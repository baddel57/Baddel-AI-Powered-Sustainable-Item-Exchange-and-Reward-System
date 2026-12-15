const CONDITION_RANKS = Object.freeze({
    damaged: 0,
    poor: 1,
    fair: 2,
    good: 3,
    excellent: 4
});

// Standardize furniture condition
function normalizeCondition(condition) {
    if (typeof condition !== 'string') {
        return null;
    }

    const normalized = condition.trim().toLowerCase();

    if (!Object.hasOwn(CONDITION_RANKS, normalized)) {
        return null;
    }

    return normalized;
}

// Check whether a condition is valid
function isValidCondition(condition) {
    return normalizeCondition(condition) !== null;
}

// Get the numerical condition rank
function getConditionRank(condition) {
    const normalized = normalizeCondition(condition);

    if (!normalized) {
        return null;
    }

    return CONDITION_RANKS[normalized];
}

// Convert condition to a standard display format
function formatCondition(condition) {
    const normalized = normalizeCondition(condition);

    if (!normalized) {
        return null;
    }

    return normalized.charAt(0).toUpperCase() +
        normalized.slice(1);
}

// Check whether furniture meets partner requirements
function meetsMinimumCondition(
    furnitureCondition,
    minimumCondition
) {
    const furnitureRank = getConditionRank(
        furnitureCondition
    );

    const minimumRank = getConditionRank(
        minimumCondition
    );

    if (furnitureRank === null || minimumRank === null) {
        return false;
    }

    return furnitureRank >= minimumRank;
}

// Retrieve all supported conditions
function getSupportedConditions() {
    return Object.keys(CONDITION_RANKS).map(
        formatCondition
    );
}

module.exports = {
    normalizeCondition,
    isValidCondition,
    getConditionRank,
    formatCondition,
    meetsMinimumCondition,
    getSupportedConditions
};