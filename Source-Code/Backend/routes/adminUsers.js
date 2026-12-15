const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const router = express.Router();

router.use(authenticateToken);
router.use(requireAdmin);

const USER_FIELDS = `
    user_id,
    full_name,
    email,
    phone,
    role,
    is_active,
    created_at,
    date_of_birth,
    gender
`;

function validId(value) {
    return typeof value === 'string' &&
        /^[1-9]\d*$/.test(value) &&
        Number.isInteger(Number(value)) &&
        Number(value) <= 2147483647;
}

// 1. List, search and filter accounts
router.get('/', async (req, res) => {
    try {
        const {
            role = 'all',
            status = 'all',
            search = ''
        } = req.query;

        const allowedRoles = [
            'all',
            'user',
            'partner',
            'admin'
        ];

        const allowedStatuses = [
            'all',
            'active',
            'inactive'
        ];

        if (!allowedRoles.includes(role)) {
            return res.status(400).json({
                message: 'Invalid role filter'
            });
        }

        if (!allowedStatuses.includes(status)) {
            return res.status(400).json({
                message: 'Invalid status filter'
            });
        }

        if (
            typeof search !== 'string' ||
            search.trim().length > 255
        ) {
            return res.status(400).json({
                message: 'Invalid search value'
            });
        }

        const conditions = [];
        const values = [];

        if (role !== 'all') {
            values.push(role);
            conditions.push(
                `role = $${values.length}`
            );
        }

        if (status !== 'all') {
            values.push(status === 'active');
            conditions.push(
                `is_active = $${values.length}`
            );
        }

        if (search.trim()) {
            values.push(search.trim());

            conditions.push(`
                (
                    STRPOS(
                        LOWER(full_name),
                        LOWER($${values.length})
                    ) > 0
                    OR STRPOS(
                        LOWER(email),
                        LOWER($${values.length})
                    ) > 0
                )
            `);
        }

        const whereClause = conditions.length
            ? `WHERE ${conditions.join(' AND ')}`
            : '';

        const result = await db.query(`
            SELECT ${USER_FIELDS},
    COALESCE((
        SELECT SUM(
            CASE
                WHEN rt.transaction_type = 'earned' THEN rt.points
                WHEN rt.transaction_type = 'redeemed' THEN -rt.points
                ELSE 0
            END
        )
        FROM reward_transactions rt
        WHERE rt.user_id = users.user_id
    ), 0) AS points
            FROM users
            ${whereClause}
            ORDER BY created_at DESC NULLS LAST,
                     user_id DESC
        `, values);

        return res.status(200).json(result.rows);

    } catch (error) {
        console.error(
            'Admin user list error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve accounts'
        });
    }
});

// 2. Get individual account details
router.get('/:id', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid user ID'
            });
        }

        const result = await db.query(`
            SELECT ${USER_FIELDS},
    COALESCE((
        SELECT SUM(
            CASE
                WHEN rt.transaction_type = 'earned' THEN rt.points
                WHEN rt.transaction_type = 'redeemed' THEN -rt.points
                ELSE 0
            END
        )
        FROM reward_transactions rt
        WHERE rt.user_id = users.user_id
    ), 0) AS points
            FROM users
            WHERE user_id = $1
        `, [Number(req.params.id)]);

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Account not found'
            });
        }

        return res.status(200).json(result.rows[0]);

    } catch (error) {
        console.error(
            'Admin user details error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve account'
        });
    }
});

