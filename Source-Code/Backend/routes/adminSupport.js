const express = require('express');
const db = require('../db');

const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const {
    createNotification
} = require('../services/notificationService');

const router = express.Router();

const VALID_STATUSES = [
    'pending',
    'in_progress',
    'resolved'
];

// Protect all admin support endpoints
router.use(authenticateToken);
router.use(requireAdmin);

// Validate PostgreSQL IDs
function validId(id) {
    return (
        typeof id === 'number' ||
        typeof id === 'string'
    ) &&
        /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// ==================================================
// 1. GET ALL SUPPORT REQUESTS
// GET /api/admin-support
// GET /api/admin-support?status=pending
// ==================================================

router.get('/', async (req, res) => {
    try {
        const status = req.query.status === undefined
            ? 'all'
            : req.query.status;

        if (
            typeof status !== 'string' ||
            (
                status !== 'all' &&
                !VALID_STATUSES.includes(status)
            )
        ) {
            return res.status(400).json({
                message: 'Invalid support request status',
                allowed_statuses: [
                    'all',
                    ...VALID_STATUSES
                ]
            });
        }

        const values = [];

        let query = `
            SELECT
                s.support_id,
                s.user_id,
                u.full_name,
                u.email,
                u.role,
                (
                    SELECT p.company_name
                    FROM partners p
                    WHERE p.user_id = s.user_id
                    ORDER BY p.partner_id DESC
                    LIMIT 1
                ) AS business_name,
                s.subject,
                s.message,
                s.admin_response,
                s.status,
                s.created_at,
                s.updated_at,
                s.responded_by,
                s.responded_at,
                a.full_name AS responded_by_name
            FROM support_requests s
            INNER JOIN users u
                ON u.user_id = s.user_id
            LEFT JOIN users a
                ON a.user_id = s.responded_by
        `;

        if (status !== 'all') {
            values.push(status);

            query += ' WHERE s.status = $1';
        }

        query += `
            ORDER BY
                s.created_at DESC NULLS LAST,
                s.support_id DESC
        `;

        const result = await db.query(
            query,
            values
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(
            'Admin support retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve support requests'
        });
    }
});

// ==================================================
// 2. GET SUPPORT STATISTICS
// GET /api/admin-support/statistics
// ==================================================

router.get('/statistics', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT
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
             FROM support_requests`
        );

        const statistics = result.rows[0];

        return res.json({
            total: Number(statistics.total),
            pending: Number(statistics.pending),
            in_progress: Number(
                statistics.in_progress
            ),
            resolved: Number(statistics.resolved)
        });

    } catch (error) {
        console.error(
            'Support statistics error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve support statistics'
        });
    }
});

// ==================================================
// 3. GET SPECIFIC SUPPORT REQUEST
// GET /api/admin-support/:id
// ==================================================

router.get('/:id', async (req, res) => {
    try {
        const supportId = req.params.id;

        if (!validId(supportId)) {
            return res.status(400).json({
                message: 'Invalid support request ID'
            });
        }

        const result = await db.query(
            `SELECT
                s.support_id,
                s.user_id,
                u.full_name,
                u.email,
                u.role,
                s.subject,
                s.message,
                s.admin_response,
                s.status,
                s.created_at,
                s.updated_at,
                s.responded_by,
                s.responded_at,
                a.full_name AS responded_by_name
             FROM support_requests s
             INNER JOIN users u
                ON u.user_id = s.user_id
             LEFT JOIN users a
                ON a.user_id = s.responded_by
             WHERE s.support_id = $1`,
            [supportId]
        );

        if (result.rowCount === 0) {
            return res.status(404).json({
                message: 'Support request not found'
            });
        }

        return res.json(result.rows[0]);

    } catch (error) {
        console.error(
            'Admin support detail error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve support request'
        });
    }
});

// ==================================================
// 4. UPDATE SUPPORT REQUEST STATUS
// PATCH /api/admin-support/:id/status
// ==================================================

router.patch('/:id/status', async (req, res) => {
    let client;

    try {
        const supportId = req.params.id;
        const admin = req.admin;

        if (!validId(supportId)) {
            return res.status(400).json({
                message: 'Invalid support request ID'
            });
        }

        const body = req.body || {};

        if (
            typeof body !== 'object' ||
            Array.isArray(body)
        ) {
            return res.status(400).json({
                message: 'Invalid request body'
            });
        }

        const allowedFields = [
            'status',
            'admin_response'
        ];

        const invalidFields = Object.keys(body).filter(
            field => !allowedFields.includes(field)
        );

        if (invalidFields.length > 0) {
            return res.status(400).json({
                message: 'Unsupported fields provided',
                fields: invalidFields
            });
        }

        const {
            status,
            admin_response
        } = body;

        // Only allow forward status changes
        if (
            typeof status !== 'string' ||
            !['in_progress', 'resolved'].includes(status)
        ) {
            return res.status(400).json({
                message: 'Status must be in_progress or resolved'
            });
        }

        let cleanResponse = null;

        // Validate optional admin response
        if (admin_response !== undefined) {
            if (
                typeof admin_response !== 'string' ||
                admin_response.trim().length === 0 ||
                admin_response.trim().length > 5000 ||
                admin_response.includes('\u0000')
            ) {
                return res.status(400).json({
                    message: 'Admin response must contain 1 to 5000 characters'
                });
            }

            cleanResponse = admin_response.trim();
        }

        // Resolution requires a response
        if (
            status === 'resolved' &&
            cleanResponse === null
        ) {
            return res.status(400).json({
                message: 'Admin response is required to resolve a support request'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        // Recheck admin authorization inside transaction
        const activeAdmin = await client.query(
            `SELECT user_id
             FROM users
             WHERE user_id = $1
             AND firebase_uid = $2
             AND role = 'admin'
             AND is_active = true
             FOR SHARE`,
            [
                admin.user_id,
                req.user.uid
            ]
        );

        if (activeAdmin.rowCount !== 1) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Admin access is no longer available'
            });
        }

        // Lock request to prevent simultaneous updates
        const existing = await client.query(
            `SELECT *
             FROM support_requests
             WHERE support_id = $1
             FOR UPDATE`,
            [supportId]
        );

        if (existing.rowCount === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Support request not found'
            });
        }

        const supportRequest = existing.rows[0];

        // Prevent changes to resolved requests
        if (supportRequest.status === 'resolved') {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Support request is already resolved'
            });
        }

        // Prevent duplicate status updates
        if (supportRequest.status === status) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Support request already has this status'
            });
        }

        // Validate status transition
        const validTransition =
            (
                supportRequest.status === 'pending' &&
                ['in_progress', 'resolved'].includes(status)
            ) ||
            (
                supportRequest.status === 'in_progress' &&
                status === 'resolved'
            );

        if (!validTransition) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Invalid support request status transition'
            });
        }

        // Update support request
        const updated = await client.query(
            `UPDATE support_requests
             SET
                status = $1,
                admin_response = COALESCE(
                    $2::text,
                    admin_response
                ),
                responded_by = CASE
                    WHEN $2::text IS NOT NULL
                    THEN $3::integer
                    ELSE responded_by
                END,
                responded_at = CASE
                    WHEN $2::text IS NOT NULL
                    THEN CURRENT_TIMESTAMP
                    ELSE responded_at
                END,
                updated_at = CURRENT_TIMESTAMP
             WHERE support_id = $4
             RETURNING *`,
            [
                status,
                cleanResponse,
                admin.user_id,
                supportId
            ]
        );

        const updatedRequest = updated.rows[0];

        // Notify request owner
        if (status === 'in_progress') {
            await createNotification(
                supportRequest.user_id,
                'Support Request In Progress',
                `Your support request #${supportId} regarding "${supportRequest.subject}" is now being reviewed by our support team.`,
                client, { notification_type: "support_in_progress", support_request_id: supportId }
            );
        }

        if (status === 'resolved') {
            await createNotification(
                supportRequest.user_id,
                'Support Request Resolved',
                `Your support request #${supportId} regarding "${supportRequest.subject}" has been resolved. Open your support requests to view the admin response.`,
                client, { notification_type: "support_reply", support_request_id: supportId }
            );
        }

        // Save update and notification together
        await client.query('COMMIT');

        return res.json({
            message: status === 'resolved'
                ? 'Support request resolved successfully'
                : 'Support request marked as in progress',
            support_request: updatedRequest
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Admin support update error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to update support request'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

module.exports = router;