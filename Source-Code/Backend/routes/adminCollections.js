const express = require('express');
const db = require('../db');

const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const {
    createNotification
} = require('../services/notificationService');

const {
    calculateFinalReward
} = require('../services/rewardCalculationService');

const router = express.Router();

router.use(authenticateToken);
router.use(requireAdmin);

// Validate PostgreSQL IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Common collection details
const collectionDetailsQuery = `
    SELECT
        cr.*,
        f.title AS furniture_title,
        f.description AS furniture_description,
        f.category_id,
        f.status AS furniture_status,
        u.user_id AS owner_id,
        u.full_name AS owner_name,
        u.email AS owner_email,
        p.company_name AS partner_name,
        ar.detected_type,
        CASE
                    WHEN f.assessment_status IN (
                        'review_approved',
                        'assessment_completed'
                    )
                    THEN CASE
                        WHEN f.condition IN ('Good', 'Damaged')
                        THEN f.condition
                        ELSE NULL
                    END

                    WHEN f.assessment_status IN (
                        'pending_review',
                        'processing',
                        'resubmission_required',
                        'review_cancelled'
                    )
                    THEN NULL

                    ELSE ar.condition
                END AS ai_condition,
                ar.condition AS original_ai_condition,
        ar.confidence AS ai_confidence,
        ar.damage_description,
                ar.sofa_seats_estimate,
                ar.damage_evidence_score,
                ar.original_response->>'quantity' AS quantity,
                f.assessment_status,
                ar.estimated_points_min,
                ar.estimated_points_max,
                admin.full_name AS verified_by_name,
        rejected_admin.full_name AS rejected_by_name,
        rt.points AS awarded_points,
        rt.transaction_id AS reward_transaction_id,
        rt.created_at AS reward_awarded_at,
        (
            SELECT COALESCE(
                jsonb_agg(
                    jsonb_build_object(
                        'image_id', fi.image_id
                    )
                    ORDER BY fi.image_id
                ),
                '[]'::jsonb
            )
            FROM furniture_images fi
            WHERE fi.furniture_id = f.furniture_id
        ) AS images
    FROM collection_requests cr
    INNER JOIN furniture f
        ON f.furniture_id = cr.furniture_id
    INNER JOIN users u
        ON u.user_id = f.user_id
    LEFT JOIN partners p
        ON p.partner_id = cr.partner_id
    LEFT JOIN ai_results ar
        ON ar.furniture_id = f.furniture_id
    LEFT JOIN users admin
        ON admin.user_id = cr.verified_by
    LEFT JOIN users rejected_admin
        ON rejected_admin.user_id = cr.rejected_by
    LEFT JOIN reward_transactions rt
        ON rt.request_id = cr.request_id
        AND rt.transaction_type = 'earned'
`;

// 1. Retrieve collections
router.get('/', async (req, res) => {
    try {
        const status = req.query.status || 'collected';

        const allowedStatuses = [
            'pending',
            'accepted',
            'scheduled',
            'collected',
            'verified',
            'rejected',
            'cancelled',
            'all'
        ];

        if (!allowedStatuses.includes(status)) {
            return res.status(400).json({
                message: 'Invalid collection status'
            });
        }

        const values = [];

        let query = collectionDetailsQuery;

        if (status !== 'all') {
            query += ' WHERE cr.status = $1';
            values.push(status);
        }

        query += ' ORDER BY cr.updated_at DESC';

        const result = await db.query(
            query,
            values
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(
            'Admin collection retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve collections'
        });
    }
});

// 2. Retrieve specific collection details
router.get('/:id', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const result = await db.query(
            collectionDetailsQuery +
            ' WHERE cr.request_id = $1',
            [req.params.id]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        return res.json(result.rows[0]);

    } catch (error) {
        console.error(
            'Admin collection details error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve collection details'
        });
    }
});

