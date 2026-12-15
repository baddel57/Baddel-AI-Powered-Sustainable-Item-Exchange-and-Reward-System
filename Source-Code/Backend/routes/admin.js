const express = require('express');
const db = require('../db');
const authenticateToken = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');

const {
    createNotification
} = require('../services/notificationService');

const router = express.Router();

// Protect all admin routes
router.use(authenticateToken);
router.use(requireAdmin);

// Validate PostgreSQL integer IDs
function isValidId(id) {
    return (
        Number.isSafeInteger(id) &&
        id > 0 &&
        id <= 2147483647
    );
}

// Retrieve and lock authenticated admin
async function getActiveAdmin(client, firebaseUid) {
    const result = await client.query(
        `SELECT user_id
         FROM users
         WHERE firebase_uid = $1
         AND role = 'admin'
         AND is_active = true
         FOR UPDATE`,
        [firebaseUid]
    );

    return result.rows[0] || null;
}

// Retrieve partner furniture categories
async function getPartnerCategories(client, partnerId) {
    const result = await client.query(
        `SELECT category_id
         FROM partner_categories
         WHERE partner_id = $1
         ORDER BY category_id`,
        [partnerId]
    );

    return result.rows.map(row => row.category_id);
}

// Create controlled HTTP errors
function httpError(status, message, details = {}) {
    const error = new Error(message);

    error.httpStatus = status;
    error.details = details;

    return error;
}

// Execute database transaction safely
async function runTransaction(callback) {
    const client = await db.connect();

    let transactionStarted = false;
    let destroyConnection = false;

    try {
        await client.query('BEGIN');

        transactionStarted = true;

        const result = await callback(client);

        await client.query('COMMIT');

        transactionStarted = false;

        return result;

    } catch (error) {
        if (transactionStarted) {
            try {
                await client.query('ROLLBACK');

            } catch (rollbackError) {
                console.error(
                    'Admin transaction rollback error:',
                    rollbackError.message
                );

                destroyConnection = true;
            }
        }

        throw error;

    } finally {
        client.release(destroyConnection);
    }
}

// Return controlled review errors
function handleReviewError(
    res,
    error,
    fallbackMessage,
    handleConflicts = false
) {
    if (error.httpStatus) {
        return res.status(error.httpStatus).json({
            message: error.message,
            ...error.details
        });
    }

    if (handleConflicts && error.code === '23505') {
        return res.status(409).json({
            message:
                'Requested changes conflict with existing partner information'
        });
    }

    if (handleConflicts && error.code === '23503') {
        return res.status(409).json({
            message:
                'Requested changes reference unavailable database records'
        });
    }

    console.error(
        fallbackMessage + ':',
        error.message
    );

    return res.status(500).json({
        message: fallbackMessage
    });
}

// Common partner application SELECT query
const partnerApplicationQuery = `
    SELECT
        p.*,
        u.full_name AS applicant_name,
        u.email AS applicant_email,
        u.phone AS applicant_phone,
        COALESCE(
            (
                SELECT array_agg(
                    pc.category_id
                    ORDER BY pc.category_id
                )
                FROM partner_categories pc
                WHERE pc.partner_id = p.partner_id
            ),
            ARRAY[]::integer[]
        ) AS category_ids
    FROM partners p
    JOIN users u
        ON p.user_id = u.user_id
`;

// ======================================================
// PARTNER APPLICATION MANAGEMENT
// ======================================================

// 1. Get all partner applications
router.get('/partners', async (req, res) => {
    try {
        const result = await db.query(
            `${partnerApplicationQuery}
             ORDER BY p.created_at DESC`
        );

        const historyResult = await db.query(`
            SELECT
                history_id,
                partner_id,
                admin_id,
                action,
                status,
                message,
                created_at
            FROM partner_application_history
            ORDER BY created_at DESC, history_id DESC
        `);

        const historyByPartner = new Map();

        for (const row of historyResult.rows) {
            if (!historyByPartner.has(row.partner_id)) {
                historyByPartner.set(row.partner_id, []);
            }

            historyByPartner.get(row.partner_id).push(row);
        }

return res.status(200).json({
            applications: result.rows.map(application => ({
                ...application,
                history: historyByPartner.get(application.partner_id) || []
            }))
        });

    } catch (error) {
        console.error(
            'Get partner applications error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve partner applications'
        });
    }
});

