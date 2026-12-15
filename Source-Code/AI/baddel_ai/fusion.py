
"""Multi-view condition fusion for same_item mode (pure functions, no models).

Condition rules (damage-priority)
---------------------------------
Damaged:
    At least one valid image is classified Damaged.

Good:
    All uploaded images were successfully assessed
    and all are classified Good.

Uncertain:
    No valid Damaged prediction, but at least one
    Uncertain prediction or assessment failure.

Manual review policies
----------------------
Original policy:
    Individual uncertainty and unresolved upstream
    review requirements trigger manual review.

Submission evidence v2:
    Individual condition uncertainty does not require
    manual review when another valid photograph
    establishes the final condition as Damaged.

    Other unresolved review requirements remain active,
    including assessment failures, category disagreement,
    multiple furniture detections and overlap concerns.

A mixture of Good and Damaged images does not by itself
require manual review.

Damage probabilities are never averaged.
The maximum valid damage probability is reported as a
damage evidence score, not a calibrated item-level probability.
"""

from __future__ import annotations

from typing import Any, Dict, List, Optional, Sequence


GOOD, DAMAGED, UNCERTAIN = "Good", "Damaged", "Uncertain"


# Supported per-image outcomes
ASSESSED_OUTCOMES = (
    GOOD,
    DAMAGED,
    UNCERTAIN
)

FAILURE_OUTCOMES = (
    "DetectionFailed",
    "AmbiguousTarget",
    "InvalidCrop",
    "AssessmentFailed",
    "ImageLoadFailed"
)


# Review reason descriptions
_REASON_TEXT = {
    UNCERTAIN:
        "image classified Uncertain by System 2",

    "DetectionFailed":
        "no supported furniture detected in the image",

    "AmbiguousTarget":
        "several furniture items detected and the intended target cannot be reliably identified",

    "InvalidCrop":
        "furniture crop is invalid (too small or empty)",

    "AssessmentFailed":
        "damage assessment failed",

    "ImageLoadFailed":
        "image could not be read",
}


# Review reason codes
_REASON_CODE = {
    UNCERTAIN: "IMAGE_UNCERTAIN",
    "DetectionFailed": "DETECTION_FAILED",
    "AmbiguousTarget": "AMBIGUOUS_TARGET",
    "InvalidCrop": "INVALID_CROP",
    "AssessmentFailed": "ASSESSMENT_FAILED",
    "ImageLoadFailed": "IMAGE_LOAD_FAILED",
}


EVIDENCE_NOTE = (
    "Maximum damage probability over valid images. "
    "A damage evidence score, not a calibrated item-level "
    "probability. Probabilities are never averaged across photographs."
)


def fuse_same_item(
    outcomes: Sequence[str],
    damage_probabilities: Sequence[Optional[float]],
    extra_review_reasons: Optional[List[Dict[str, Any]]] = None,
    review_policy: str = "mandatory"
) -> Dict[str, Any]:

    # -------------------------------------------------
    # 1. Validate inputs
    # -------------------------------------------------

    if len(outcomes) != len(damage_probabilities):
        raise ValueError(
            "outcomes and damage_probabilities must have the same length"
        )

    if not outcomes:
        raise ValueError(
            "at least one image outcome is required"
        )

    if review_policy not in (
        "mandatory",
        "good_no_detection_090",
        "good_no_detection_095",
        "submission_evidence_v2"
    ):
        raise ValueError(
            f"unknown review policy: {review_policy!r}"
        )

    for o in outcomes:
        if o not in ASSESSED_OUTCOMES + FAILURE_OUTCOMES:
            raise ValueError(
                f"unknown image outcome: {o!r}"
            )

    # -------------------------------------------------
    # 2. Identify valid assessments
    # -------------------------------------------------

    valid = [
        (i, o, p)
        for i, (o, p) in enumerate(
            zip(outcomes, damage_probabilities)
        )
        if o in ASSESSED_OUTCOMES
    ]

    n_total = len(outcomes)
    n_valid = len(valid)

    # -------------------------------------------------
    # 3. Original damage-priority condition rules
    # -------------------------------------------------

    if any(o == DAMAGED for _, o, _ in valid):

        condition = DAMAGED

    elif (
        n_valid == n_total
        and all(o == GOOD for _, o, _ in valid)
    ):

        condition = GOOD

    else:

        condition = UNCERTAIN

    # -------------------------------------------------
    # 4. Collect individual and upstream review reasons
    # -------------------------------------------------

    reasons: List[Dict[str, Any]] = []

    for i, o in enumerate(outcomes):

        if o in _REASON_CODE:

            reasons.append({
                "code": _REASON_CODE[o],
                "source": "fusion",
                "image": i,
                "message": _REASON_TEXT[o]
            })

    reasons.extend(extra_review_reasons or [])

    # -------------------------------------------------
    # 5. NEW: Submission-level condition review
    # -------------------------------------------------

    if (
        review_policy == "submission_evidence_v2"
        and condition == DAMAGED
    ):

        uncertain_images = {
            i
            for i, outcome in enumerate(outcomes)
            if outcome == UNCERTAIN
        }

        # Remove only condition uncertainty reasons
        # belonging to uncertain photographs.
        #
        # A valid Damaged prediction already establishes
        # the final submission condition.
        #
        # All unrelated review reasons remain active.

        reasons = [
            r for r in reasons
            if not (
                r["code"] in (
                    "IMAGE_UNCERTAIN",
                    "S2_REVIEW"
                )
                and r.get("image") in uncertain_images
            )
        ]

    # -------------------------------------------------
    # 6. Original damage evidence calculation
    # -------------------------------------------------

    probs = [
        p for _, _, p in valid
        if p is not None
    ]

    # -------------------------------------------------
    # 7. Final submission result
    # -------------------------------------------------

    return {
        "condition": condition,

        "manual_review_required": bool(reasons),

        "review_reasons": reasons,

        "damage_evidence_score":
            max(probs) if probs else None,

        "damage_evidence_note": EVIDENCE_NOTE,

        "n_images": n_total,

        "n_valid_assessments": n_valid,

        "per_image_outcomes": list(outcomes),

        "per_image_damage_probabilities":
            list(damage_probabilities),
    }
