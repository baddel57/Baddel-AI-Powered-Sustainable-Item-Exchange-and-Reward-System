const MAX_POINTS = 2147483647;

const REWARD_RULES = Object.freeze({
    chair: Object.freeze({
        good: Object.freeze([80, 100, 120]),
        damaged: Object.freeze([40, 50, 60])
    }),

    table: Object.freeze({
        good: Object.freeze([160, 200, 240]),
        damaged: Object.freeze([80, 100, 120])
    }),

    sofa: Object.freeze({
        good: Object.freeze([120, 150, 180]),
        damaged: Object.freeze([60, 75, 90])
    })
});

const QUALITY_LEVELS = Object.freeze([
    'poor',
    'average',
    'good'
]);

function normalize(value) {
    return typeof value === 'string'
        ? value.trim().toLowerCase()
        : '';
}

// Calculate estimated reward range.
function calculateRewardRange({
    category,
    condition,
    sofaSeats = null,
    reviewRequired = false
}) {
    if (typeof reviewRequired !== 'boolean') {
        throw new Error('Invalid review status');
    }

    const furnitureType = normalize(category);
    const furnitureCondition = normalize(condition);

    if (
        reviewRequired ||
        furnitureCondition === 'uncertain'
    ) {
        return null;
    }

    if (!Object.hasOwn(REWARD_RULES, furnitureType)) {
        throw new Error('Unsupported furniture category');
    }

    if (
        !Object.hasOwn(
            REWARD_RULES[furnitureType],
            furnitureCondition
        )
    ) {
        throw new Error('Unsupported furniture condition');
    }

    let multiplier = 1;

    if (furnitureType === 'sofa') {
        if (
            !Number.isSafeInteger(sofaSeats) ||
            sofaSeats < 1
        ) {
            throw new Error(
                'A valid sofa seat count is required'
            );
        }

        multiplier = sofaSeats;
    }

    const rates =
        REWARD_RULES[furnitureType][furnitureCondition];

    const points = rates.map(
        rate => rate * multiplier
    );

    if (
        points.some(
            point =>
                !Number.isSafeInteger(point) ||
                point > MAX_POINTS
        )
    ) {
        throw new Error('Reward points exceed allowed range');
    }

    return {
        category: furnitureType,
        condition: furnitureCondition,
        sofa_seats:
            furnitureType === 'sofa'
                ? multiplier
                : null,

        estimated_points_min: points[0],
        estimated_points_average: points[1],
        estimated_points_max: points[2],

        quality_points: {
            poor: points[0],
            average: points[1],
            good: points[2]
        }
    };
}

// Calculate exact points from verified quality.
// This function does not credit the user's wallet.
function calculateFinalReward({
    category,
    condition,
    sofaSeats = null,
    quality
}) {
    const qualityLevel = normalize(quality);

    if (!QUALITY_LEVELS.includes(qualityLevel)) {
        throw new Error('Invalid inspection quality');
    }

    const range = calculateRewardRange({
        category,
        condition,
        sofaSeats
    });

    if (!range) {
        throw new Error(
            'Furniture assessment must be resolved first'
        );
    }

    return {
        ...range,
        quality: qualityLevel,
        final_points: range.quality_points[qualityLevel]
    };
}

module.exports = {
    calculateRewardRange,
    calculateFinalReward
};