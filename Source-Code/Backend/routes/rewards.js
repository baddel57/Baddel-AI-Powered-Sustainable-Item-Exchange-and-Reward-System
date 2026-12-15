const express = require('express');
const crypto = require('crypto');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const {
    createNotification
} = require('../services/notificationService');

const router = express.Router();

router.use(authenticateToken);

// Validate PostgreSQL IDs
function validId(id) {
    return /^\d+$/.test(String(id)) &&
        Number(id) > 0 &&
        Number(id) <= 2147483647;
}

// Retrieve active user
async function getActiveUser(firebaseUid) {
    const result = await db.query(
        `SELECT user_id, full_name, email, role
         FROM users
         WHERE firebase_uid = $1
         AND is_active = true`,
        [firebaseUid]
    );

    return result.rows[0] || null;
}

// Calculate reward balance
async function getRewardBalance(client, userId) {
    const result = await client.query(
        `SELECT
            COALESCE(
                SUM(points) FILTER (
                    WHERE transaction_type = 'earned'
                ), 0
            ) AS total_earned,

            COALESCE(
                SUM(points) FILTER (
                    WHERE transaction_type = 'redeemed'
                ), 0
            ) AS total_redeemed

         FROM reward_transactions
         WHERE user_id = $1`,
        [userId]
    );

    const totalEarned = Number(
        result.rows[0].total_earned
    );

    const totalRedeemed = Number(
        result.rows[0].total_redeemed
    );

    if (
        !Number.isSafeInteger(totalEarned) ||
        !Number.isSafeInteger(totalRedeemed)
    ) {
        throw new Error(
            'Reward balance exceeds safe integer range'
        );
    }

    return {
        total_earned: totalEarned,
        total_redeemed: totalRedeemed,
        available_balance: totalEarned - totalRedeemed
    };
}

// Generate secure voucher code
function generateVoucherCode() {
    return 'BADDEL-' +
        crypto.randomBytes(16)
            .toString('hex')
            .toUpperCase();
}

// 1. Retrieve reward balance
router.get('/balance', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user || user.role !== 'user') {
            return res.status(403).json({
                message: 'Active user access is required'
            });
        }

        const balance = await getRewardBalance(
            db,
            user.user_id
        );

        return res.status(200).json({
            user_id: user.user_id,
            ...balance
        });

    } catch (error) {
        console.error(
            'Reward balance error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve reward balance'
        });
    }
});

// 2. Retrieve reward transaction history
router.get('/transactions', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user || user.role !== 'user') {
            return res.status(403).json({
                message: 'Active user access is required'
            });
        }

        const transactionType = req.query.type || 'all';

        const allowedTypes = [
            'all',
            'earned',
            'redeemed'
        ];

        if (!allowedTypes.includes(transactionType)) {
            return res.status(400).json({
                message: 'Invalid transaction type'
            });
        }

        const values = [user.user_id];

        let query = `
            SELECT
                rt.transaction_id,
                rt.request_id,
                rt.points,
                rt.transaction_type,
                rt.description,
                rt.created_at,
                f.furniture_id,
                f.title AS furniture_title,
                p.company_name AS partner_name

            FROM reward_transactions rt

            LEFT JOIN collection_requests cr
                ON cr.request_id = rt.request_id

            LEFT JOIN furniture f
                ON f.furniture_id = cr.furniture_id

            LEFT JOIN partners p
                ON p.partner_id = cr.partner_id

            WHERE rt.user_id = $1
        `;

        if (transactionType !== 'all') {
            query += ' AND rt.transaction_type = $2';

            values.push(transactionType);
        }

        query += `
            ORDER BY
                rt.created_at DESC,
                rt.transaction_id DESC
        `;

        const result = await db.query(
            query,
            values
        );

        return res.status(200).json(result.rows);

    } catch (error) {
        console.error(
            'Reward transaction retrieval error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve reward transactions'
        });
    }
});

