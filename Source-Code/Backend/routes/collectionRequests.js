const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const {
    isValidCondition
} = require('../services/conditionService');

const {
    generateMatches
} = require('../services/matchingService');

const {
    createNotification
} = require('../services/notificationService');

const router = express.Router();

router.use(authenticateToken);

// Validate PostgreSQL IDs
function validId(id) {
    return (
        typeof id === 'number' ||
        typeof id === 'string'
    ) &&
        /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Get active user
async function getActiveUser(firebaseUid) {
    const result = await db.query(
        `SELECT user_id, role
         FROM users
         WHERE firebase_uid = $1
         AND is_active = true`,
        [firebaseUid]
    );

    return result.rows[0];
}

// ==================================================
// 1. SUBMIT COLLECTION REQUEST
// ==================================================

router.post('/', async (req, res) => {
    let client;

    try {
        const {
            furniture_id,
            address_id
        } = req.body || {};

        if (
            !validId(furniture_id) ||
            !validId(address_id)
        ) {
            return res.status(400).json({
                message: 'Valid furniture and address IDs are required'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        // Lock user account
        const userResult = await client.query(
            `SELECT user_id, role, is_active, full_name, phone
             FROM users
             WHERE firebase_uid = $1
             FOR UPDATE`,
            [req.user.uid]
        );

        if (userResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'User not found'
            });
        }

        const user = userResult.rows[0];

        if (user.is_active !== true) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Account is deactivated'
            });
        }

        if (user.role !== 'user') {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Only regular users can submit furniture'
            });
        }

        // Require customer contact information before collection.
        const customerName = String(user.full_name ?? '').trim();

        const customerPhone = String(user.phone ?? '').trim();

        const normalizedPhone = customerPhone.replace(
            /[\s()-]/g,
            ''
        );

        if (
            !customerName ||
            !/^\+?[0-9]{7,15}$/.test(normalizedPhone) ||
            customerPhone.length > 20
        ) {
            await client.query('ROLLBACK');

            return res.status(400).json({
                code: 'CUSTOMER_CONTACT_REQUIRED',
                message:
                    'Please complete your full name and valid phone number in your profile before submitting a collection request.'
            });
        }

        // Lock furniture
        const furnitureResult = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1
             AND user_id = $2
             FOR UPDATE`,
            [furniture_id, user.user_id]
        );

        if (furnitureResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Furniture not found'
            });
        }

        const furniture = furnitureResult.rows[0];

        // Prevent duplicate submissions
        const existingRequest = await client.query(
            `SELECT request_id
             FROM collection_requests
             WHERE furniture_id = $1`,
            [furniture_id]
        );

        if (existingRequest.rows.length > 0) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'A collection request already exists'
            });
        }

        // Require completed furniture analysis
        if (furniture.status !== 'analyzed') {
            await client.query('ROLLBACK');

            return res.status(400).json({
                message: 'Furniture analysis must be completed first'
            });
        }

        if (!furniture.category_id) {
            await client.query('ROLLBACK');

            return res.status(400).json({
                message: 'Furniture category is required'
            });
        }

        // Retrieve AI assessment
        const aiResult = await client.query(
            `SELECT *
             FROM ai_results
             WHERE furniture_id = $1
             FOR UPDATE`,
            [furniture_id]
        );

        const assessment = aiResult.rows[0];

        const reviewResult = await client.query(
            `SELECT review_id, status, final_condition
             FROM assessment_reviews
             WHERE furniture_id = $1
             ORDER BY created_at DESC, review_id DESC
             LIMIT 1`,
            [furniture_id]
        );

        const latestReview = reviewResult.rows[0];

        const pendingReview = await client.query(
            `SELECT review_id
             FROM assessment_reviews
             WHERE furniture_id = $1
             AND status = 'pending'
             LIMIT 1`,
            [furniture_id]
        );

        let effectiveCondition = null;

        if (
            assessment &&
            pendingReview.rows.length === 0
        ) {
            if (
                furniture.assessment_status ===
                    'review_approved' &&
                latestReview &&
                ['approved_good', 'approved_damaged']
                    .includes(latestReview.status) &&
                ['Good', 'Damaged']
                    .includes(latestReview.final_condition) &&
                furniture.condition ===
                    latestReview.final_condition
            ) {
                effectiveCondition =
                    latestReview.final_condition;

            } else if (
                furniture.assessment_status ===
                    'assessment_completed' &&
                assessment.manual_review_required === false &&
                ['Good', 'Damaged']
                    .includes(assessment.condition) &&
                furniture.condition === assessment.condition
            ) {
                effectiveCondition = assessment.condition;
            }
        }

        if (!effectiveCondition) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message:
                    'A completed and approved furniture assessment is required'
            });
        }

        // Verify address ownership
        const addressResult = await client.query(
            `SELECT *
             FROM user_addresses
             WHERE address_id = $1
             AND user_id = $2`,
            [address_id, user.user_id]
        );

        if (addressResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Address not found'
            });
        }

        const address = addressResult.rows[0];

        if (
            !address.city?.trim() ||
            !address.district?.trim() ||
            !address.street?.trim()
        ) {
            await client.query('ROLLBACK');

            return res.status(400).json({
                message: 'Collection address is incomplete'
            });
        }

        // Create permanent address snapshot
        const collectionAddress = [
            address.city,
            address.district,
            address.street,
            address.building
        ].filter(Boolean).join(', ');

        // Create collection request
        const requestResult = await client.query(
            `INSERT INTO collection_requests (
                furniture_id,
                collection_address,
                collection_method,
                city,
                district,
                street,
                building,
                instructions,
                status
             )
             VALUES (
                $1, $2, $3, $4, $5,
                $6, $7, $8, 'pending'
             )
             RETURNING *`,
            [
                furniture_id,
                collectionAddress,
                'Partner Collection',
                address.city,
                address.district,
                address.street,
                address.building,
                address.instructions
            ]
        );

        const collectionRequest =
            requestResult.rows[0];

        // Update furniture status
        await client.query(
            `UPDATE furniture
             SET status = 'submitted',
                 updated_at = CURRENT_TIMESTAMP
             WHERE furniture_id = $1`,
            [furniture_id]
        );

        // Generate eligible partner matches
        const matches = await generateMatches(
            client,
            collectionRequest.request_id
        );

        // Automatic notifications
        const furnitureTitle =
            furniture.title?.trim() ||
            'your furniture';

        const requestId =
            collectionRequest.request_id;

        await createNotification(
            user.user_id,
            'Collection Request Submitted',
            `Your collection request #${requestId} for "${furnitureTitle}" has been submitted successfully.`,
            client, { notification_type: "collection_submitted", collection_request_id: requestId }
        );

        if (matches.length > 0) {

            await createNotification(
                user.user_id,
                'Suitable Partners Found',
                `Suitable partners have been found for your collection request #${requestId}. You will be notified when a partner accepts your request.`,
                client, { notification_type: "partners_found", collection_request_id: requestId }
            );

            const matchedPartners = await client.query(
                `SELECT DISTINCT
                    p.user_id
                 FROM partner_matches pm

                 INNER JOIN partners p
                    ON pm.partner_id = p.partner_id

                 INNER JOIN users u
                    ON p.user_id = u.user_id

                 WHERE pm.request_id = $1
                 AND pm.status = 'available'
                 AND p.application_status = 'approved'
                 AND p.agreement_approved = true
                 AND u.role = 'partner'
                 AND u.is_active = true

                 ORDER BY p.user_id`,
                [requestId]
            );

            for (const partner of matchedPartners.rows) {
                await createNotification(
                    partner.user_id,
                    'New Furniture Match',
                    `A new furniture collection opportunity for "${furnitureTitle}" is available. Open your matches to review collection request #${requestId}.`,
                    client, { notification_type: "new_match", collection_request_id: requestId }
                );
            }

        } else {

            await createNotification(
                user.user_id,
                'Waiting for Suitable Partners',
                `Your collection request #${requestId} is pending because no suitable partners are currently available.`,
                client, { notification_type: "waiting_for_partners", collection_request_id: requestId }
            );
        }

        await client.query('COMMIT');

        return res.status(201).json({
            message: 'Collection request submitted successfully',

            collection_request: collectionRequest,

            matching: {
                matched_partners: matches.length,

                status: matches.length > 0
                    ? 'matches_found'
                    : 'waiting_for_partners',

                message: matches.length > 0
                    ? 'Suitable partners have been found'
                    : 'Your request is waiting for suitable partners'
            }
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Collection submission error:',
            error.message
        );

        if (error.code === '23505') {
            return res.status(409).json({
                message: 'A collection request already exists'
            });
        }

        return res.status(500).json({
            message: 'Failed to submit collection request'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// ==================================================
// 2. GET USER'S COLLECTION REQUESTS
// ==================================================

router.get('/', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        const result = await db.query(
            `SELECT
                cr.*,
                f.title AS furniture_title,
                f.description AS furniture_description,
                f.category_id,
                f.status AS furniture_status,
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
                p.company_name AS partner_name,

                (
                    SELECT SUM(rt.points)::int
                    FROM reward_transactions rt
                    WHERE rt.request_id = cr.request_id
                    AND rt.user_id = f.user_id
                    AND rt.transaction_type = 'earned'
                    AND cr.status = 'verified'
                ) AS awarded_points,

                (
                    SELECT COUNT(*)::int
                    FROM partner_matches pm
                    WHERE pm.request_id = cr.request_id
                    AND pm.status = 'available'
                ) AS available_matches

             FROM collection_requests cr

             INNER JOIN furniture f
                ON cr.furniture_id = f.furniture_id

             LEFT JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id

             LEFT JOIN partners p
                ON cr.partner_id = p.partner_id

             WHERE f.user_id = $1

             ORDER BY cr.created_at DESC`,
            [user.user_id]
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to retrieve collection requests'
        });
    }
});

