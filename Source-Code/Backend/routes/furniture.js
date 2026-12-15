
const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const upload = require('../middleware/upload');
const validateImage = require('../middleware/validateImage');
const { uploadImage, deleteImage } = require('../uploadImage');
const { drive } = require('../googleDrive');
const { pipeline } = require('stream/promises');

const router = express.Router();

// Require authentication for all furniture routes
router.use(authenticateToken);

// Validate integer IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number.isSafeInteger(Number(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Get PostgreSQL user ID from Firebase UID
async function getUserId(uid) {
    const result = await db.query(
        `SELECT user_id
         FROM users
         WHERE firebase_uid = $1
         AND is_active = true`,
        [uid]
    );

    return result.rows.length > 0
        ? result.rows[0].user_id
        : null;
}

// Validate furniture information
function validateFurniture(data) {
    if (data.title !== undefined && data.title !== null) {
        if (
            typeof data.title !== 'string' ||
            data.title.trim().length === 0 ||
            data.title.length > 150
        ) {
            return 'Title must contain between 1 and 150 characters';
        }
    }

    if (data.condition !== undefined && data.condition !== null) {
        if (
            typeof data.condition !== 'string' ||
            data.condition.length > 50
        ) {
            return 'Condition must not exceed 50 characters';
        }
    }

    if (data.description !== undefined && data.description !== null) {
        if (typeof data.description !== 'string') {
            return 'Description must be text';
        }
    }

    if (data.category_id !== undefined && data.category_id !== null) {
        if (!validId(data.category_id)) {
            return 'Invalid category ID';
        }
    }

    return null;
}

// Check whether a category exists
async function categoryExists(categoryId) {
    if (categoryId === null || categoryId === undefined) {
        return true;
    }

    const result = await db.query(
        `SELECT category_id
         FROM categories
         WHERE category_id = $1 AND category_id IN (1, 2, 3)`,
        [categoryId]
    );

    return result.rows.length > 0;
}

// Get furniture belonging to a specific user
async function getOwnedFurniture(
    furnitureId,
    userId,
    connection = db,
    lock = false
) {
    const result = await connection.query(
        `SELECT *
         FROM furniture
         WHERE furniture_id = $1
         AND user_id = $2
         ${lock ? 'FOR UPDATE' : ''}`,
        [furnitureId, userId]
    );

    return result.rows[0] || null;
}

// Verify furniture ownership before processing image
async function verifyImageOwner(req, res, next) {
    try {
        const furnitureId = req.params.id;

        if (!validId(furnitureId)) {
            return res.status(400).json({
                message: 'Invalid furniture ID'
            });
        }

        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'Active user not found'
            });
        }

        const furniture = await getOwnedFurniture(
            furnitureId,
            userId
        );

        if (!furniture) {
            return res.status(404).json({
                message: 'Furniture not found'
            });
        }

        req.dbUserId = userId;
        req.furniture = furniture;

        next();

    } catch (error) {
        console.error('Ownership verification error:', error.message);

        res.status(500).json({
            message: 'Failed to verify furniture ownership'
        });
    }
}

// Verify that furniture is still a draft
function requireDraft(req, res, next) {
    if (req.furniture.status !== 'draft') {
        return res.status(409).json({
            message: 'Only draft furniture images can be modified'
        });
    }

    next();
}

// Handle Multer upload errors
function handleImageUpload(req, res, next) {
    upload.single('image')(req, res, (error) => {
        if (error) {
            if (error.code === 'LIMIT_FILE_SIZE') {
                return res.status(413).json({
                    message: 'Image must not exceed 5 MB'
                });
            }

            return res.status(400).json({
                message: error.message
            });
        }

        next();
    });
}

