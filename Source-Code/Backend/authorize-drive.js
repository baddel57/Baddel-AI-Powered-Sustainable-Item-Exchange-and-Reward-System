const fs = require('fs');
const path = require('path');
const express = require('express');
const crypto = require('crypto');
const { google } = require('googleapis');

const credentials = require('./google-drive-credentials.json');

const { client_id, client_secret } = credentials.web;

const oauth2Client = new google.auth.OAuth2(
    client_id,
    client_secret,
    'http://localhost:3000/oauth2callback'
);

const SCOPES = [
    'https://www.googleapis.com/auth/drive.file'
];

const TOKEN_PATH = path.join(
    __dirname,
    'google-drive-token.json'
);

const app = express();
const state = crypto.randomBytes(32).toString('hex');

const authUrl = oauth2Client.generateAuthUrl({
    access_type: 'offline',
    prompt: 'consent',
    scope: SCOPES,
    state: state,
    login_hint: 'baddel.admin@gmail.com'
});

app.get('/oauth2callback', async (req, res) => {
    try {
        if (req.query.state !== state) {
            return res.status(400).send('Invalid OAuth state.');
        }

        const code = req.query.code;

        if (!code) {
            return res.status(400).send('Authorization code missing.');
        }

        const { tokens } = await oauth2Client.getToken(code);

        if (!tokens.refresh_token) {
            return res.status(400).send('Refresh token missing.');
        }

        fs.writeFileSync(
            TOKEN_PATH,
            JSON.stringify(tokens, null, 2)
        );

        console.log('Google Drive authorized successfully!');
        console.log('Token saved to google-drive-token.json');

        res.send(
            'Baddel Google Drive authorization successful! ' +
            'You can close this window.'
        );

        server.close();

    } catch (error) {
        console.error('Authorization failed.');
        res.status(500).send('Authorization failed.');
    }
});

const server = app.listen(3000, 'localhost', () => {
    console.log('Open this URL in your browser:');
    console.log(authUrl);
});