const db = require('../db');

// Validate PostgreSQL IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Validate optional notification metadata
function validateMetadata(metadata) {
    if (
        !metadata ||
        typeof metadata !== 'object' ||
        Array.isArray(metadata)
    ) {
        throw new Error('Invalid notification metadata');
    }

    const {
        notification_type = null,
        collection_request_id = null,
        support_request_id = null,
        assessment_review_id = null
    } = metadata;

    if (
        notification_type !== null &&
        (
            typeof notification_type !== 'string' ||
            !notification_type.trim() ||
            notification_type.trim().length > 50
        )
    ) {
        throw new Error('Invalid notification type');
    }

    if (
        collection_request_id !== null &&
        !validId(collection_request_id)
    ) {
        throw new Error('Invalid collection request ID');
    }

    if (
        support_request_id !== null &&
        !validId(support_request_id)
    ) {
        throw new Error('Invalid support request ID');
    }

    if (
        assessment_review_id !== null &&
        !validId(assessment_review_id)
    ) {
        throw new Error('Invalid assessment review ID');
    }

    return {
        notification_type:
            notification_type === null
                ? null
                : notification_type.trim(),

        collection_request_id:
            collection_request_id === null
                ? null
                : Number(collection_request_id),

        support_request_id:
            support_request_id === null
                ? null
                : Number(support_request_id),

        assessment_review_id:
            assessment_review_id === null
                ? null
                : Number(assessment_review_id)
    };
}

// Create a notification
async function createNotification(
    userId,
    title,
    message,
    client = db,
    metadata = {}
) {
    if (!validId(userId)) {
        throw new Error('Invalid notification user ID');
    }

    if (
        typeof title !== 'string' ||
        !title.trim()
    ) {
        throw new Error('Notification title is required');
    }

    if (
        typeof message !== 'string' ||
        !message.trim()
    ) {
        throw new Error('Notification message is required');
    }

    const validated = validateMetadata(metadata);

    const result = await client.query(
        `INSERT INTO notifications (
            user_id,
            title,
            message,
            is_read,
            notification_type,
            collection_request_id,
            support_request_id,
            assessment_review_id
        )
         VALUES ($1, $2, $3, false, $4, $5, $6, $7)
         RETURNING *`,
        [
            Number(userId),
            title.trim(),
            message.trim(),
            validated.notification_type,
            validated.collection_request_id,
            validated.support_request_id,
            validated.assessment_review_id
        ]
    );

    return result.rows[0];
}

// Create notifications for all active admins
async function notifyAdmins(
    title,
    message,
    client = db,
    metadata = {}
) {
    const validated = validateMetadata(metadata);

    const result = await client.query(
        `SELECT user_id
         FROM users
         WHERE role = 'admin'
         AND is_active = true
         ORDER BY user_id`
    );

    const notifications = [];

    for (const admin of result.rows) {
        const notification = await createNotification(
            admin.user_id,
            title,
            message,
            client,
            validated
        );

        notifications.push(notification);
    }

    return notifications;
}

module.exports = {
    createNotification,
    notifyAdmins
};