// 2. Get a specific partner application
router.get('/partners/:partnerId', async (req, res) => {
    try {
        const partnerId = Number(req.params.partnerId);

        if (!isValidId(partnerId)) {
            return res.status(400).json({
                message: 'Invalid partner ID'
            });
        }

        const result = await db.query(
            `${partnerApplicationQuery}
             WHERE p.partner_id = $1`,
            [partnerId]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Partner application not found'
            });
        }

        const history = await db.query(
            `SELECT
                history_id,
                partner_id,
                admin_id,
                action,
                status,
                message,
                created_at
             FROM partner_application_history
             WHERE partner_id = $1
             ORDER BY created_at DESC, history_id DESC`,
            [partnerId]
        );

        return res.status(200).json({
            application: result.rows[0],
            history: history.rows
        });

    } catch (error) {
        console.error(
            'Get partner application error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve partner application'
        });
    }
});

// 3. Review a partner application
async function reviewPartnerApplication(req, res, decision) {
    const isApproval = decision === 'approved';

    try {
        // Validate partner ID
        const partnerId = Number(req.params.partnerId);

        if (!isValidId(partnerId)) {
            throw httpError(
                400,
                'Invalid partner ID'
            );
        }

        let reviewMessage = 'Partner application approved';

        // Validate rejection reason
        if (!isApproval) {
            const { review_message } = req.body || {};

            if (
                typeof review_message !== 'string' ||
                review_message.trim().length === 0
            ) {
                throw httpError(
                    400,
                    'Rejection reason is required'
                );
            }

            reviewMessage = review_message.trim();

            if (reviewMessage.length > 1000) {
                throw httpError(
                    400,
                    'Rejection reason must not exceed 1000 characters'
                );
            }
        }

        const response = await runTransaction(async client => {
            // Retrieve authenticated admin
            const admin = await getActiveAdmin(
                client,
                req.user.uid
            );

            if (!admin) {
                throw httpError(
                    403,
                    'Admin access is required'
                );
            }

            const adminId = admin.user_id;

            // Retrieve partner application ownership
            const initialPartnerResult = await client.query(
                `SELECT user_id
                 FROM partners
                 WHERE partner_id = $1`,
                [partnerId]
            );

            if (initialPartnerResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Partner application not found'
                );
            }

            // Retrieve and lock applicant account
            const userResult = await client.query(
                `SELECT
                    user_id,
                    full_name,
                    email,
                    role,
                    is_active
                 FROM users
                 WHERE user_id = $1
                 FOR UPDATE`,
                [initialPartnerResult.rows[0].user_id]
            );

            // Retrieve and lock partner application
            const partnerResult = await client.query(
                `SELECT
                    partner_id,
                    user_id,
                    application_status,
                    terms_accepted,
                    terms_acknowledged_at,
                    agreement_approved
                 FROM partners
                 WHERE partner_id = $1
                 FOR UPDATE`,
                [partnerId]
            );

            if (partnerResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Partner application not found'
                );
            }

            const partner = partnerResult.rows[0];

            // Only pending applications can be reviewed
            if (partner.application_status !== 'pending') {
                throw httpError(
                    409,
                    isApproval
                        ? 'Only pending applications can be approved'
                        : 'Only pending applications can be rejected',
                    {
                        application_status:
                            partner.application_status
                    }
                );
            }

            // Verify terms acceptance before approval
            if (
                isApproval &&
                (
                    partner.terms_accepted !== true ||
                    !partner.terms_acknowledged_at
                )
            ) {
                throw httpError(
                    409,
                    'Partner must accept the terms before approval'
                );
            }

            // Prevent reviewing an approved agreement
            if (partner.agreement_approved === true) {
                throw httpError(
                    409,
                    isApproval
                        ? 'Partner agreement is already approved'
                        : 'Cannot reject an approved partner agreement'
                );
            }

            if (userResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Applicant account not found'
                );
            }

            const applicant = userResult.rows[0];

            // Verify application ownership
            if (applicant.user_id !== partner.user_id) {
                throw httpError(
                    409,
                    'Applicant information changed during review'
                );
            }

            // Verify active account before approval
            if (isApproval && applicant.is_active !== true) {
                throw httpError(
                    409,
                    'Cannot approve an inactive user account'
                );
            }

            // Prevent administrators reviewing themselves
            if (applicant.user_id === adminId) {
                throw httpError(
                    403,
                    isApproval
                        ? 'Administrators cannot approve their own applications'
                        : 'Administrators cannot reject their own applications'
                );
            }

            // Verify regular user role
            if (applicant.role !== 'user') {
                throw httpError(
                    409,
                    isApproval
                        ? 'Applicant must have the user role before approval'
                        : 'Applicant must have the user role before rejection'
                );
            }

            // Update partner application
            const updatedPartner = await client.query(
                `UPDATE partners
                 SET
                    application_status = $1,
                    agreement_approved = $2,
                    review_message = $3,
                    reviewed_by = $4,
                    reviewed_at = CURRENT_TIMESTAMP,
                    updated_at = CURRENT_TIMESTAMP
                 WHERE partner_id = $5
                 RETURNING *`,
                [
                    decision,
                    isApproval,
                    reviewMessage,
                    adminId,
                    partnerId
                ]
            );

            if (updatedPartner.rows.length !== 1) {
                throw new Error(
                    'Failed to update partner application'
                );
            }

            let updatedApplicant = applicant;

            // Change applicant role only upon approval
            if (isApproval) {
                const updatedUser = await client.query(
                    `UPDATE users
                     SET role = 'partner'
                     WHERE user_id = $1
                     AND role = 'user'
                     AND is_active = true
                     RETURNING
                        user_id,
                        full_name,
                        email,
                        role,
                        is_active`,
                    [partner.user_id]
                );

                if (updatedUser.rows.length !== 1) {
                    throw new Error(
                        'Failed to update applicant role'
                    );
                }

                updatedApplicant = updatedUser.rows[0];
            }

            // Record application review history
            const historyResult = await client.query(
                `INSERT INTO partner_application_history (
                    partner_id,
                    admin_id,
                    action,
                    status,
                    message
                 )
                 VALUES ($1, $2, $3, $4, $5)
                 RETURNING
                    history_id,
                    partner_id,
                    admin_id,
                    action,
                    status,
                    message,
                    created_at`,
                [
                    partnerId,
                    adminId,
                    decision,
                    decision,
                    reviewMessage
                ]
            );

            // Retrieve partner furniture categories
            const categoryIds = await getPartnerCategories(
                client,
                partnerId
            );

            // AUTOMATIC NOTIFICATION
            if (isApproval) {
                await createNotification(
                    applicant.user_id,
                    'Partner Application Approved',
                    'Congratulations! Your Baddel partner application has been approved. You can now access your partner account.',
                    client, { notification_type: "partner_application_approved" }
                );

            } else {
                await createNotification(
                    applicant.user_id,
                    'Partner Application Rejected',
                    `Your Baddel partner application has been rejected. Reason: ${reviewMessage}`,
                    client, { notification_type: "partner_application_rejected" }
                );
            }

            // Return response after successful transaction
            return {
                message: isApproval
                    ? 'Partner application approved successfully'
                    : 'Partner application rejected successfully',
                partner: {
                    ...updatedPartner.rows[0],
                    category_ids: categoryIds
                },
                user: updatedApplicant,
                history: historyResult.rows[0]
            };
        });

        return res.status(200).json(response);

    } catch (error) {
        return handleReviewError(
            res,
            error,
            isApproval
                ? 'Failed to approve partner application'
                : 'Failed to reject partner application'
        );
    }
}

