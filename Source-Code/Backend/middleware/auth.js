const auth = require('../firebase');
const db = require('../db');

// Verify Firebase authentication token
async function verifyFirebaseToken(req, res, next) {
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
        return res.status(401).json({
            message: 'Authentication token is required'
        });
    }

    const token = authHeader.split(' ')[1];

    try {
        const decodedToken = await auth.verifyIdToken(token);

        req.user = decodedToken;

        next();

    } catch (error) {
        return res.status(401).json({
            message: 'Invalid or expired token'
        });
    }
}

// Verify that the account exists and is active
async function requireActiveAccount(req, res, next) {
    try {
        const result = await db.query(
            `SELECT user_id, firebase_uid, full_name,
                    email, role, is_active
             FROM users
             WHERE firebase_uid = $1`,
            [req.user.uid]
        );

        if (result.rows.length === 0) {
            return res.status(403).json({
                message: 'User account not registered'
            });
        }

        const account = result.rows[0];

        if (account.is_active !== true) {
            return res.status(403).json({
                message: 'Your account has been deactivated'
            });
        }

        req.account = account;

        next();

    } catch (error) {
        console.error(
            'Account verification error:',
            error.message
        );

        return res.status(500).json({
            message: 'Failed to verify account status'
        });
    }
}

// Default authentication for protected routes
function authenticateToken(req, res, next) {
    return verifyFirebaseToken(req, res, () => {
        return requireActiveAccount(req, res, next);
    });
}

module.exports = authenticateToken;
module.exports.verifyFirebaseToken = verifyFirebaseToken;
module.exports.requireActiveAccount = requireActiveAccount;