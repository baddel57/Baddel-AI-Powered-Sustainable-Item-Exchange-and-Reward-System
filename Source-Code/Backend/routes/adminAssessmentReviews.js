const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const {
    createNotification
} = require('../services/notificationService');

const {
    calculateRewardRange
} = require('../services/rewardCalculationService');

const router = express.Router();

router.use(authenticateToken);
router.use(requireAdmin);

router.use((req, res, next) => {
    res.set('Cache-Control', 'private, no-store');
    next();
});

const STATUSES = [
    'pending',
    'approved_good',
    'approved_damaged',
    'resubmission_required',
    'cancelled'
];

const DECISIONS = {
    approve_good: {
        status: 'approved_good',
        condition: 'Good',
        title: 'Furniture Assessment Approved',
        message: 'Your furniture has been approved as Good. You can now continue your submission.',
        notificationType: 'assessment_approved'
    },

    approve_damaged: {
        status: 'approved_damaged',
        condition: 'Damaged',
        title: 'Furniture Assessment Approved',
        message: 'Your furniture has been approved as Damaged. You can now continue your submission.',
        notificationType: 'assessment_approved'
    },

    request_new_photos: {
        status: 'resubmission_required',
        condition: null,
        title: 'New Photographs Required',
        message: 'Please upload 2–3 clear, well-lit photographs of the same furniture item from different angles. Ensure the entire item and any visible damage can be seen clearly.',
        notificationType: 'assessment_resubmission_required'
    },

    cancel: {
        status: 'cancelled',
        condition: null,
        title: 'Furniture Assessment Cancelled',
        message: 'Your furniture submission has been cancelled following manual review.',
        notificationType: 'assessment_cancelled'
    }
};

function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

const REVIEW_FIELDS = `
    ar.*,
    f.title AS furniture_title,
    f.description AS furniture_description,
    f.user_id,
    f.status AS furniture_status,
    f.assessment_status,
    f.category_id,
    c.category_name,
    u.full_name AS user_name,
    u.email AS user_email,
    a.full_name AS admin_name,
    ar.original_ai_response #>> '{furniture,category}' AS detected_type,
    (ar.original_ai_response #>> '{furniture,category_confidence}')::numeric AS confidence,
    ar.original_ai_response ->> 'damage_description' AS damage_description,
    (ar.original_ai_response ->> 'damage_evidence_score')::numeric AS damage_evidence_score,
    (ar.original_ai_response #>> '{furniture,sofa_seats_estimate}')::integer AS sofa_seats_estimate,
    (ar.original_ai_response ->> 'manual_review_required')::boolean AS manual_review_required,
    (ar.original_ai_response ->> 'quantity')::integer AS quantity
`;

const REVIEW_JOINS = `
    FROM assessment_reviews ar
    JOIN furniture f
        ON f.furniture_id = ar.furniture_id
    JOIN users u
        ON u.user_id = f.user_id
    JOIN ai_results ai
        ON ai.result_id = ar.ai_result_id
        AND ai.furniture_id = ar.furniture_id
    LEFT JOIN categories c
        ON c.category_id = f.category_id
    LEFT JOIN users a
        ON a.user_id = ar.admin_id
`;

// Retrieve review statistics
router.get('/statistics', async (req, res) => {
    try {
        const result = await db.query(`
            SELECT status, COUNT(*)::int AS count
            FROM assessment_reviews
            GROUP BY status
        `);

        const statistics = {
            pending: 0,
            approved_good: 0,
            approved_damaged: 0,
            resubmission_required: 0,
            cancelled: 0,
            total: 0
        };

        for (const row of result.rows) {
            statistics[row.status] = row.count;
            statistics.total += row.count;
        }

        return res.json(statistics);

    } catch (error) {
        console.error(
            'Assessment statistics error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve assessment statistics'
        });
    }
});

