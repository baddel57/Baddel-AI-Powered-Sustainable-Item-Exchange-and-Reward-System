const db = require('../db');

function validId(value) {
    return /^\d+$/.test(String(value)) &&
        Number(value) > 0 &&
        Number(value) <= 2147483647;
}

async function beginAssessment(furnitureId, userId) {
    if (!validId(furnitureId) || !validId(userId)) {
        throw new Error('Invalid assessment identifiers');
    }

    const client = await db.connect();

    try {
        await client.query('BEGIN');

        const owner = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND role = 'user'
             AND is_active = true
             FOR SHARE`,
            [userId]
        );

        if (owner.rows.length !== 1) {
            throw new Error('Active user account required');
        }

        const result = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1
             AND user_id = $2
             FOR UPDATE`,
            [furnitureId, userId]
        );

        const furniture = result.rows[0];

        if (!furniture) {
            throw new Error('Furniture not found');
        }

        if (furniture.status !== 'draft') {
            throw new Error(
                'Furniture is not ready for assessment'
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
            throw new Error(
                'Collection request already exists'
            );
        }

        const review = await client.query(
            `SELECT review_id
             FROM assessment_reviews
             WHERE furniture_id = $1
             AND status = 'pending'
             LIMIT 1`,
            [furnitureId]
        );

        if (review.rows.length > 0) {
            throw new Error(
                'Furniture is already under review'
            );
        }

        const images = await client.query(
            `SELECT image_id, google_drive_file_id
             FROM furniture_images
             WHERE furniture_id = $1
             ORDER BY uploaded_at, image_id
             FOR SHARE`,
            [furnitureId]
        );

        if (
            images.rows.length < 2 ||
            images.rows.length > 3
        ) {
            throw new Error(
                'Upload exactly two or three photographs'
            );
        }

        const fileIds = images.rows.map(
            image => image.google_drive_file_id
        );

        if (
            fileIds.some(
                id => typeof id !== 'string' || !id.trim()
            ) ||
            new Set(fileIds).size !== fileIds.length
        ) {
            throw new Error('Invalid furniture photographs');
        }

        const updated = await client.query(
            `UPDATE furniture
             SET status = 'analyzing',
                 assessment_status = 'processing',
                 condition = NULL,
                 updated_at = CURRENT_TIMESTAMP
             WHERE furniture_id = $1
             AND user_id = $2
             RETURNING *`,
            [furnitureId, userId]
        );

        await client.query('COMMIT');

        return {
            furniture: updated.rows[0],
            previous_assessment_status:
                furniture.assessment_status,
            image_ids: images.rows.map(
                image => image.image_id
            ),
            drive_file_ids: fileIds
        };

    } catch (error) {
        await client.query('ROLLBACK');
        throw error;

    } finally {
        client.release();
    }
}

async function recoverFailedAssessment(
    furnitureId,
    userId,
    previousStatus
) {
    if (!validId(furnitureId) || !validId(userId)) {
        throw new Error('Invalid assessment identifiers');
    }

    const restoredStatus =
        previousStatus === 'resubmission_required'
            ? 'resubmission_required'
            : 'awaiting_ai';

    const result = await db.query(
        `UPDATE furniture f
         SET status = 'draft',
             assessment_status = $3,
             condition = NULL,
             updated_at = CURRENT_TIMESTAMP
         WHERE f.furniture_id = $1
         AND f.user_id = $2
         AND f.status = 'analyzing'
         AND f.assessment_status = 'processing'
         AND NOT EXISTS (
             SELECT 1
             FROM assessment_reviews ar
             WHERE ar.furniture_id = f.furniture_id
             AND ar.status = 'pending'
         )
         AND NOT EXISTS (
             SELECT 1
             FROM collection_requests cr
             WHERE cr.furniture_id = f.furniture_id
         )
         RETURNING f.*`,
        [furnitureId, userId, restoredStatus]
    );

    return result.rows[0] || null;
}

module.exports = {
    beginAssessment,
    recoverFailedAssessment
};