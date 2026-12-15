# Baddel AI V2 - Verification Report

## Objective

Improve the integrated manual review policy by considering evidence
across the complete submission instead of automatically requiring
review for every individual image-level issue.

## Preserved Components

- Original System 1 models and weights.
- Original System 2 MobileNetV3-Large model and weights.
- Original preprocessing and model thresholds.
- Full-image condition assessment.
- Existing condition fusion rules.
- Existing API response structure.

## Verification Results

| Verification | Result |
|---|---|
| Python syntax verification | Passed |
| Regression tests | 58 passed |
| Regression failures | 0 |
| Skipped regression tests | 24 |
| Dependency warnings | 1 |
| Controlled V2 review-policy tests | 23/23 passed |
| Model integrity in source API | Verified |
| API health | Passed |
| API configuration | Passed |
| API prediction | Passed |
| Notebook and API selected result comparison | Matched |

## Real Submission Verification

### Case 1: Damaged Sofa

- Three photographs.
- One Uncertain view.
- One damaged close-up without a furniture detection.
- Final category: Sofa.
- Category confidence: Approximately 98.75%.
- Final condition: Damaged.
- Damage evidence: Approximately 98.39%.
- Estimated sofa seats: One.
- Manual review: False.

### Case 2: Damaged Chair

- Two photographs.
- No successful furniture detections.
- Both photographs classified as Chair with confidence above 95%.
- Both photographs assessed as Damaged.
- Combined category confidence: 99.05%.
- Damage evidence: 94.47%.
- Previous manual review: True.
- Updated manual review: False.

The updated result was confirmed through both Notebook 01 and
the FastAPI endpoint.

### Case 3: Conflicting Furniture Categories

- Two damaged chair photographs and one good table photograph.
- Combined category confidence: 66.03%.
- Final condition: Damaged.
- Manual review: True.
- Category disagreement and low confidence safeguards preserved.

## Controlled Test Coverage

All 23 controlled scenarios passed, covering:

- Condition fusion and uncertainty.
- Missing and incorrect detections.
- Original Good exception.
- New Damaged chair and table exception.
- Individual and combined confidence safeguards.
- Exact 95% confidence boundary.
- Category disagreement.
- Multiple furniture detections.
- Missing sofa seat estimation.
- Failed image handling.
- Preservation of original System 1 review requirements.

## Limitations

- Controlled tests use simulated model outputs and verify
  integration logic rather than statistical model accuracy.
- No representative labelled multi-view dataset was used to
  measure the overall V2 manual review rate.
- The 95% Damaged exception has been functionally verified but
  has not been statistically validated on a representative dataset.
- Physical furniture identity is not independently verified.
- Classification confidence does not guarantee correctness.
- Twenty-four regression tests remain skipped.
- One existing Starlette dependency deprecation warning remains.
- Verification used an existing Python environment.
- Fresh-environment installation has not been independently verified.

## Deployment Package Verification

Status: Passed.

The separately copied V2 deployment package was verified
through its own FastAPI instance on port 8001.

- API health: Passed.
- Model integrity: Verified.
- Active policy: submission_evidence_v2.
- Damage strategy: full_image.
- Deployment mode: same_item.
- Category: Chair.
- Category confidence: 0.9904685616493225.
- Condition: Damaged.
- Damage evidence: 0.9447296968719421.
- Quantity: 1.
- Manual review required: False.
- Final review reasons: Empty.

The reported prediction fields matched the source V2 API.

Verification used the existing Python environment.
A fresh-environment installation remains unverified.

The package is functionally verified for backend integration.
