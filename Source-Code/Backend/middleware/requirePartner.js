const db = require('../db');

async function requirePartner(req, res, next) {
    try {
        // Check authentication
        if (!req.user || !req.user.uid) {
            return res.status(401).json({
                message: 'Authentication required'
            });
        }

        // Find an active and approved partner
        const result = await db.query(
            `SELECT
                u.user_id,
                u.firebase_uid,
                u.full_name,
                u.email,
                u.role,
                p.partner_id,
                p.company_name,
                p.application_status,
                p.agreement_approved
            FROM users u
            INNER JOIN partners p
                ON p.user_id = u.user_id
            WHERE u.firebase_uid = $1
                AND u.is_active = true
                AND u.role = 'partner'
                AND p.application_status = 'approved'
                AND p.agreement_approved = true`,
            [req.user.uid]
        );

        // Reject unauthorized users
        if (result.rows.length === 0) {
            return res.status(403).json({
                message: 'Approved partner access required'
            });
        }

        // Attach partner information to the request
        req.partner = result.rows[0];

        next();

    } catch (error) {
        console.error(
            'Partner authorization error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to verify partner access'
        });
    }
}

module.exports = requirePartner;