// Retrieve assessment reviews
router.get('/', async (req, res) => {
    try {
        const status = req.query.status ?? 'all';

        if (
            status !== 'all' &&
            !STATUSES.includes(status)
        ) {
            return res.status(400).json({
                message: 'Invalid assessment status'
            });
        }

        const values = [];

        let query = `
            SELECT ${REVIEW_FIELDS}
            ${REVIEW_JOINS}
        `;

        if (status !== 'all') {
            query += ' WHERE ar.status = $1';
            values.push(status);
        }

        query += `
            ORDER BY
                CASE
                    WHEN ar.status = 'pending'
                    THEN 0
                    ELSE 1
                END,
                ar.created_at DESC,
                ar.review_id DESC
        `;

        const result = await db.query(query, values);

        return res.json(result.rows);

    } catch (error) {
        console.error(
            'Assessment retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve assessment reviews'
        });
    }
});

// Retrieve a specific assessment
router.get('/:id', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid assessment review ID'
            });
        }

        const result = await db.query(
            `SELECT ${REVIEW_FIELDS}
             ${REVIEW_JOINS}
             WHERE ar.review_id = $1`,
            [Number(req.params.id)]
        );

        if (result.rows.length !== 1) {
            return res.status(404).json({
                message: 'Assessment review not found'
            });
        }

        const review = result.rows[0];

        const images = await db.query(
            `SELECT
                review_image_id AS image_id,
                uploaded_at
             FROM assessment_review_images
             WHERE review_id = $1
             ORDER BY uploaded_at, review_image_id`,
            [review.review_id]
        );

        const history = await db.query(
            `SELECT
                review_id,
                ai_condition,
                status,
                final_condition,
                admin_message,
                admin_id,
                created_at,
                reviewed_at
             FROM assessment_reviews
             WHERE furniture_id = $1
             ORDER BY created_at DESC, review_id DESC`,
            [review.furniture_id]
        );

        return res.json({
            review,
            images: images.rows,
            history: history.rows
        });

    } catch (error) {
        console.error(
            'Assessment details error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve assessment details'
        });
    }
});

