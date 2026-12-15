const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const router = express.Router();

router.use(authenticateToken);
router.use(requireAdmin);

// Validate PostgreSQL IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Validate reward information
function normalizeReward(data) {
    const reward = { ...data };

    reward.reward_type =
        reward.reward_type ?? 'percentage';

    if (reward.reward_type === 'sar_voucher') {
        reward.discount_percentage = null;

        reward.points_required =
            Number.isInteger(reward.voucher_value_sar)
                ? reward.voucher_value_sar * 20
                : null;

        reward.validity_days =
            reward.validity_days ?? 30;

        reward.is_demo = true;

        if (typeof reward.store_name === 'string') {
            reward.store_name =
                reward.store_name.trim();
        }

    } else if (reward.reward_type === 'percentage') {
        reward.store_name = null;
        reward.voucher_value_sar = null;
        reward.validity_days = null;
        reward.is_demo = true;
    }

    return reward;
}

function validateReward(data) {
    if (
        typeof data.title !== 'string' ||
        !data.title.trim() ||
        data.title.trim().length > 150
    ) {
        return 'A valid reward title is required';
    }

    if (
        data.description != null &&
        typeof data.description !== 'string'
    ) {
        return 'Invalid reward description';
    }

    if (
        data.is_active !== undefined &&
        typeof data.is_active !== 'boolean'
    ) {
        return 'Invalid reward active status';
    }

    if (
        !['percentage', 'sar_voucher']
            .includes(data.reward_type)
    ) {
        return 'Invalid reward type';
    }

    if (data.reward_type === 'sar_voucher') {
        if (
            typeof data.store_name !== 'string' ||
            !data.store_name.trim() ||
            data.store_name.trim().length > 150
        ) {
            return 'A valid store name is required';
        }

        if (
            ![5, 10, 15, 25, 50, 100]
                .includes(data.voucher_value_sar)
        ) {
            return 'Invalid SAR voucher value';
        }

        if (
            !Number.isInteger(data.validity_days) ||
            data.validity_days < 1 ||
            data.validity_days > 365
        ) {
            return 'Validity must be between 1 and 365 days';
        }

        if (
            data.points_required !==
                data.voucher_value_sar * 20
        ) {
            return 'Invalid voucher conversion';
        }

        if (data.is_demo !== true) {
            return 'Only demo SAR vouchers are supported';
        }

    } else {
        if (
            !Number.isInteger(data.discount_percentage) ||
            data.discount_percentage < 1 ||
            data.discount_percentage > 100
        ) {
            return 'Discount percentage must be between 1 and 100';
        }

        if (
            !Number.isInteger(data.points_required) ||
            data.points_required <= 0 ||
            data.points_required > 2147483647
        ) {
            return 'Points required must be a positive integer';
        }
    }

    return null;
}

// 1. Retrieve all rewards
router.get('/', async (req, res) => {
    try {
        const status = req.query.status || 'all';

        if (!['all', 'active', 'inactive'].includes(status)) {
            return res.status(400).json({
                message: 'Invalid reward status'
            });
        }

        let query = 'SELECT * FROM rewards';
        const values = [];

        if (status !== 'all') {
            query += ' WHERE is_active = $1';
            values.push(status === 'active');
        }

        query += ' ORDER BY created_at DESC, reward_id DESC';

        const result = await db.query(query, values);

        return res.status(200).json(result.rows);

    } catch (error) {
        console.error(
            'Admin reward retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve rewards'
        });
    }
});

// 2. Retrieve specific reward
router.get('/:id', async (req, res) => {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid reward ID'
            });
        }

        const result = await db.query(
            `SELECT *
             FROM rewards
             WHERE reward_id = $1`,
            [req.params.id]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Reward not found'
            });
        }

        return res.status(200).json(result.rows[0]);

    } catch (error) {
        console.error(
            'Admin reward details error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve reward details'
        });
    }
});

