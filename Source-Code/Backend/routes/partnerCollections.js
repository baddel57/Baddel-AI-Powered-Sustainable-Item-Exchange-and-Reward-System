const express = require('express');
const db = require('../db');

const authenticateToken = require('../middleware/auth');
const requirePartner = require('../middleware/requirePartner');

const {
    createNotification
} = require('../services/notificationService');

const {
    notifyAdmins
} = require('../services/notificationService');

const router = express.Router();

router.use(authenticateToken);
router.use(requirePartner);

// Validate PostgreSQL IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Validate collection date and time
function validSchedule(value) {
    if (typeof value !== 'string') {
        return false;
    }

    const pattern =
        /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})$/;

    if (!pattern.test(value)) {
        return false;
    }

    const date = new Date(value);

    return !Number.isNaN(date.getTime()) &&
        date.getTime() > Date.now();
}

// Format collection date using Saudi Arabia time
function formatSchedule(value) {
    return new Intl.DateTimeFormat('en-GB', {
        timeZone: 'Asia/Riyadh',
        weekday: 'long',
        day: 'numeric',
        month: 'long',
        year: 'numeric',
        hour: 'numeric',
        minute: '2-digit',
        hour12: true
    }).format(new Date(value));
}

// 1. Get all assigned collections
router.get('/', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT
                cr.request_id,
                cr.furniture_id,
                cr.partner_id,
                cr.status,
                cr.collection_method,
                cr.city,
                cr.district,
                cr.scheduled_at,
                cr.created_at,
                cr.updated_at,
                cr.collected_at,
                cr.verified_by,
                cr.verified_at,
                cr.cancelled_at,
                cr.cancelled_by,
                cr.cancellation_reason,
                cr.rejected_at,
                cr.rejected_by,
                cr.rejection_reason,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN u.full_name
                    ELSE NULL
                END AS customer_name,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN u.phone
                    ELSE NULL
                END AS customer_phone,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.collection_address
                    ELSE NULL
                END AS collection_address,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.street
                    ELSE NULL
                END AS street,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.building
                    ELSE NULL
                END AS building,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.instructions
                    ELSE NULL
                END AS instructions,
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
                ar.detected_type,
                ar.confidence,
                ar.damage_evidence_score,
                ar.sofa_seats_estimate,
                ar.estimated_points_min,
                ar.estimated_points_max,
                cr.partner_quality,
                cr.partner_inspection_notes,
                cr.partner_inspected_at,
                cr.admin_quality,
                cr.admin_reward_category,
                cr.admin_reward_condition,
                cr.admin_reward_sofa_seats,
                ar.damage_description,
                ar.original_response->>'quantity' AS quantity,
                f.assessment_status,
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
             LEFT JOIN users u
                ON u.user_id = f.user_id
             LEFT JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id
             WHERE cr.partner_id = $1
             ORDER BY cr.created_at DESC`,
            [req.partner.partner_id]
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to retrieve collections'
        });
    }
});

// 2. Get a specific assigned collection
router.get('/:id', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const result = await db.query(
            `SELECT
                cr.request_id,
                cr.furniture_id,
                cr.partner_id,
                cr.status,
                cr.collection_method,
                cr.city,
                cr.district,
                cr.scheduled_at,
                cr.created_at,
                cr.updated_at,
                cr.collected_at,
                cr.verified_by,
                cr.verified_at,
                cr.cancelled_at,
                cr.cancelled_by,
                cr.cancellation_reason,
                cr.rejected_at,
                cr.rejected_by,
                cr.rejection_reason,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN u.full_name
                    ELSE NULL
                END AS customer_name,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN u.phone
                    ELSE NULL
                END AS customer_phone,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.collection_address
                    ELSE NULL
                END AS collection_address,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.street
                    ELSE NULL
                END AS street,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.building
                    ELSE NULL
                END AS building,

                CASE WHEN (
                    cr.status IN ('accepted', 'scheduled')
                    AND EXISTS (
                        SELECT 1
                        FROM partner_matches pm
                        WHERE pm.request_id = cr.request_id
                        AND pm.partner_id = cr.partner_id
                        AND pm.status = 'accepted'
                    )
                )
                    THEN cr.instructions
                    ELSE NULL
                END AS instructions,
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
                ar.detected_type,
                ar.confidence,
                ar.damage_evidence_score,
                ar.sofa_seats_estimate,
                ar.estimated_points_min,
                ar.estimated_points_max,
                cr.partner_quality,
                cr.partner_inspection_notes,
                cr.partner_inspected_at,
                cr.admin_quality,
                cr.admin_reward_category,
                cr.admin_reward_condition,
                cr.admin_reward_sofa_seats,
                ar.damage_description,
                ar.original_response->>'quantity' AS quantity,
                f.assessment_status,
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
             LEFT JOIN users u
                ON u.user_id = f.user_id
             LEFT JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id
             WHERE cr.request_id = $1
             AND cr.partner_id = $2`,
            [
                req.params.id,
                req.partner.partner_id
            ]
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
            message: 'Failed to retrieve collection'
        });
    }
});

// 3. Schedule or reschedule a collection
router.patch('/:id/schedule', async (req, res) => {
    let client;

    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const { scheduled_at } = req.body || {};

        if (!validSchedule(scheduled_at)) {
            return res.status(400).json({
                message: 'A valid future collection date with timezone is required'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        // Lock collection and verify ownership
        const requestResult = await client.query(
            `SELECT *
             FROM collection_requests
             WHERE request_id = $1
             AND partner_id = $2
             FOR UPDATE`,
            [
                req.params.id,
                req.partner.partner_id
            ]
        );

        if (requestResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        const collection = requestResult.rows[0];

        // Recheck partner authorization
        const partnerResult = await client.query(
            `SELECT
                p.partner_id,
                p.company_name
             FROM partners p
             INNER JOIN users u
                ON u.user_id = p.user_id
             WHERE p.partner_id = $1
             AND p.application_status = 'approved'
             AND p.agreement_approved = true
             AND u.is_active = true
             AND u.role = 'partner'
             FOR UPDATE OF p, u`,
            [req.partner.partner_id]
        );

        if (partnerResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Approved partner access required'
            });
        }

        const partner = partnerResult.rows[0];

        // Only accepted or scheduled collections
        // can be scheduled
        if (!['accepted', 'scheduled'].includes(
            collection.status
        )) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection cannot be scheduled in its current status'
            });
        }

        // Verify furniture is still submitted
        const furnitureResult = await client.query(
            `SELECT
                status,
                user_id,
                title
             FROM furniture
             WHERE furniture_id = $1
             FOR UPDATE`,
            [collection.furniture_id]
        );

        if (
            furnitureResult.rows.length === 0 ||
            furnitureResult.rows[0].status !== 'submitted'
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture is not ready for collection'
            });
        }

        const furniture = furnitureResult.rows[0];

        const wasScheduled =
            collection.status === 'scheduled';

        // Recheck date after acquiring locks
        if (!validSchedule(scheduled_at)) {
            await client.query('ROLLBACK');

            return res.status(400).json({
                message: 'Collection date must be in the future'
            });
        }

        const newSchedule =
            new Date(scheduled_at).toISOString();

        // Check whether the schedule actually changed
        const scheduleChanged =
            !wasScheduled ||
            !collection.scheduled_at ||
            new Date(collection.scheduled_at).getTime() !==
            new Date(newSchedule).getTime();

        // Update collection schedule
        const result = await client.query(
            `UPDATE collection_requests
             SET scheduled_at = $1,
                 status = 'scheduled',
                 updated_at = CURRENT_TIMESTAMP
             WHERE request_id = $2
             AND partner_id = $3
             RETURNING *`,
            [
                newSchedule,
                req.params.id,
                req.partner.partner_id
            ]
        );

        // Automatically notify furniture owner
        // Only create a notification if the date changed
        if (scheduleChanged) {
            const formattedDate =
                formatSchedule(newSchedule);

            const furnitureTitle =
                furniture.title || 'your furniture';

            const notificationTitle = wasScheduled
                ? 'Collection Rescheduled'
                : 'Collection Scheduled';

            const notificationMessage = wasScheduled
                ? `${partner.company_name} has rescheduled the collection of "${furnitureTitle}" to ${formattedDate} (Saudi Arabia time).`
                : `${partner.company_name} has scheduled the collection of "${furnitureTitle}" for ${formattedDate} (Saudi Arabia time).`;

            await createNotification(
                furniture.user_id,
                notificationTitle,
                notificationMessage,
                client, { notification_type: wasScheduled ? "rescheduled" : "scheduled", collection_request_id: collection.request_id }
            );
        }

        await client.query('COMMIT');

        return res.json({
            message: wasScheduled
                ? 'Collection rescheduled successfully'
                : 'Collection scheduled successfully',
            collection_request: result.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Collection scheduling error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to schedule collection'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// 4. Confirm furniture collection
router.patch('/:id/collect', async (req, res) => {
    let client;

    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid collection request ID'
            });
        }

        const body = req.body ?? {};

        const allowedFields = [
            'partner_quality',
            'partner_inspection_notes'
        ];

        if (
            typeof body !== 'object' ||
            Array.isArray(body) ||
            Object.keys(body).some(
                key => !allowedFields.includes(key)
            )
        ) {
            return res.status(400).json({
                message: 'Invalid inspection fields'
            });
        }

        const quality = body.partner_quality;

        if (
            body.partner_inspection_notes != null &&
            typeof body.partner_inspection_notes !== 'string'
        ) {
            return res.status(400).json({
                message: 'Inspection notes must be text'
            });
        }

        const notes =
            body.partner_inspection_notes?.trim() || null;

        if (!['poor', 'average', 'good'].includes(quality)) {
            return res.status(400).json({
                message: 'Select Poor, Average or Good furniture quality'
            });
        }

        if (notes !== null && notes.length > 1000) {
            return res.status(400).json({
                message: 'Inspection notes cannot exceed 1000 characters'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        // Lock collection and verify ownership
        const requestResult = await client.query(
            `SELECT *
             FROM collection_requests
             WHERE request_id = $1
             AND partner_id = $2
             FOR UPDATE`,
            [
                req.params.id,
                req.partner.partner_id
            ]
        );

        if (requestResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Collection request not found'
            });
        }

        const collection = requestResult.rows[0];

        // Recheck partner authorization
        const partnerResult = await client.query(
            `SELECT
                p.partner_id,
                p.company_name
             FROM partners p
             INNER JOIN users u
                ON u.user_id = p.user_id
             WHERE p.partner_id = $1
             AND p.application_status = 'approved'
             AND p.agreement_approved = true
             AND u.is_active = true
             AND u.role = 'partner'
             FOR UPDATE OF p, u`,
            [req.partner.partner_id]
        );

        if (partnerResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Approved partner access required'
            });
        }

        const partner = partnerResult.rows[0];

        // Collection must be scheduled first
        if (
            collection.status !== 'scheduled' ||
            !collection.scheduled_at
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection must be scheduled before confirmation'
            });
        }

        // Early collection is allowed after physical pickup.

        // Lock and verify furniture
        const furnitureResult = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1
             FOR UPDATE`,
            [collection.furniture_id]
        );

        if (
            furnitureResult.rows.length === 0 ||
            furnitureResult.rows[0].status !== 'submitted'
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture is not ready for collection'
            });
        }

        const furniture = furnitureResult.rows[0];

        const acceptedMatch = await client.query(
            `SELECT match_id
             FROM partner_matches
             WHERE request_id = $1
             AND partner_id = $2
             AND status = 'accepted'
             FOR SHARE`,
            [
                collection.request_id,
                req.partner.partner_id
            ]
        );

        if (acceptedMatch.rows.length !== 1) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'A valid accepted partner match is required'
            });
        }

        // Update collection status
        const collectionResult = await client.query(
            `UPDATE collection_requests
             SET status = 'collected',
                 partner_quality = $3,
                 partner_inspection_notes = $4,
                 partner_inspected_at = clock_timestamp(),
                 collected_at = clock_timestamp(),
                 updated_at = clock_timestamp()
             WHERE request_id = $1
             AND partner_id = $2
             RETURNING *`,
            [
                req.params.id,
                req.partner.partner_id,
                quality,
                notes
            ]
        );

        // Update furniture status
        const updatedFurniture = await client.query(
            `UPDATE furniture
             SET status = 'collected',
                 updated_at = CURRENT_TIMESTAMP
             WHERE furniture_id = $1
             RETURNING *`,
            [collection.furniture_id]
        );

        // Automatically notify furniture owner
        await createNotification(
            furniture.user_id,
            'Furniture Collected',
            `${partner.company_name} has confirmed the collection of "${furniture.title || 'your furniture'}". Your collection is now awaiting admin verification before reward points are awarded.`,
            client, { notification_type: "collected", collection_request_id: collection.request_id }
        );

        await notifyAdmins(
            'Reward Verification Required',
            `${partner.company_name} has submitted an inspection for "${furniture.title || 'Furniture'}" (request #${collection.request_id}). Review the inspection and verify the final reward.`,
            client,
            {
                notification_type: 'reward_verification_required',
                collection_request_id: collection.request_id
            }
        );

        await client.query('COMMIT');

        return res.json({
            message: 'Furniture collection confirmed successfully',
            collection_request: collectionResult.rows[0],
            furniture: updatedFurniture.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Collection confirmation error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to confirm collection'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

module.exports = router;