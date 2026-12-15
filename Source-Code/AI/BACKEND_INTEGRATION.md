# Baddel AI V2 - Backend Integration Guide

## API Configuration

Base URL for local development:

    http://127.0.0.1:8000

Endpoints:

- GET /health
- GET /config
- POST /analyze

## Analyze Submission

Send a multipart/form-data POST request to /analyze.

Use the repeated field name photos for each uploaded image.

Requirements:

- Minimum two photographs.
- Maximum three photographs.
- Maximum 20 MB per photograph.
- Photographs should represent the same physical furniture item.
- No mode parameter is required.

Example:

    curl.exe -X POST http://127.0.0.1:8000/analyze -F "photos=@image1.jpg" -F "photos=@image2.jpg"

## Important Response Fields

- furniture.category
- furniture.category_confidence
- furniture.sofa_seats_estimate
- quantity
- condition
- damage_evidence_score
- manual_review_required
- review_reasons
- images
- review_policy
- model_integrity_verified

A verified example is provided in examples/example_response.json.

## Manual Review Integration

The backend must use the top-level manual_review_required field
to determine whether a submission requires administrative review.

If manual_review_required is true:

- Route the submission to administrative review.
- Display the final top-level review_reasons.

If manual_review_required is false:

- Continue the normal application workflow.

Do not independently trigger administrative review from individual
image review reasons. These are diagnostic information and may have
been resolved by submission-level evidence.

Do not independently recreate the previous review policy in the
application backend or Flutter frontend.

## Condition Interpretation

- Good: All uploaded photographs were successfully assessed as Good.
- Damaged: At least one valid photograph was assessed as Damaged.
- Uncertain: Insufficient evidence to establish Good or Damaged.

Condition and manual review are separate decisions.

The damage_evidence_score represents the maximum valid damage
probability across the submitted photographs. It is not a calibrated
submission-level probability.

## Error Handling

- HTTP 400: Invalid image count or invalid request input.
- HTTP 413: Image exceeds the upload size limit.
- HTTP 422: Missing or malformed multipart input.
- HTTP 500: Unexpected server error.

## Compatibility

Software version: 1.0.0
Schema version: 1.0
Review policy: submission_evidence_v2

The existing API structure is preserved.

## Production Responsibilities

The application backend is responsible for authentication,
authorization, database storage, secure file handling, rate limiting,
HTTPS and production hosting.

The AI service does not independently verify that photographs
represent the same physical furniture item.