// ==================================================
// 3. GET SPECIFIC COLLECTION REQUEST
// ==================================================

router.get('/:id', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const result = await db.query(
            `SELECT
                cr.*,
                f.title AS furniture_title,
                f.description AS furniture_description,
                f.category_id,
                f.status AS furniture_status,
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
                p.company_name AS partner_name,

                (
                    SELECT SUM(rt.points)::int
                    FROM reward_transactions rt
                    WHERE rt.request_id = cr.request_id
                    AND rt.user_id = f.user_id
                    AND rt.transaction_type = 'earned'
                    AND cr.status = 'verified'
                ) AS awarded_points,

                (
                    SELECT COUNT(*)::int
                    FROM partner_matches pm
                    WHERE pm.request_id = cr.request_id
                    AND pm.status = 'available'
                ) AS available_matches

             FROM collection_requests cr

             INNER JOIN furniture f
                ON cr.furniture_id = f.furniture_id

             LEFT JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id

             LEFT JOIN partners p
                ON cr.partner_id = p.partner_id

             WHERE cr.request_id = $1
             AND f.user_id = $2`,
            [req.params.id, user.user_id]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        return res.json(result.rows[0]);

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to retrieve collection request'
        });
    }
});

// ==================================================
// 4. CANCEL COLLECTION REQUEST
// ==================================================

