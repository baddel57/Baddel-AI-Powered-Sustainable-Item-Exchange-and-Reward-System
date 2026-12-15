const {
    beginAssessment,
    recoverFailedAssessment
} = require('./assessmentLifecycleService');

const {
    processAssessment
} = require('./assessmentProcessingService');

async function runAssessment(
    furnitureId,
    userId,
    analyzer
) {
    if (typeof analyzer !== 'function') {
        throw new Error('Assessment analyzer is unavailable');
    }

    const started = await beginAssessment(
        furnitureId,
        userId
    );

    try {
        const response = await analyzer(
            started.drive_file_ids
        );

        const result = await processAssessment(
            furnitureId,
            userId,
            response,
            started.image_ids
        );

        return result;

    } catch (error) {
        try {
            await recoverFailedAssessment(
                furnitureId,
                userId,
                started.previous_assessment_status
            );

        } catch (recoveryError) {
            console.error(
                'Assessment recovery failed:',
                recoveryError.message
            );
        }

        throw error;
    }
}

module.exports = {
    runAssessment
};