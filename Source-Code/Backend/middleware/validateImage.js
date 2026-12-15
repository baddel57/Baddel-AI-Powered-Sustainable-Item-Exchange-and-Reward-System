const allowedMimeTypes = [
    'image/jpeg',
    'image/png',
    'image/webp'
];

const validateImage = async (req, res, next) => {
    if (!req.file || !req.file.buffer) {
        return res.status(400).json({
            message: 'Image is required'
        });
    }

    try {
        const { fileTypeFromBuffer } = await import('file-type');

        const detectedType = await fileTypeFromBuffer(
            req.file.buffer
        );

        if (
            !detectedType ||
            !allowedMimeTypes.includes(detectedType.mime)
        ) {
            return res.status(400).json({
                message: 'Invalid or unsupported image format'
            });
        }

        if (detectedType.mime !== req.file.mimetype) {
            return res.status(400).json({
                message: 'Image content does not match its declared type'
            });
        }

        req.file.detectedMimeType = detectedType.mime;
        req.file.detectedExtension = detectedType.ext;

        next();

    } catch (error) {
        console.error('Image validation error:', error.message);

        return res.status(400).json({
            message: 'Unable to validate image'
        });
    }
};

module.exports = validateImage;