// 3. Retrieve available rewards
router.get('/available', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user || user.role !== 'user') {
            return res.status(403).json({
                message: 'Active user access is required'
            });
        }

        const balance = await getRewardBalance(
            db,
            user.user_id
        );

        const result = await db.query(
            `SELECT
                reward_id,
                title,
                description,
                discount_percentage,
                reward_type,
                store_name,
                voucher_value_sar,
                validity_days,
                is_demo,
                points_required,
                is_active,
                created_at,
                updated_at
             FROM rewards
             WHERE is_active = true
             ORDER BY points_required ASC, reward_id ASC`
        );

        const rewards = result.rows.map(reward => ({
            ...reward,

            can_redeem:
                balance.available_balance >=
                    reward.points_required &&
                (
                    reward.reward_type !== 'sar_voucher' ||
                    reward.is_demo === true
                ),

            points_needed: Math.max(
                0,
                reward.points_required -
                balance.available_balance
            )
        }));

        return res.status(200).json({
            available_balance: balance.available_balance,
            rewards
        });

    } catch (error) {
        console.error(
            'Available rewards error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve available rewards'
        });
    }
});

// 4. Retrieve user redemption history
router.get('/redemptions', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user || user.role !== 'user') {
            return res.status(403).json({
                message: 'Active user access is required'
            });
        }

        const result = await db.query(
            `SELECT
                redemption_id,
                reward_id,
                transaction_id,
                reward_title,
                discount_percentage,
                reward_type,
                store_name,
                voucher_value_sar,
                is_demo,
                points_spent,
                voucher_code,
                redeemed_at,
                expires_at,
                used_at,
                CASE
                    WHEN voucher_status = 'issued'
                    AND expires_at IS NOT NULL
                    AND expires_at <= CURRENT_TIMESTAMP
                    THEN 'expired'
                    ELSE voucher_status
                END AS voucher_status
             FROM reward_redemptions
             WHERE user_id = $1
             ORDER BY
                redeemed_at DESC,
                redemption_id DESC`,
            [user.user_id]
        );

        return res.status(200).json(result.rows);

    } catch (error) {
        console.error(
            'Redemption history error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve redemption history'
        });
    }
});

