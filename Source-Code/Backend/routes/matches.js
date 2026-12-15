const express = require('express');
const db = require('../db');

const authenticateToken = require('../middleware/auth');
const requirePartner = require('../middleware/requirePartner');

const {
    isEligiblePartner
} = require('../services/matchingService');

const {
    createNotification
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

// 1. Get partner's available matches
router.get('/', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT
                pm.match_id,
                pm.request_id,
                pm.status,
                pm.created_at,
                f.furniture_id,
                f.title,
                f.description,
                f.category_id,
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
                ) AS images,
                cr.city,
                cr.district,
                cr.collection_method

             FROM partner_matches pm

             INNER JOIN collection_requests cr
                ON cr.request_id = pm.request_id

             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id

             INNER JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id

             WHERE pm.partner_id = $1
             AND pm.status = 'available'
             AND cr.status = 'pending'
             AND cr.partner_id IS NULL

             ORDER BY pm.created_at DESC`,
            [req.partner.partner_id]
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to retrieve matches'
        });
    }
});

// 2. Get partner's match history
router.get('/history', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT
                pm.match_id,
                pm.request_id,
                pm.status AS match_status,
                pm.created_at,
                f.title,
                f.category_id,
                cr.city,
                cr.status AS collection_status

             FROM partner_matches pm

             INNER JOIN collection_requests cr
                ON cr.request_id = pm.request_id

             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id

             WHERE pm.partner_id = $1

             ORDER BY pm.created_at DESC`,
            [req.partner.partner_id]
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to retrieve match history'
        });
    }
});

