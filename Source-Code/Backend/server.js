
require('dotenv').config();

const express = require('express');
const cors = require('cors');
const db = require('./db');
const authenticateToken = require('./middleware/auth');

// Automatic rematching service
const {
    startRematching,
    stopRematching
} = require('./services/rematchingService');

// Import API routes
const userRoutes = require('./routes/users');
const addressRoutes = require('./routes/addresses');
const categoryRoutes = require('./routes/categories');
const furnitureRoutes = require('./routes/furniture');
const partnerRoutes = require('./routes/partners');
const adminRoutes = require('./routes/admin');
const collectionRequestRoutes = require('./routes/collectionRequests');
const matchRoutes = require('./routes/matches');
const partnerCollectionRoutes = require('./routes/partnerCollections');
const adminCollectionRoutes = require('./routes/adminCollections');
const rewardRoutes = require('./routes/rewards');
const adminRewardRoutes = require('./routes/adminRewards');
const notificationRoutes = require('./routes/notifications');
const supportRoutes = require('./routes/support');
const adminSupportRoutes = require('./routes/adminSupport');
const adminDashboardRoutes = require('./routes/adminDashboard');
const adminUserRoutes = require('./routes/adminUsers');

const app = express();

// Allow local Flutter Web development
app.use(cors({
    origin: [
        'http://localhost:8080',
        'http://127.0.0.1:8080'
    ],
    methods: [
        'GET',
        'POST',
        'PUT',
        'PATCH',
        'DELETE',
        'OPTIONS'
    ],
    allowedHeaders: [
        'Content-Type',
        'Authorization'
    ]
}));

app.use(express.json());

// API routes
app.use('/api/users', userRoutes);
app.use('/api/addresses', addressRoutes);
app.use('/api/categories', categoryRoutes);
app.use('/api/furniture', furnitureRoutes);
app.use('/api/partners', partnerRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/collection-requests', collectionRequestRoutes);
app.use('/api/matches', matchRoutes);
app.use('/api/partner-collections', partnerCollectionRoutes);
app.use('/api/admin-collections', adminCollectionRoutes);
app.use('/api/rewards', rewardRoutes);
app.use('/api/admin-rewards', adminRewardRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/api/support', supportRoutes);
app.use('/api/admin-support', adminSupportRoutes);
app.use('/api/admin-dashboard', adminDashboardRoutes);
app.use('/api/admin-users', adminUserRoutes);
app.use('/api/admin-furniture', require('./routes/adminFurniture'));
app.use('/api/admin-assessment-reviews', require('./routes/adminAssessmentReviews'));

// Test the backend and database connection
app.get('/api/health', async (req, res) => {
    try {
        await db.query('SELECT 1');

        res.json({
            message: 'Baddel backend is running',
            database: 'Connected'
        });

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Database connection failed'
        });
    }
});

// Test Firebase authentication
app.get('/api/auth/test', authenticateToken, (req, res) => {
    res.json({
        message: 'Authentication successful',
        uid: req.user.uid,
        email: req.user.email
    });
});

const PORT = process.env.PORT || 3000;

// Start backend
const {
    recoverInterruptedAssessments
} = require('./services/assessmentRecoveryService');

const server = require('node:http').createServer(app);

async function startBackend() {
    const recovery = await recoverInterruptedAssessments();

    console.log(
        'Interrupted assessments recovered:',
        recovery.recovered_count
    );

    if (isShuttingDown) {
        return;
    }

    server.listen(PORT, '127.0.0.1', () => {
        console.log(
            `Baddel server running on http://localhost:${PORT}`
        );

        startRematching();
    });
}

server.on('error', error => {
    console.error('Backend server error:', error.message);
    process.exit(1);
});

// Graceful shutdown
let isShuttingDown = false;

function shutdown(signal) {
    if (isShuttingDown) {
        return;
    }

    isShuttingDown = true;

    console.log(`\n${signal} received. Shutting down Baddel...`);

    // Stop scheduling new rematching operations
    stopRematching();

    // Stop accepting new HTTP requests
    server.close(async () => {
        try {
            await db.end();

            console.log('Database connection closed');
            console.log('Baddel server stopped');

            process.exit(0);

        } catch (error) {
            console.error(
                'Shutdown error:',
                error.message
            );

            process.exit(1);
        }
    });
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));

startBackend().catch(async error => {
    console.error('Backend startup failed:', error.message);

    try {
        await db.end();
    } finally {
        process.exit(1);
    }
});