// 5. Redeem reward
router.post('/:id/redeem', async (req, res) => {
    let client;

    try {
        // Validate reward ID
        if (!validId(req.params.id)) {
            return res.status(400).json({
                message: 'Invalid reward ID'
            });
        }

        // Redemption does not accept client-supplied
        // points, user IDs, discounts or voucher codes.
        if (
            req.body !== undefined &&
            (
                !req.body ||
                typeof req.body !== 'object' ||
                Array.isArray(req.body) ||
                Object.keys(req.body).length > 0
            )
        ) {
            return res.status(400).json({
                message: 'Redemption does not accept request body fields'
            });
        }

        client = await db.connect();

        await client.query(
            'BEGIN ISOLATION LEVEL READ COMMITTED'
        );

        // Lock user record to prevent simultaneous
        // redemptions from overspending the balance.
        const userResult = await client.query(
            `SELECT
                user_id,
                full_name,
                email,
                role
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true
             AND role = 'user'
             FOR UPDATE`,
            [req.user.uid]
        );

        if (userResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(403).json({
                message: 'Active user access is required'
            });
        }

        const user = userResult.rows[0];

        // Lock reward against changes during redemption
        const rewardResult = await client.query(
            `SELECT *
             FROM rewards
             WHERE reward_id = $1
             FOR SHARE`,
            [req.params.id]
        );

        if (rewardResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return res.status(404).json({
                message: 'Reward not found'
            });
        }

        const reward = rewardResult.rows[0];

        // Prevent redemption of inactive rewards
        if (!reward.is_active) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Reward is no longer available'
            });
        }

        // Validate SAR voucher configuration.

        if (reward.reward_type === 'sar_voucher') {
            const validValues = [5, 10, 15, 25, 50, 100];

            const validConfiguration =
                validValues.includes(reward.voucher_value_sar) &&
                reward.points_required ===
                    reward.voucher_value_sar * 20 &&
                typeof reward.store_name === 'string' &&
                reward.store_name.trim().length > 0 &&
                Number.isInteger(reward.validity_days) &&
                reward.validity_days >= 1 &&
                reward.validity_days <= 365;

            if (!validConfiguration) {
                await client.query('ROLLBACK');

                return res.status(409).json({
                    message: 'Voucher configuration is invalid'
                });
            }

            // Real store vouchers require an actual
            // merchant fulfillment integration.

            if (reward.is_demo !== true) {
                await client.query('ROLLBACK');

                return res.status(409).json({
                    message: 'Store voucher fulfillment is not available yet'
                });
            }
        }

        // Calculate current balance after locking user
        const balance = await getRewardBalance(
            client,
            user.user_id
        );

        // Prevent insufficient balance
        if (
            balance.available_balance <
            reward.points_required
        ) {
            await client.query('ROLLBACK');

            return res.status(409).json({
                message: 'Insufficient reward points',

                available_balance:
                    balance.available_balance,

                points_required:
                    reward.points_required,

                points_needed:
                    reward.points_required -
                    balance.available_balance
            });
        }

        // Record points spent
        const transactionResult = await client.query(
            `INSERT INTO reward_transactions (
                user_id,
                request_id,
                points,
                transaction_type,
                description
             )
             VALUES (
                $1,
                NULL,
                $2,
                'redeemed',
                $3
             )
             RETURNING *`,
            [
                user.user_id,
                reward.points_required,
                `Redeemed reward: ${reward.title}`
            ]
        );

        const transaction = transactionResult.rows[0];

        // Generate unique voucher and save redemption
        let redemption = null;

        for (let attempt = 0; attempt < 5; attempt++) {
            const voucherCode = generateVoucherCode();

            const redemptionResult = await client.query(
                `INSERT INTO reward_redemptions (
                    user_id,
                    reward_id,
                    transaction_id,
                    reward_title,
                    discount_percentage,
                    points_spent,
                    voucher_code,
                    reward_type,
                    store_name,
                    voucher_value_sar,
                    expires_at,
                    voucher_status,
                    is_demo
                )
                 VALUES (
                    $1, $2, $3, $4, $5, $6, $7,
                    $8, $9, $10,
                    CASE
                        WHEN $8::varchar = 'sar_voucher'
                        THEN CURRENT_TIMESTAMP +
                            ($11::integer * INTERVAL '1 day')
                        ELSE NULL
                    END,
                    'issued',
                    $12
                 )
                 ON CONFLICT (voucher_code)
                 DO NOTHING
                 RETURNING *`,
                [
                    user.user_id,
                    reward.reward_id,
                    transaction.transaction_id,
                    reward.title,
                    reward.discount_percentage,
                    reward.points_required,
                    voucherCode,
                    reward.reward_type,
                    reward.store_name,
                    reward.voucher_value_sar,
                    reward.validity_days,
                    reward.is_demo
                ]
            );

            if (redemptionResult.rows.length > 0) {
                redemption = redemptionResult.rows[0];
                break;
            }
        }

        // Roll back if voucher creation fails
        if (!redemption) {
            throw new Error(
                'Failed to generate unique voucher code'
            );
        }

        // Retrieve updated balance
        const updatedBalance = await getRewardBalance(
            client,
            user.user_id
        );

        const voucherDescription =
            reward.reward_type === 'sar_voucher'
                ? reward.voucher_value_sar + ' SAR demo voucher for ' +
                  reward.store_name
                : reward.discount_percentage + '% discount voucher';

        // AUTOMATIC NOTIFICATION
        // Notify user about successful reward redemption
        await createNotification(
            user.user_id,
            'Reward Redeemed Successfully',
            `You have successfully redeemed "${reward.title}" ` +
            `using ${reward.points_required} reward points. ` +
            `Your ${voucherDescription} ` +
            `is available in your redemption history. ` +
            `Your remaining balance is ` +
            `${updatedBalance.available_balance} points.`,
            client, { notification_type: "reward_redeemed" }
        );

        // Save transaction, redemption and notification together
        await client.query('COMMIT');

        return res.status(201).json({
            message: 'Reward redeemed successfully',

            redemption,

            transaction,

            balance: updatedBalance
        });

    } catch (error) {
        if (client) {
            await client.query('ROLLBACK').catch(() => {});
        }

        console.error(
            'Reward redemption error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to redeem reward'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

module.exports = router;