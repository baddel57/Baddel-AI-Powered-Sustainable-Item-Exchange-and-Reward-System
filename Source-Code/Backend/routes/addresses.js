const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const router = express.Router();

// Get the authenticated user's PostgreSQL ID
async function getUserId(firebaseUid) {
    const result = await db.query(
        'SELECT user_id FROM users WHERE firebase_uid = $1 AND is_active = true',
        [firebaseUid]
    );

    return result.rows[0]?.user_id;
}

// Validate address ID
function validAddressId(id) {
    return /^\d+$/.test(id) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Validate address fields
function validateAddress(body) {
    const fields = [
        'city', 'district', 'street',
        'building', 'instructions'
    ];

    for (const field of fields) {
        if (
            body[field] !== undefined &&
            body[field] !== null &&
            typeof body[field] !== 'string'
        ) {
            return `${field} must be a string`;
        }
    }

    return null;
}

// 1. Add a new address
router.post('/', authenticateToken, async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        const validationError = validateAddress(req.body);

        if (validationError) {
            return res.status(400).json({
                message: validationError
            });
        }

        const {
            city,
            district,
            street,
            building,
            instructions
        } = req.body;

        if (!city?.trim() || !district?.trim() || !street?.trim()) {
            return res.status(400).json({
                message: 'City, district and street are required'
            });
        }

        const result = await db.query(
            `INSERT INTO user_addresses
            (user_id, city, district, street, building, instructions)
            VALUES ($1, $2, $3, $4, $5, $6)
            RETURNING *`,
            [
                userId,
                city.trim(),
                district.trim(),
                street.trim(),
                building?.trim() || null,
                instructions?.trim() || null
            ]
        );

        res.status(201).json({
            message: 'Address added successfully',
            address: result.rows[0]
        });

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to add address'
        });
    }
});

// 2. Get all addresses belonging to the logged-in user
router.get('/', authenticateToken, async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        const result = await db.query(
            `SELECT * FROM user_addresses
            WHERE user_id = $1
            ORDER BY updated_at DESC`,
            [userId]
        );

        res.json(result.rows);

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to retrieve addresses'
        });
    }
});

// 3. Get a specific address
router.get('/:id', authenticateToken, async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        if (!validAddressId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid address ID'
            });
        }

        const result = await db.query(
            `SELECT * FROM user_addresses
            WHERE address_id = $1 AND user_id = $2`,
            [req.params.id, userId]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Address not found'
            });
        }

        res.json(result.rows[0]);

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to retrieve address'
        });
    }
});

// 4. Update an existing address
router.patch('/:id', authenticateToken, async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        if (!validAddressId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid address ID'
            });
        }

        const validationError = validateAddress(req.body);

        if (validationError) {
            return res.status(400).json({
                message: validationError
            });
        }

        const allowedFields = [
            'city',
            'district',
            'street',
            'building',
            'instructions'
        ];

        const requiredFields = [
            'city',
            'district',
            'street'
        ];

        const updates = [];
        const values = [];

        for (const field of allowedFields) {
            if (req.body[field] !== undefined) {
                const value = req.body[field]?.trim() || null;

                if (requiredFields.includes(field) && !value) {
                    return res.status(400).json({
                        message: `${field} cannot be empty`
                    });
                }

                values.push(value);
                updates.push(`${field} = $${values.length}`);
            }
        }

        if (updates.length === 0) {
            return res.status(400).json({
                message: 'No address fields provided'
            });
        }

        updates.push('updated_at = CURRENT_TIMESTAMP');

        values.push(req.params.id);
        values.push(userId);

        const result = await db.query(
            `UPDATE user_addresses
            SET ${updates.join(', ')}
            WHERE address_id = $${values.length - 1}
            AND user_id = $${values.length}
            RETURNING *`,
            values
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Address not found'
            });
        }

        res.json({
            message: 'Address updated successfully',
            address: result.rows[0]
        });

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to update address'
        });
    }
});

// 5. Delete an address
router.delete('/:id', authenticateToken, async (req, res) => {
    try {
        const userId = await getUserId(req.user.uid);

        if (!userId) {
            return res.status(404).json({
                message: 'User not found or inactive'
            });
        }

        if (!validAddressId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid address ID'
            });
        }

        const result = await db.query(
            `DELETE FROM user_addresses
            WHERE address_id = $1 AND user_id = $2
            RETURNING address_id`,
            [req.params.id, userId]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Address not found'
            });
        }

        res.json({
            message: 'Address deleted successfully'
        });

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to delete address'
        });
    }
});

module.exports = router;