// Delete a Google Drive file with limited retries
async function cleanupDriveFile(fileId) {
    // Preserve photographs associated with assessment history.
    try {
        const archived = await db.query(
            `SELECT 1
             FROM assessment_review_images
             WHERE google_drive_file_id = $1
             LIMIT 1`,
            [fileId]
        );

        if (archived.rows.length > 0) {
            return true;
        }

    } catch (error) {
        console.error(
            'Archived photograph protection error:',
            error.message
        );

        // Never delete a file if its archive status
        // cannot be verified.
        return false;
    }

    for (let attempt = 1; attempt <= 3; attempt++) {
        try {
            await deleteImage(fileId);
            return true;

        } catch (error) {
            const status = Number(
                error.response?.status || error.code
            );

            // File is already deleted
            if (status === 404) {
                return true;
            }

            console.error(
                `Drive cleanup attempt ${attempt} failed:`,
                fileId,
                error.message
            );

            if (attempt < 3) {
                await new Promise(resolve =>
                    setTimeout(resolve, attempt * 500)
                );
            }
        }
    }

    return false;
}

// Roll back an unfinished database transaction
async function rollbackTransaction(client) {
    if (!client) return;

    try {
        await client.query('ROLLBACK');

    } catch (error) {
        console.error('Rollback error:', error.message);
    }
}

// 1. Create furniture
router.post('/', async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'Active user not found'
            });
        }

        const {
            category_id = null,
            title = null,
            description = null,
            condition = null
        } = req.body || {};

        const validationError = validateFurniture({
            category_id,
            title,
            description,
            condition
        });

        if (validationError) {
            return res.status(400).json({
                message: validationError
            });
        }

        if (!(await categoryExists(category_id))) {
            return res.status(400).json({
                message: 'Category not found'
            });
        }

        const result = await db.query(
            `INSERT INTO furniture
             (user_id, category_id, title, description, condition)
             VALUES ($1, $2, $3, $4, $5)
             RETURNING *`,
            [
                userId,
                category_id,
                title,
                description,
                condition
            ]
        );

        res.status(201).json({
            message: 'Furniture created successfully',
            furniture: result.rows[0]
        });

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to create furniture'
        });
    }
});

// 2. Get all furniture belonging to the logged-in user
router.get('/', async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'Active user not found'
            });
        }

        const result = await db.query(
            `SELECT f.*, c.category_name
             FROM furniture f
             LEFT JOIN categories c
             ON f.category_id = c.category_id
             WHERE f.user_id = $1
             ORDER BY f.created_at DESC`,
            [userId]
        );

        res.json(result.rows);

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to retrieve furniture'
        });
    }
});

// 3. Get a specific furniture item
// Unified furniture submission and collection history.
// Resolve an assessment notification to its furniture submission.
router.get('/assessment-review/:reviewId', async (req, res) => {
    try {
        if (!validId(req.params.reviewId)) {
            return res.status(400).json({
                message: 'Invalid assessment review ID'
            });
        }

        const result = await db.query(
            `SELECT
                ar.review_id AS assessment_review_id,
                ar.furniture_id,
                ar.status AS review_status,
                ar.ai_condition,
                ar.final_condition,
                ar.admin_message,
                ar.review_reasons,
                ar.created_at,
                ar.reviewed_at,
                f.title,
                f.status,
                f.assessment_status,
                f.condition,
                cr.request_id AS collection_request_id

             FROM assessment_reviews ar

             JOIN furniture f
                ON f.furniture_id = ar.furniture_id

             JOIN users u
                ON u.user_id = f.user_id

             LEFT JOIN LATERAL (
                SELECT request_id
                FROM collection_requests
                WHERE furniture_id = f.furniture_id
                ORDER BY request_id DESC
                LIMIT 1
             ) cr ON true

             WHERE ar.review_id = $1
             AND u.firebase_uid = $2
             AND u.is_active = true
             AND u.role = 'user'`,
            [
                Number(req.params.reviewId),
                req.user.uid
            ]
        );

        if (result.rows.length !== 1) {
            return res.status(404).json({
                message: 'Assessment review not found'
            });
        }

        res.set('Cache-Control', 'private, no-store');

        return res.json(result.rows[0]);

    } catch (error) {
        console.error(
            'Assessment navigation error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve assessment'
        });
    }
});