// Submit an administrative decision
router.patch('/:id/decision', async (req, res) => {
    if (!validId(req.params.id)) {
        return res.status(400).json({
            message: 'Invalid assessment review ID'
        });
    }

    const {
        decision,
        admin_message
    } = req.body ?? {};

    if (
        typeof decision !== 'string' ||
        !Object.hasOwn(DECISIONS, decision)
    ) {
        return res.status(400).json({
            message: 'Invalid assessment decision'
        });
    }

    if (
        admin_message !== undefined &&
        (
            typeof admin_message !== 'string' ||
            !admin_message.trim() ||
            admin_message.trim().length > 1000
        )
    ) {
        return res.status(400).json({
            message: 'Invalid administrative message'
        });
    }

    const selected = DECISIONS[decision];

    const message =
        admin_message?.trim() || selected.message;

    let client;

    try {
        client = await db.connect();

        await client.query('BEGIN');

        async function reject(status, message) {
            await client.query('ROLLBACK');

            return res.status(status).json({
                message
            });
        }

        const adminResult = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND role = 'admin'
             AND is_active = true
             FOR SHARE`,
            [req.admin.user_id]
        );

        if (adminResult.rows.length !== 1) {
            return await reject(
                403,
                'Active admin access is required'
            );
        }

        const lookup = await client.query(
            `SELECT furniture_id
             FROM assessment_reviews
             WHERE review_id = $1`,
            [Number(req.params.id)]
        );

        if (lookup.rows.length !== 1) {
            return await reject(
                404,
                'Assessment review not found'
            );
        }

        const furnitureId =
            lookup.rows[0].furniture_id;

        const furnitureResult = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1
             FOR UPDATE`,
            [furnitureId]
        );

        const furniture = furnitureResult.rows[0];

        const reviewResult = await client.query(
            `SELECT *
             FROM assessment_reviews
             WHERE review_id = $1
             AND furniture_id = $2
             FOR UPDATE`,
            [
                Number(req.params.id),
                furnitureId
            ]
        );

        const review = reviewResult.rows[0];

        if (
            !review ||
            review.status !== 'pending'
        ) {
            return await reject(
                409,
                'This assessment has already been reviewed'
            );
        }

        if (
            !furniture ||
            furniture.status !== 'analyzing' ||
            furniture.assessment_status !== 'pending_review'
        ) {
            return await reject(
                409,
                'Furniture is not awaiting assessment review'
            );
        }

        const collection = await client.query(
            `SELECT request_id
             FROM collection_requests
             WHERE furniture_id = $1`,
            [furnitureId]
        );

        if (collection.rows.length > 0) {
            return await reject(
                409,
                'Furniture already has a collection request'
            );
        }

        const assessment = await client.query(
            `SELECT
                result_id,
                detected_type,
                sofa_seats_estimate
             FROM ai_results
             WHERE result_id = $1
             AND furniture_id = $2
             FOR UPDATE`,
            [
                review.ai_result_id,
                furnitureId
            ]
        );

        if (assessment.rows.length !== 1) {
            return await reject(
                409,
                'Original assessment is unavailable'
            );
        }

        let rewardRange = null;

        if (selected.condition !== null) {
            const supportedCategory = await client.query(
                `SELECT category_id, category_name
                 FROM categories
                 WHERE category_id = $1
                 AND category_id IN (1, 2, 3)
                 FOR SHARE`,
                [furniture.category_id]
            );

            if (supportedCategory.rows.length !== 1) {
                return await reject(
                    409,
                    'A supported furniture category is required before approval. Please request new photographs or cancel the request.'
                );
            }

            const categoryMap = {
                chair: 'chair',
                chairs: 'chair',
                table: 'table',
                tables: 'table',
                sofa: 'sofa',
                sofas: 'sofa'
            };

            const categoryName = String(
                supportedCategory.rows[0].category_name
            ).trim().toLowerCase();

            const category = categoryMap[categoryName];

            const ai = assessment.rows[0];

            if (
                !category ||
                category !== String(
                    ai.detected_type
                ).trim().toLowerCase()
            ) {
                return await reject(
                    409,
                    'Furniture category must be resolved before approval.'
                );
            }

            if (
                category === 'sofa' &&
                (
                    !Number.isSafeInteger(ai.sofa_seats_estimate) ||
                    ai.sofa_seats_estimate < 1 ||
                    ai.sofa_seats_estimate > 11930464
                )
            ) {
                return await reject(
                    409,
                    'A valid sofa seat count is required before approval.'
                );
            }

            rewardRange = calculateRewardRange({
                category,
                condition: selected.condition,
                sofaSeats: ai.sofa_seats_estimate
            });
        }

        const updated = await client.query(
            `UPDATE assessment_reviews
             SET status = $1,
                 final_condition = $2,
                 admin_id = $3,
                 admin_message = $4,
                 reviewed_at = CURRENT_TIMESTAMP
             WHERE review_id = $5
             RETURNING *`,
            [
                selected.status,
                selected.condition,
                req.admin.user_id,
                message,
                review.review_id
            ]
        );

        if (selected.condition !== null) {

            await client.query(
                `UPDATE ai_results
                 SET estimated_points_min = $1,
                     estimated_points_max = $2
                 WHERE result_id = $3
                 AND furniture_id = $4`,
                [
                    rewardRange.estimated_points_min,
                    rewardRange.estimated_points_max,
                    review.ai_result_id,
                    furnitureId
                ]
            );

            await client.query(
                `UPDATE furniture
                 SET condition = $1,
                     status = 'analyzed',
                     assessment_status = 'review_approved',
                     updated_at = CURRENT_TIMESTAMP
                 WHERE furniture_id = $2`,
                [
                    selected.condition,
                    furnitureId
                ]
            );

        } else if (
            decision === 'request_new_photos'
        ) {
            const archivedPhotos = await client.query(
                `SELECT
                    fi.image_id,
                    EXISTS (
                        SELECT 1
                        FROM assessment_review_images ari
                        WHERE ari.review_id = $2
                        AND ari.original_image_id = fi.image_id
                        AND ari.google_drive_file_id =
                            fi.google_drive_file_id
                    ) AS archived
                 FROM furniture_images fi
                 WHERE fi.furniture_id = $1
                 FOR UPDATE OF fi`,
                [furnitureId, review.review_id]
            );

            if (
                archivedPhotos.rows.length < 2 ||
                archivedPhotos.rows.length > 3 ||
                archivedPhotos.rows.some(
                    photo => !photo.archived
                )
            ) {
                return await reject(
                    409,
                    'Original photographs must be preserved before resubmission'
                );
            }

            // Clear active photograph associations only.
            // Preserve original Google Drive photographs.
            await client.query(
                `DELETE FROM furniture_images
                 WHERE furniture_id = $1`,
                [furnitureId]
            );

            await client.query(
                `UPDATE furniture
                 SET status = 'draft',
                     condition = NULL,
                     assessment_status = 'resubmission_required',
                     updated_at = CURRENT_TIMESTAMP
                 WHERE furniture_id = $1`,
                [furnitureId]
            );

        } else {
            await client.query(
                `UPDATE furniture
                 SET status = 'cancelled',
                     assessment_status = 'review_cancelled',
                     updated_at = CURRENT_TIMESTAMP
                 WHERE furniture_id = $1`,
                [furnitureId]
            );
        }

        await createNotification(
            furniture.user_id,
            selected.title,
            message,
            client,
            {
                notification_type:
                    selected.notificationType,

                assessment_review_id:
                    review.review_id
            }
        );

        await client.query('COMMIT');

        return res.json({
            message: 'Assessment decision saved successfully',
            review: updated.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Assessment decision error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to save assessment decision'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// Retrieve an archived assessment photograph
router.get('/:id/images/:imageId', async (req, res) => {
    try {
        if (
            !validId(req.params.id) ||
            !validId(req.params.imageId)
        ) {
            return res.status(400).json({
                message: 'Invalid assessment image ID'
            });
        }

        const result = await db.query(
            `SELECT google_drive_file_id
             FROM assessment_review_images
             WHERE review_id = $1
             AND review_image_id = $2`,
            [
                Number(req.params.id),
                Number(req.params.imageId)
            ]
        );

        if (result.rows.length !== 1) {
            return res.status(404).json({
                message: 'Assessment photograph not found'
            });
        }

        const { drive } = require('../googleDrive');

        const fileId =
            result.rows[0].google_drive_file_id;

        const metadata = await drive.files.get({
            fileId,
            fields: 'mimeType,size,trashed'
        });

        const mimeType = metadata.data.mimeType;
        const size = Number(metadata.data.size);

        const allowedTypes = [
            'image/jpeg',
            'image/png',
            'image/webp'
        ];

        if (metadata.data.trashed) {
            return res.status(404).json({
                message: 'Photograph is unavailable'
            });
        }

        if (!allowedTypes.includes(mimeType)) {
            return res.status(415).json({
                message: 'Unsupported photograph format'
            });
        }

        if (
            !Number.isSafeInteger(size) ||
            size <= 0 ||
            size > 5 * 1024 * 1024
        ) {
            return res.status(413).json({
                message: 'Invalid photograph size'
            });
        }

        const response = await drive.files.get(
            {
                fileId,
                alt: 'media'
            },
            {
                responseType: 'stream'
            }
        );

        const chunks = [];
        let received = 0;

        for await (const chunk of response.data) {
            const buffer = Buffer.from(chunk);

            received += buffer.length;

            if (received > 5 * 1024 * 1024) {
                response.data.destroy();

                return res.status(413).json({
                    message: 'Photograph exceeds size limit'
                });
            }

            chunks.push(buffer);
        }

        if (received !== size) {
            return res.status(502).json({
                message: 'Incomplete photograph download'
            });
        }

        res.set({
            'Content-Type': mimeType,
            'Content-Length': String(received),
            'Content-Disposition': 'inline',
            'Cache-Control': 'private, no-store',
            'X-Content-Type-Options': 'nosniff'
        });

        return res.send(Buffer.concat(chunks));

    } catch (error) {
        console.error(
            'Assessment photograph error:',
            error.message
        );

        if (
            error.code === 404 ||
            error.response?.status === 404
        ) {
            return res.status(404).json({
                message: 'Photograph is unavailable'
            });
        }

        return res.status(500).json({
            message: 'Failed to retrieve assessment photograph'
        });
    }
});

module.exports = router;