const {
    meetsMinimumCondition
} = require('./conditionService');

// Normalize text for comparisons
function normalizeText(value) {
    if (typeof value !== 'string') {
        return '';
    }

    return value.trim().toLowerCase();
}

// Check whether the partner covers the collection city
function matchesServiceArea(partner, collection) {
    const collectionCity = normalizeText(
        collection.city
    );

    if (!collectionCity) {
        return false;
    }

    const serviceAreas = normalizeText(
        partner.service_area
    )
        .split(/[,\u060C;\n]+/)
        .map(area => area.trim())
        .filter(Boolean);

    return serviceAreas.includes(collectionCity);
}

// Check transportation availability
function hasTransportation(partner) {
    return normalizeText(
        partner.transportation
    ) === 'available';
}

// Check remaining weekly capacity
function hasRemainingCapacity(partner) {
    const capacity = Number(
        partner.weekly_capacity
    );

    const usedCapacity = Number(
        partner.used_capacity
    );

    return Number.isInteger(capacity) &&
        capacity > 0 &&
        Number.isInteger(usedCapacity) &&
        usedCapacity >= 0 &&
        usedCapacity < capacity;
}

// Check all matching requirements
function isEligiblePartner(partner, collection) {
    return (
        matchesServiceArea(partner, collection) &&

        meetsMinimumCondition(
            collection.ai_condition,
            partner.minimum_condition
        ) &&

        hasTransportation(partner) &&

        hasRemainingCapacity(partner)
    );
}

// Generate matches inside an existing transaction
async function generateMatches(client, requestId) {
    // Lock collection request
    const requestResult = await client.query(
        `SELECT *
         FROM collection_requests
         WHERE request_id = $1
         FOR UPDATE`,
        [requestId]
    );

    if (requestResult.rows.length === 0) {
        throw new Error(
            'Collection request not found'
        );
    }

    const request = requestResult.rows[0];

    if (
        request.status !== 'pending' ||
        request.partner_id !== null
    ) {
        return [];
    }

    // Retrieve furniture and AI assessment
    const furnitureResult = await client.query(
        `SELECT
            f.furniture_id,
            f.user_id,
            f.category_id,
            f.status AS furniture_status,
            CASE
                WHEN f.assessment_status IN (
                    'review_approved',
                    'assessment_completed'
                )
                THEN CASE
                    WHEN f.condition IN ('Good', 'Damaged')
                    THEN f.condition
                    ELSE NULL
                END

                WHEN f.assessment_status IN (
                    'pending_review',
                    'processing',
                    'resubmission_required',
                    'review_cancelled'
                )
                THEN NULL

                ELSE ar.condition
            END AS ai_condition
         FROM furniture f
         INNER JOIN ai_results ar
            ON ar.furniture_id = f.furniture_id
         WHERE f.furniture_id = $1`,
        [request.furniture_id]
    );

    if (furnitureResult.rows.length === 0) {
        throw new Error(
            'Furniture assessment not found'
        );
    }

    const collection = {
        ...request,
        ...furnitureResult.rows[0]
    };

    if (
        !collection.category_id ||
        !collection.ai_condition ||
        collection.furniture_status !== 'submitted'
    ) {
        throw new Error(
            'Furniture is not ready for matching'
        );
    }

    // Find active, approved partners
    // accepting the furniture category
    const partnersResult = await client.query(
        `SELECT
            p.partner_id,
            p.user_id,
            p.company_name,
            p.city,
            p.service_area,
            p.minimum_condition,
            p.weekly_capacity,
            p.furniture_purpose,
            p.transportation,
            p.storage,

            (
                SELECT COUNT(*)::int
                FROM collection_requests cr
                WHERE cr.partner_id = p.partner_id
                AND (
                    cr.status IN (
                        'accepted',
                        'scheduled'
                    )
                    OR (
                        cr.status IN (
                            'collected',
                            'verified',
                            'rejected'
                        )
                        AND cr.scheduled_at >= (
                            date_trunc(
                                'week',
                                CURRENT_TIMESTAMP
                                AT TIME ZONE 'Asia/Riyadh'
                            )
                            AT TIME ZONE 'Asia/Riyadh'
                        )
                        AND cr.scheduled_at < (
                            (
                                date_trunc(
                                    'week',
                                    CURRENT_TIMESTAMP
                                    AT TIME ZONE 'Asia/Riyadh'
                                ) + INTERVAL '1 week'
                            )
                            AT TIME ZONE 'Asia/Riyadh'
                        )
                    )
                )
            ) AS used_capacity

         FROM partners p

         INNER JOIN users u
            ON u.user_id = p.user_id

         INNER JOIN partner_categories pc
            ON pc.partner_id = p.partner_id

         WHERE u.is_active = true
         AND u.role = 'partner'
         AND p.application_status = 'approved'
         AND p.agreement_approved = true
         AND pc.category_id = $1
         AND p.user_id <> $2

         ORDER BY p.partner_id`,
        [
            collection.category_id,
            collection.user_id
        ]
    );

    // Filter suitable partners
    const eligiblePartners =
        partnersResult.rows.filter(partner =>
            isEligiblePartner(
                partner,
                collection
            )
        );

    const matches = [];

    // Create matches without duplicates
    for (const partner of eligiblePartners) {
        const result = await client.query(
            `INSERT INTO partner_matches (
                request_id,
                partner_id,
                status
             )
             VALUES ($1, $2, 'available')

             ON CONFLICT (
                request_id,
                partner_id
             )
             DO NOTHING

             RETURNING *`,
            [
                requestId,
                partner.partner_id
            ]
        );

        if (result.rows.length > 0) {
            matches.push(result.rows[0]);
        }
    }

    return matches;
}

module.exports = {
    normalizeText,
    matchesServiceArea,
    hasTransportation,
    hasRemainingCapacity,
    isEligiblePartner,
    generateMatches
};