// 3. Verify collection and award reward points
router.patch('/:id/verify', async (req, res) => {
    let client;

    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        // Lock collection and furniture records
        const collectionResult = await client.query(
            `SELECT
                cr.*,
                f.status AS furniture_status,
                f.user_id AS owner_id,
                f.title AS furniture_title
             FROM collection_requests cr
             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id
             WHERE cr.request_id = $1
             FOR UPDATE OF cr, f`,
            [req.params.id]
        );

        if (collectionResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        const collection = collectionResult.rows[0];

        // Prevent repeated verification
        if (
            collection.status === 'verified' ||
            collection.verified_at !== null ||
            collection.verified_by !== null
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection has already been verified'
            });
        }

        // Prevent verification of rejected collections
        if (
            collection.status === 'rejected' ||
            collection.rejected_at !== null ||
            collection.rejected_by !== null
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Rejected collections cannot be verified'
            });
        }

        // Only completed collections can be verified
        if (collection.status !== 'collected') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection must be completed before verification'
            });
        }

        // Verify furniture status
        if (collection.furniture_status !== 'collected') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture has not been marked as collected'
            });
        }

        // Verify collection information
        if (
            !collection.partner_id ||
            !collection.collected_at ||
            !collection.scheduled_at
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection information is incomplete'
            });
        }

        // Check accepted partner match
        const matchResult = await client.query(
            `SELECT match_id
             FROM partner_matches
             WHERE request_id = $1
             AND partner_id = $2
             AND status = 'accepted'
             FOR SHARE`,
            [
                collection.request_id,
                collection.partner_id
            ]
        );

        if (matchResult.rows.length !== 1) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Valid accepted partner match is required'
            });
        }

        // Verify admin authorization
        const adminResult = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND role = 'admin'
             AND is_active = true
             FOR SHARE`,
            [req.admin.user_id]
        );

        if (adminResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Active admin access is required'
            });
        }

        const body = req.body ?? {};

        const allowedFields = [
            'quality',
            'category',
            'condition',
            'sofa_seats',
            'correction_reason'
        ];

        const fail = async (status, message) => {
            await client.query('ROLLBACK');
            return res.status(status).json({ message });
        };

        if (
            typeof body !== 'object' ||
            Array.isArray(body) ||
            Object.keys(body).some(
                key => !allowedFields.includes(key)
            )
        ) {
            return await fail(
                400,
                'Invalid reward verification fields'
            );
        }

        if (
            !['poor', 'average', 'good'].includes(
                collection.partner_quality
            ) ||
            !collection.partner_inspected_at
        ) {
            return await fail(
                409,
                'Partner inspection is required before verification'
            );
        }

        const quality = body.quality;
        const category = body.category;
        const condition = body.condition;

        const sofaSeats = body.sofa_seats ?? null;

        const correctionReason =
            typeof body.correction_reason === 'string'
                ? body.correction_reason.trim()
                : '';

        if (!['poor', 'average', 'good'].includes(quality)) {
            return await fail(400, 'Invalid furniture quality');
        }

        if (!['chair', 'table', 'sofa'].includes(category)) {
            return await fail(400, 'Invalid furniture category');
        }

        if (!['Good', 'Damaged'].includes(condition)) {
            return await fail(400, 'Invalid furniture condition');
        }

        if (
            category === 'sofa' &&
            (
                !Number.isSafeInteger(sofaSeats) ||
                sofaSeats < 1 ||
                sofaSeats > 11930464
            )
        ) {
            return await fail(400, 'Invalid sofa seat count');
        }

        if (category !== 'sofa' && sofaSeats !== null) {
            return await fail(
                400,
                'Seat count is only applicable to sofas'
            );
        }

        if (
            correctionReason.length > 1000 ||
            (
                body.correction_reason != null &&
                typeof body.correction_reason !== 'string'
            )
        ) {
            return await fail(400, 'Invalid correction reason');
        }

        const aiResult = await client.query(
            `SELECT
                ar.detected_type,
                ar.sofa_seats_estimate,
                ar.estimated_points_min,
                ar.estimated_points_max,
                f.condition AS effective_condition,
                f.assessment_status
             FROM ai_results ar
             INNER JOIN furniture f
                ON f.furniture_id = ar.furniture_id
             WHERE ar.furniture_id = $1
             FOR SHARE OF ar`,
            [collection.furniture_id]
        );

        if (aiResult.rows.length !== 1) {
            return await fail(
                409,
                'AI assessment is required before verification'
            );
        }

        const assessment = aiResult.rows[0];

        const pendingReview = await client.query(
            `SELECT review_id
             FROM assessment_reviews
             WHERE furniture_id = $1
             AND status = 'pending'`,
            [collection.furniture_id]
        );

        if (
            pendingReview.rows.length > 0 ||
            !['Good', 'Damaged'].includes(
                assessment.effective_condition
            )
        ) {
            return await fail(
                409,
                'Furniture assessment must be resolved first'
            );
        }

        const corrected =
            quality !== collection.partner_quality ||
            category !== assessment.detected_type ||
            condition !== assessment.effective_condition ||
            sofaSeats !== (
                assessment.detected_type === 'sofa'
                    ? assessment.sofa_seats_estimate
                    : null
            );

        if (corrected && !correctionReason) {
            return await fail(
                400,
                'Explain why the original inspection or assessment was corrected'
            );
        }

        let calculation;

        try {
            calculation = calculateFinalReward({
                category,
                condition,
                sofaSeats,
                quality
            });
        } catch (error) {
            return await fail(
                400,
                'Unable to calculate a valid furniture reward'
            );
        }

        const rewardPoints = calculation.final_points;
// Prevent duplicate rewards
        const existingReward = await client.query(
            `SELECT transaction_id
             FROM reward_transactions
             WHERE request_id = $1
             AND transaction_type = 'earned'`,
            [collection.request_id]
        );

        if (existingReward.rows.length > 0) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Reward points have already been awarded for this collection'
            });
        }

        // Retrieve partner account
        const partnerResult = await client.query(
            `SELECT user_id
             FROM partners
             WHERE partner_id = $1`,
            [collection.partner_id]
        );

        if (partnerResult.rows.length !== 1) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection partner information is missing'
            });
        }

        const partnerUserId =
            partnerResult.rows[0].user_id;

        const furnitureTitle =
            collection.furniture_title || 'Furniture';

        // Verify collection
        const updateResult = await client.query(
            `UPDATE collection_requests
             SET status = 'verified',
                 admin_quality = $3,
                 admin_reward_category = $4,
                 admin_reward_condition = $5,
                 admin_reward_sofa_seats = $6,
                 admin_reward_correction_reason = $7,
                 verified_by = $1,
                 verified_at = CURRENT_TIMESTAMP,
                 updated_at = CURRENT_TIMESTAMP
             WHERE request_id = $2
             RETURNING *`,
            [
                req.admin.user_id,
                collection.request_id,
                quality,
                category,
                condition,
                sofaSeats,
                correctionReason || null
            ]
        );

        // Award points
        const rewardResult = await client.query(
            `INSERT INTO reward_transactions (
                user_id,
                request_id,
                points,
                transaction_type,
                description
             )
             VALUES ($1, $2, $3, 'earned', $4)
             RETURNING *`,
            [
                collection.owner_id,
                collection.request_id,
                rewardPoints,
                `Reward for verified furniture collection: ${furnitureTitle}`
            ]
        );

        // Calculate current balance
        const balanceResult = await client.query(
            `SELECT
                COALESCE(
                    SUM(
                        CASE
                            WHEN transaction_type = 'earned'
                                THEN points
                            WHEN transaction_type = 'redeemed'
                                THEN -points
                            ELSE 0
                        END
                    ),
                    0
                ) AS balance
             FROM reward_transactions
             WHERE user_id = $1`,
            [collection.owner_id]
        );

        // Notify furniture owner
        await createNotification(
            collection.owner_id,
            'Collection Verified',
            `Your furniture collection for "${furnitureTitle}" has been successfully verified by the Baddel admin.`,
            client, { notification_type: "verified", collection_request_id: collection.request_id }
        );

        // Notify owner about reward points
        await createNotification(
            collection.owner_id,
            'Reward Points Earned',
            `You have earned ${rewardPoints} reward points for your furniture "${furnitureTitle}". You can view your points in your rewards balance.`,
            client, { notification_type: "reward_earned", collection_request_id: collection.request_id }
        );

        // Notify partner
        await createNotification(
            partnerUserId,
            'Collection Verified',
            `The collection of "${furnitureTitle}" (request #${collection.request_id}) has been successfully verified by the Baddel admin.`,
            client, { notification_type: "verified", collection_request_id: collection.request_id }
        );

        await client.query('COMMIT');

        return res.status(200).json({
            message: 'Collection verified successfully',
            collection_request: updateResult.rows[0],
            reward: rewardResult.rows[0],
            awarded_points: rewardPoints,
            current_balance: Number(
                balanceResult.rows[0].balance
            )
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        if (
            error.code === '23505' &&
            error.constraint === 'unique_collection_reward'
        ) {
            return res.status(409).json({
                message: 'Reward points have already been awarded for this collection'
            });
        }

        console.error(
            'Collection verification and reward error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to verify collection and award reward points'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// 4. Reject a completed collection
router.patch('/:id/reject', async (req, res) => {
    let client;

    try {
        // Validate collection ID
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const { rejection_reason } = req.body || {};

        // Validate rejection reason
        if (
            typeof rejection_reason !== 'string' ||
            rejection_reason.trim().length === 0 ||
            rejection_reason.trim().length > 1000
        ) {
            return res.status(400).json({
                message: 'Rejection reason must contain between 1 and 1000 characters'
            });
        }

        const reason = rejection_reason.trim();

        client = await db.connect();

        await client.query('BEGIN');

        // Lock collection and furniture
        const collectionResult = await client.query(
            `SELECT
                cr.*,
                f.status AS furniture_status,
                f.user_id AS owner_id,
                f.title AS furniture_title
             FROM collection_requests cr
             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id
             WHERE cr.request_id = $1
             FOR UPDATE OF cr, f`,
            [req.params.id]
        );

        if (collectionResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        const collection = collectionResult.rows[0];

        // Prevent repeated rejection
        if (
            collection.status === 'rejected' ||
            collection.rejected_at !== null ||
            collection.rejected_by !== null
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection has already been rejected'
            });
        }

        // Protect verified collections
        if (
            collection.status === 'verified' ||
            collection.verified_at !== null ||
            collection.verified_by !== null
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Verified collections cannot be rejected'
            });
        }

        // Only collected requests can be rejected
        if (collection.status !== 'collected') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Only completed collections can be rejected'
            });
        }

        // Verify furniture status
        if (collection.furniture_status !== 'collected') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture has not been marked as collected'
            });
        }

        // Verify collection information
        if (
            !collection.partner_id ||
            !collection.collected_at ||
            !collection.scheduled_at
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection information is incomplete'
            });
        }

        // Verify accepted partner match
        const matchResult = await client.query(
            `SELECT match_id
             FROM partner_matches
             WHERE request_id = $1
             AND partner_id = $2
             AND status = 'accepted'
             FOR SHARE`,
            [
                collection.request_id,
                collection.partner_id
            ]
        );

        if (matchResult.rows.length !== 1) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Valid accepted partner match is required'
            });
        }

        // Recheck admin authorization
        const adminResult = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND role = 'admin'
             AND is_active = true
             FOR SHARE`,
            [req.admin.user_id]
        );

        if (adminResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Active admin access is required'
            });
        }

        // Ensure no reward has already been awarded
        const existingReward = await client.query(
            `SELECT transaction_id
             FROM reward_transactions
             WHERE request_id = $1
             AND transaction_type = 'earned'`,
            [collection.request_id]
        );

        if (existingReward.rows.length > 0) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collections with awarded rewards cannot be rejected'
            });
        }

        // Retrieve assigned partner account
        const partnerResult = await client.query(
            `SELECT user_id
             FROM partners
             WHERE partner_id = $1`,
            [collection.partner_id]
        );

        if (partnerResult.rows.length !== 1) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection partner information is missing'
            });
        }

        const partnerUserId =
            partnerResult.rows[0].user_id;

        const furnitureTitle =
            collection.furniture_title || 'Furniture';

        // Reject collection and preserve history
        const rejectedResult = await client.query(
            `UPDATE collection_requests
             SET status = 'rejected',
                 rejection_reason = $1,
                 rejected_by = $2,
                 rejected_at = CURRENT_TIMESTAMP,
                 updated_at = CURRENT_TIMESTAMP
             WHERE request_id = $3
             RETURNING *`,
            [
                reason,
                req.admin.user_id,
                collection.request_id
            ]
        );

        // Furniture remains collected.
        // Accepted partner match is preserved.
        // No reward transaction is created.

        // Notify furniture owner
        await createNotification(
            collection.owner_id,
            'Collection Rejected',
            `Your collection request #${collection.request_id} for "${furnitureTitle}" has been rejected during admin verification. Reason: ${reason}. No reward points have been awarded. Please contact Baddel support if you need assistance.`,
            client, { notification_type: "rejected", collection_request_id: collection.request_id }
        );

        // Notify assigned partner
        await createNotification(
            partnerUserId,
            'Collection Rejected',
            `The collection of "${furnitureTitle}" (request #${collection.request_id}) has been rejected during admin verification. Reason: ${reason}. Please contact Baddel support if you need assistance.`,
            client, { notification_type: "rejected", collection_request_id: collection.request_id }
        );

        // Commit rejection and notifications together
        await client.query('COMMIT');

        return res.status(200).json({
            message: 'Collection rejected successfully',
            collection_request: rejectedResult.rows[0],
            awarded_points: 0
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Collection rejection error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to reject collection'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

router.get('/:id/images/:imageId', async (req, res) => {
    try {
        res.set('Cache-Control', 'private, no-store');

        const { id, imageId } = req.params;

        if (!validId(id) || !validId(imageId)) {
            return res.status(400).json({
                message: 'Invalid photograph identifiers'
            });
        }

        const result = await db.query(`
            SELECT fi.google_drive_file_id
            FROM furniture_images fi
            INNER JOIN collection_requests cr
                ON cr.furniture_id = fi.furniture_id
            WHERE cr.request_id = $1
              AND fi.image_id = $2
              AND cr.status IN (
                  'collected',
                  'verified',
                  'rejected'
              )
`, [id, imageId]);

        if (!result.rows.length) {
            return res.status(404).json({
                message: 'Photograph not available'
            });
        }

        const { drive } = require('../googleDrive');
        const fileId = result.rows[0].google_drive_file_id;

        const metadata = await drive.files.get({
            fileId,
            fields: 'mimeType,size,trashed'
        }, {
            timeout: 30000
        });

        const mime = metadata.data.mimeType;
        const size = Number(metadata.data.size);
        const maxSize = 5 * 1024 * 1024;

        if (
            metadata.data.trashed ||
            !['image/jpeg', 'image/png', 'image/webp'].includes(mime) ||
            !Number.isSafeInteger(size) ||
            size <= 0 ||
            size > maxSize
        ) {
            return res.status(404).json({
                message: 'Photograph not available'
            });
        }

        const photo = await drive.files.get({
            fileId,
            alt: 'media'
        }, {
            responseType: 'stream',
            timeout: 60000
        });

        const chunks = [];
        let total = 0;

        for await (const chunk of photo.data) {
            const buffer = Buffer.from(chunk);
            total += buffer.length;

            if (total > maxSize || total > size) {
                photo.data.destroy();
                throw new Error('Invalid photograph size');
            }

            chunks.push(buffer);
        }

        if (total !== size) {
            throw new Error('Incomplete photograph');
        }

        res.set({
            'Content-Type': mime,
            'Content-Length': String(total),
            'X-Content-Type-Options': 'nosniff'
        });

        return res.send(Buffer.concat(chunks));

    } catch (error) {
        console.error('Admin collection photograph retrieval failed');

        return res.status(500).json({
            message: 'Unable to retrieve photograph'
        });
    }
});


module.exports = router;