const { drive } = require('../googleDrive');

const AI_BASE_URL = 'http://127.0.0.1:8000';

const MAX_IMAGE_SIZE = 5 * 1024 * 1024;

const IMAGE_TYPES = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp'
};

// Verify that the existing AI service is available.
async function checkAIHealth() {
    const response = await fetch(
        `${AI_BASE_URL}/health`,
        {
            method: 'GET',
            signal: AbortSignal.timeout(10000),
            redirect: 'error'
        }
    );

    if (!response.ok) {
        throw new Error('AI service is unavailable');
    }

    const health = await response.json();

    if (
        health.status !== 'ok' ||
        health.model_integrity_verified !== true ||
        health.schema_version !== '1.0' ||
        health.deployment?.mode !== 'same_item' ||
        health.deployment?.damage_strategy !== 'full_image' ||
        health.deployment?.review_policy !== 'submission_evidence_v2' ||
        health.deployment?.multiple_furniture_requires_review !== true
    ) {
        throw new Error('AI deployment verification failed');
    }

    return health;
}

// Retrieve a private furniture image from Google Drive.
async function retrievePhoto(fileId) {
    const metadata = await drive.files.get(
        {
            fileId,
            fields: 'mimeType,size,trashed'
        },
        {
            timeout: 30000
        }
    );

    const mimeType = metadata.data.mimeType;
    const size = Number(metadata.data.size);

    if (metadata.data.trashed) {
        throw new Error('Furniture image is unavailable');
    }

    if (!Object.hasOwn(IMAGE_TYPES, mimeType)) {
        throw new Error('Unsupported furniture image format');
    }

    if (
        !Number.isSafeInteger(size) ||
        size <= 0 ||
        size > MAX_IMAGE_SIZE
    ) {
        throw new Error('Invalid furniture image size');
    }

    const response = await drive.files.get(
        {
            fileId,
            alt: 'media'
        },
        {
            responseType: 'stream',
            timeout: 30000
        }
    );

    const chunks = [];
    let received = 0;

    const timer = setTimeout(() => {
        response.data.destroy(
            new Error('Image download timed out')
        );
    }, 60000);

    try {
        for await (const chunk of response.data) {
            const buffer = Buffer.from(chunk);

            received += buffer.length;

            if (received > MAX_IMAGE_SIZE) {
                response.data.destroy();

                throw new Error(
                    'Furniture image exceeds size limit'
                );
            }

            chunks.push(buffer);
        }
    } finally {
        clearTimeout(timer);
    }

    if (received !== size) {
        throw new Error('Incomplete furniture image download');
    }

    return {
        buffer: Buffer.concat(chunks),
        mimeType,
        extension: IMAGE_TYPES[mimeType]
    };
}

// Validate the original AI response without changing it.
function validateAIResponse(result, expectedImages) {
    if (
        !result ||
        typeof result !== 'object' ||
        Array.isArray(result)
    ) {
        throw new Error('Invalid AI response');
    }

    if (
        result.schema_version !== '1.0' ||
        result.model_integrity_verified !== true ||
        result.mode !== 'same_item' ||
        result.damage_strategy !== 'full_image' ||
        result.review_policy !== 'submission_evidence_v2'
    ) {
        throw new Error('Unexpected AI deployment response');
    }

    if (
        !['Good', 'Damaged', 'Uncertain']
            .includes(result.condition) ||
        typeof result.manual_review_required !== 'boolean' ||
        !Array.isArray(result.review_reasons) ||
        result.quantity !== 1
    ) {
        throw new Error('Invalid AI assessment fields');
    }

    if (
        !result.furniture ||
        typeof result.furniture !== 'object' ||
        Array.isArray(result.furniture)
    ) {
        throw new Error('Missing AI furniture assessment');
    }

    if (
        result.n_images !== expectedImages ||
        !Array.isArray(result.images) ||
        result.images.length !== expectedImages
    ) {
        throw new Error('AI image count does not match submission');
    }

    if (
        !Number.isInteger(result.n_valid_assessments) ||
        result.n_valid_assessments < 0 ||
        result.n_valid_assessments > expectedImages
    ) {
        throw new Error('Invalid AI assessment count');
    }

    return result;
}

// Send existing furniture images to the original AI API.
async function analyzeFurniture(driveFileIds) {
    if (
        !Array.isArray(driveFileIds) ||
        ![2, 3].includes(driveFileIds.length) ||
        driveFileIds.some(
            id => typeof id !== 'string' || !id.trim()
        ) ||
        new Set(driveFileIds).size !== driveFileIds.length
    ) {
        throw new Error(
            'Two or three distinct furniture images are required'
        );
    }

    await checkAIHealth();

    const form = new FormData();

    for (let index = 0; index < driveFileIds.length; index++) {
        const photo = await retrievePhoto(
            driveFileIds[index]
        );

        const blob = new Blob(
            [photo.buffer],
            { type: photo.mimeType }
        );

        form.append(
            'photos',
            blob,
            `photo${index + 1}.${photo.extension}`
        );
    }

    const response = await fetch(
        `${AI_BASE_URL}/analyze`,
        {
            method: 'POST',
            body: form,
            signal: AbortSignal.timeout(300000),
            redirect: 'error'
        }
    );

    if (!response.ok) {
        await response.body?.cancel();

        throw new Error(
            `AI assessment failed with HTTP ${response.status}`
        );
    }

    const result = await response.json();

    // Preserve the complete original AI response.
    return validateAIResponse(
        result,
        driveFileIds.length
    );
}

module.exports = {
    checkAIHealth,
    analyzeFurniture
};