const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const {
    createNotification,
    notifyAdmins
} = require('../services/notificationService');

const router = express.Router();

const VALID_STATUSES = [
    'pending',
    'in_progress',
    'resolved'
];

router.use(authenticateToken);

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

// Get active user or partner
router.use(async (req, res, next) => {
    try {
        const result = await db.query(
            `SELECT user_id, role, is_active
             FROM users
             WHERE firebase_uid = $1`,
            [req.user.uid]
        );

        const user = result.rows[0];

        if (!user || !user.is_active) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        if (!['user', 'partner'].includes(user.role)) {
            return res.status(403).json({
                message: 'Only users and partners can access support'
            });
        }

        req.supportUser = user;

        next();

    } catch (error) {
        console.error(
            'Support authentication error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to verify support access'
        });
    }
});

// ==================================================
// 1. SUBMIT SUPPORT REQUEST
// POST /api/support
// ==================================================

router.post('/', async (req, res) => {
    let client;

    try {
        const user = req.supportUser;

        const body = req.body || {};

        const {
            subject,
            message
        } = body;

        // Reject unsupported fields
        const allowedFields = [
            'subject',
            'message'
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

        // Validate subject
        if (
            typeof subject !== 'string' ||
            subject.trim().length === 0 ||
            subject.trim().length > 150 ||
            subject.includes('\u0000')
        ) {
            return res.status(400).json({
                message: 'Subject must contain 1 to 150 characters'
            });
        }

        // Validate message
        if (
            typeof message !== 'string' ||
            message.trim().length === 0 ||
            message.trim().length > 5000 ||
            message.includes('\u0000')
        ) {
            return res.status(400).json({
                message: 'Message must contain 1 to 5000 characters'
            });
        }

        const cleanSubject = subject.trim();
        const cleanMessage = message.trim();

        client = await db.connect();

        await client.query('BEGIN');

        // Recheck account inside transaction
        const activeUser = await client.query(
            `SELECT user_id, role
             FROM users
             WHERE user_id = $1
             AND firebase_uid = $2
             AND is_active = true
             FOR SHARE`,
            [user.user_id, req.user.uid]
        );

        if (
            activeUser.rowCount !== 1 ||
            !['user', 'partner'].includes(
                activeUser.rows[0].role
            )
        ) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Support access is no longer available'
            });
        }

        // Create support request
        const result = await client.query(
            `INSERT INTO support_requests (
                user_id,
                subject,
                message,
                status
             )
             VALUES ($1, $2, $3, 'pending')
             RETURNING
                support_id,
                user_id,
                subject,
                message,
                admin_response,
                status,
                created_at,
                updated_at,
                responded_at`,
            [
                user.user_id,
                cleanSubject,
                cleanMessage
            ]
        );

        const supportRequest = result.rows[0];

        const supportId = supportRequest.support_id;

        // Notify request owner
        await createNotification(
            user.user_id,
            'Support Request Submitted',
            `Your support request #${supportId} regarding "${cleanSubject}" has been submitted successfully. Our support team will review your request.`,
            client, { notification_type: "support_submitted", support_request_id: supportId }
        );

        // Notify active admins
        await notifyAdmins(
            'New Support Request',
            `A new support request #${supportId} has been submitted regarding "${cleanSubject}". Open the support management section to review it.`,
            client, { notification_type: "new_support_request", support_request_id: supportId }
        );

        // Save request and notifications together
        await client.query('COMMIT');

        return res.status(201).json({
            message: 'Support request submitted successfully',
            support_request: supportRequest
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Support submission error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to submit support request'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// ==================================================
// 2. GET OWN SUPPORT REQUESTS
// GET /api/support
// GET /api/support?status=pending
// ==================================================

router.get('/', async (req, res) => {
    try {
        const user = req.supportUser;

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

        const values = [user.user_id];

        let query = `
            SELECT
                support_id,
                user_id,
                subject,
                message,
                admin_response,
                status,
                created_at,
                updated_at,
                responded_at
            FROM support_requests
            WHERE user_id = $1
        `;

        // Apply optional status filter
        if (status !== 'all') {
            values.push(status);

            query += ' AND status = $2';
        }

        query += `
            ORDER BY
                created_at DESC NULLS LAST,
                support_id DESC
        `;

        const result = await db.query(
            query,
            values
        );

        return res.json(result.rows);

    } catch (error) {
        console.error(
            'Support retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve support requests'
        });
    }
});

// ==================================================
// 3. GET SPECIFIC SUPPORT REQUEST
// GET /api/support/:id
// ==================================================

router.get('/:id', async (req, res) => {
    try {
        const user = req.supportUser;

        const supportId = req.params.id;

        if (!validId(supportId)) {
            return res.status(400).json({
                message: 'Invalid support request ID'
            });
        }

        // Only retrieve requests owned by current user
        const result = await db.query(
            `SELECT
                support_id,
                user_id,
                subject,
                message,
                admin_response,
                status,
                created_at,
                updated_at,
                responded_at
             FROM support_requests
             WHERE support_id = $1
             AND user_id = $2`,
            [
                supportId,
                user.user_id
            ]
        );

        if (result.rowCount === 0) {
            return res.status(404).json({
                message: 'Support request not found'
            });
        }

        return res.json(result.rows[0]);

    } catch (error) {
        console.error(
            'Support detail error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve support request'
        });
    }
});

module.exports = router;