// Approve a partner application
router.patch('/partners/:partnerId/approve', (req, res) => {
    return reviewPartnerApplication(
        req,
        res,
        'approved'
    );
});

// Reject a partner application
router.patch('/partners/:partnerId/reject', (req, res) => {
    return reviewPartnerApplication(
        req,
        res,
        'rejected'
    );
});

// ======================================================
// PARTNER CHANGE REQUEST MANAGEMENT
// ======================================================

// Allowed partner text fields and maximum lengths
const changeRequestTextFields = {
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

// Required partner text fields
const requiredChangeFields = new Set([
    'company_name',
    'company_address',
    'city',
    'contact_name',
    'business_type',
    'furniture_purpose',
    'minimum_condition'
]);

// Allowed partner change request fields
const allowedChangeFields = new Set([
    ...Object.keys(changeRequestTextFields),
    'weekly_capacity',
    'category_ids'
]);

// Validate stored requested changes before approval
function validateRequestedChanges(requestedChanges) {
    if (
        !requestedChanges ||
        typeof requestedChanges !== 'object' ||
        Array.isArray(requestedChanges) ||
        Object.keys(requestedChanges).length === 0
    ) {
        return {
            error: 'Requested changes must contain valid fields'
        };
    }

    const validatedChanges = {};

    for (const [field, value] of Object.entries(requestedChanges)) {

        // Prevent modification of protected fields
        if (!allowedChangeFields.has(field)) {
            return {
                error: `Changes to ${field} are not allowed`
            };
        }

        // Validate weekly capacity
        if (field === 'weekly_capacity') {
            if (
                !Number.isInteger(value) ||
                value <= 0 ||
                value > 2147483647
            ) {
                return {
                    error: 'Weekly capacity must be a positive integer'
                };
            }

            validatedChanges[field] = value;

            continue;
        }

        // Validate furniture categories
        if (field === 'category_ids') {
            if (
                !Array.isArray(value) ||
                value.length === 0 ||
                value.some(id => !isValidId(id))
            ) {
                return {
                    error: 'Select valid furniture categories'
                };
            }

            validatedChanges[field] = [...new Set(value)]
                .sort((a, b) => a - b);

            continue;
        }

        // Allow NULL for optional fields
        if (
            value === null &&
            !requiredChangeFields.has(field)
        ) {
            validatedChanges[field] = null;

            continue;
        }

        // Validate text fields
        if (
            typeof value !== 'string' ||
            value.trim().length > changeRequestTextFields[field]
        ) {
            return {
                error: `Invalid value for ${field}`
            };
        }

        const trimmedValue = value.trim();

        if (
            field === 'minimum_condition' &&
            !['Good', 'Damaged'].includes(trimmedValue)
        ) {
            return {
                error: 'Minimum condition must be Good or Damaged'
            };
        }

        // Prevent empty required fields
        if (
            requiredChangeFields.has(field) &&
            !trimmedValue
        ) {
            return {
                error: `${field} cannot be empty`
            };
        }

        // Validate supporting link
        if (field === 'supporting_link' && trimmedValue) {
            try {
                const url = new URL(trimmedValue);

                if (!['http:', 'https:'].includes(url.protocol)) {
                    throw new Error('Invalid protocol');
                }

            } catch {
                return {
                    error: 'Supporting link must be a valid HTTP or HTTPS URL'
                };
            }
        }

        validatedChanges[field] = trimmedValue || null;
    }

    return {
        changes: validatedChanges
    };
}

// Common change request SELECT query
const changeRequestQuery = `
    SELECT
        cr.*,
        p.company_name,
        p.user_id,
        p.application_status,
        p.agreement_approved,
        u.full_name AS partner_name,
        u.email AS partner_email,
        u.is_active AS partner_is_active,
        reviewer.full_name AS reviewer_name
    FROM partner_change_requests cr
    JOIN partners p
        ON cr.partner_id = p.partner_id
    JOIN users u
        ON p.user_id = u.user_id
    LEFT JOIN users reviewer
        ON cr.reviewed_by = reviewer.user_id
`;

// 4. Get all partner change requests
router.get('/change-requests', async (req, res) => {
    try {
        const { status } = req.query;

        const allowedStatuses = [
            'pending',
            'approved',
            'rejected'
        ];

        // Validate optional status filter
        if (
            status !== undefined &&
            !allowedStatuses.includes(status)
        ) {
            return res.status(400).json({
                message: 'Invalid change request status'
            });
        }

        let query = changeRequestQuery;

        const values = [];

        // Filter requests by status when provided
        if (status !== undefined) {
            query += ' WHERE cr.status = $1';

            values.push(status);
        }

        query += `
            ORDER BY
                cr.created_at DESC,
                cr.change_id DESC
        `;

        const result = await db.query(
            query,
            values
        );

        return res.status(200).json({
            change_requests: result.rows
        });

    } catch (error) {
        console.error(
            'Get partner change requests error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve partner change requests'
        });
    }
});