router.patch('/:id/cancel', async (req, res) => {
    let client;

    try {
        // Validate collection request ID
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const requestId = Number(req.params.id);

        // Validate cancellation reason
        const { cancellation_reason } = req.body || {};

        if (
            typeof cancellation_reason !== 'string' ||
            cancellation_reason.trim().length === 0 ||
            cancellation_reason.trim().length > 500 ||
            cancellation_reason.includes('\u0000')
        ) {
            return res.status(400).json({
                message: 'Cancellation reason must contain between 1 and 500 characters'
            });
        }

        const reason = cancellation_reason.trim();

        // Verify user account
        const user = await getActiveUser(req.user.uid);

        if (!user) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        if (user.role !== 'user') {
            return res.status(403).json({
                message: 'Only regular users can cancel collection requests'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        // Lock collection request first.
        // Prevent simultaneous acceptance,
        // scheduling, collection and cancellation.
        const requestResult = await client.query(
            `SELECT cr.*
             FROM collection_requests cr
             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id
             WHERE cr.request_id = $1
             AND f.user_id = $2
             FOR UPDATE OF cr`,
            [
                requestId,
                user.user_id
            ]
        );

        if (requestResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        const collection = requestResult.rows[0];

        // Recheck user authorization
        const activeUserResult = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND firebase_uid = $2
             AND role = 'user'
             AND is_active = true
             FOR NO KEY UPDATE`,
            [
                user.user_id,
                req.user.uid
            ]
        );

        if (activeUserResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Active regular user access required'
            });
        }

        // Prevent duplicate cancellation
        if (collection.status === 'cancelled') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection request is already cancelled'
            });
        }

        // Allow cancellation before collection
        const cancellableStatuses = [
            'pending',
            'accepted',
            'scheduled'
        ];

        if (
            !cancellableStatuses.includes(collection.status) ||
            collection.collected_at !== null ||
            collection.verified_at !== null ||
            collection.verified_by !== null
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection cannot be cancelled in its current status'
            });
        }

        // Lock and verify furniture ownership
        const furnitureResult = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1
             AND user_id = $2
             FOR UPDATE`,
            [
                collection.furniture_id,
                user.user_id
            ]
        );

        if (furnitureResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Furniture not found'
            });
        }

        const furniture = furnitureResult.rows[0];

        if (furniture.status !== 'submitted') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture cannot be cancelled in its current status'
            });
        }

        // Additional reward protection
        const rewardResult = await client.query(
            `SELECT transaction_id
             FROM reward_transactions
             WHERE request_id = $1
             AND transaction_type = 'earned'`,
            [requestId]
        );

        if (rewardResult.rows.length > 0) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection cannot be cancelled after rewards have been awarded'
            });
        }

        // Update collection request.
        // Keep partner_id and scheduled_at for history.
        const cancelledRequest = await client.query(
            `UPDATE collection_requests
             SET status = 'cancelled',
                 cancellation_reason = $1,
                 cancelled_at = clock_timestamp(),
                 cancelled_by = $2,
                 updated_at = clock_timestamp()
             WHERE request_id = $3
             RETURNING *`,
            [
                reason,
                user.user_id,
                requestId
            ]
        );

        // Update furniture status
        const cancelledFurniture = await client.query(
            `UPDATE furniture
             SET status = 'cancelled',
                 updated_at = clock_timestamp()
             WHERE furniture_id = $1
             RETURNING *`,
            [collection.furniture_id]
        );

        // Expire available and accepted matches.
        // Preserve declined and previously expired matches.
        const expiredMatches = await client.query(
            `UPDATE partner_matches
             SET status = 'expired'
             WHERE request_id = $1
             AND status IN ('available', 'accepted')
             RETURNING partner_id`,
            [requestId]
        );

        // Identify affected partners
        const affectedPartnerIds = [
            ...new Set([
                ...expiredMatches.rows.map(
                    match => match.partner_id
                ),
                collection.partner_id
            ].filter(id => id !== null))
        ];

        const furnitureTitle =
            furniture.title?.trim() ||
            'your furniture';

        // Notify furniture owner
        await createNotification(
            user.user_id,
            'Collection Request Cancelled',
            `Your collection request #${requestId} for "${furnitureTitle}" has been cancelled successfully. No reward points will be awarded for this request.`,
            client, { notification_type: "cancelled", collection_request_id: requestId }
        );

        // Notify affected partners
        let notifiedPartners = 0;

        if (affectedPartnerIds.length > 0) {

            const partnerResult = await client.query(
                `SELECT DISTINCT
                    p.user_id
                 FROM partners p
                 INNER JOIN users u
                    ON u.user_id = p.user_id
                 WHERE p.partner_id = ANY($1::int[])
                 AND u.user_id <> $2
                 ORDER BY p.user_id`,
                [
                    affectedPartnerIds,
                    user.user_id
                ]
            );

            for (const partner of partnerResult.rows) {

                await createNotification(
                    partner.user_id,
                    'Collection Request Cancelled',
                    `Collection request #${requestId} for "${furnitureTitle}" has been cancelled by the furniture owner. This collection is no longer available.`,
                    client, { notification_type: "cancelled", collection_request_id: requestId }
                );

                notifiedPartners++;
            }
        }

        // Commit all cancellation changes together
        await client.query('COMMIT');

        return res.status(200).json({
            message: 'Collection request cancelled successfully',

            collection_request:
                cancelledRequest.rows[0],

            furniture:
                cancelledFurniture.rows[0],

            expired_matches:
                expiredMatches.rowCount,

            notified_partners:
                notifiedPartners
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Collection cancellation error:',
            error.message
        );

        if (
            error.code === '40P01' ||
            error.code === '40001'
        ) {
            return res.status(409).json({
                message: 'Collection is being updated. Please try again.'
            });
        }

        return res.status(500).json({
            message: 'Failed to cancel collection request'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

module.exports = router;