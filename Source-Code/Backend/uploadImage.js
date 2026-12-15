require('dotenv').config();

const { drive } = require('./googleDrive');
const { Readable } = require('stream');
const { randomUUID } = require('crypto');

const allowedTypes = {
    'image/jpeg': '.jpg',
    'image/png': '.png',
    'image/webp': '.webp'
};

const MAX_FILE_SIZE = 5 * 1024 * 1024;

const FOLDER_TYPE =
    'application/vnd.google-apps.folder';

const folderOperations = new Map();

function validId(value) {
    return /^\d+$/.test(String(value)) &&
        Number.isSafeInteger(Number(value)) &&
        Number(value) > 0 &&
        Number(value) <= 2147483647;
}

function escapeQuery(value) {
    return String(value)
        .replace(/\\/g, '\\\\')
        .replace(/'/g, "\\'");
}

async function withFolderLock(key, operation) {
    const previous =
        folderOperations.get(key) || Promise.resolve();

    const current = previous
        .catch(() => {})
        .then(operation);

    folderOperations.set(key, current);

    try {
        return await current;
    } finally {
        if (folderOperations.get(key) === current) {
            folderOperations.delete(key);
        }
    }
}

async function getOrCreateFolder(parentId, name) {
    const key = `${parentId}:${name}`;

    return withFolderLock(key, async () => {
        const folders = [];
        let pageToken;

        do {
            const response = await drive.files.list({
                q: [
                    `'${escapeQuery(parentId)}' in parents`,
                    `name = '${escapeQuery(name)}'`,
                    `mimeType = '${FOLDER_TYPE}'`,
                    'trashed = false'
                ].join(' and '),
                fields: 'nextPageToken,files(id,name)',
                pageSize: 100,
                pageToken
            });

            folders.push(...(response.data.files || []));

            pageToken = response.data.nextPageToken;

        } while (pageToken);

        if (folders.length > 1) {
            throw new Error(
                'Duplicate storage folders require review'
            );
        }

        if (folders.length === 1) {
            return folders[0].id;
        }

        const response = await drive.files.create({
            requestBody: {
                name,
                mimeType: FOLDER_TYPE,
                parents: [parentId]
            },
            fields: 'id,name'
        });

        if (!response.data.id) {
            throw new Error('Failed to create storage folder');
        }

        return response.data.id;
    });
}

function submissionDate(value) {
    const date = new Date(value);

    if (!value || Number.isNaN(date.getTime())) {
        throw new Error('Invalid furniture creation date');
    }

    const parts = new Intl.DateTimeFormat('en-GB', {
        timeZone: 'Asia/Riyadh',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        hourCycle: 'h23'
    }).formatToParts(date);

    const values = Object.fromEntries(
        parts.map(part => [part.type, part.value])
    );

    return (
        `${values.year}-${values.month}-${values.day}` +
        `_${values.hour}-${values.minute}-${values.second}`
    );
}

// Upload furniture image
async function uploadImage(file, context = null) {
    if (
        !file ||
        !Buffer.isBuffer(file.buffer) ||
        file.buffer.length === 0
    ) {
        throw new Error('No valid image provided');
    }

    if (!Object.hasOwn(allowedTypes, file.mimetype)) {
        throw new Error(
            'Only JPG, PNG and WEBP images are allowed'
        );
    }

    if (file.buffer.length > MAX_FILE_SIZE) {
        throw new Error('Image must not exceed 5 MB');
    }

    const rootFolderId =
        process.env.GOOGLE_DRIVE_FOLDER_ID;

    if (!rootFolderId) {
        throw new Error('Google Drive folder ID is missing');
    }

    let folderId = rootFolderId;

    let fileName =
        randomUUID() + allowedTypes[file.mimetype];

    // Preserve compatibility with standalone image tests.
    // Application uploads always provide verified context.
    if (context !== null) {
        const {
            userId,
            furnitureId,
            createdAt
        } = context;

        if (!validId(userId) || !validId(furnitureId)) {
            throw new Error('Invalid furniture storage context');
        }

        const dateFolder = submissionDate(createdAt);

        const userFolderId = await getOrCreateFolder(
            rootFolderId,
            `User_${Number(userId)}`
        );

        folderId = await getOrCreateFolder(
            userFolderId,
            `Furniture_${Number(furnitureId)}_${dateFolder}`
        );

        fileName =
            'image_' +
            randomUUID() +
            allowedTypes[file.mimetype];
    }

    const response = await drive.files.create({
        requestBody: {
            name: fileName,
            parents: [folderId]
        },
        media: {
            mimeType: file.mimetype,
            body: Readable.from(file.buffer)
        },
        fields: 'id,name,mimeType,size'
    });

    return {
        fileId: response.data.id,
        fileName: response.data.name,
        mimeType: response.data.mimeType,
        size: response.data.size
    };
}

// Delete furniture image
async function deleteImage(fileId) {
    if (!fileId) {
        throw new Error('Image file ID is required');
    }

    await drive.files.delete({
        fileId: fileId
    });

    return true;
}

module.exports = {
    uploadImage,
    deleteImage
};