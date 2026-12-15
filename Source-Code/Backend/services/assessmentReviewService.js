const db = require('../db');
const {
    notifyAdmins
} = require('./notificationService');

const CONDITIONS = [
    'Good',
    'Damaged',
    'Uncertain'
];

function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

async function createAssessmentReview(
    furnitureId,
    aiResultId,
    aiResponse,
    existingClient = null
) {
    if (
        !validId(furnitureId) ||
        !validId(aiResultId)
    ) {
        throw new Error('Invalid assessment identifiers');
    }

    if (
        !aiResponse ||
        typeof aiResponse !== 'object' ||
        Array.isArray(aiResponse) ||
        !CONDITIONS.includes(aiResponse.condition) ||
        typeof aiResponse.manual_review_required !== 'boolean'
    ) {
        throw new Error('Invalid AI assessment response');
    }

    const requiresReview =
        aiResponse.condition === 'Uncertain' ||
        aiResponse.manual_review_required === true;

    if (!requiresReview) {
        return null;
    }

    const reasons = aiResponse.review_reasons ?? [];

    if (!Array.isArray(reasons)) {
        throw new Error('Invalid review reasons');
    }

    const client = existingClient || await db.connect();

    try {
        if (!existingClient) await client.query('BEGIN');

        const furnitureResult = await client.query(
            `SELECT f.*, u.is_active, u.role
             FROM furniture f
             JOIN users u ON u.user_id = f.user_id
             WHERE f.furniture_id = $1
             FOR UPDATE OF f`,
            [Number(furnitureId)]
        );

        const furniture = furnitureResult.rows[0];

        if (
            !furniture ||
            !furniture.is_active ||
            furniture.role !== 'user'
        ) {
            throw new Error('Eligible furniture owner not found');
        }

        const existing = await client.query(
            `SELECT *
             FROM assessment_reviews
             WHERE furniture_id = $1
             AND status = 'pending'`,
            [Number(furnitureId)]
        );

        if (existing.rows.length > 0) {
            const review = existing.rows[0];

            if (
                Number(review.ai_result_id) !==
                Number(aiResultId)
            ) {
                throw new Error(
                    'Another assessment is awaiting review'
                );
            }

            if (!existingClient) await client.query('COMMIT');

            return review;
        }

        if (
            !['draft', 'analyzing', 'analyzed']
                .includes(furniture.status)
        ) {
            throw new Error(
                'Furniture is not eligible for assessment review'
            );
        }

        const collection = await client.query(
            `SELECT request_id
             FROM collection_requests
             WHERE furniture_id = $1`,
            [Number(furnitureId)]
        );

        if (collection.rows.length > 0) {
            throw new Error(
                'Furniture already has a collection request'
            );
        }

        const assessment = await client.query(
            `SELECT result_id, condition
             FROM ai_results
             WHERE result_id = $1
             AND furniture_id = $2
             FOR UPDATE`,
            [
                Number(aiResultId),
                Number(furnitureId)
            ]
        );

        if (assessment.rows.length !== 1) {
            throw new Error('Assessment record not found');
        }

        if (
            assessment.rows[0].condition !==
            aiResponse.condition
        ) {
            throw new Error(
                'Assessment condition does not match AI response'
            );
        }

        const result = await client.query(
            `INSERT INTO assessment_reviews (
                furniture_id,
                ai_result_id,
                original_ai_response,
                ai_condition,
                review_reasons,
                status
             )
             VALUES (
                $1, $2, $3::jsonb,
                $4, $5::jsonb, 'pending'
             )
             RETURNING *`,
            [
                Number(furnitureId),
                Number(aiResultId),
                JSON.stringify(aiResponse),
                aiResponse.condition,
                JSON.stringify(reasons)
            ]
        );

        const review = result.rows[0];

        const images = await client.query(
            `SELECT
                image_id,
                google_drive_file_id,
                uploaded_at
             FROM furniture_images
             WHERE furniture_id = $1
             ORDER BY uploaded_at, image_id
             FOR SHARE`,
            [Number(furnitureId)]
        );

        if (
            images.rows.length < 2 ||
            images.rows.length > 3
        ) {
            throw new Error(
                'Assessment requires 2 or 3 photographs'
            );
        }

        for (const image of images.rows) {
            await client.query(
                `INSERT INTO assessment_review_images (
                    review_id,
                    original_image_id,
                    google_drive_file_id,
                    uploaded_at
                 )
                 VALUES ($1, $2, $3, $4)`,
                [
                    review.review_id,
                    image.image_id,
                    image.google_drive_file_id,
                    image.uploaded_at
                ]
            );
        }

        await client.query(
            `UPDATE furniture
             SET status = 'analyzing',
                 assessment_status = 'pending_review',
                 updated_at = CURRENT_TIMESTAMP
             WHERE furniture_id = $1`,
            [Number(furnitureId)]
        );

        await notifyAdmins(
            'New Assessment Requires Review',
            'A furniture assessment requires manual review. Please review the submitted photographs and assessment details.',
            client,
            {
                notification_type: 'assessment_review_required',
                assessment_review_id: review.review_id
            }
        );

        if (!existingClient) await client.query('COMMIT');

        return review;

    } catch (error) {
        if (!existingClient) await client.query('ROLLBACK');
        throw error;

    } finally {
        if (!existingClient) client.release();
    }
}

module.exports = {
    createAssessmentReview
};