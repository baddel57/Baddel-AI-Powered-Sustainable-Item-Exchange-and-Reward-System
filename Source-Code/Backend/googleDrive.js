const { google } = require('googleapis');
const fs = require('fs');
const path = require('path');

const CREDENTIALS_PATH = path.join(
    __dirname,
    'google-drive-credentials.json'
);

const TOKEN_PATH = path.join(
    __dirname,
    'google-drive-token.json'
);

const credentials = JSON.parse(
    fs.readFileSync(CREDENTIALS_PATH, 'utf8')
);

const { client_id, client_secret, redirect_uris } =
    credentials.web;

const oauth2Client = new google.auth.OAuth2(
    client_id,
    client_secret,
    redirect_uris[0]
);

// Load saved credentials if available
if (fs.existsSync(TOKEN_PATH)) {
    const tokens = JSON.parse(
        fs.readFileSync(TOKEN_PATH, 'utf8')
    );

    oauth2Client.setCredentials(tokens);
}

const drive = google.drive({
    version: 'v3',
    auth: oauth2Client
});

module.exports = {
    drive,
    oauth2Client,
    TOKEN_PATH
};