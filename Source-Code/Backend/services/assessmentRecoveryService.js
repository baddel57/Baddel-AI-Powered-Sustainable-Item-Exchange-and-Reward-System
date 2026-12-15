const db = require('../db');

async function recoverInterruptedAssessments() {
    const result = await db.query(`
        UPDATE furniture f
        SET
            status = 'draft',

            assessment_status = CASE
                WHEN (
                    SELECT ar.status
                    FROM assessment_reviews ar
                    WHERE ar.furniture_id = f.furniture_id
                    ORDER BY ar.created_at DESC, ar.review_id DESC
                    LIMIT 1
                ) = 'resubmission_required'
                THEN 'resubmission_required'
                ELSE 'awaiting_ai'
            END,

            condition = NULL,
            updated_at = CURRENT_TIMESTAMP

        WHERE f.status = 'analyzing'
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

        RETURNING
            f.furniture_id,
            f.user_id,
            f.status,
            f.assessment_status
    `);

    return {
        recovered_count: result.rowCount,
        furniture: result.rows
    };
}

module.exports = {
    recoverInterruptedAssessments
};