const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const router = express.Router();

router.use(authenticateToken);
router.use(requireAdmin);

router.get('/', async (req, res) => {
    try {
        const result = await db.query(`
            SELECT
                f.furniture_id,
                f.user_id,
                f.category_id,
                f.title,
                f.description,
                f.condition,
                f.status,
                f.created_at,
                f.updated_at,
                u.full_name AS owner_name,
                c.category_name,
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
                ar.estimated_points_min,
                ar.estimated_points_max,
                cr.request_id,
                cr.status AS collection_status,
                cr.partner_id,
                cr.city,
                cr.district,
                cr.collection_method,
                p.company_name AS partner_name
            FROM furniture f
            INNER JOIN users u
                ON u.user_id = f.user_id
            LEFT JOIN categories c
                ON c.category_id = f.category_id
            LEFT JOIN ai_results ar
                ON ar.furniture_id = f.furniture_id
            LEFT JOIN LATERAL (
                SELECT
                    request_id,
                    status,
                    partner_id,
                    city,
                    district,
                    collection_method
                FROM collection_requests
                WHERE furniture_id = f.furniture_id
                ORDER BY created_at DESC, request_id DESC
                LIMIT 1
            ) cr ON true
            LEFT JOIN partners p
                ON p.partner_id = cr.partner_id
            WHERE f.status IN (
                'submitted',
                'collected',
                'cancelled'
            )
            ORDER BY f.created_at DESC, f.furniture_id DESC
        `);

        res.setHeader('Cache-Control', 'private, no-store');

        return res.json(result.rows);

    } catch (error) {
        console.error(
            'Admin furniture retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve furniture submissions'
        });
    }
});

module.exports = router;