// 3. Accept a match
router.patch('/:id/accept', async (req, res) => {
    let client;

    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid match ID'
            });
        }

        const partnerId = req.partner.partner_id;
        const matchId = req.params.id;

        client = await db.connect();

        await client.query('BEGIN');

        // Verify match ownership
        const initialMatch = await client.query(
            `SELECT request_id
             FROM partner_matches
             WHERE match_id = $1
             AND partner_id = $2`,
            [matchId, partnerId]
        );

        if (initialMatch.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Match not found'
            });
        }

        const requestId =
            initialMatch.rows[0].request_id;

        // Lock collection request to prevent
        // two partners accepting the same request
        const requestResult = await client.query(
            `SELECT *
             FROM collection_requests
             WHERE request_id = $1
             FOR UPDATE`,
            [requestId]
        );

        const collection = requestResult.rows[0];

        if (
            !collection ||
            collection.status !== 'pending' ||
            collection.partner_id !== null
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Collection request is no longer available'
            });
        }

        // Lock partner to prevent exceeding capacity
        const partnerResult = await client.query(
            `SELECT p.*
             FROM partners p
             INNER JOIN users u
                ON u.user_id = p.user_id
             WHERE p.partner_id = $1
             AND u.is_active = true
             AND u.role = 'partner'
             AND p.application_status = 'approved'
             AND p.agreement_approved = true
             FOR UPDATE OF p, u`,
            [partnerId]
        );

        if (partnerResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Partner is no longer eligible'
            });
        }

        const partner = partnerResult.rows[0];

        // Lock and recheck match
        const matchResult = await client.query(
            `SELECT *
             FROM partner_matches
             WHERE match_id = $1
             AND partner_id = $2
             FOR UPDATE`,
            [matchId, partnerId]
        );

        if (
            matchResult.rows.length === 0 ||
            matchResult.rows[0].status !== 'available'
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Match is no longer available'
            });
        }

        // Recheck furniture and AI assessment
        const furnitureResult = await client.query(
            `SELECT
                f.user_id,
                f.title,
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
                ar.condition AS original_ai_condition
             FROM furniture f
             INNER JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id
             WHERE f.furniture_id = $1
             FOR UPDATE OF f, ar`,
            [collection.furniture_id]
        );

        const furniture = furnitureResult.rows[0];

        if (
            !furniture ||
            furniture.furniture_status !== 'submitted' ||
            furniture.user_id === partner.user_id
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture is no longer eligible'
            });
        }

        // Recheck accepted furniture category
        const categoryResult = await client.query(
            `SELECT 1
             FROM partner_categories
             WHERE partner_id = $1
             AND category_id = $2`,
            [partnerId, furniture.category_id]
        );

        if (categoryResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Furniture category is no longer accepted'
            });
        }

        // Recalculate current capacity
        // Rejected collections still consume capacity
        // because furniture was physically collected
        const capacityResult = await client.query(
            `SELECT COUNT(*)::int AS used_capacity
             FROM collection_requests
             WHERE partner_id = $1
             AND (
                status IN ('accepted', 'scheduled')
                OR (
                    status IN (
                        'collected',
                        'verified',
                        'rejected'
                    )
                    AND scheduled_at >= (
                        date_trunc(
                            'week',
                            CURRENT_TIMESTAMP
                            AT TIME ZONE 'Asia/Riyadh'
                        )
                        AT TIME ZONE 'Asia/Riyadh'
                    )
                    AND scheduled_at < (
                        (
                            date_trunc(
                                'week',
                                CURRENT_TIMESTAMP
                                AT TIME ZONE 'Asia/Riyadh'
                            ) + INTERVAL '1 week'
                        )
                        AT TIME ZONE 'Asia/Riyadh'
                    )
                )
             )`,
            [partnerId]
        );

        partner.used_capacity =
            capacityResult.rows[0].used_capacity;

        // Recheck all matching requirements
        const eligible = isEligiblePartner(
            partner,
            {
                ...collection,
                ...furniture
            }
        );

        if (!eligible) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Partner no longer meets matching requirements'
            });
        }

        // Accept the selected match
        await client.query(
            `UPDATE partner_matches
             SET status = 'accepted'
             WHERE match_id = $1`,
            [matchId]
        );

        // Assign collection request to partner
        const updatedRequest = await client.query(
            `UPDATE collection_requests
             SET partner_id = $1,
                 status = 'accepted',
                 updated_at = CURRENT_TIMESTAMP
             WHERE request_id = $2
             RETURNING *`,
            [partnerId, requestId]
        );

        // Expire all other available matches
        await client.query(
            `UPDATE partner_matches
             SET status = 'expired'
             WHERE request_id = $1
             AND match_id <> $2
             AND status = 'available'`,
            [requestId, matchId]
        );

        // Automatically notify the furniture owner
        await createNotification(
            furniture.user_id,
            'Collection Request Accepted',
            `${partner.company_name} has accepted your collection request for "${furniture.title || 'your furniture'}". You will receive another notification when your collection is scheduled.`,
            client, { notification_type: "accepted", collection_request_id: requestId }
        );

        await client.query('COMMIT');

        return res.json({
            message: 'Match accepted successfully',
            collection_request: updatedRequest.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Match acceptance error:',
            error.message
        );

        if (error.code === '23505') {
            return res.status(409).json({
                message: 'Collection request has already been accepted'
            });
        }

        return res.status(500).json({
            message: 'Failed to accept match'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// 4. Decline a match
router.patch('/:id/decline', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid match ID'
            });
        }

        const result = await db.query(
            `UPDATE partner_matches
             SET status = 'declined'
             WHERE match_id = $1
             AND partner_id = $2
             AND status = 'available'
             RETURNING *`,
            [
                req.params.id,
                req.partner.partner_id
            ]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Available match not found'
            });
        }

        return res.json({
            message: 'Match declined successfully',
            match: result.rows[0]
        });

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to decline match'
        });
    }
});

// Secure partner furniture photograph access
router.get('/furniture/:furnitureId/images/:imageId', async (req, res) => {
    try {
        res.set('Cache-Control', 'private, no-store');

        const { furnitureId, imageId } = req.params;

        if (!validId(furnitureId) || !validId(imageId)) {
            return res.status(400).json({
                message: 'Invalid photograph identifiers'
            });
        }

        const result = await db.query(`
            SELECT fi.google_drive_file_id
            FROM furniture_images fi
            INNER JOIN furniture f
                ON f.furniture_id = fi.furniture_id
            WHERE fi.furniture_id = $1
              AND fi.image_id = $2
              AND EXISTS (
                  SELECT 1
                  FROM collection_requests cr
                  INNER JOIN partner_matches pm
                      ON pm.request_id = cr.request_id
                  WHERE cr.furniture_id = f.furniture_id
                    AND pm.partner_id = $3
                    AND (
                        (
                            pm.status = 'available'
                            AND cr.status = 'pending'
                            AND cr.partner_id IS NULL
                        )
                        OR (
                            pm.status = 'accepted'
                            AND cr.partner_id = $3
                            AND cr.status IN (
                                'accepted',
                                'scheduled',
                                'collected',
                                'verified',
                                'rejected'
                            )
                        )
                    )
              )
        `, [
            furnitureId,
            imageId,
            req.partner.partner_id
        ]);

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
        console.error('Partner photograph retrieval failed');

        return res.status(500).json({
            message: 'Unable to retrieve photograph'
        });
    }
});

module.exports = router;