const db = require('../db');

async function requireAdmin(req, res, next) {
    try {
        if (!req.user?.uid) {
            return res.status(401).json({
                message: 'Authentication is required'
            });
        }

        const result = await db.query(
            `SELECT user_id, full_name, email, role
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true`,
            [req.user.uid]
        );

        if (result.rows.length === 0) {
            return res.status(403).json({
                message: 'Active user account not found'
            });
        }

        const user = result.rows[0];

        if (user.role !== 'admin') {
            return res.status(403).json({
                message: 'Admin access is required'
            });
        }

        req.admin = user;

        next();

    } catch (error) {
        console.error(
            'Admin authorization error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to verify admin access'
        });
    }
}

module.exports = requireAdmin;