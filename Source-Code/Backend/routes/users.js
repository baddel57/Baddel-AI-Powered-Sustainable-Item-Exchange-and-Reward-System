const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const { verifyFirebaseToken } = authenticateToken;

const router = express.Router();

// Register or synchronize a Firebase user
router.post('/sync', verifyFirebaseToken, async (req, res) => {
    try {
        const { uid, email } = req.user;
        const { full_name, phone } = req.body || {};

        if (!email ||
            typeof full_name !== 'string' ||
            !full_name.trim() ||
            full_name.trim().length > 150) {
            return res.status(400).json({
                message: 'Valid email and full name are required'
            });
        }

        if (
            phone != null &&
            (typeof phone !== 'string' || phone.length > 20)
        ) {
            return res.status(400).json({
                message: 'Invalid phone number'
            });
        }

        const result = await db.query(
            `INSERT INTO users
                (firebase_uid, full_name, email, phone)
             VALUES ($1, $2, $3, $4)
             ON CONFLICT (firebase_uid)
             DO NOTHING
             RETURNING *`,
            [
                uid,
                full_name.trim(),
                email,
                phone || null
            ]
        );

        if (result.rows.length > 0) {
            return res.status(201).json({
                message: 'User registered successfully',
                user: result.rows[0]
            });
        }

        const existing = await db.query(
            `SELECT *
             FROM users
             WHERE firebase_uid = $1`,
            [uid]
        );

        const user = existing.rows[0];

        if (!user) {
            return res.status(404).json({
                message: 'User account not found'
            });
        }

        if (user.is_active !== true) {
            return res.status(403).json({
                message: 'Your account has been deactivated'
            });
        }

        return res.status(200).json({
            message: 'User already exists',
            user
        });

    } catch (error) {
        console.error(error.message);

        if (error.code === '23505') {
            return res.status(409).json({
                message: 'An account with this email already exists'
            });
        }

        if (['22001', '23514'].includes(error.code)) {
            return res.status(400).json({
                message: 'Invalid registration information'
            });
        }

        return res.status(500).json({
            message: 'Failed to synchronize user'
        });
    }
});

// Get the logged-in user's profile
router.get('/me', authenticateToken, async (req, res) => {
    try {
        const result = await db.query(
            `SELECT *
             FROM users
             WHERE firebase_uid = $1
             AND is_active = TRUE`,
            [req.user.uid]
        );

        if (result.rows.length === 0) {
            return res.status(403).json({
                message: 'Active user account not found'
            });
        }

        return res.status(200).json(result.rows[0]);

    } catch (error) {
        console.error(error.message);

        return res.status(500).json({
            message: 'Failed to retrieve user'
        });
    }
});

// Update the logged-in user's profile
router.patch('/me', authenticateToken, async (req, res) => {
    let client;

    try {
        const {
            full_name,
            phone,
            date_of_birth,
            gender
        } = req.body || {};

        if (
            full_name !== undefined &&
            (typeof full_name !== 'string' ||
             !full_name.trim() ||
             full_name.trim().length > 150)
        ) {
            return res.status(400).json({
                message: 'Invalid full name'
            });
        }

        if (
            phone != null &&
            (typeof phone !== 'string' ||
             phone.length > 20)
        ) {
            return res.status(400).json({
                message: 'Invalid phone number'
            });
        }

        if (
            date_of_birth != null &&
            (typeof date_of_birth !== 'string' ||
             !/^\d{4}-\d{2}-\d{2}$/.test(date_of_birth) ||
             date_of_birth > new Date().toISOString().slice(0, 10))
        ) {
            return res.status(400).json({
                message: 'Invalid date of birth'
            });
        }

        if (
            gender != null &&
            typeof gender !== 'string'
        ) {
            return res.status(400).json({
                message: 'Invalid gender'
            });
        }

        // Validate non-empty phone numbers.
        const requestedPhone =
            typeof phone === 'string' ? phone.trim() : phone;

        if (
            requestedPhone != null &&
            requestedPhone !== '' &&
            !/^\+?[0-9]{7,15}$/.test(
                requestedPhone.replace(/[\s()-]/g, '')
            )
        ) {
            return res.status(400).json({
                message: 'Please enter a valid phone number'
            });
        }

        const fields = [];
        const values = [];

        const updates = {
            full_name: full_name?.trim(),
            phone: requestedPhone === '' ? null : requestedPhone,
            date_of_birth,
            gender
        };

        for (const [field, value] of Object.entries(updates)) {
            if (value !== undefined) {
                values.push(value);
                fields.push(`${field} = $${values.length}`);
            }
        }

        if (fields.length === 0) {
            return res.status(400).json({
                message: 'No profile fields provided'
            });
        }

        // Serialize profile updates with collection submissions.
        client = await db.connect();

        await client.query('BEGIN');

        const accountResult = await client.query(
            `SELECT user_id, role
             FROM users
             WHERE firebase_uid = $1
             AND is_active = TRUE
             FOR UPDATE`,
            [req.user.uid]
        );

        if (accountResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Active user account not found'
            });
        }

        const account = accountResult.rows[0];

        // Protect customer contact during active collections.
        if (
            account.role === 'user' &&
            phone !== undefined &&
            (requestedPhone === null || requestedPhone === '')
        ) {
            const activeRequests = await client.query(
                `SELECT EXISTS (
                    SELECT 1
                    FROM collection_requests cr
                    INNER JOIN furniture f
                        ON f.furniture_id = cr.furniture_id
                    WHERE f.user_id = $1
                    AND cr.status IN (
                        'pending',
                        'accepted',
                        'scheduled'
                    )
                ) AS has_active_collection`,
                [account.user_id]
            );

            if (activeRequests.rows[0].has_active_collection) {
                await client.query('ROLLBACK');

                return res.status(409).json({
                    code: 'ACTIVE_COLLECTION_CONTACT_REQUIRED',
                    message:
                        'A valid phone number is required while you have an active collection request.'
                });
            }
        }

        values.push(req.user.uid);

        const result = await client.query(
            `UPDATE users
             SET ${fields.join(', ')}
             WHERE firebase_uid = $${values.length}
             AND is_active = TRUE
             RETURNING *`,
            values
        );

        if (result.rows.length === 0) {
            await client.query('ROLLBACK');
            return res.status(403).json({
                message: 'Active user account not found'
            });
        }

        await client.query('COMMIT');

        return res.status(200).json({
            message: 'Profile updated successfully',
            user: result.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }
        console.error(error.message);

        if (
            ['22007', '22008', '22001', '23514']
                .includes(error.code)
        ) {
            return res.status(400).json({
                message: 'Invalid profile information'
            });
        }

        return res.status(500).json({
            message: 'Failed to update profile'
        });
    } finally {
        if (client) {
            client.release();
        }
    }
});

module.exports = router;