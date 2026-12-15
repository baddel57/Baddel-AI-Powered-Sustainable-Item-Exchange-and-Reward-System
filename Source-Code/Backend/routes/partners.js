const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');

const {
    createNotification,
    notifyAdmins
} = require('../services/notificationService');

const router = express.Router();

router.use(authenticateToken);

// Get the authenticated active user from PostgreSQL
async function getActiveUser(firebaseUid, client = db) {
    const result = await client.query(
        `SELECT user_id, full_name, email, role
         FROM users
         WHERE firebase_uid = $1
         AND is_active = true`,
        [firebaseUid]
    );

    return result.rows[0] || null;
}

// Submit a partner application
router.post('/apply', async (req, res) => {
    let client;
    let transactionStarted = false;

    try {
        const user = await getActiveUser(req.user.uid);

        if (!user) {
            return res.status(403).json({
                message: 'Active user account is required'
            });
        }

        if (user.role !== 'user') {
            return res.status(403).json({
                message: 'Only regular users can submit an application'
            });
        }

        const {
            company_name,
            commercial_registration,
            company_address,
            city,
            description,
            contact_name,
            weekly_capacity,
            business_type,
            furniture_purpose,
            minimum_condition,
            transportation,
            storage,
            service_area,
            supporting_link,
            terms_accepted,
            category_ids
        } = req.body || {};

        // Validate text fields
        const textFields = [
            [company_name, 150],
            [commercial_registration, 50],
            [company_address, 2000],
            [city, 100],
            [description, 5000],
            [contact_name, 150],
            [business_type, 100],
            [furniture_purpose, 100],
            [minimum_condition, 50],
            [transportation, 2000],
            [storage, 2000],
            [service_area, 2000],
            [supporting_link, 2000]
        ];

        for (const [value, maxLength] of textFields) {
            if (
                value !== undefined &&
                value !== null &&
                (typeof value !== 'string' ||
                 value.trim().length > maxLength)
            ) {
                return res.status(400).json({
                    message: 'Invalid text field or maximum length exceeded'
                });
            }
        }

        if (
            typeof minimum_condition !== 'string' ||
            !['Good', 'Damaged'].includes(minimum_condition.trim())
        ) {
            return res.status(400).json({
                message: 'Minimum condition must be Good or Damaged'
            });
        }

        // Validate required information
        if (
            !company_name?.trim() ||
            !contact_name?.trim() ||
            !company_address?.trim() ||
            !city?.trim() ||
            !business_type?.trim() ||
            !furniture_purpose?.trim() ||
            !minimum_condition?.trim()
        ) {
            return res.status(400).json({
                message: 'Please complete all required fields'
            });
        }

        // Validate weekly capacity
        if (
            !Number.isInteger(weekly_capacity) ||
            weekly_capacity <= 0 ||
            weekly_capacity > 2147483647
        ) {
            return res.status(400).json({
                message: 'Weekly capacity must be a positive integer'
            });
        }

        // Validate terms acceptance
        if (terms_accepted !== true) {
            return res.status(400).json({
                message: 'You must accept the partnership terms'
            });
        }

        // Validate selected categories
        if (
            !Array.isArray(category_ids) ||
            category_ids.length === 0 ||
            category_ids.some(id =>
                !Number.isInteger(id) ||
                id <= 0 ||
                id > 2147483647
            )
        ) {
            return res.status(400).json({
                message: 'Select valid furniture categories'
            });
        }

        const uniqueCategoryIds = [...new Set(category_ids)];

        // Convert empty optional fields to NULL
        const optionalText = value => value?.trim() || null;

        // Validate optional supporting link
        if (optionalText(supporting_link)) {
            try {
                const url = new URL(supporting_link.trim());

                if (!['http:', 'https:'].includes(url.protocol)) {
                    throw new Error('Invalid protocol');
                }

            } catch {
                return res.status(400).json({
                    message: 'Supporting link must be a valid HTTP or HTTPS URL'
                });
            }
        }

        client = await db.connect();

        await client.query('BEGIN');
        transactionStarted = true;

        // Recheck and lock the active user
        const activeUserResult = await client.query(
            `SELECT user_id, role
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true
             FOR UPDATE`,
            [req.user.uid]
        );

        const activeUser = activeUserResult.rows[0];

        if (!activeUser || activeUser.role !== 'user') {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(403).json({
                message: 'User is not eligible to apply'
            });
        }

        // Prevent duplicate applications
        const existingApplication = await client.query(
            `SELECT partner_id
             FROM partners
             WHERE user_id = $1`,
            [activeUser.user_id]
        );

        if (existingApplication.rows.length > 0) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(409).json({
                message: 'You already have a partner application'
            });
        }

        // Verify that all selected categories exist
        const categories = await client.query(
            `SELECT category_id
             FROM categories
             WHERE category_id = ANY($1::int[]) AND category_id IN (1, 2, 3)`,
            [uniqueCategoryIds]
        );

        if (categories.rows.length !== uniqueCategoryIds.length) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(400).json({
                message: 'One or more categories do not exist'
            });
        }

        // Create partner application
        const result = await client.query(
            `INSERT INTO partners (
                user_id,
                company_name,
                commercial_registration,
                company_address,
                city,
                description,
                contact_name,
                weekly_capacity,
                business_type,
                furniture_purpose,
                minimum_condition,
                transportation,
                storage,
                service_area,
                supporting_link,
                terms_accepted,
                terms_acknowledged_at,
                application_status,
                agreement_approved
            )
            VALUES (
                $1, $2, $3, $4, $5,
                $6, $7, $8, $9, $10,
                $11, $12, $13, $14, $15,
                true, CURRENT_TIMESTAMP, 'pending', false
            )
            RETURNING *`,
            [
                activeUser.user_id,
                company_name.trim(),
                optionalText(commercial_registration),
                company_address.trim(),
                city.trim(),
                optionalText(description),
                contact_name.trim(),
                weekly_capacity,
                business_type.trim(),
                furniture_purpose.trim(),
                minimum_condition.trim(),
                optionalText(transportation),
                optionalText(storage),
                optionalText(service_area),
                optionalText(supporting_link)
            ]
        );

        const partner = result.rows[0];

        // Save selected furniture categories
        for (const categoryId of uniqueCategoryIds) {
            await client.query(
                `INSERT INTO partner_categories (
                    partner_id,
                    category_id
                )
                VALUES ($1, $2)`,
                [partner.partner_id, categoryId]
            );
        }

        // Record application history
        await client.query(
            `INSERT INTO partner_application_history (
                partner_id,
                action,
                status,
                message
            )
            VALUES ($1, $2, $3, $4)`,
            [
                partner.partner_id,
                'submitted',
                'pending',
                'Partner application submitted'
            ]
        );

        // Notify the applicant
        await createNotification(
            activeUser.user_id,
            'Partner Application Submitted',
            `Your partner application for ${partner.company_name} has been submitted successfully and is awaiting admin review.`,
            client, { notification_type: "partner_application_submitted" }
        );

        // Notify all active admins
        await notifyAdmins(
            'New Partner Application',
            `A new partner application has been submitted by ${partner.company_name}. Application ID: ${partner.partner_id}. Please review the application.`,
            client, { notification_type: "new_partner_application" }
        );

        await client.query('COMMIT');
        transactionStarted = false;

        return res.status(201).json({
            message: 'Partner application submitted successfully',
            partner,
            category_ids: uniqueCategoryIds
        });

    } catch (error) {
        if (client && transactionStarted) {
            try {
                await client.query('ROLLBACK');

            } catch (rollbackError) {
                console.error(rollbackError.message);
                client.release(true);
                client = null;
            }
        }

        if (error.code === '23505') {
            return res.status(409).json({
                message: 'Partner application or commercial registration already exists'
            });
        }

        console.error('Partner application error:', error.message);

        return res.status(500).json({
            message: 'Failed to submit partner application'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// Retrieve the authenticated user's partner application
router.get('/me', async (req, res) => {
    try {
        const user = await getActiveUser(req.user.uid);

        if (!user) {
            return res.status(403).json({
                message: 'Active user account is required'
            });
        }

        const result = await db.query(
            `SELECT p.*,
                ARRAY(
                    SELECT pc.category_id
                    FROM partner_categories pc
                    WHERE pc.partner_id = p.partner_id
                    ORDER BY pc.category_id
                ) AS category_ids
             FROM partners p
             WHERE p.user_id = $1`,
            [user.user_id]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Partner application not found'
            });
        }

        return res.status(200).json({
            partner: result.rows[0]
        });

    } catch (error) {
        console.error(
            'Retrieve partner application error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve partner application'
        });
    }
});