// 3. Create reward
router.post('/', async (req, res) => {
    try {
        let data = req.body;

        if (!data || typeof data !== 'object' || Array.isArray(data)) {
            return res.status(400).json({
                message: 'Invalid reward information'
            });
        }

        const allowedFields = [
            'title',
            'description',
            'discount_percentage',
            'points_required',
            'is_active',
            'reward_type',
            'store_name',
            'voucher_value_sar',
            'validity_days',
            'is_demo'
        ];

        if (
            Object.keys(data).some(
                field => !allowedFields.includes(field)
            )
        ) {
            return res.status(400).json({
                message: 'Invalid reward creation field'
            });
        }

        data = normalizeReward(data);

        const validationError = validateReward(data);

        if (validationError) {
            return res.status(400).json({
                message: validationError
            });
        }

        const result = await db.query(
            `INSERT INTO rewards (
                title,
                description,
                discount_percentage,
                points_required,
                is_active,
                reward_type,
                store_name,
                voucher_value_sar,
                validity_days,
                is_demo
            )
             VALUES (
                $1, $2, $3, $4, $5,
                $6, $7, $8, $9, $10
             )
             RETURNING *`,
            [
                data.title.trim(),
                data.description?.trim() || null,
                data.discount_percentage,
                data.points_required,
                data.is_active ?? true,
                data.reward_type,
                data.store_name,
                data.voucher_value_sar,
                data.validity_days,
                data.is_demo
            ]
        );

        return res.status(201).json({
            message: 'Reward created successfully',
            reward: result.rows[0]
        });

    } catch (error) {
        console.error(
            'Reward creation error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to create reward'
        });
    }
});

// 4. Update reward information
router.patch('/:id', async (req, res) => {
    let client;

    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid reward ID'
            });
        }

        const changes = req.body;

        const allowedFields = [
            'title',
            'description',
            'discount_percentage',
            'points_required',
            'is_active',
            'reward_type',
            'store_name',
            'voucher_value_sar',
            'validity_days',
            'is_demo'
        ];

        if (
            !changes ||
            typeof changes !== 'object' ||
            Array.isArray(changes) ||
            Object.keys(changes).length === 0
        ) {
            return res.status(400).json({
                message: 'Reward changes are required'
            });
        }

        if (
            Object.keys(changes).some(
                field => !allowedFields.includes(field)
            )
        ) {
            return res.status(400).json({
                message: 'Invalid reward update field'
            });
        }

        client = await db.connect();

        await client.query('BEGIN');

        const existingResult = await client.query(
            `SELECT *
             FROM rewards
             WHERE reward_id = $1
             FOR UPDATE`,
            [req.params.id]
        );

        if (existingResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Reward not found'
            });
        }

        const existingReward = existingResult.rows[0];

        const updatedReward = normalizeReward({
            ...existingReward,
            ...changes
        });

        const validationError = validateReward(updatedReward);

        if (validationError) {
            await client.query('ROLLBACK');

            return res.status(400).json({
                message: validationError
            });
        }

        const result = await client.query(
            `UPDATE rewards
             SET title = $1,
                 description = $2,
                 discount_percentage = $3,
                 points_required = $4,
                 is_active = $5,
                 reward_type = $7,
                 store_name = $8,
                 voucher_value_sar = $9,
                 validity_days = $10,
                 is_demo = $11,
                 updated_at = CURRENT_TIMESTAMP
             WHERE reward_id = $6
             RETURNING *`,
            [
                updatedReward.title.trim(),
                updatedReward.description?.trim() || null,
                updatedReward.discount_percentage,
                updatedReward.points_required,
                updatedReward.is_active,
                req.params.id,
                updatedReward.reward_type,
                updatedReward.store_name,
                updatedReward.voucher_value_sar,
                updatedReward.validity_days,
                updatedReward.is_demo
            ]
        );

        await client.query('COMMIT');

        return res.status(200).json({
            message: 'Reward updated successfully',
            reward: result.rows[0]
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Reward update error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to update reward'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// Change reward availability
async function changeRewardStatus(req, res, isActive) {
    try {
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid reward ID'
            });
        }

        const result = await db.query(
            `UPDATE rewards
             SET is_active = $1,
                 updated_at = CURRENT_TIMESTAMP
             WHERE reward_id = $2
             RETURNING *`,
            [isActive, req.params.id]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Reward not found'
            });
        }

        return res.status(200).json({
            message: isActive
                ? 'Reward activated successfully'
                : 'Reward deactivated successfully',
            reward: result.rows[0]
        });

    } catch (error) {
        console.error(
            'Reward status update error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to update reward status'
        });
    }
}

// 5. Deactivate reward
router.patch('/:id/deactivate', (req, res) => {
    return changeRewardStatus(req, res, false);
});

// 6. Reactivate reward
router.patch('/:id/activate', (req, res) => {
    return changeRewardStatus(req, res, true);
});

module.exports = router;