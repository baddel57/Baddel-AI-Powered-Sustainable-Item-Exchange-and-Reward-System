const fs = require('fs');

const path = 'routes/partners.js';

let code = fs.readFileSync(path, 'utf8')
    .replace(/\r\n/g, '\n');

function replaceRequired(source, oldValue, newValue) {
    if (source.split(oldValue).length !== 2) {
        throw new Error('Unexpected code structure. No changes saved.');
    }

    return source.replace(oldValue, () => newValue);
}

if (code.includes("router.post('/resubmit'")) {
    throw new Error('Resubmission endpoint already exists.');
}

// Reuse the existing application handler.
code = replaceRequired(
    code,
    "router.post('/apply', async (req, res) => {",
    "async function submitPartnerApplication(req, res, resubmitting = false) {"
);

// Lock the existing application and validate its status.
code = replaceRequired(
    code,
    `SELECT partner_id
             FROM partners
             WHERE user_id = $1`,
    `SELECT partner_id, application_status, agreement_approved
             FROM partners
             WHERE user_id = $1
             FOR UPDATE`
);

code = replaceRequired(
    code,
    `        if (existingApplication.rows.length > 0) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(409).json({
                message: 'You already have a partner application'
            });
        }`,
    `        const previousApplication = existingApplication.rows[0];

        if (resubmitting) {
            if (!previousApplication) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(404).json({
                    message: 'Partner application not found'
                });
            }

            if (
                previousApplication.application_status !== 'rejected' ||
                previousApplication.agreement_approved === true
            ) {
                await client.query('ROLLBACK');
                transactionStarted = false;

                return res.status(409).json({
                    message: 'Only rejected applications can be resubmitted'
                });
            }
        } else if (previousApplication) {
            await client.query('ROLLBACK');
            transactionStarted = false;

            return res.status(409).json({
                message: 'You already have a partner application'
            });
        }`
);

// Keep the original INSERT for new applications.
code = replaceRequired(
    code,
    `        // Create partner application
        const result = await client.query(`,
    `        // Create or resubmit partner application
        const result = resubmitting
            ? await client.query(
                \`UPDATE partners
                 SET company_name = $1,
                     commercial_registration = $2,
                     company_address = $3,
                     city = $4,
                     description = $5,
                     contact_name = $6,
                     weekly_capacity = $7,
                     business_type = $8,
                     furniture_purpose = $9,
                     minimum_condition = $10,
                     transportation = $11,
                     storage = $12,
                     service_area = $13,
                     supporting_link = $14,
                     terms_accepted = true,
                     terms_acknowledged_at = CURRENT_TIMESTAMP,
                     application_status = 'pending',
                     agreement_approved = false,
                     review_message = NULL,
                     reviewed_by = NULL,
                     reviewed_at = NULL,
                     updated_at = CURRENT_TIMESTAMP
                 WHERE partner_id = $15
                 AND user_id = $16
                 AND application_status = 'rejected'
                 AND agreement_approved = false
                 RETURNING *\`,
                [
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
                    optionalText(supporting_link),
                    previousApplication.partner_id,
                    activeUser.user_id
                ]
            )
            : await client.query(`
);

// Replace category associations only during resubmission.
code = replaceRequired(
    code,
    `        const partner = result.rows[0];

        // Save selected furniture categories`,
    `        if (result.rows.length !== 1) {
            throw new Error('Failed to save partner application');
        }

        const partner = result.rows[0];

        if (resubmitting) {
            await client.query(
                'DELETE FROM partner_categories WHERE partner_id = $1',
                [partner.partner_id]
            );
        }

        // Save selected furniture categories`
);

// Preserve history using the existing supported action.
code = replaceRequired(
    code,
    `                'submitted',
                'pending',
                'Partner application submitted'`,
    `                'submitted',
                'pending',
                resubmitting
                    ? 'Partner application resubmitted'
                    : 'Partner application submitted'`
);

// Update notification titles and messages.
code = replaceRequired(
    code,
    "'Partner Application Submitted',",
    "resubmitting ? 'Partner Application Resubmitted' : 'Partner Application Submitted',"
);

code = replaceRequired(
    code,
    "has been submitted successfully and is awaiting admin review.",
    "has been ${resubmitting ? 'resubmitted' : 'submitted'} successfully and is awaiting admin review."
);

code = replaceRequired(
    code,
    "'New Partner Application',",
    "resubmitting ? 'Partner Application Resubmitted' : 'New Partner Application',"
);

code = replaceRequired(
    code,
    'A new partner application has been submitted by',
    'A partner application has been ${resubmitting ? "resubmitted" : "submitted"} by'
);

// Return the appropriate success response.
code = replaceRequired(
    code,
    `        return res.status(201).json({
            message: 'Partner application submitted successfully',`,
    `        return res.status(resubmitting ? 200 : 201).json({
            message: resubmitting
                ? 'Partner application resubmitted successfully'
                : 'Partner application submitted successfully',`
);

// Register both endpoints.
code = replaceRequired(
    code,
    `});

// Retrieve the authenticated user's partner application`,
    `}

router.post('/apply', (req, res) => {
    return submitPartnerApplication(req, res, false);
});

router.post('/resubmit', (req, res) => {
    return submitPartnerApplication(req, res, true);
});

// Retrieve the authenticated user's partner application`
);

// Validate JavaScript syntax before saving.
new (require('vm').Script)(code);

fs.writeFileSync(path, code, 'utf8');

console.log('SUCCESS: Partner resubmission endpoint added.');
console.log('Existing partner routes preserved.');