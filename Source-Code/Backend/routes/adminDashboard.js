const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const router = express.Router();

// Only authenticated active admins can access
router.use(authenticateToken);
router.use(requireAdmin);

// ==================================================
// 1. GET OVERALL DASHBOARD STATISTICS
// GET /api/admin-dashboard/statistics
// ==================================================

router.get('/statistics', async (req, res) => {
    let client;

    try {
        client = await db.connect();

        await client.query(
            'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY'
        );

        // ==========================================
        // USER STATISTICS
        // ==========================================

        const usersResult = await client.query(`
            SELECT
                COUNT(*) AS total_accounts,

                COUNT(*) FILTER (
                    WHERE is_active = true
                ) AS active_accounts,

                COUNT(*) FILTER (
                    WHERE is_active = false
                ) AS inactive_accounts,

                COUNT(*) FILTER (
                    WHERE role = 'user'
                ) AS regular_users,

                COUNT(*) FILTER (
                    WHERE role = 'partner'
                ) AS partner_accounts,

                COUNT(*) FILTER (
                    WHERE role = 'admin'
                ) AS admin_accounts,

                COUNT(*) FILTER (
                    WHERE role = 'user'
                    AND is_active = true
                ) AS active_regular_users

            FROM users
        `);

        // ==========================================
        // PARTNER STATISTICS
        // ==========================================

        const partnersResult = await client.query(`
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE application_status = 'pending'
                ) AS pending,

                COUNT(*) FILTER (
                    WHERE application_status = 'approved'
                ) AS approved,

                COUNT(*) FILTER (
                    WHERE application_status = 'rejected'
                ) AS rejected,

                COUNT(*) FILTER (
                    WHERE application_status = 'more_info'
                ) AS more_info

            FROM partners
        `);

        // ==========================================
        // FURNITURE STATISTICS
        // ==========================================

        const furnitureResult = await client.query(`
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE status = 'draft'
                ) AS draft,

                COUNT(*) FILTER (
                    WHERE status = 'analyzing'
                ) AS analyzing,

                COUNT(*) FILTER (
                    WHERE status = 'analyzed'
                ) AS analyzed,

                COUNT(*) FILTER (
                    WHERE status = 'submitted'
                ) AS submitted,

                COUNT(*) FILTER (
                    WHERE status = 'collected'
                ) AS collected,

                COUNT(*) FILTER (
                    WHERE status = 'cancelled'
                ) AS cancelled

            FROM furniture
        `);

        // ==========================================
        // COLLECTION STATISTICS
        // ==========================================

        const collectionsResult = await client.query(`
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE status = 'pending'
                ) AS pending,

                COUNT(*) FILTER (
                    WHERE status = 'accepted'
                ) AS accepted,

                COUNT(*) FILTER (
                    WHERE status = 'scheduled'
                ) AS scheduled,

                COUNT(*) FILTER (
                    WHERE status = 'collected'
                ) AS collected,

                COUNT(*) FILTER (
                    WHERE status = 'verified'
                ) AS verified,

                COUNT(*) FILTER (
                    WHERE status = 'rejected'
                ) AS rejected,

                COUNT(*) FILTER (
                    WHERE status = 'cancelled'
                ) AS cancelled

            FROM collection_requests
        `);

        // ==========================================
        // MATCHING STATISTICS
        // ==========================================

        const matchesResult = await client.query(`
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE status = 'available'
                ) AS available,

                COUNT(*) FILTER (
                    WHERE status = 'accepted'
                ) AS accepted,

                COUNT(*) FILTER (
                    WHERE status = 'declined'
                ) AS declined,

                COUNT(*) FILTER (
                    WHERE status = 'expired'
                ) AS expired

            FROM partner_matches
        `);

        // ==========================================
        // REWARD POINTS STATISTICS
        // ==========================================

        const pointsResult = await client.query(`
            SELECT
                COUNT(*) AS total_transactions,

                COALESCE(
                    SUM(points) FILTER (
                        WHERE transaction_type = 'earned'
                    ),
                    0
                ) AS total_points_earned,

                COALESCE(
                    SUM(points) FILTER (
                        WHERE transaction_type = 'redeemed'
                    ),
                    0
                ) AS total_points_redeemed

            FROM reward_transactions
        `);

        // ==========================================
        // AVAILABLE REWARDS
        // ==========================================

        const rewardsResult = await client.query(`
            SELECT
                COUNT(*) AS total_rewards,

                COUNT(*) FILTER (
                    WHERE is_active = true
                ) AS active_rewards,

                COUNT(*) FILTER (
                    WHERE is_active = false
                ) AS inactive_rewards

            FROM rewards
        `);

        // ==========================================
        // REWARD REDEMPTIONS
        // ==========================================

        const redemptionsResult = await client.query(`
            SELECT
                COUNT(*) AS total_redemptions
            FROM reward_redemptions
        `);

        // ==========================================
        // SUPPORT STATISTICS
        // ==========================================

        const supportResult = await client.query(`
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE status = 'pending'
                ) AS pending,

                COUNT(*) FILTER (
                    WHERE status = 'in_progress'
                ) AS in_progress,

                COUNT(*) FILTER (
                    WHERE status = 'resolved'
                ) AS resolved

            FROM support_requests
        `);

        // ==========================================
        // CATEGORY STATISTICS
        // ==========================================

        const categoriesResult = await client.query(`
            SELECT
                COUNT(*) AS total_categories
            FROM categories
        `);

        // ==========================================
        // NOTIFICATION STATISTICS
        // ==========================================

        const notificationsResult = await client.query(`
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE is_read = true
                ) AS read,

                COUNT(*) FILTER (
                    WHERE is_read = false
                ) AS unread

            FROM notifications
        `);

        // Convert PostgreSQL numeric strings to numbers
        function convertNumbers(row) {
            return Object.fromEntries(
                Object.entries(row).map(
                    ([key, value]) => [
                        key,
                        Number(value)
                    ]
                )
            );
        }

        const points = convertNumbers(
            pointsResult.rows[0]
        );

        const statistics = {
            users: convertNumbers(
                usersResult.rows[0]
            ),

            partners: convertNumbers(
                partnersResult.rows[0]
            ),

            furniture: convertNumbers(
                furnitureResult.rows[0]
            ),

            collections: convertNumbers(
                collectionsResult.rows[0]
            ),

            matches: convertNumbers(
                matchesResult.rows[0]
            ),

            rewards: {
                ...convertNumbers(
                    rewardsResult.rows[0]
                ),

                ...convertNumbers(
                    redemptionsResult.rows[0]
                ),

                ...points,

                outstanding_points:
                    points.total_points_earned -
                    points.total_points_redeemed
            },

            support: convertNumbers(
                supportResult.rows[0]
            ),

            categories: convertNumbers(
                categoriesResult.rows[0]
            ),

            notifications: convertNumbers(
                notificationsResult.rows[0]
            ),

            generated_at: new Date().toISOString()
        };

        await client.query('COMMIT');

        return res.status(200).json(statistics);

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK')
                .catch(() => {});
        }

        console.error(
            'Dashboard statistics error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve dashboard statistics'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// ==================================================
// 2. GET RECENT SYSTEM ACTIVITY
// GET /api/admin-dashboard/recent-activity
// GET /api/admin-dashboard/recent-activity?limit=20
// ==================================================

router.get('/recent-activity', async (req, res) => {
    try {
        const rawLimit = req.query.limit === undefined
            ? '10'
            : req.query.limit;

        // Validate activity limit
        if (
            typeof rawLimit !== 'string' ||
            !/^\d+$/.test(rawLimit) ||
            Number(rawLimit) < 1 ||
            Number(rawLimit) > 100
        ) {
            return res.status(400).json({
                message: 'Limit must be an integer between 1 and 100'
            });
        }

        const limit = Number(rawLimit);

        const result = await db.query(`
            SELECT
                activity_type,
                reference_id,
                title,
                status,
                created_at
            FROM (

                -- Partner applications

                SELECT
                    'partner_application'::text
                        AS activity_type,

                    partner_id AS reference_id,

                    company_name::text AS title,

                    application_status::text AS status,

                    created_at

                FROM partners

                UNION ALL

                -- Furniture records

                SELECT
                    'furniture'::text AS activity_type,

                    furniture_id AS reference_id,

                    title::text,

                    status::text,

                    created_at

                FROM furniture

                UNION ALL

                -- Collection requests

                SELECT
                    'collection_request'::text
                        AS activity_type,

                    cr.request_id AS reference_id,

                    f.title::text,

                    cr.status::text,

                    cr.created_at

                FROM collection_requests cr

                JOIN furniture f
                    ON f.furniture_id = cr.furniture_id

                UNION ALL

                -- Reward transactions

                SELECT
                    'reward_transaction'::text
                        AS activity_type,

                    transaction_id AS reference_id,

                    CASE
                        WHEN transaction_type = 'earned'
                        THEN 'Reward points earned'
                        ELSE 'Reward points redeemed'
                    END AS title,

                    transaction_type::text AS status,

                    created_at

                FROM reward_transactions

                UNION ALL

                -- Support requests

                SELECT
                    'support_request'::text
                        AS activity_type,

                    support_id AS reference_id,

                    'Support request'::text AS title,

                    status::text,

                    created_at

                FROM support_requests

            ) AS activity

            WHERE created_at IS NOT NULL

            ORDER BY
                created_at DESC,
                activity_type ASC,
                reference_id DESC

            LIMIT $1
        `, [limit]);

        return res.status(200).json({
            count: result.rowCount,
            limit: limit,
            activities: result.rows
        });

    } catch (error) {
        console.error(
            'Dashboard recent activity error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve recent activity'
        });
    }
});

module.exports = router;