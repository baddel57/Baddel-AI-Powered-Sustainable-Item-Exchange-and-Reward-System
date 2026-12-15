# Baddel AI Deployment V2

## Overview

Baddel AI is an integrated furniture identification and condition
assessment system designed for the Baddel application.

The system combines:

- System 1: YOLO-based furniture detection and classification.
- System 2: Distilled MobileNetV3-Large condition assessment.
- Submission-level evidence fusion and manual review logic.

## Supported Inputs

- Two or three photographs of the same physical furniture item.
- Supported categories: Chair, Sofa and Table.
- Quantity: One furniture item per submission.
- Condition assessment: Good, Damaged or Uncertain.

## V2 Improvements

The active review policy is submission_evidence_v2.

V2 resolves individual review reasons when sufficient consistent
evidence is available across the submission.

Improvements include:

- Resolving missing detections using reliable supporting views.
- Resolving individual incorrect detections using consistent evidence.
- Resolving individual condition uncertainty when damage is established.
- Preserving the original high-confidence Good exception.
- Extending the missing-detection exception to consistently Damaged
  chairs and tables with individual and combined category confidence
  of at least 95%.

Individual image diagnostics remain available.

The original trained models, weights, preprocessing, model thresholds
and full-image condition assessment strategy remain unchanged.

## Installation

Python 3.11 is recommended.

Create a virtual environment:

    py -3.11 -m venv .venv

Activate it on Windows:

    .\.venv\Scripts\Activate.ps1

Install dependencies:

    python -m pip install -r requirements.txt

Check dependencies:

    python -m pip check

Verify model integrity:

    python scripts/verify_models.py

## Start the API

    python -m uvicorn baddel_ai.api:app --host 127.0.0.1 --port 8000

API documentation:

    http://127.0.0.1:8000/docs

## Deployment

The lightweight condition assessment model is deployed through
the Python backend API, not directly on the mobile device.

See BACKEND_INTEGRATION.md for API integration instructions.

See VERIFICATION_REPORT.md for verification results and limitations.