// 3. Deactivate or reactivate an account
async function changeAccountStatus(
    req,
    res,
    activate
) {
    if (!validId(req.params.id)) {
        return res.status(400).json({
            message: 'Invalid user ID'
        });
    }

    if (
        req.body !== undefined &&
        (
            req.body === null ||
            typeof req.body !== 'object' ||
            Array.isArray(req.body) ||
            Object.keys(req.body).length > 0
        )
    ) {
        return res.status(400).json({
            message: 'Request body must be empty'
        });
    }

    const userId = Number(req.params.id);

    let client;

    try {
        client = await db.connect();

        await client.query('BEGIN');

        // Lock the target account
        const result = await client.query(`
            SELECT ${USER_FIELDS}
            FROM users
            WHERE user_id = $1
            FOR UPDATE
        `, [userId]);

        if (result.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Account not found'
            });
        }

        const account = result.rows[0];

        // Protect the logged-in administrator
        if (account.user_id === req.admin.user_id) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message:
                    'You cannot change your own account status'
            });
        }

        // Protect all administrator accounts
        if (account.role === 'admin') {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message:
                    'Administrator accounts cannot be modified'
            });
        }

        // Prevent repeated status changes
        if (account.is_active === activate) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: activate
                    ? 'Account is already active'
                    : 'Account is already inactive'
            });
        }

        // Check unfinished collections before deactivation
        if (!activate) {
            const ongoing = await client.query(`
                SELECT DISTINCT cr.request_id
                FROM collection_requests cr
                INNER JOIN furniture f
                    ON f.furniture_id = cr.furniture_id
                LEFT JOIN partners p
                    ON p.partner_id = cr.partner_id
                WHERE cr.status IN (
                    'pending',
                    'accepted',
                    'scheduled',
                    'collected'
                )
                AND (
                    f.user_id = $1
                    OR p.user_id = $1
                )
            `, [userId]);

            if (ongoing.rows.length > 0) {
                await client.query('ROLLBACK');

                return res.status(409).json({
                    message:
                        'Account has unfinished collection requests',
                    ongoing_collections: ongoing.rows.length
                });
            }
        }

        // Update account activation status
        const updated = await client.query(`
            UPDATE users
            SET is_active = $1
            WHERE user_id = $2
            RETURNING ${USER_FIELDS}
        `, [activate, userId]);

        await client.query('COMMIT');

        return res.status(200).json({
            message: activate
                ? 'Account reactivated successfully'
                : 'Account deactivated successfully',
            user: updated.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK')
                .catch(() => {});
        }

        console.error(
            'Account status update error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to update account status'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
}

// 4. Deactivate account
router.patch('/:id/deactivate', (req, res) => {
    return changeAccountStatus(req, res, false);
});

// 5. Reactivate account
router.patch('/:id/reactivate', (req, res) => {
    return changeAccountStatus(req, res, true);
});


router.get('/:id/activity', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid user ID'
            });
        }

        const userId = Number(req.params.id);

        const account = await db.query(
            `SELECT user_id FROM users
             WHERE user_id = $1 AND role = 'user'`,
            [userId]
        );

        if (!account.rows.length) {
            return res.status(404).json({
                message: 'User account not found'
            });
        }

        const results = await Promise.all([
            db.query(
                `SELECT city, district, street,
                        building, instructions, updated_at
                 FROM user_addresses
                 WHERE user_id = $1
                 ORDER BY updated_at DESC NULLS LAST`,
                [userId]
            ),

            db.query(
                `SELECT f.furniture_id, f.title,
                        f.status, f.created_at,
                        c.category_name
                 FROM furniture f
                 LEFT JOIN categories c
                    ON c.category_id = f.category_id
                 WHERE f.user_id = $1
                 AND f.status IN (
                    'submitted', 'collected', 'cancelled'
                 )
                 ORDER BY f.created_at DESC`,
                [userId]
            ),

            db.query(
                `SELECT cr.request_id, f.title,
                        cr.status, cr.city, cr.district,
                        cr.created_at, cr.collected_at
                 FROM collection_requests cr
                 JOIN furniture f
                    ON f.furniture_id = cr.furniture_id
                 WHERE f.user_id = $1
                 ORDER BY cr.created_at DESC`,
                [userId]
            ),

            db.query(
                `SELECT support_id, subject, message,
                        admin_response, status, created_at
                 FROM support_requests
                 WHERE user_id = $1
                 ORDER BY created_at DESC`,
                [userId]
            )
        ]);

        res.set('Cache-Control', 'private, no-store');

        return res.status(200).json({
            addresses: results[0].rows,
            submissions: results[1].rows,
            collections: results[2].rows,
            support: results[3].rows
        });

    } catch (error) {
        console.error(
            'Admin user activity error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve user activity'
        });
    }
});

module.exports = router;