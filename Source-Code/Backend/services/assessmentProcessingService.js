const db = require('../db');

const {
    createAssessmentReview
} = require('./assessmentReviewService');

const {
    calculateRewardRange
} = require('./rewardCalculationService');

const CATEGORY_NAMES = {
    chair: 'Chairs',
    sofa: 'Sofas',
    table: 'Tables'
};

function validId(value) {
    return /^\d+$/.test(String(value)) &&
        Number(value) > 0 &&
        Number(value) <= 2147483647;
}

function validateScore(value, name) {
    if (value === null || value === undefined) {
        return null;
    }

    if (
        typeof value !== 'number' ||
        !Number.isFinite(value) ||
        value < 0 ||
        value > 1
    ) {
        throw new Error('Invalid ' + name);
    }

    return value;
}

function validateResponse(response) {
    if (
        !response ||
        typeof response !== 'object' ||
        Array.isArray(response)
    ) {
        throw new Error('Invalid assessment response');
    }

    if (
        !['Good', 'Damaged', 'Uncertain']
            .includes(response.condition)
    ) {
        throw new Error('Invalid assessment condition');
    }

    if (
        typeof response.manual_review_required !== 'boolean'
    ) {
        throw new Error('Missing manual review indicator');
    }

    if (response.quantity !== 1) {
        throw new Error('Expected one furniture item');
    }

    if (!Array.isArray(response.review_reasons)) {
        throw new Error('Invalid review reasons');
    }

    const requiresReview =
        response.condition === 'Uncertain' ||
        response.manual_review_required;

    const category = response.furniture?.category ?? null;

    if (
        category !== null &&
        !Object.hasOwn(CATEGORY_NAMES, category)
    ) {
        throw new Error('Unsupported furniture category');
    }

    if (!category && !requiresReview) {
        throw new Error('Furniture category is missing');
    }

    const confidence = validateScore(
        response.furniture?.category_confidence,
        'category confidence'
    );

    const damageScore = validateScore(
        response.damage_evidence_score,
        'damage evidence score'
    );

    const sofaSeats =
        response.furniture?.sofa_seats_estimate ?? null;

    if (
        sofaSeats !== null &&
        (
            category !== 'sofa' ||
            !Number.isInteger(sofaSeats) ||
            sofaSeats < 1 ||
            sofaSeats > 2147483647
        )
    ) {
        throw new Error('Invalid sofa seat estimate');
    }

    if (!requiresReview && confidence === null) {
        throw new Error('Category confidence is missing');
    }

    return {
        category,
        confidence,
        damageScore,
        sofaSeats,
        requiresReview
    };
}