// Submit a partner change request
router.post('/change-requests', async (req, res) => {
    let client;
    let transactionStarted = false;

    try {
        const user = await getActiveUser(req.user.uid);

        if (!user || user.role !== 'partner') {
            return res.status(403).json({
                message: 'Only active partners can submit change requests'
            });
        }

        const { requested_changes, reason } = req.body || {};

        // Validate request structure
        if (
            !requested_changes ||
            typeof requested_changes !== 'object' ||
            Array.isArray(requested_changes) ||
            Object.keys(requested_changes).length === 0
        ) {
            return res.status(400).json({
                message: 'At least one requested change is required'
            });
        }

        // Validate reason
        if (
            typeof reason !== 'string' ||
            !reason.trim() ||
            reason.trim().length > 2000
        ) {
            return res.status(400).json({
                message: 'A valid reason is required (maximum 2000 characters)'
            });
        }

        // Allowed text fields and maximum lengths
        const textFields = {
            company_name: 150,
            commercial_registration: 50,
            company_address: 2000,
            city: 100,
            description: 5000,
            contact_name: 150,
            business_type: 100,
            furniture_purpose: 100,
            minimum_condition: 50,
            transportation: 2000,
            storage: 2000,
            service_area: 2000,
            supporting_link: 2000
        };

        // Fields that cannot be empty
        const requiredFields = new Set([
            'company_name',
            'company_address',
            'city',
            'contact_name',
            'business_type',
            'furniture_purpose',
            'minimum_condition'
        ]);

        // Allowed change request fields
        const allowedFields = new Set([
            ...Object.keys(textFields),
            'weekly_capacity',
            'category_ids'
        ]);

        const validatedChanges = {};

        // Validate each requested change
        for (const [field, value] of Object.entries(requested_changes)) {
            if (!allowedFields.has(field)) {
                return res.status(400).json({
                    message: `Changes to ${field} are not allowed`
                });
            }

            // Validate weekly capacity
            if (field === 'weekly_capacity') {
                if (
                    !Number.isInteger(value) ||
                    value <= 0 ||
                    value > 2147483647
                ) {
                    return res.status(400).json({
                        message: 'Weekly capacity must be a positive integer'
                    });
                }

                validatedChanges[field] = value;
                continue;
            }

            // Validate category IDs
            if (field === 'category_ids') {
                if (
                    !Array.isArray(value) ||
                    value.length === 0 ||
                    value.some(id =>
                        !Number.isInteger(id) ||
                        id <= 0 ||
                        id > 2147483647
                    )
                ) {
                    return res.status(400).json({
                        message: 'Select valid furniture categories'
                    });
                }

                validatedChanges[field] = [...new Set(value)]
                    .sort((a, b) => a - b);

                continue;
            }

            // Validate optional NULL values
            if (value === null && !requiredFields.has(field)) {
                validatedChanges[field] = null;
                continue;
            }

            // Validate text fields
            if (
                typeof value !== 'string' ||
                value.trim().length > textFields[field]
            ) {
                return res.status(400).json({
                    message: `Invalid value for ${field}`
                });
            }

            const trimmedValue = value.trim();

            if (
                field === 'minimum_condition' &&
                !['Good', 'Damaged'].includes(trimmedValue)
            ) {
                return res.status(400).json({
                    message: 'Minimum condition must be Good or Damaged'
                });
            }

            if (requiredFields.has(field) && !trimmedValue) {
                return res.status(400).json({
                    message: `${field} cannot be empty`
                });
            }

            // Validate supporting link
            if (field === 'supporting_link' && trimmedValue) {
                try {
                    const url = new URL(trimmedValue);

                    if (!['http:', 'https:'].includes(url.protocol)) {
                        throw new Error('Invalid protocol');
                    }

                } catch {
                    return res.status(400).json({
                        message: 'Supporting link must be a valid HTTP or HTTPS URL'
                    });
                }
            }

            validatedChanges[field] = trimmedValue || null;
        }

        client = await db.connect();

        await client.query('BEGIN');
        transactionStarted = true;

        // Recheck and lock the authenticated user
        const activeUserResult = await client.query(
            `SELECT user_id, role
             FROM users
             WHERE firebase_uid = $1
             AND is_active = true
             FOR UPDATE`,
            [req.user.uid]
        );

        const activeUser = activeUserResult.rows[0];

        if (!activeUser || activeUser.role !== 'partner') {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(403).json({
                message: 'Active partner account is required'
            });
        }

        // Retrieve and lock the approved partner
        const partnerResult = await client.query(
            `SELECT *
             FROM partners
             WHERE user_id = $1
             AND application_status = 'approved'
             AND agreement_approved = true
             FOR UPDATE`,
            [activeUser.user_id]
        );

        const partner = partnerResult.rows[0];

        if (!partner) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(403).json({
                message: 'Approved partner account is required'
            });
        }

        // Prevent multiple pending requests
        const pendingRequest = await client.query(
            `SELECT change_id
             FROM partner_change_requests
             WHERE partner_id = $1
             AND status = 'pending'`,
            [partner.partner_id]
        );

        if (pendingRequest.rows.length > 0) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(409).json({
                message: 'You already have a pending change request'
            });
        }

        // Verify selected categories
        if (validatedChanges.category_ids) {
            const categories = await client.query(
                `SELECT category_id
                 FROM categories
                 WHERE category_id = ANY($1::int[]) AND category_id IN (1, 2, 3)`,
                [validatedChanges.category_ids]
            );

            if (
                categories.rows.length !==
                validatedChanges.category_ids.length
            ) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(400).json({
                    message: 'One or more categories do not exist'
                });
            }

            // Retrieve current categories
            const currentCategories = await client.query(
                `SELECT category_id
                 FROM partner_categories
                 WHERE partner_id = $1
                 ORDER BY category_id`,
                [partner.partner_id]
            );

            partner.category_ids = currentCategories.rows.map(
                row => row.category_id
            );
        }

        // Check commercial registration availability
        if (validatedChanges.commercial_registration) {
            const existingRegistration = await client.query(
                `SELECT partner_id
                 FROM partners
                 WHERE commercial_registration = $1
                 AND partner_id <> $2`,
                [
                    validatedChanges.commercial_registration,
                    partner.partner_id
                ]
            );

            if (existingRegistration.rows.length > 0) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(409).json({
                    message: 'Commercial registration already exists'
                });
            }
        }

        // Remove fields that have not actually changed
        const actualChanges = {};

        for (const [field, value] of Object.entries(validatedChanges)) {
            if (
                JSON.stringify(partner[field]) !==
                JSON.stringify(value)
            ) {
                actualChanges[field] = value;
            }
        }

        if (Object.keys(actualChanges).length === 0) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(400).json({
                message: 'No changes were detected'
            });
        }

        // Save the pending change request
        const result = await client.query(
            `INSERT INTO partner_change_requests (
                partner_id,
                requested_changes,
                reason,
                status
            )
            VALUES ($1, $2::jsonb, $3, 'pending')
            RETURNING *`,
            [
                partner.partner_id,
                JSON.stringify(actualChanges),
                reason.trim()
            ]
        );

        const changeRequest = result.rows[0];

        // Notify the partner
        await createNotification(
            activeUser.user_id,
            'Partner Change Request Submitted',
            `Your change request (ID: ${changeRequest.change_id}) has been submitted successfully and is awaiting admin review.`,
            client, { notification_type: "partner_change_submitted" }
        );

        // Notify all active admins
        await notifyAdmins(
            'New Partner Change Request',
            `${partner.company_name} has submitted a new partner change request. Request ID: ${changeRequest.change_id}. Please review the requested changes.`,
            client, { notification_type: "new_partner_change_request" }
        );

        await client.query('COMMIT');
        transactionStarted = false;

        return res.status(201).json({
            message: 'Partner change request submitted successfully',
            change_request: changeRequest
        });

    } catch (error) {
        if (client && transactionStarted) {
            try {
                await client.query('ROLLBACK');

            } catch (rollbackError) {
                console.error(rollbackError.message);
                client.release(true);
                client = null;
            }
        }

        if (
            error.code === '23505' &&
            error.constraint === 'unique_pending_partner_change_request'
        ) {
            return res.status(409).json({
                message: 'You already have a pending change request'
            });
        }

        console.error(
            'Partner change request error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to submit partner change request'
        });

    } finally {
        if (client) {
            client.release();
        }
    }
});

// Retrieve the authenticated partner's change requests
router.get('/change-requests', async (req, res) => {
    try {
        const result = await db.query(
            `SELECT p.partner_id,
                COALESCE(
                    (
                        SELECT jsonb_agg(to_jsonb(cr)
                            ORDER BY cr.created_at DESC NULLS LAST,
                                     cr.change_id DESC)
                        FROM partner_change_requests cr
                        WHERE cr.partner_id = p.partner_id
                    ),
                    '[]'::jsonb
                ) AS change_requests
             FROM users u
             JOIN partners p ON p.user_id = u.user_id
             WHERE u.firebase_uid = $1
             AND u.is_active = true
             AND u.role = 'partner'
             AND p.application_status = 'approved'
             AND p.agreement_approved = true`,
            [req.user.uid]
        );

        if (result.rows.length === 0) {
            return res.status(403).json({
                message: 'Approved active partner account is required'
            });
        }

        return res.status(200).json({
            change_requests: result.rows[0].change_requests
        });

    } catch (error) {
        console.error(
            'Retrieve partner change requests error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve partner change requests'
        });
    }
});

module.exports = router;