// 5. Get a specific partner change request
router.get('/change-requests/:changeId', async (req, res) => {
    try {
        const changeId = Number(req.params.changeId);

        if (!isValidId(changeId)) {
            return res.status(400).json({
                message: 'Invalid change request ID'
            });
        }

        const result = await db.query(
            `${changeRequestQuery}
             WHERE cr.change_id = $1`,
            [changeId]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Partner change request not found'
            });
        }

        const changeRequest = result.rows[0];

        // Retrieve current partner information
        const partnerResult = await db.query(
            `SELECT *
             FROM partners
             WHERE partner_id = $1`,
            [changeRequest.partner_id]
        );

        if (partnerResult.rows.length === 0) {
            return res.status(404).json({
                message: 'Partner account not found'
            });
        }

        // Retrieve current furniture categories
        const categoryIds = await getPartnerCategories(
            db,
            changeRequest.partner_id
        );

        return res.status(200).json({
            change_request: changeRequest,
            current_partner: {
                ...partnerResult.rows[0],
                category_ids: categoryIds
            }
        });

    } catch (error) {
        console.error(
            'Get partner change request error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to retrieve partner change request'
        });
    }
});

// 6. Review a partner change request
async function reviewPartnerChangeRequest(req, res, decision) {
    const isApproval = decision === 'approved';

    try {
        // Validate change request ID
        const changeId = Number(req.params.changeId);

        if (!isValidId(changeId)) {
            throw httpError(
                400,
                'Invalid change request ID'
            );
        }

        // Validate admin response
        const { admin_response } = req.body || {};

        if (
            admin_response !== undefined &&
            admin_response !== null &&
            typeof admin_response !== 'string'
        ) {
            throw httpError(
                400,
                'Admin response must be valid text'
            );
        }

        let adminResponse = admin_response?.trim() || '';

        if (adminResponse.length > 1000) {
            throw httpError(
                400,
                'Admin response must not exceed 1000 characters'
            );
        }

        // Require a reason when rejecting a request
        if (!isApproval && !adminResponse) {
            throw httpError(
                400,
                'Rejection reason is required'
            );
        }

        // Default approval response
        if (isApproval && !adminResponse) {
            adminResponse = 'Partner change request approved';
        }

        const response = await runTransaction(async client => {
            // Retrieve authenticated admin
            const admin = await getActiveAdmin(
                client,
                req.user.uid
            );

            if (!admin) {
                throw httpError(
                    403,
                    'Admin access is required'
                );
            }

            const adminId = admin.user_id;

            // Retrieve change request ownership
            const ownershipResult = await client.query(
                `SELECT
                    cr.partner_id,
                    p.user_id
                 FROM partner_change_requests cr
                 JOIN partners p
                    ON cr.partner_id = p.partner_id
                 WHERE cr.change_id = $1`,
                [changeId]
            );

            if (ownershipResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Partner change request not found'
                );
            }

            const ownership = ownershipResult.rows[0];

            // Retrieve and lock partner user account
            const userResult = await client.query(
                `SELECT
                    user_id,
                    full_name,
                    email,
                    role,
                    is_active
                 FROM users
                 WHERE user_id = $1
                 FOR UPDATE`,
                [ownership.user_id]
            );

            if (userResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Partner user account not found'
                );
            }

            const partnerUser = userResult.rows[0];

            // Prevent administrators reviewing their own requests
            if (partnerUser.user_id === adminId) {
                throw httpError(
                    403,
                    'Administrators cannot review their own change requests'
                );
            }

            // Retrieve and lock partner account
            const partnerResult = await client.query(
                `SELECT *
                 FROM partners
                 WHERE partner_id = $1
                 FOR UPDATE`,
                [ownership.partner_id]
            );

            if (partnerResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Partner account not found'
                );
            }

            const partner = partnerResult.rows[0];

            // Verify partner ownership
            if (partner.user_id !== partnerUser.user_id) {
                throw httpError(
                    409,
                    'Partner ownership changed during review'
                );
            }

            // Retrieve and lock change request
            const requestResult = await client.query(
                `SELECT *
                 FROM partner_change_requests
                 WHERE change_id = $1
                 FOR UPDATE`,
                [changeId]
            );

            if (requestResult.rows.length === 0) {
                throw httpError(
                    404,
                    'Partner change request not found'
                );
            }

            const changeRequest = requestResult.rows[0];

            // Verify change request ownership
            if (changeRequest.partner_id !== partner.partner_id) {
                throw httpError(
                    409,
                    'Change request ownership changed during review'
                );
            }

            // Only pending requests can be reviewed
            if (changeRequest.status !== 'pending') {
                throw httpError(
                    409,
                    'Only pending change requests can be reviewed',
                    {
                        status: changeRequest.status
                    }
                );
            }

            let updatedPartner = partner;

            // Apply requested changes only upon approval
            if (isApproval) {

                // Verify approved and active partner account
                if (
                    partnerUser.is_active !== true ||
                    partnerUser.role !== 'partner' ||
                    partner.application_status !== 'approved' ||
                    partner.agreement_approved !== true
                ) {
                    throw httpError(
                        409,
                        'Approved active partner account is required'
                    );
                }

                // Revalidate stored requested changes
                const validation = validateRequestedChanges(
                    changeRequest.requested_changes
                );

                if (validation.error) {
                    throw httpError(
                        400,
                        validation.error
                    );
                }

                const requestedChanges = validation.changes;

                // Verify selected furniture categories
                if (
                    Object.prototype.hasOwnProperty.call(
                        requestedChanges,
                        'category_ids'
                    )
                ) {
                    const categoriesResult = await client.query(
                        `SELECT category_id
                         FROM categories
                         WHERE category_id = ANY($1::int[]) AND category_id IN (1, 2, 3)`,
                        [requestedChanges.category_ids]
                    );

                    if (
                        categoriesResult.rows.length !==
                        requestedChanges.category_ids.length
                    ) {
                        throw httpError(
                            400,
                            'One or more requested categories do not exist'
                        );
                    }
                }

                // Verify commercial registration is not duplicated
                if (requestedChanges.commercial_registration) {
                    const registrationResult = await client.query(
                        `SELECT partner_id
                         FROM partners
                         WHERE commercial_registration = $1
                         AND partner_id <> $2`,
                        [
                            requestedChanges.commercial_registration,
                            partner.partner_id
                        ]
                    );

                    if (registrationResult.rows.length > 0) {
                        throw httpError(
                            409,
                            'Commercial registration already exists'
                        );
                    }
                }

                // Prepare validated partner field updates
                const updateFields = [];
                const updateValues = [];

                for (
                    const [field, value]
                    of Object.entries(requestedChanges)
                ) {
                    // Categories are stored separately
                    if (field === 'category_ids') {
                        continue;
                    }

                    // Only allowed columns can be updated
                    if (!allowedChangeFields.has(field)) {
                        throw new Error(
                            'Attempted modification of a protected field'
                        );
                    }

                    updateValues.push(value);

                    updateFields.push(
                        `${field} = $${updateValues.length}`
                    );
                }

                // Update modification timestamp
                updateFields.push(
                    'updated_at = CURRENT_TIMESTAMP'
                );

                updateValues.push(partner.partner_id);

                // Update partner information
                const updatedPartnerResult = await client.query(
                    `UPDATE partners
                     SET ${updateFields.join(', ')}
                     WHERE partner_id = $${updateValues.length}
                     RETURNING *`,
                    updateValues
                );

                if (updatedPartnerResult.rows.length !== 1) {
                    throw new Error(
                        'Failed to update partner information'
                    );
                }

                updatedPartner = updatedPartnerResult.rows[0];

                // Update furniture categories if requested
                if (
                    Object.prototype.hasOwnProperty.call(
                        requestedChanges,
                        'category_ids'
                    )
                ) {
                    // Remove previous category associations
                    await client.query(
                        `DELETE FROM partner_categories
                         WHERE partner_id = $1`,
                        [partner.partner_id]
                    );

                    // Insert approved category associations
                    for (
                        const categoryId
                        of requestedChanges.category_ids
                    ) {
                        await client.query(
                            `INSERT INTO partner_categories (
                                partner_id,
                                category_id
                             )
                             VALUES ($1, $2)`,
                            [
                                partner.partner_id,
                                categoryId
                            ]
                        );
                    }
                }
            }

            // Update change request review information
            const updatedRequestResult = await client.query(
                `UPDATE partner_change_requests
                 SET
                    status = $1,
                    admin_response = $2,
                    reviewed_by = $3,
                    reviewed_at = CURRENT_TIMESTAMP
                 WHERE change_id = $4
                 AND status = 'pending'
                 RETURNING *`,
                [
                    decision,
                    adminResponse,
                    adminId,
                    changeId
                ]
            );

            if (updatedRequestResult.rows.length !== 1) {
                throw new Error(
                    'Failed to update partner change request'
                );
            }

            // Retrieve current furniture categories
            const categoryIds = await getPartnerCategories(
                client,
                partner.partner_id
            );

            // AUTOMATIC NOTIFICATION
            if (isApproval) {
                await createNotification(
                    partnerUser.user_id,
                    'Partner Change Request Approved',
                    `Your partner change request #${changeId} has been approved. Your partner information has been updated. Admin response: ${adminResponse}`,
                    client, { notification_type: "partner_change_approved" }
                );

            } else {
                await createNotification(
                    partnerUser.user_id,
                    'Partner Change Request Rejected',
                    `Your partner change request #${changeId} has been rejected. Reason: ${adminResponse}`,
                    client, { notification_type: "partner_change_rejected" }
                );
            }

            // Return response after successful transaction
            return {
                message: isApproval
                    ? 'Partner change request approved successfully'
                    : 'Partner change request rejected successfully',
                change_request: updatedRequestResult.rows[0],
                partner: {
                    ...updatedPartner,
                    category_ids: categoryIds
                }
            };
        });

        return res.status(200).json(response);

    } catch (error) {
        return handleReviewError(
            res,
            error,
            isApproval
                ? 'Failed to approve partner change request'
                : 'Failed to reject partner change request',
            true
        );
    }
}

// Approve a partner change request
router.patch('/change-requests/:changeId/approve', (req, res) => {
    return reviewPartnerChangeRequest(
        req,
        res,
        'approved'
    );
});

// Reject a partner change request
router.patch('/change-requests/:changeId/reject', (req, res) => {
    return reviewPartnerChangeRequest(
        req,
        res,
        'rejected'
    );
});

module.exports = router;