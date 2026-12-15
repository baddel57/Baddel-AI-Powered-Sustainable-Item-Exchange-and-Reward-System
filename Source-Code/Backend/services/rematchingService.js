const db = require('../db');

const {
    generateMatches
} = require('./matchingService');

const {
    createNotification
} = require('./notificationService');

const REMATCH_INTERVAL = 5 * 60 * 1000;

let timer = null;
let isRunning = false;

// Process one pending collection request
async function rematchRequest(requestId) {
    const client = await db.connect();

    try {
        await client.query('BEGIN');

        // Lock and recheck the collection request
        const requestResult = await client.query(
            `SELECT
                cr.request_id,
                cr.status,
                cr.partner_id,
                f.title,
                f.user_id,
                f.status AS furniture_status

             FROM collection_requests cr

             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id

             INNER JOIN users u
                ON u.user_id = f.user_id

             WHERE cr.request_id = $1
             AND cr.status = 'pending'
             AND cr.partner_id IS NULL
             AND f.status = 'submitted'
             AND u.is_active = true
             AND u.role = 'user'

             FOR UPDATE OF cr SKIP LOCKED`,
            [requestId]
        );

        if (requestResult.rows.length === 0) {
            await client.query('ROLLBACK');

            return {
                processed: false,
                new_matches: 0
            };
        }

        const request = requestResult.rows[0];

        // Check existing available matches
        const existingMatches = await client.query(
            `SELECT COUNT(*)::int AS total
             FROM partner_matches
             WHERE request_id = $1
             AND status = 'available'`,
            [requestId]
        );

        const previousAvailable =
            existingMatches.rows[0].total;

        // Generate new eligible matches
        const newMatches = await generateMatches(
            client,
            requestId
        );

        if (newMatches.length === 0) {
            await client.query('COMMIT');

            return {
                processed: true,
                new_matches: 0
            };
        }

        const furnitureTitle =
            request.title?.trim() ||
            'your furniture';

        // Notify the owner when new partners are found
        // after having no available matches
        if (previousAvailable === 0) {
            await createNotification(
                request.user_id,
                'Suitable Partners Found',
                `Suitable partners have now been found for your collection request #${requestId} for "${furnitureTitle}". You will be notified when a partner accepts your request.`,
                client, { notification_type: "partners_found", collection_request_id: requestId }
            );
        }

        // Retrieve only newly matched partners
        const matchIds = newMatches.map(
            match => match.match_id
        );

        const partnersResult = await client.query(
            `SELECT DISTINCT p.user_id

             FROM partner_matches pm

             INNER JOIN partners p
                ON p.partner_id = pm.partner_id

             INNER JOIN users u
                ON u.user_id = p.user_id

             WHERE pm.match_id = ANY($1::integer[])
             AND pm.status = 'available'
             AND p.application_status = 'approved'
             AND p.agreement_approved = true
             AND u.role = 'partner'
             AND u.is_active = true

             ORDER BY p.user_id`,
            [matchIds]
        );

        // Notify newly matched partners
        for (const partner of partnersResult.rows) {
            await createNotification(
                partner.user_id,
                'New Furniture Match',
                `A new furniture collection opportunity for "${furnitureTitle}" is available. Open your matches to review collection request #${requestId}.`,
                client, { notification_type: "new_match", collection_request_id: requestId }
            );
        }

        // Save matches and notifications together
        await client.query('COMMIT');

        return {
            processed: true,
            new_matches: newMatches.length
        };

    } catch (error) {
        await client.query('ROLLBACK').catch(() => {});

        throw error;

    } finally {
        client.release();
    }
}

// Process all pending collection requests
async function runRematching() {
    // Prevent overlapping runs in this server process
    if (isRunning) {
        return {
            skipped: true,
            processed_requests: 0,
            new_matches: 0,
            failed_requests: 0
        };
    }

    isRunning = true;

    const summary = {
        skipped: false,
        processed_requests: 0,
        new_matches: 0,
        failed_requests: 0
    };

    try {
        const pendingRequests = await db.query(
            `SELECT cr.request_id

             FROM collection_requests cr

             INNER JOIN furniture f
                ON f.furniture_id = cr.furniture_id

             INNER JOIN users u
                ON u.user_id = f.user_id

             WHERE cr.status = 'pending'
             AND cr.partner_id IS NULL
             AND f.status = 'submitted'
             AND u.is_active = true
             AND u.role = 'user'

             ORDER BY cr.request_id`
        );

        for (const request of pendingRequests.rows) {
            try {
                const result = await rematchRequest(
                    request.request_id
                );

                if (result.processed) {
                    summary.processed_requests++;
                }

                summary.new_matches +=
                    result.new_matches;

            } catch (error) {
                summary.failed_requests++;

                console.error(
                    `Rematching failed for request #${request.request_id}:`,
                    error.message
                );
            }
        }

        if (
            summary.new_matches > 0 ||
            summary.failed_requests > 0
        ) {
            console.log(
                'Automatic rematching result:',
                summary
            );
        }

        return summary;

    } finally {
        isRunning = false;
    }
}

// Run rematching safely from the scheduler
async function runScheduledRematching() {
    try {
        await runRematching();

    } catch (error) {
        console.error(
            'Automatic rematching error:',
            error.message
        );
    }
}

// Start automatic rematching
function startRematching() {
    if (timer !== null) {
        return false;
    }

    console.log(
        'Automatic rematching started (every 5 minutes)'
    );

    timer = setInterval(
        runScheduledRematching,
        REMATCH_INTERVAL
    );

    // Run immediately when the service starts
    void runScheduledRematching();

    return true;
}

// Stop automatic rematching
function stopRematching() {
    if (timer === null) {
        return false;
    }

    clearInterval(timer);

    timer = null;

    console.log(
        'Automatic rematching stopped'
    );

    return true;
}

module.exports = {
    rematchRequest,
    runRematching,
    startRematching,
    stopRematching
};