router.get('/my-requests', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT
                f.furniture_id,
                f.title,
                f.description,
                f.category_id,
                c.category_name,
                f.condition,
                f.status,
                f.assessment_status,
                f.created_at,
                f.updated_at,

                ai.original_response,
 ai.damage_evidence_score,
 ai.sofa_seats_estimate,
 ai.manual_review_required,
 ai.review_reasons AS ai_review_reasons,
 ai.analyzed_at,
 ai.result_id,
                ai.detected_type,
                ai.confidence,
                ai.condition AS ai_condition,
                ai.damage_description,
                ai.estimated_points_min,
                ai.estimated_points_max,

                COALESCE(
                    archived.images,
                    '[]'::jsonb
                ) AS archived_images,
                ar.original_ai_response AS previous_review_response,
                ar.ai_condition AS previous_review_condition,
                ar.review_id AS assessment_review_id,
                ar.status AS review_status,
                ar.final_condition,
                ar.admin_message,
                ar.review_reasons,
                ar.reviewed_at,

                cr.request_id AS collection_request_id,
                cr.status AS collection_status,

                COALESCE(
                    photos.images,
                    '[]'::jsonb
                ) AS images

             FROM furniture f

             JOIN users u
                ON u.user_id = f.user_id

             LEFT JOIN categories c
                ON c.category_id = f.category_id

             LEFT JOIN ai_results ai
 ON ai.furniture_id = f.furniture_id
 AND f.status <> 'draft'
 AND f.assessment_status IS DISTINCT FROM 'processing'

             LEFT JOIN LATERAL (
                SELECT *
                FROM assessment_reviews
                WHERE furniture_id = f.furniture_id
                ORDER BY created_at DESC, review_id DESC
                LIMIT 1
             ) ar ON true

             LEFT JOIN LATERAL (
                SELECT request_id, status
                FROM collection_requests
                WHERE furniture_id = f.furniture_id
                ORDER BY request_id DESC
                LIMIT 1
             ) cr ON true

             LEFT JOIN LATERAL (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'image_id', image_id,
                        'uploaded_at', uploaded_at
                    )
                    ORDER BY uploaded_at, image_id
                ) AS images
                FROM furniture_images
                WHERE furniture_id = f.furniture_id
             ) photos ON true

             LEFT JOIN LATERAL (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'image_id', ari.review_image_id,
                        'review_id', ari.review_id,
                        'uploaded_at', ari.uploaded_at
                    )
                    ORDER BY ari.uploaded_at, ari.review_image_id
                ) AS images
                FROM assessment_review_images ari
                WHERE ari.review_id = ar.review_id
             ) archived ON true

             WHERE u.firebase_uid = $1
             AND u.is_active = true
             AND u.role = 'user'

             ORDER BY
                f.updated_at DESC,
                f.furniture_id DESC`,
            [req.user.uid]
        );

        const requests = result.rows.map(item => {
            let nextAction = 'view_details';

            const assessmentStatus = item.assessment_status;

            const reviewIsCurrent = [
                'pending_review',
                'review_approved',
                'resubmission_required',
                'review_cancelled'
            ].includes(assessmentStatus);

            item.previous_review_id = item.assessment_review_id;
            item.previous_review_status = item.review_status;
            item.previous_admin_message = item.admin_message;

            if (!reviewIsCurrent) {
                item.assessment_review_id = null;
                item.review_status = null;
                item.final_condition = null;
                item.admin_message = null;
                item.review_reasons = null;
                item.reviewed_at = null;
            }

            if (!item.collection_request_id) {
                if (
                    item.status === 'draft' &&
                    assessmentStatus === 'resubmission_required'
                ) {
                    nextAction = 'try_again';

                } else if (item.status === 'draft') {
                    nextAction = 'continue_upload';

                } else if (
                    item.status === 'analyzed' &&
                    ['Good', 'Damaged'].includes(item.condition) &&
                    (
                        (
                            assessmentStatus === 'review_approved' &&
                            ['approved_good', 'approved_damaged']
                                .includes(item.review_status) &&
                            item.final_condition === item.condition
                        ) ||
                        (
                            assessmentStatus === 'assessment_completed' &&
                            item.manual_review_required === false &&
                            item.ai_condition === item.condition
                        )
                    )
                ) {
                    nextAction = 'continue_request';

                } else if (
                    item.status === 'analyzed' &&
                    ![
                        'review_approved',
                        'assessment_completed'
                    ].includes(assessmentStatus)
                ) {
                    nextAction = 'try_again';
                }
            }

return {
                ...item,
                next_action: nextAction
            };
        });

        res.set('Cache-Control', 'private, no-store');

        return res.json(requests);

    } catch (error) {
        console.error(
            'My Requests retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve your requests'
        });
    }
});

router.get('/:id', async (req, res) => {
    try {
        const furnitureId = req.params.id;

        if (!validId(furnitureId)) {
            return res.status(400).json({
                message: 'Invalid furniture ID'
            });
        }

        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'Active user not found'
            });
        }

        const result = await db.query(
            `SELECT f.*, c.category_name
             FROM furniture f
             LEFT JOIN categories c
             ON f.category_id = c.category_id
             WHERE f.furniture_id = $1
             AND f.user_id = $2`,
            [furnitureId, userId]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Furniture not found'
            });
        }

        res.json(result.rows[0]);

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to retrieve furniture'
        });
    }
});

// 4. Update furniture
router.patch('/:id', async (req, res) => {
    try {
        const furnitureId = req.params.id;

        if (!validId(furnitureId)) {
            return res.status(400).json({
                message: 'Invalid furniture ID'
            });
        }

        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'Active user not found'
            });
        }

        const allowedFields = [
            'category_id',
            'title',
            'description',
            'condition'
        ];

        const data = req.body || {};
        const fields = Object.keys(data);

        if (fields.length === 0) {
            return res.status(400).json({
                message: 'No fields provided for update'
            });
        }

        if (fields.some(field => !allowedFields.includes(field))) {
            return res.status(400).json({
                message: 'One or more fields cannot be updated'
            });
        }

        const validationError = validateFurniture(data);

        if (validationError) {
            return res.status(400).json({
                message: validationError
            });
        }

        if (!(await categoryExists(data.category_id))) {
            return res.status(400).json({
                message: 'Category not found'
            });
        }

        const values = [];
        const updates = [];

        for (const field of fields) {
            values.push(data[field]);
            updates.push(`${field} = $${values.length}`);
        }

        updates.push('updated_at = CURRENT_TIMESTAMP');

        values.push(furnitureId);
        values.push(userId);

        const result = await db.query(
            `UPDATE furniture
             SET ${updates.join(', ')}
             WHERE furniture_id = $${values.length - 1}
             AND user_id = $${values.length}
             AND status = 'draft'
             RETURNING *`,
            values
        );

        if (result.rows.length === 0) {
            const existing = await db.query(
                `SELECT status
                 FROM furniture
                 WHERE furniture_id = $1
                 AND user_id = $2`,
                [furnitureId, userId]
            );

            if (existing.rows.length === 0) {
                return res.status(404).json({
                    message: 'Furniture not found'
                });
            }

            return res.status(409).json({
                message: 'Only draft furniture can be updated'
            });
        }

        res.json({
            message: 'Furniture updated successfully',
            furniture: result.rows[0]
        });

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to update furniture'
        });
    }
});

// 5. Delete furniture and associated images
router.delete('/:id', async (req, res) => {
    let client;
    let transactionStarted = false;
    let imageFileIds = [];

    try {
        const furnitureId = req.params.id;

        if (!validId(furnitureId)) {
            return res.status(400).json({
                message: 'Invalid furniture ID'
            });
        }

        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'Active user not found'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');
        transactionStarted = true;

        const furniture = await getOwnedFurniture(
            furnitureId,
            userId,
            client,
            true
        );

        if (!furniture) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(404).json({
                message: 'Furniture not found'
            });
        }

        if (furniture.status !== 'draft') {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(409).json({
                message: 'Only draft furniture can be deleted'
            });
        }

        // Remove image records before deleting furniture
        const images = await client.query(
            `DELETE FROM furniture_images
             WHERE furniture_id = $1
             RETURNING google_drive_file_id`,
            [furnitureId]
        );

        imageFileIds = images.rows.map(
            image => image.google_drive_file_id
        );

        // Delete furniture
        await client.query(
            `DELETE FROM furniture
             WHERE furniture_id = $1
             AND user_id = $2
             AND status = 'draft'`,
            [furnitureId, userId]
        );

        await client.query('COMMIT');
        transactionStarted = false;

        client.release();
        client = null;

        // Clean up Google Drive after database commit
        let failedCleanup = 0;

        for (const fileId of imageFileIds) {
            const deleted = await cleanupDriveFile(fileId);

            if (!deleted) {
                failedCleanup++;
            }
        }

        const response = {
            message: 'Furniture deleted successfully'
        };

        if (failedCleanup > 0) {
            response.warning =
                'Some image files require storage cleanup';
        }

        res.json(response);

    } catch (error) {
        if (transactionStarted) {
            await rollbackTransaction(client);
        }

        if (error.code === '23503') {
            return res.status(409).json({
                message: 'Furniture cannot be deleted because related records exist'
            });
        }

        console.error('Furniture deletion error:', error.message);

        res.status(500).json({
            message: 'Failed to delete furniture'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// 6. Upload an image to a furniture item
router.post(
    '/:id/images',
    verifyImageOwner,
    requireDraft,
    handleImageUpload,
    validateImage,
    async (req, res) => {
        let client;
        let transactionStarted = false;
        let uploadedFile = null;
        let commitAttempted = false;

        try {
            const furnitureId = req.params.id;
            const userId = req.dbUserId;

            client = await db.connect();

            await client.query('BEGIN');
            transactionStarted = true;

            // Recheck ownership and status
            const furniture = await getOwnedFurniture(
                furnitureId,
                userId,
                client,
                true
            );

            if (!furniture) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(404).json({
                    message: 'Furniture not found'
                });
            }

            if (furniture.status !== 'draft') {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(409).json({
                    message: 'Only draft furniture images can be modified'
                });
            }

            // Upload image to private Google Drive storage
            uploadedFile = await uploadImage(req.file, {
                userId: userId,
                furnitureId: furnitureId,
                createdAt: furniture.created_at
            });

            // Save Google Drive file ID in PostgreSQL
            const result = await client.query(
                `INSERT INTO furniture_images
                 (furniture_id, google_drive_file_id)
                 VALUES ($1, $2)
                 RETURNING image_id, furniture_id, uploaded_at`,
                [
                    furnitureId,
                    uploadedFile.fileId
                ]
            );

            commitAttempted = true;

            await client.query('COMMIT');
            transactionStarted = false;

            res.status(201).json({
                message: 'Image uploaded successfully',
                image: result.rows[0]
            });

        } catch (error) {
            if (transactionStarted) {
                await rollbackTransaction(client);
            }

            // Remove uploaded file if database insertion failed
            if (uploadedFile && !commitAttempted) {
                await cleanupDriveFile(uploadedFile.fileId);
            }

            // A failed COMMIT response may have an uncertain outcome
            if (uploadedFile && commitAttempted) {
                console.error(
                    'Image upload requires reconciliation:',
                    uploadedFile.fileId
                );
            }

            console.error('Image upload error:', error.message);

            res.status(500).json({
                message: 'Failed to upload furniture image'
            });

        } finally {
            if (client) {
                client.release();
            }
        }
    }
);

// 7. Get all images belonging to a furniture item
router.get(
    '/:id/images',
    verifyImageOwner,
    async (req, res) => {
        try {
            const furnitureId = req.params.id;
            const userId = req.dbUserId;

            const result = await db.query(
                `SELECT
                    fi.image_id,
                    fi.furniture_id,
                    fi.uploaded_at
                 FROM furniture_images fi
                 INNER JOIN furniture f
                 ON fi.furniture_id = f.furniture_id
                 WHERE fi.furniture_id = $1
                 AND f.user_id = $2
                 ORDER BY fi.uploaded_at ASC, fi.image_id ASC`,
                [furnitureId, userId]
            );

            res.json(result.rows);

        } catch (error) {
            console.error('Image retrieval error:', error.message);

            res.status(500).json({
                message: 'Failed to retrieve furniture images'
            });
        }
    }
);

// 8. Retrieve a specific image from Google Drive
router.get(
    '/:id/images/:imageId',
    verifyImageOwner,
    async (req, res) => {
        try {
            const furnitureId = req.params.id;
            const imageId = req.params.imageId;
            const userId = req.dbUserId;

            if (!validId(imageId)) {
                return res.status(400).json({
                    message: 'Invalid image ID'
                });
            }

            // Verify that the image belongs to the user's furniture
            const result = await db.query(
                `SELECT fi.google_drive_file_id
                 FROM furniture_images fi
                 INNER JOIN furniture f
                 ON fi.furniture_id = f.furniture_id
                 WHERE fi.image_id = $1
                 AND fi.furniture_id = $2
                 AND f.user_id = $3`,
                [imageId, furnitureId, userId]
            );

            if (result.rows.length === 0) {
                return res.status(404).json({
                    message: 'Image not found'
                });
            }

            const fileId =
                result.rows[0].google_drive_file_id;

            // Retrieve image metadata
            const metadata = await drive.files.get({
                fileId: fileId,
                fields: 'mimeType,size'
            });

            const allowedTypes = [
                'image/jpeg',
                'image/png',
                'image/webp'
            ];

            if (!allowedTypes.includes(metadata.data.mimeType)) {
                return res.status(415).json({
                    message: 'Unsupported image format'
                });
            }

            // Retrieve image content
            const imageResponse = await drive.files.get(
                {
                    fileId: fileId,
                    alt: 'media'
                },
                {
                    responseType: 'stream'
                }
            );

            res.setHeader(
                'Content-Type',
                metadata.data.mimeType
            );

            res.setHeader(
                'Cache-Control',
                'private, no-store'
            );

            res.setHeader(
                'X-Content-Type-Options',
                'nosniff'
            );

            res.setHeader(
                'Content-Disposition',
                'inline'
            );

            // Stream image directly to the authenticated user
            await pipeline(imageResponse.data, res);

        } catch (error) {
            console.error('Image download error:', error.message);

            if (res.headersSent || res.destroyed) {
                if (!res.destroyed) {
                    res.destroy();
                }

                return;
            }

            const status = Number(
                error.response?.status || error.code
            );

            if (status === 404) {
                return res.status(404).json({
                    message: 'Image file not found'
                });
            }

            res.status(500).json({
                message: 'Failed to retrieve image'
            });
        }
    }
);

// 9. Delete a specific furniture image
router.delete(
    '/:id/images/:imageId',
    verifyImageOwner,
    requireDraft,
    async (req, res) => {
        let client;
        let transactionStarted = false;

        try {
            const furnitureId = req.params.id;
            const imageId = req.params.imageId;
            const userId = req.dbUserId;

            if (!validId(imageId)) {
                return res.status(400).json({
                    message: 'Invalid image ID'
                });
            }

            client = await db.connect();

            await client.query('BEGIN');
            transactionStarted = true;

            // Recheck ownership and lock furniture
            const furniture = await getOwnedFurniture(
                furnitureId,
                userId,
                client,
                true
            );

            if (!furniture) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(404).json({
                    message: 'Furniture not found'
                });
            }

            if (furniture.status !== 'draft') {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(409).json({
                    message: 'Only draft furniture images can be modified'
                });
            }

            // Delete the image record from PostgreSQL
            const result = await client.query(
                `DELETE FROM furniture_images
                 WHERE image_id = $1
                 AND furniture_id = $2
                 RETURNING google_drive_file_id`,
                [imageId, furnitureId]
            );

            if (result.rows.length === 0) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(404).json({
                    message: 'Image not found'
                });
            }

            const fileId =
                result.rows[0].google_drive_file_id;

            await client.query('COMMIT');
            transactionStarted = false;

            client.release();
            client = null;

            // Delete the actual image from Google Drive
            const deleted = await cleanupDriveFile(fileId);

            const response = {
                message: 'Image deleted successfully'
            };

            if (!deleted) {
                response.warning =
                    'Image file requires storage cleanup';
            }

            res.json(response);

        } catch (error) {
            if (transactionStarted) {
                await rollbackTransaction(client);
            }

            console.error('Image deletion error:', error.message);

            res.status(500).json({
                message: 'Failed to delete furniture image'
            });

        } finally {
            if (client) {
                client.release();
            }
        }
    }
);

// Restart an assessment without creating another furniture item.
router.post('/:id/retry-assessment', async (req, res) => {
    let client;
    let transactionStarted = false;
    let imageFileIds = [];

    try {
        const furnitureId = req.params.id;

        if (!validId(furnitureId)) {
            return res.status(400).json({
                message: 'Invalid furniture ID'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');
        transactionStarted = true;

        const user = await client.query(
            `SELECT user_id
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true
             AND role = 'user'
             FOR SHARE`,
            [req.user.uid]
        );

        const reject = async (status, message) => {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(status).json({
                message
            });
        };

        if (user.rows.length !== 1) {
            return await reject(
                403,
                'Active user account required'
            );
        }

        const userId = user.rows[0].user_id;

        const furniture = await getOwnedFurniture(
            furnitureId,
            userId,
            client,
            true
        );

        if (!furniture) {
            return await reject(
                404,
                'Furniture not found'
            );
        }

        const collection = await client.query(
            `SELECT request_id
             FROM collection_requests
             WHERE furniture_id = $1
             LIMIT 1`,
            [furnitureId]
        );

        if (collection.rows.length > 0) {
            return await reject(
                409,
                'Furniture already has a collection request'
            );
        }

        const pendingReview = await client.query(
            `SELECT review_id
             FROM assessment_reviews
             WHERE furniture_id = $1
             AND status = 'pending'
             LIMIT 1`,
            [furnitureId]
        );

        if (pendingReview.rows.length > 0) {
            return await reject(
                409,
                'Furniture is currently under review'
            );
        }

        // Resume an existing draft without deleting new uploads.
        if (furniture.status === 'draft') {
            await client.query('COMMIT');
            transactionStarted = false;

            return res.json({
                message: 'Continue uploading photographs',
                furniture,
                next_action: 'continue_upload'
            });
        }

        // Only completed, unsubmitted assessments can be retried.
        if (furniture.status !== 'analyzed') {
            return await reject(
                409,
                'This assessment cannot be restarted'
            );
        }

        const images = await client.query(
            `DELETE FROM furniture_images
             WHERE furniture_id = $1
             RETURNING google_drive_file_id`,
            [furnitureId]
        );

        imageFileIds = images.rows.map(
            image => image.google_drive_file_id
        );

        const updated = await client.query(
            `UPDATE furniture
             SET status = 'draft',
                 condition = NULL,
                 assessment_status = 'awaiting_ai',
                 updated_at = CURRENT_TIMESTAMP
             WHERE furniture_id = $1
             AND user_id = $2
             RETURNING *`,
            [furnitureId, userId]
        );

        await client.query('COMMIT');
        transactionStarted = false;

        client.release();
        client = null;

        // Existing cleanup protection preserves archived photographs.
        let failedCleanup = 0;

        for (const fileId of imageFileIds) {
            if (!(await cleanupDriveFile(fileId))) {
                failedCleanup++;
            }
        }

        const response = {
            message: 'Ready for new photographs',
            furniture: updated.rows[0],
            next_action: 'continue_upload'
        };

        if (failedCleanup > 0) {
            response.warning =
                'Some previous photographs require storage cleanup';
        }

        return res.json(response);

    } catch (error) {
        if (transactionStarted) {
            await rollbackTransaction(client);
        }

        console.error(
            'Assessment retry error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to restart assessment'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});


// Owner-only archived assessment photographs
router.get('/assessment-review/:id/images/:imageId', async (req, res) => {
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
            `SELECT ari.google_drive_file_id
             FROM assessment_review_images ari
             JOIN assessment_reviews ar
                 ON ar.review_id = ari.review_id
             JOIN furniture f
                 ON f.furniture_id = ar.furniture_id
             JOIN users u
                 ON u.user_id = f.user_id
             WHERE ari.review_id = $1
             AND ari.review_image_id = $2
             AND u.firebase_uid = $3
             AND u.is_active = true
             AND u.role = 'user'`,
            [
                Number(req.params.id),
                Number(req.params.imageId),
                req.user.uid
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

router.post('/:id/analyze', async (req, res) => {
    res.set('Cache-Control', 'private, no-store');

    const furnitureId = Number(req.params.id);

    if (
        !/^\d+$/.test(req.params.id) ||
        !Number.isInteger(furnitureId) ||
        furnitureId < 1 ||
        furnitureId > 2147483647
    ) {
        return res.status(400).json({
            message: 'Invalid furniture ID'
        });
    }

    try {
        const owner = await db.query(
            `SELECT user_id
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true
             AND role = 'user'`,
            [req.user.uid]
        );

        if (owner.rows.length !== 1) {
            return res.status(403).json({
                message: 'Active user account required'
            });
        }

        const userId = owner.rows[0].user_id;

        const result = await db.query(
            `SELECT furniture_id, status, assessment_status
             FROM furniture
             WHERE furniture_id = $1
             AND user_id = $2`,
            [furnitureId, userId]
        );

        if (result.rows.length !== 1) {
            return res.status(404).json({
                message: 'Furniture not found'
            });
        }

        if (result.rows[0].status !== 'draft') {
            return res.status(409).json({
                message: 'Furniture is not ready for assessment'
            });
        }

        const fs = require('node:fs');
        const path = require('node:path');

        const aiPath = path.join(
            __dirname,
            '../services/aiService.js'
        );

        if (!fs.existsSync(aiPath)) {
            return res.status(503).json({
                message: 'Assessment service is temporarily unavailable'
            });
        }

        const { analyzeFurniture } = require(aiPath);

        if (typeof analyzeFurniture !== 'function') {
            return res.status(503).json({
                message: 'Assessment service is temporarily unavailable'
            });
        }

        const {
            runAssessment
        } = require('../services/assessmentWorkflowService');

        const assessment = await runAssessment(
            furnitureId,
            userId,
            analyzeFurniture
        );

        return res.status(200).json(assessment);

    } catch (error) {
        const expectedErrors = {
            'Furniture not found': 404,
            'Active user account required': 403,
            'Furniture is not ready for assessment': 409,
            'Collection request already exists': 409,
            'Furniture is already under review': 409,
            'Upload exactly two or three photographs': 400,
            'Invalid furniture photographs': 400
        };

        if (
            Object.prototype.hasOwnProperty.call(
                expectedErrors,
                error.message
            )
        ) {
            return res.status(
                expectedErrors[error.message]
            ).json({
                message: error.message
            });
        }

        console.error(
            'Furniture assessment failed:',
            error.message
        );

        return res.status(503).json({
            message: 'Assessment could not be completed. Please try again.'
        });
    }
});

module.exports = router;
