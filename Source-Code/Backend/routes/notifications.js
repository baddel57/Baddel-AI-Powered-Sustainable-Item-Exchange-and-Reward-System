const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const router = express.Router();

router.use(authenticateToken);

// Validate PostgreSQL IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Verify active account
router.use(async (req, res, next) => {
    try {
        const result = await db.query(
            `SELECT user_id, role
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true`,
            [req.user.uid]
        );

        const user = result.rows[0];

        if (
            !user ||
            !['user', 'partner', 'admin'].includes(user.role)
        ) {
            return res.status(403).json({
                message: 'Active account access is required'
            });
        }

        req.notificationUser = user;

        next();

    } catch (error) {
        console.error(
            'Notification authentication error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to verify notification access'
        });
    }
});

// 1. Retrieve own notifications
router.get('/', async (req, res) => {
    try {
        const status = req.query.status ?? 'all';

        const allowedStatuses = [
            'all',
            'read',
            'unread'
        ];

        if (!allowedStatuses.includes(status)) {
            return res.status(400).json({
                message: 'Invalid notification status'
            });
        }

        const values = [
            req.notificationUser.user_id
        ];

        let query = `
            SELECT
                notification_id,
                title,
                message,
                is_read,
                created_at,
                notification_type,
                collection_request_id,
                support_request_id,
                assessment_review_id
            FROM notifications
            WHERE user_id = $1
        `;

        if (status !== 'all') {
            query += ' AND is_read = $2';

            values.push(status === 'read');
        }

        query += `
            ORDER BY
                created_at DESC NULLS LAST,
                notification_id DESC
        `;

        const result = await db.query(
            query,
            values
        );

        return res.status(200).json(result.rows);

    } catch (error) {
        console.error(
            'Notification retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve notifications'
        });
    }
});

// 2. Retrieve unread notification count
router.get('/unread-count', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT COUNT(*) AS unread_count
             FROM notifications
             WHERE user_id = $1
             AND is_read = false`,
            [req.notificationUser.user_id]
        );

        return res.status(200).json({
            unread_count: Number(
                result.rows[0].unread_count
            )
        });

    } catch (error) {
        console.error(
            'Unread notification count error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve unread count'
        });
    }
});

// 3. Mark all own notifications as read
router.patch('/read-all', async (req, res) => {
    try {
        const result = await db.query(
            `UPDATE notifications
             SET is_read = true
             WHERE user_id = $1
             AND is_read = false`,
            [req.notificationUser.user_id]
        );

        return res.status(200).json({
            message: 'All notifications marked as read',
            updated_count: result.rowCount
        });

    } catch (error) {
        console.error(
            'Mark all notifications error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to mark notifications as read'
        });
    }
});

// 4. Retrieve a specific own notification
router.get('/:id', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid notification ID'
            });
        }

        const result = await db.query(
            `SELECT
                notification_id,
                title,
                message,
                is_read,
                created_at,
                notification_type,
                collection_request_id,
                support_request_id,
                assessment_review_id
             FROM notifications
             WHERE notification_id = $1
             AND user_id = $2`,
            [
                req.params.id,
                req.notificationUser.user_id
            ]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Notification not found'
            });
        }

        return res.status(200).json(
            result.rows[0]
        );

    } catch (error) {
        console.error(
            'Notification details error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve notification'
        });
    }
});

// 5. Mark a specific own notification as read
router.patch('/:id/read', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid notification ID'
            });
        }

        const result = await db.query(
            `UPDATE notifications
             SET is_read = true
             WHERE notification_id = $1
             AND user_id = $2
             RETURNING
                notification_id,
                title,
                message,
                is_read,
                created_at,
                notification_type,
                collection_request_id,
                support_request_id,
                assessment_review_id`,
            [
                req.params.id,
                req.notificationUser.user_id
            ]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Notification not found'
            });
        }

        return res.status(200).json({
            message: 'Notification marked as read',
            notification: result.rows[0]
        });

    } catch (error) {
        console.error(
            'Notification read update error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to mark notification as read'
        });
    }
});

module.exports = router;