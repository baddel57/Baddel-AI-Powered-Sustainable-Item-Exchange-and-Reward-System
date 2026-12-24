<div align="center">

<img src="Figures/logo.png" alt="Baddel" width="190">

<h2>AI-Powered Sustainable Item Exchange and Reward System</h2>

<p><i>Give Furniture a Second Life.</i></p>

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Node.js](https://img.shields.io/badge/Node.js-339933?style=for-the-badge&logo=node.js&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)
![PyTorch](https://img.shields.io/badge/PyTorch-EE4C2C?style=for-the-badge&logo=pytorch&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=for-the-badge&logo=fastapi&logoColor=white)

**Senior Capstone Project | Effat University | 2026**

[Project Report](Project-Report/) · [Source Code](Source-Code/) · [Project Figures](Figures/) · [Video Demo](https://drive.google.com/file/d/1lIsk-20q8j7IQJz_rYYGOG68D11ltjK0/view?usp=sharing)

</div>

---

## Project Overview

Baddel (بدّل) is an AI-powered sustainable furniture exchange and reward system that encourages furniture reuse through deep learning, intelligent partner matching, coordinated collection, and verified rewards.

The application enables users to submit photographs of unwanted furniture, receive an AI-powered assessment of its category and visible condition, and exchange eligible items through collection partners in return for reward points.

By integrating artificial intelligence with a structured furniture exchange process, Baddel aims to reduce furniture waste and promote responsible consumption and circular economy practices.

The current implementation supports three furniture categories:

**Chair · Sofa · Table**

---

## Project Objectives

- Promote sustainable furniture reuse and reduce unnecessary disposal.
- Automate furniture detection and classification using deep learning.
- Assess visible furniture damage through computer vision.
- Develop an efficient condition assessment model using knowledge distillation.
- Improve automatic assessment reliability through uncertainty-aware referral.
- Connect furniture owners with eligible collection partners.
- Provide a verified points-based reward and voucher redemption system.
- Encourage participation in sustainable consumption practices.

---

## System Architecture

Baddel follows a modular architecture that integrates a Flutter frontend, Node.js backend, PostgreSQL database, Firebase Authentication, Google Drive image storage, and a dedicated AI inference service.

<div align="center">

<img src="Figures/baddel_final_architecture.png" alt="Baddel System Architecture" width="950">

<p><i>Overall System Architecture</i></p>

</div>

### Technology Stack

| Component | Technology | Responsibility |
|---|---|---|
| Frontend | Flutter and Dart | User, Partner, and Admin interfaces |
| Backend | Node.js and Express.js | REST APIs and business logic |
| Database | PostgreSQL | Relational data management |
| Authentication | Firebase Authentication | Account authentication |
| Token Verification | Firebase Admin SDK | Identity verification |
| Image Storage | Google Drive API | Private furniture image storage |
| AI Deployment | Python and FastAPI | Model inference |
| Deep Learning | PyTorch and Ultralytics | Model development |
| Furniture Classification | YOLO11 | Detection and classification |
| Condition Assessment | MobileNetV3-Large | Visible damage assessment |
| Teacher Model | DINOv2 and CLIP | Knowledge distillation |

---

## Artificial Intelligence and Deep Learning

Baddel integrates two complementary AI systems that perform furniture classification and visible condition assessment. Multi-image evidence processing combines predictions from submitted photographs to support reliable assessment and manual review when necessary.

### System 1 — Furniture Detection and Classification

The furniture classification system uses YOLO11-based models to detect furniture objects and a YOLO11m classification model (YOLO11m-cls) to classify supported items into three categories: Chair, Sofa, and Table.

The detection stage supports furniture localization and quantity-related validation, while the classification stage identifies the furniture category.

Class probabilities are averaged across two or three photographs. Low-confidence or conflicting classifications are referred for review. Furniture counting and seat-estimation accuracy have not been measured separately.

<div align="center">

<img src="Figures/U.png" alt="Furniture Detection and Classification System" width="850">

<p><i>Furniture Detection and Classification</i></p>

</div>

### System 2 — Furniture Condition Assessment

The deployed furniture condition assessment system uses a lightweight MobileNetV3-Large student model trained through knowledge distillation from a reference model combining DINOv2 and CLIP features.

The deployed student, identified as M4, uses a frozen pretrained backbone. An additional uncertainty-aware referral mechanism, identified as M5, identifies ambiguous predictions that require manual review.

The updated research also investigates fully fine-tuned MobileNetV3-Large models with and without knowledge distillation, alongside DINOv2-Small as an alternative pretrained architecture. These experimental models are not currently deployed in the application.

The system evaluates two primary furniture conditions:

- **Good:** Furniture without significant visible damage.
- **Damaged:** Furniture displaying visible damage.

A third operational outcome, **Review**, identifies uncertain assessments requiring manual administrative review.

| Damage Probability | Assessment |
|---|---|
| At most 0.19 | Good |
| Between 0.19 and 0.59 | Review |
| At least 0.59 | Damaged |

Across multiple photographs, any Damaged result triggers a Damaged assessment. All submitted views must be classified as Good for the overall assessment to be Good. Other combinations are referred for review.

<div align="center">

<img src="Figures/damage_output_examples.jpg" alt="Furniture Condition Assessment Examples" width="850">

<p><i>Examples of Furniture Condition Assessment</i></p>

</div>

The AI assessment evaluates visible photographic evidence. It does not determine hidden structural damage or physical damage severity.

---

## Dataset Preparation

### Furniture Classification Dataset

The furniture classification dataset contains 10,500 labeled images distributed equally across three furniture categories.

The dataset was constructed using images from HomeObjects-3K, Amazon Berkeley Objects, Kaggle Multi-Angle Furniture, Pix3D, Open Images V7, and COCO 2017.

Dataset preparation included bounding-box cropping, duplicate grouping, source caps, and CLIP-based screening to remove unsuitable images.

| Category | Number of Images |
|---|---:|
| Chair | 3,500 |
| Sofa | 3,500 |
| Table | 3,500 |
| **Total** | **10,500** |

| Dataset Split | Images |
|---|---:|
| Training | 8,400 |
| Validation | 1,050 |
| Testing | 1,050 |
| **Total** | **10,500** |

<div align="center">

<img src="Figures/dataset_counts_3class.png" alt="Furniture Classification Dataset Distribution" width="700">

<p><i>Furniture Classification Dataset Distribution</i></p>

</div>

### Furniture Condition Assessment Dataset

The furniture condition dataset was collected through automated web scraping of publicly accessible websites using searches for good and damaged furniture.

A total of 1,503 photographs were initially collected. Following duplicate removal, the final dataset contained 1,500 labeled images representing chairs, sofas, and tables.

One annotator assigned the binary condition labels. The team reviewed the labels and discussed ambiguous cases. Independent inter-annotator agreement was not measured.

| Category | Good | Damaged | Total |
|---|---:|---:|---:|
| Chair | 249 | 250 | 499 |
| Sofa | 250 | 250 | 500 |
| Table | 250 | 251 | 501 |
| **Total** | **749** | **751** | **1,500** |

<div align="center">

<img src="Figures/damage_split_distribution.png" alt="Furniture Condition Dataset Distribution" width="700">

<p><i>Furniture Condition Dataset Distribution</i></p>

</div>

| Dataset Split | Images |
|---|---:|
| Training | 1,050 |
| Validation | 228 |
| Reserved Test | 222 |
| **Total** | **1,500** |

The training and validation images form a development dataset of 1,278 images.

Dataset preprocessing includes:

- Image cleaning and label verification.
- Exact and perceptual duplicate detection.
- RGB image conversion.
- Aspect-ratio-preserving image resizing.
- Grey padding.
- Group-aware dataset splitting.
- Preparation of model-specific image resolutions.

Furniture category is retained as metadata and is not provided as an input to the condition assessment classifier.

[View Condition Dataset Preprocessing Examples (PDF)](Figures/fig01.pdf)

**Dataset limitations:** Original source URLs, physical-item independence, and image redistribution rights are unverified. Some reserved test images were inspected during preliminary experiments, although the exact number is unknown. Consequently, the condition assessment results should not be interpreted as a fully independent confirmatory evaluation.

Public accessibility of photographs does not establish permission for their redistribution.

---

## Experimental Results and Evaluation

The developed AI models were evaluated using reserved test datasets to assess furniture classification performance, condition assessment accuracy, computational efficiency, and prediction reliability.

Condition assessment findings remain exploratory because of prior test exposure and unverified source independence.

### Furniture Classification Results

<div align="center">

| Evaluation Metric | Result |
|---|---:|
| Classification Model | **YOLO11m-cls** |
| Classification Accuracy | **93.90%** |
| Weighted F1-Score | **0.9391** |
| Supported Categories | **3** |
| Dataset Size | **10,500 Images** |
| Test Dataset | **1,050 Images** |

<img src="Figures/confusion_3class.png" alt="Furniture Classification Confusion Matrix" width="650">

<p><i>Furniture Classification Confusion Matrix</i></p>

</div>

The classification model demonstrates strong performance in distinguishing chairs, sofas, and tables within the evaluated dataset.

| Furniture Category | Classification Accuracy |
|---|---:|
| Chair | 94.3% |
| Sofa | 92.6% |
| Table | 94.9% |

### Preliminary Condition Assessment Experiments

Several deep learning architectures were investigated during the preliminary chair-only experiments.

These experiments evaluated supervised feature extraction, knowledge distillation, anomaly detection, and complementary visual feature fusion to determine suitable approaches for furniture condition assessment.

| Model | Approach | AUROC | Evaluation Split |
|---|---|---:|---|
| ResNet18 + CNN | Normal-only distillation | 0.580–0.600 | Test |
| ResNet18 | Probe / fine-tuning | 0.899 / 0.906 | Test |
| ResNet50 | Linear probe | 0.899 | Test |
| ConvNeXt-Tiny | Linear probe | 0.877 | Test |
| CLIP B/16 / B/32 | Feature probe | 0.971 / 0.949 | Test |
| DINOv2-Base / Small | Feature probe | 0.953 / 0.921 | Test |
| PatchCore + ResNet18 / ResNet50 | Normal-only anomaly detection | 0.572 / 0.549 | Validation |
| PatchCore + MobileNetV3-Small | Normal-only anomaly detection | 0.621 | Validation |
| DINOv2 + CLIP + Logistic Regression | Feature fusion | Approximately 0.970 | Cross-validation |
| DINOv2 + Memory Bank | Chair-only anomaly detection | 0.843 | Validation |

These results guided subsequent model selection. The preliminary experiments used different evaluation protocols and dataset splits and are therefore not directly comparable with the final three-category experiments.

The preliminary fusion result was reconstructed from the condition assessment experiment records.

### Final Condition Assessment Model Variants

| Model | Architecture | Description |
|---|---|---|
| M0 | DINOv2-Base | Pretrained visual features with logistic regression |
| M1 | DINOv2 + CLIP | Concatenated complementary visual features |
| M2 | Adaptive Fusion | Learnable gated feature fusion |
| M3 | MobileNetV3-Large | Frozen backbone without knowledge distillation |
| M4 | MobileNetV3-Large | Frozen backbone with knowledge distillation |
| M5 | M4 + Referral | Uncertainty-aware decision mechanism |
| M6 | MobileNetV3-Large | Full fine-tuning without knowledge distillation |
| M7 | MobileNetV3-Large | Full fine-tuning with knowledge distillation |
| M8 | DINOv2-Small | Smaller pretrained architecture with logistic regression |

M3 and M4 train only 961 parameters, while M6 and M7 fine-tune the entire MobileNetV3-Large network.

M5 is a referral policy applied to M4 rather than a separately trained model.

### Furniture Condition Assessment Results

The following table summarizes the updated reserved-test evaluation.

Stochastic model results use three-seed summaries where applicable. The adaptive fusion model, M2, uses its selected checkpoint.

<div align="center">

| Model | Accuracy (%) | F1-Score | AUROC |
|---|---:|---:|---:|
| M0 — DINOv2-Base | 93.24 | 0.9309 | 0.9772 |
| M1 — DINOv2 + CLIP | 93.24 | 0.9309 | 0.9780 |
| M2 — Adaptive Fusion | 93.24 | 0.9309 | 0.9766 |
| M3 — Frozen, without KD | 81.68 | 0.8154 | 0.8974 |
| M4 — Frozen, with KD | 84.84 ± 1.58 | 0.8455 ± 0.0124 | 0.9092 |
| M6 — Fully Fine-Tuned, without KD | 84.83 | 0.8490 | 0.9274 |
| M7 — Fully Fine-Tuned, with KD | 86.94 | 0.8668 | 0.9447 |
| M8 — DINOv2-Small | 91.89 | 0.9182 | 0.9653 |

<img src="Figures/fig03.png" alt="Furniture Condition Assessment Confusion Matrices" width="850">

<p><i>Reserved-Test Condition Confusion Matrices (Selected Checkpoints)</i></p>

<a href="Figures/fig03.pdf">View Original Figure</a>

</div>

The results show that DINOv2 and the combined DINOv2 and CLIP architecture achieve identical classification accuracy and F1-score.

The fully fine-tuned distilled MobileNetV3-Large model (M7) achieves higher predictive performance than the frozen distilled model (M4), while maintaining a compact architecture.

### Feature Fusion and Knowledge Distillation

The combination of DINOv2 and CLIP features produces an AUROC improvement of only 0.0008 compared with DINOv2 alone.

Both models achieve identical test accuracy of 93.24% and F1-score of 0.9309. Consequently, the experiments provide no meaningful evidence that feature fusion improves furniture condition assessment.

The combined architecture is therefore used as a reference model for knowledge distillation rather than as evidence of improved recognition through feature fusion.

| Paired Comparison | Development / Validation AUROC Gain (95% CI) | Test AUROC Gain (95% CI) |
|---|---:|---:|
| M4 − M3 | +0.0030 [−0.00066, +0.00630] | +0.0118 [+0.00490, +0.01981] |
| M7 − M6 | +0.0121 [−0.00008, +0.02542] | +0.0173 [+0.0054, +0.0309] |

Knowledge distillation produces positive improvements on the reserved test set. However, the development and validation confidence intervals include zero, indicating that these improvements are not consistent across evaluation splits.

<div align="center">

<img src="Figures/fig04_cropped.png" alt="MobileNetV3-Large Training and Validation Loss Curves" width="850">

<p><i>Training and Validation Loss for Frozen and Fully Fine-Tuned Models</i></p>

<a href="Figures/fig04_cropped.pdf">View Original Figure</a>

</div>

### Model Efficiency

Knowledge distillation transfers predictive knowledge from a larger reference model into a computationally efficient student architecture.

The computational cost reduction results from the compact student architecture rather than the distillation training process itself.

<div align="center">

| Model | Parameters (M) | Size (MiB) | Median CPU Latency (ms) | IQR (ms) |
|---|---:|---:|---:|---:|
| M0 — DINOv2-Base | 86.58 | 330.40 | 637.21 | 7.09 |
| M1 — DINOv2 + CLIP | 172.78 | 659.29 | 749.31 | 8.20 |
| M2 — Adaptive Fusion | 172.90 | 659.74 | 743.66 | 11.47 |
| M3 — Frozen, without KD | 2.97 | 11.54 | 11.16 | 0.20 |
| M4 — Frozen, with KD | 2.97 | 11.54 | 11.14 | 0.37 |
| M6 — Fully Fine-Tuned, without KD | 2.97 | 11.53 | 11.24 | 0.14 |
| M7 — Fully Fine-Tuned, with KD | 2.97 | 11.53 | 11.28 | 0.12 |
| M8 — DINOv2-Small | 22.06 | 84.24 | 187.11 | 5.62 |

<img src="Figures/fig05.png" alt="Median CPU Inference Latency Comparison" width="850">

<p><i>Median CPU Inference Latency Across Ten Benchmark Sessions</i></p>

<a href="Figures/fig05.pdf">View Original Figure</a>

</div>

The CPU benchmark was conducted using an Intel Core i9-9900K processor with four threads, ten order-balanced sessions, a batch size of one, 30 warm-up calls, and 100 measured inference calls per model in each session.

The reported results represent session medians and their interquartile ranges. M1–M4 were evaluated in benchmark series A, while the displayed M0 and M6–M8 results are from series B. The figure also reports M0 in series A.

Preprocessing and network latency are excluded.

**Key efficiency findings:**

- The deployed student contains approximately 2.97 million parameters.
- It has **58 times fewer parameters** than the combined reference model.
- It has a **57 times smaller model file**.
- The deployed student achieves a median CPU latency of **11.14 ms**.
- The fully fine-tuned distilled model achieves a median CPU latency of **11.28 ms**.
- Within CPU benchmark series A, M4 is approximately **67.27 times faster** than M1.
- Models with and without knowledge distillation have nearly identical inference latency when using the same architecture.

The deployed M4 model also achieves a median GPU inference latency of 8.63 ms, compared with 52.90 ms for the reference model. GPU timing variability was not measured.

The AUROC decreases from 0.9780 for M1 to 0.9092 for M4. The deployed student retains 85.6% of the reference model's above-chance discrimination, which is below the original 90% target.

The fully fine-tuned distilled model, M7, achieves an AUROC of 0.9447 and retains approximately 93.0% of above-chance discrimination. However, this model has not yet been deployed or evaluated on the additional image dataset.

### Deployed Condition Assessment Model

The current Baddel application uses the frozen distilled MobileNetV3-Large model (M4), trained using seed 42, together with the uncertainty-aware referral mechanism (M5).

These deployed-model results are distinct from the average performance calculated across three training seeds.

<div align="center">

| Evaluation Metric | Result |
|---|---:|
| Condition Assessment Accuracy | **83.33%** |
| AUROC | **0.9094** |
| F1-Score | **0.8384** |
| Selective Accuracy | **87.65%** |
| Selective Coverage | **76.58%** |
| Model Size | **11.54 MiB** |
| Parameters | **2.97 Million** |
| Median CPU Inference Latency | **11.14 ms** |
| Median GPU Inference Latency | **8.63 ms** |

</div>

Binary classification accuracy and F1-score are evaluated at a threshold of 0.50. The referral mechanism is evaluated using the deployment threshold of 0.48 and the selected acceptance boundaries.

### Uncertainty-Aware Decision Mechanism

The uncertainty-aware mechanism allows the system to refer ambiguous assessments rather than automatically accepting every prediction.

| Evaluation Metric | Without Referral (M4) | With Referral (M5) |
|---|---:|---:|
| Accepted Images | 222 | 170 |
| Referred Images | 0 | 52 |
| Coverage | 100% | 76.58% |
| Accepted Accuracy | 82.43% | 87.65% |
| F1-Score | 0.8312 | 0.8976 |
| Missed Damage | 15 | 8 |
| False Alarms | 24 | 13 |

The referral mechanism improves accuracy on automatically accepted predictions while reducing the number of images automatically classified.

Human review accuracy was not measured.

### Additional Image Evaluation

An additional evaluation was conducted using 60 furniture photographs, with ten images for each furniture category and condition combination.

Two potential duplicate images were replaced. No matching exact or near-duplicate images remained according to the applied checks.

However, the independence of the original image sources remains unverified.

| Model | Accuracy (%) | F1-Score | AUROC |
|---|---:|---:|---:|
| M0 | 95.00 | 0.949 | 0.992 |
| M1 | 95.00 | 0.949 | 0.996 |
| M2 | 96.67 | 0.967 | 0.990 |
| M3 | 93.33 | 0.935 | 0.970 |
| M4 | 91.67 | 0.921 | 0.967 |

The evaluation uses a binary classification threshold of 0.50, seed 42 for M3 and M4, and the selected checkpoint for M2.

| Selective Evaluation Metric | Result |
|---|---:|
| Additional Images | 60 |
| Accepted Images | 49 |
| Referred Images | 11 |
| Selective Accuracy | 93.88% |
| Selective Coverage | 81.67% |

The accepted accuracy has a 95% confidence interval of 87.23–100%, while the coverage confidence interval is 71.67–90.00%.

The distilled model does not outperform the non-distilled student on this additional dataset, further demonstrating that knowledge distillation improvements vary across evaluation datasets.

M6, M7, and M8 were not evaluated on the additional images.

### Error Analysis and Shortcut Testing

An error analysis was conducted to investigate incorrect condition assessments and identify potential limitations.

| Furniture Category | Accuracy at Threshold 0.48 | Missed Damages |
|---|---:|---:|
| Chair | 75.68% | 8 |
| Sofa | 86.49% | 4 |
| Table | 85.14% | 3 |
| **Total Missed Damages** | — | **15** |

Chairs represent the most challenging furniture category within the evaluated dataset.

Potential contributing factors include subtle upholstery damage, thin structural components, cluttered backgrounds, multiple furniture objects, and challenging viewing angles.

The referral mechanism identifies five of the eight missed chair damages for additional review.

Shortcut testing was also conducted to determine whether the models might rely on image characteristics unrelated to furniture damage.

| Shortcut Evaluation | AUROC |
|---|---:|
| Simple Image Statistics | 0.657 |
| Padding and Image Geometry | 0.620 |
| Prepared 224-Pixel Image Content | 0.584 |

These findings suggest that visual shortcuts may contribute to predictive performance. Independent-source datasets and padding-free controls remain necessary to investigate these effects.

### Grad-CAM Analysis

Gradient-weighted Class Activation Mapping (Grad-CAM) was used to investigate the image regions influencing model predictions.

The visualizations support qualitative error analysis but do not establish precise damage localization.

| Analysis | Figure |
|---|---|
| Missed chair damages A, D, E, and H | [View Grad-CAM Examples](Figures/fig06.pdf) |
| Missed chair damages B, C, F, and G | [View Grad-CAM Examples](Figures/fig07.pdf) |
| Correctly identified damaged furniture | [View Grad-CAM Examples](Figures/fig08.pdf) |

The photographic examples are linked as original PDFs. Image redistribution rights remain unverified.

### Research Findings

The experimental findings demonstrate that:

- Feature fusion does not provide a meaningful improvement over DINOv2 alone.
- Knowledge distillation produces positive test-set gains, but these gains vary across evaluation datasets.
- Full fine-tuning improves the predictive performance of MobileNetV3-Large.
- The compact student architecture substantially reduces computational requirements.
- Uncertainty-aware referral improves accuracy on accepted predictions at the expense of coverage.
- Additional independent-source evaluation is required before making confirmatory claims.

The original research hypotheses were revised after observing preliminary results. These revisions, prior test exposure, and associated limitations are disclosed in the academic paper.

### AI Assessment in the Application

The trained models are integrated into the Baddel application, allowing users to receive furniture category predictions, condition assessments, and estimated rewards.

<div align="center">

<table>
<tr>
<td align="center">
<img src="Figures/good_chair.png" alt="Good Chair Assessment" width="230">
</td>
<td align="center">
<img src="Figures/damaged_sofa.png" alt="Damaged Sofa Assessment" width="230">
</td>
</tr>
<tr>
<td align="center"><b>Good Chair Assessment</b></td>
<td align="center"><b>Damaged Sofa Assessment</b></td>
</tr>
</table>

</div>

The reported experimental results represent model-level performance rather than measured end-to-end application accuracy or latency.

---

## Application Development

### Frontend Development

The frontend is developed using Flutter and Dart, providing three interconnected interfaces for users, collection partners, and administrators.

The application communicates with the backend through authenticated REST API requests and presents AI assessments, collection information, notifications, and reward operations through a unified interface.

### User Interface

The user interface enables individuals to exchange unwanted furniture through a guided submission and collection process.

<div align="center">

<table>
<tr>
<td align="center">
<img src="Figures/user_signup.png" alt="User Registration" width="200">
</td>
<td align="center">
<img src="Figures/user_home.png" alt="User Home" width="200">
</td>
<td align="center">
<img src="Figures/furniture_image_upload.png" alt="Furniture Submission" width="200">
</td>
</tr>
<tr>
<td align="center"><b>Registration</b></td>
<td align="center"><b>Home</b></td>
<td align="center"><b>Furniture Submission</b></td>
</tr>
<tr>
<td align="center">
<img src="Figures/pickup_location.png" alt="Pickup Location" width="200">
</td>
<td align="center">
<img src="Figures/collection_details.png" alt="Collection Details" width="200">
</td>
<td align="center">
<img src="Figures/user_rewards.png" alt="Rewards and Vouchers" width="200">
</td>
</tr>
<tr>
<td align="center"><b>Pickup Location</b></td>
<td align="center"><b>Collection Details</b></td>
<td align="center"><b>Rewards and Vouchers</b></td>
</tr>
</table>

</div>

**Main Features**

- Secure account registration and authentication.
- Furniture submission using two or three photographs.
- AI-powered category and condition assessment.
- Estimated reward points.
- Saved addresses and pickup location selection.
- Collection request tracking and notifications.
- Reward balance and voucher redemption.

After the furniture is collected and verified, approved reward points are credited to the user's account. Users can select available demonstration vouchers and redeem them using their accumulated points.

### Partner Interface

The partner interface enables furniture collection organizations to register, configure their collection preferences, and manage eligible furniture requests.

<div align="center">

<table>
<tr>
<td align="center">
<img src="Figures/partner_registration.png" alt="Partner Registration" width="200">
</td>
<td align="center">
<img src="Figures/partner_preferences.png" alt="Partner Preferences" width="200">
</td>
<td align="center">
<img src="Figures/partner_under_review.png" alt="Application Under Review" width="200">
</td>
</tr>
<tr>
<td align="center"><b>Registration</b></td>
<td align="center"><b>Preferences</b></td>
<td align="center"><b>Application Review</b></td>
</tr>
<tr>
<td align="center">
<img src="Figures/active_requests.png" alt="Active Collection Requests" width="200">
</td>
<td align="center">
<img src="Figures/partner_review.png" alt="Partner Verification" width="200">
</td>
<td align="center">
<img src="Figures/partner_notification.png" alt="Partner Notifications" width="200">
</td>
</tr>
<tr>
<td align="center"><b>Active Requests</b></td>
<td align="center"><b>Verification</b></td>
<td align="center"><b>Notifications</b></td>
</tr>
</table>

</div>

**Main Features**

- Company registration and partnership applications.
- Accepted furniture category selection.
- Minimum furniture condition preferences.
- Weekly collection capacity configuration.
- Service area and transportation availability.
- Furniture matching and request acceptance.
- Collection scheduling and management.
- Physical furniture condition verification.

Partners receive eligible collection requests according to their configured preferences and approval status.

Following collection, the partner verifies the furniture's physical condition for subsequent administrative review.

### Administrator Interface

The administrator interface provides centralized management of the furniture exchange process, supporting partner approvals, assessment reviews, collection verification, and reward operations.

<div align="center">

<table>
<tr>
<td align="center">
<img src="Figures/admin_dashboard.png" alt="Admin Dashboard" width="230">
</td>
<td align="center">
<img src="Figures/partner_approval.png" alt="Partner Approval" width="230">
</td>
</tr>
<tr>
<td align="center"><b>Admin Dashboard</b></td>
<td align="center"><b>Partner Approval</b></td>
</tr>
<tr>
<td align="center">
<img src="Figures/admin_assessment_reviews.png" alt="AI Assessment Reviews" width="230">
</td>
<td align="center">
<img src="Figures/admin_collections.png" alt="Collection Management" width="230">
</td>
</tr>
<tr>
<td align="center"><b>Assessment Reviews</b></td>
<td align="center"><b>Collection Management</b></td>
</tr>
<tr>
<td colspan="2" align="center">
<img src="Figures/admin_voucher_management.png" alt="Voucher Management" width="230">
</td>
</tr>
<tr>
<td colspan="2" align="center"><b>Voucher Management</b></td>
</tr>
</table>

</div>

**Main Features**

- Centralized administration dashboard.
- User and partner management.
- Partnership application review and approval.
- Manual review of uncertain AI assessments.
- Furniture submission and collection monitoring.
- Final collection and condition verification.
- Reward approval and voucher management.

Administrative verification supports accountability by ensuring that reward points are issued following the required collection and verification procedures.

---

## Backend Development

The backend is developed using Node.js and Express.js and serves as the central communication layer between the frontend, database, authentication service, image storage, and AI inference service.

Its primary responsibilities include:

- REST API development and request validation.
- Firebase ID token verification.
- Role-based authorization.
- User and partner account management.
- Furniture submission and image management.
- Communication with the AI inference service.
- Intelligent partner matching.
- Collection scheduling and verification.
- Reward transactions and voucher redemption.
- Notifications and support operations.

### Partner Matching

The matching service evaluates eligible collection partners according to several criteria:

| Matching Criterion | Description |
|---|---|
| Partner Status | Approved and active partner |
| Furniture Category | Partner's accepted furniture categories |
| Furniture Condition | Partner's minimum condition preference |
| Collection Capacity | Available weekly collection capacity |
| Service Area | Compatibility with the pickup location |
| Transportation | Availability of collection transportation |

The matching process aims to connect furniture submissions with suitable partners while respecting their collection preferences and operational capacity.

---

## Database Development

Baddel uses PostgreSQL to manage structured application records through 19 relational tables.

The database supports:

- User accounts, roles, and saved addresses.
- Partner applications and collection preferences.
- Furniture submissions and image references.
- AI assessment results.
- Partner matching and collection requests.
- Collection and condition verification.
- Reward transactions and voucher redemption.
- Notifications and support.

Relational constraints and database relationships support data consistency throughout the furniture exchange workflow.

<div align="center">

<img src="Figures/baddel_postgres_erd.png" alt="Baddel PostgreSQL Database ERD" width="950">

<p><i>PostgreSQL Entity Relationship Diagram</i></p>

</div>

---

## System Integration

The frontend communicates with the Node.js backend through authenticated REST API requests.

Firebase Authentication manages user identity, while the backend verifies authentication tokens and applies role-based permissions before processing protected operations.

Furniture photographs are stored privately using the Google Drive API.

The backend communicates with the FastAPI inference service to obtain furniture classification and condition assessment results, which are stored in PostgreSQL and presented through the frontend.

### Furniture Submission and AI Assessment

<div align="center">

<img src="Figures/ch4_seq_item_analysis.png" alt="Furniture Submission and AI Assessment Sequence Diagram" width="900">

</div>

### Partner Matching, Collection and Rewards

<div align="center">

<img src="Figures/ch4_seq_matching_collection.png" alt="Partner Matching and Collection Sequence Diagram" width="900">

</div>

---

## Software Testing and Evaluation

Software testing was conducted to evaluate the AI components and verify integration between selected frontend, backend, and database workflows.

<div align="center">

| AI Software Test Category | Tests Executed | Tests Passed |
|---|---:|---:|
| Fusion Tests | 80 | 80 |
| Pipeline Tests | 23 | 23 |
| **Total** | **103** | **103** |

</div>

Integration checks covered selected workflows across the three application interfaces:

- User registration and authentication.
- Furniture submission and AI assessment.
- Partner registration and preference management.
- Partner matching and collection operations.
- Administrative review and verification.
- Reward operations and demonstration voucher redemption.

Complete regression testing, large-scale real-world evaluation, multi-photo assessment accuracy, and end-to-end application latency remain unverified.

---

## Security and Privacy

Baddel incorporates security mechanisms designed to protect application records and personal information.

- Firebase Authentication and ID token verification.
- Role-based access control.
- Protected REST API endpoints.
- Restricted access to furniture and collection records.
- Private furniture image storage.
- Administrative verification of reward operations.
- Database constraints and parameterized queries.

Private credentials, database passwords, Firebase service account keys, and Google Drive OAuth tokens must not be committed to the public repository.

---

## Installation and Setup

### Prerequisites

| Software | Requirement |
|---|---|
| Flutter | Flutter SDK |
| Dart | Included with Flutter |
| Node.js | Node.js and npm |
| Python | Python 3.11 |
| PostgreSQL | PostgreSQL database server |
| Firebase | Authorized project configuration |
| Google Drive | Authorized API configuration |

### 1. Database Setup

Create a PostgreSQL database named `baddel`.

From the repository root, import the database schema and seed data:

```bash
psql -U postgres -d baddel -f Source-Code/Database/baddel_schema.sql
psql -U postgres -d baddel -f Source-Code/Database/baddel_seed_data.sql
```

### 2. Backend Setup

```bash
cd Source-Code/Backend
npm ci
```

Create a `.env` file using `.env.example` as a template.

Configure the PostgreSQL connection, Firebase Admin credentials, and Google Drive API authorization.

Start the backend:

```bash
node server.js
```

Backend URL:

```text
http://localhost:3000
```

### 3. AI Service Setup

Open a separate terminal from the repository root.

```bash
cd Source-Code/AI
python -m venv .venv
```

For Windows PowerShell:

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe scripts/verify_models.py
.\.venv\Scripts\python.exe -m uvicorn baddel_ai.api:app --host 127.0.0.1 --port 8000
```

AI service URL:

```text
http://127.0.0.1:8000
```

### 4. Frontend Setup

Open another terminal from the repository root.

```bash
cd Source-Code/Frontend
flutter pub get
flutter run -d chrome --web-port=8080
```

### Configuration Notes

- Keep the backend and AI service running while using the application.
- Configure authorized Firebase and Google Drive credentials separately.
- Initialize the administrator using an authorized Firebase account and its corresponding PostgreSQL administrator record.
- Pretrained model weights are required for AI inference.
- Use web port 8080 to satisfy the current backend CORS configuration.

Baddel is an academic prototype. Fresh-installation partner registration and matching issues remain under review.

---

## Sustainability Impact

Baddel encourages furniture reuse by providing an alternative to unnecessary furniture disposal.

The project aims to extend furniture lifecycles, encourage responsible consumption, and support participation in circular economy practices.

### Saudi Vision 2030

Baddel supports objectives related to environmental sustainability, digital transformation, and efficient resource utilization.

### United Nations Sustainable Development Goals

The project aligns with **SDG 12 — Responsible Consumption and Production**, particularly:

- **Target 12.2:** Sustainable management and efficient use of natural resources.
- **Target 12.5:** Waste prevention, reduction, recycling, and reuse.

Actual environmental impact remains subject to future real-world evaluation.

---

## Limitations

Although Baddel demonstrates the integration of deep learning with a functional furniture exchange system, several limitations remain:

- The current system supports only chairs, sofas, and tables.
- The furniture condition model evaluates visible damage rather than hidden structural damage or damage severity.
- Original image source independence and redistribution rights remain unverified.
- Prior test exposure limits confirmatory interpretation of condition assessment results.
- Image backgrounds, padding, and photographic characteristics may influence predictions.
- Knowledge distillation improvements vary across evaluation datasets.
- Furniture counting and multi-image assessment accuracy require further evaluation.
- The improved fully fine-tuned model has not yet been integrated into the deployed application.
- End-to-end performance and real-world environmental impact have not been measured.
- Large-scale usability and collection-partner evaluations remain necessary.

---

## Future Work

- Expand the supported furniture categories.
- Increase the diversity of furniture condition datasets.
- Collect additional photographs from documented independent sources.
- Establish independent annotation agreement and clearer dataset redistribution permissions.
- Improve model robustness across different lighting conditions, viewpoints, and backgrounds.
- Investigate padding-free controls and reduce potential visual shortcuts.
- Calibrate and evaluate the fully fine-tuned M7 condition model before deployment.
- Improve multi-photo assessment and furniture quantity estimation.
- Enhance partner matching and collection coordination.
- Expand collection partner coverage.
- Conduct larger-scale user and partner evaluations.
- Evaluate system scalability and environmental impact.
- Conduct a real-world pilot with furniture collection partners.

---

## Project Report

The complete academic report presents the research background, literature review, methodology, software requirements, system design, deep learning experiments, implementation, testing, and evaluation.

The updated IEEE paper presents the integration of furniture classification, efficient condition assessment, knowledge distillation, uncertainty-aware referral, and the sustainable furniture exchange application.

[View the Complete Project Report](Project-Report/) · [Watch the Video Demo](https://drive.google.com/file/d/1lIsk-20q8j7IQJz_rYYGOG68D11ltjK0/view?usp=sharing)

---

## Project Team

<div align="center">

**Afnan Kamel** &nbsp; · &nbsp; **Afrah Bashaddadah** &nbsp; · &nbsp; **Aya Mohammed**

**Supervised by:** Dr. Naila Marir and Dr. Mohammed Nauman

</div>

### Individual Contributions

| Team Member | Contributions |
|---|---|
| Afnan Kamel | Frontend development, backend development, database development, and report preparation. |
| Afrah Bashaddadah | Furniture classification model development; assistance with data collection, frontend development, and report preparation. |
| Aya Mohammed | Furniture condition assessment model development, dataset preparation, and assistance with frontend development. |

---

## AI-Use Statement

ChatGPT and Claude assisted with technical development, debugging, and report preparation. Google Gemini assisted with frontend development. The reported numerical results are obtained from the project experiments.

---

<div align="center">

### Effat University

College of Engineering · Department of Computer Science

CS4177 — Senior Project II | Fall 2026

Jeddah, Saudi Arabia

</div>

---

<div align="center">

<img src="Figures/logo.png" alt="Baddel" width="65">

**Give Furniture a Second Life.**

<sub>Artificial Intelligence · Sustainability · Circular Economy</sub>

<sub>© 2026 Baddel</sub>

</div>