async function processAssessment(
    furnitureId,
    userId,
    response,
    expectedImageIds
) {
    if (
        !validId(furnitureId) ||
        !validId(userId)
    ) {
        throw new Error('Invalid assessment identifiers');
    }

    if (
        !Array.isArray(expectedImageIds) ||
        expectedImageIds.length < 2 ||
        expectedImageIds.length > 3 ||
        !expectedImageIds.every(validId) ||
        new Set(expectedImageIds.map(Number)).size !==
            expectedImageIds.length
    ) {
        throw new Error('Expected two or three photographs');
    }

    const assessment = validateResponse(response);

    const client = await db.connect();

    try {
        await client.query('BEGIN');

        const ownerResult = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND is_active = true
             AND role = 'user'
             FOR SHARE`,
            [userId]
        );

        if (ownerResult.rows.length !== 1) {
            throw new Error('Active furniture owner required');
        }

        const furnitureResult = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1
             AND user_id = $2
             FOR UPDATE`,
            [furnitureId, userId]
        );

        const furniture = furnitureResult.rows[0];

        if (!furniture) {
            throw new Error('Furniture not found');
        }

        if (
            furniture.status !== 'analyzing' ||
            furniture.assessment_status !== 'processing'
        ) {
            throw new Error(
                'Furniture is not awaiting assessment processing'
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
            throw new Error(
                'Furniture already has a pending review'
            );
        }

        const photographs = await client.query(
            `SELECT image_id
             FROM furniture_images
             WHERE furniture_id = $1
             ORDER BY image_id
             FOR SHARE`,
            [furnitureId]
        );

        const currentIds = photographs.rows
            .map(row => Number(row.image_id))
            .sort((a, b) => a - b);

        const expectedIds = expectedImageIds
            .map(Number)
            .sort((a, b) => a - b);

        if (
            JSON.stringify(currentIds) !==
            JSON.stringify(expectedIds)
        ) {
            throw new Error(
                'Photographs changed during assessment'
            );
        }

        let categoryId = furniture.category_id;

        if (assessment.category) {
            const categoryResult = await client.query(
                `SELECT category_id
                 FROM categories
                 WHERE category_name = $1`,
                [CATEGORY_NAMES[assessment.category]]
            );

            if (categoryResult.rows.length !== 1) {
                throw new Error(
                    'Detected category is not configured'
                );
            }

            categoryId =
                categoryResult.rows[0].category_id;
        }

        const rewardRange = calculateRewardRange({
            category: assessment.category,
            condition: response.condition,
            sofaSeats: assessment.sofaSeats,
            reviewRequired: assessment.requiresReview
        });

        const result = await client.query(
            `INSERT INTO ai_results (
                furniture_id,
                detected_type,
                confidence,
                condition,
                damage_description,
                estimated_points_min,
                estimated_points_max,
                original_response,
                damage_evidence_score,
                sofa_seats_estimate,
                manual_review_required,
                review_reasons,
                analyzed_at
             )
             VALUES (
                $1, $2, $3, $4,
                NULL, $10, $11,
                $5::jsonb,
                $6, $7, $8,
                $9::jsonb,
                CURRENT_TIMESTAMP
             )
             ON CONFLICT (furniture_id)
             DO UPDATE SET
                detected_type = EXCLUDED.detected_type,
                confidence = EXCLUDED.confidence,
                condition = EXCLUDED.condition,
                damage_description = NULL,
                estimated_points_min = EXCLUDED.estimated_points_min,
                estimated_points_max = EXCLUDED.estimated_points_max,
                original_response =
                    EXCLUDED.original_response,
                damage_evidence_score =
                    EXCLUDED.damage_evidence_score,
                sofa_seats_estimate =
                    EXCLUDED.sofa_seats_estimate,
                manual_review_required =
                    EXCLUDED.manual_review_required,
                review_reasons =
                    EXCLUDED.review_reasons,
                analyzed_at = CURRENT_TIMESTAMP
             RETURNING *`,
            [
                furnitureId,
                assessment.category,
                assessment.confidence,
                response.condition,
                JSON.stringify(response),
                assessment.damageScore,
                assessment.sofaSeats,
                response.manual_review_required,
                JSON.stringify(response.review_reasons),
                rewardRange?.estimated_points_min ?? null,
                rewardRange?.estimated_points_max ?? null
]
        );

        const savedAssessment = result.rows[0];

        await client.query(
            `UPDATE furniture
             SET category_id = $2,
                 title = CASE
                     WHEN $6::text IS NOT NULL
                     THEN INITCAP($6::text)
                     ELSE title
                 END,
                 condition = $3,
                 status = $4,
                 assessment_status = $5,
                 updated_at = CURRENT_TIMESTAMP
             WHERE furniture_id = $1`,
            [
                furnitureId,
                categoryId,
                assessment.requiresReview
                    ? null
                    : response.condition,
                assessment.requiresReview
                    ? 'analyzing'
                    : 'analyzed',
                assessment.requiresReview
                    ? 'processing'
                    : 'assessment_completed',
                 assessment.category
            ]
        );

        let review = null;

        if (assessment.requiresReview) {
            review = await createAssessmentReview(
                furnitureId,
                savedAssessment.result_id,
                response,
                client
            );

            if (!review) {
                throw new Error(
                    'Required assessment review was not created'
                );
            }
        }

        const updatedFurniture = await client.query(
            `SELECT *
             FROM furniture
             WHERE furniture_id = $1`,
            [furnitureId]
        );

        await client.query('COMMIT');

        return {
            furniture: updatedFurniture.rows[0],
            assessment: savedAssessment,
            review_required: assessment.requiresReview,
            assessment_review_id:
                review?.review_id ?? null,
            next_action: assessment.requiresReview
                ? 'await_review'
                : 'continue_request'
        };

    } catch (error) {
        await client.query('ROLLBACK');
        throw error;

    } finally {
        client.release();
    }
}

module.exports = {
    validateResponse,
    processAssessment
};