<div align="center">

<img src="Figures/logo.webp" alt="Baddel" width="220">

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

**Senior Capstone Project — Effat University**

2026

</div>

---

## Project Overview

Baddel (بدّل) is an AI-powered sustainable furniture exchange and reward system that encourages furniture reuse and reduces unnecessary disposal through computer vision, intelligent partner matching, coordinated collection, and verified rewards.

The platform connects individuals who wish to exchange unwanted furniture with eligible collection partners through an integrated application supervised by administrators.

By combining artificial intelligence with a structured reward system, Baddel aims to make sustainable furniture exchange more accessible, efficient, and rewarding.

The current implementation supports three furniture categories: **Chair, Sofa, and Table.**

---

## Project Objectives

- Promote furniture reuse and responsible consumption.
- Automate furniture detection and classification using deep learning.
- Assess visible furniture condition through computer vision.
- Connect furniture owners with eligible collection partners.
- Provide a verified points-based reward system.
- Encourage participation in circular economy practices.

---

## Application Features

Baddel provides three interconnected interfaces designed to support the complete furniture exchange process.

<div align="center">
<img src="Figures/ch4_role_interfaces_clean.png" alt="Baddel Application Interfaces" width="850">
</div>

### User

- Account registration and authentication.
- Furniture submission using multiple photographs.
- AI-powered furniture classification and condition assessment.
- Estimated reward points.
- Address and collection request management.
- Collection status tracking and notifications.
- Reward points and voucher redemption.

### Partner

- Company registration and partnership applications.
- Accepted furniture categories and condition preferences.
- Service area, transportation, and capacity management.
- Furniture matching and request acceptance.
- Collection scheduling and management.
- Physical furniture condition verification.

### Administrator

- Centralized administration dashboard.
- User and partner management.
- Partnership application review and approval.
- Manual review of uncertain AI assessments.
- Collection monitoring and final verification.
- Reward and voucher management.

---

## System Workflow

1. The user registers and submits photographs of unwanted furniture.
2. The AI service detects the furniture and identifies its category.
3. The condition assessment model evaluates visible damage.
4. The system estimates potential reward points.
5. Uncertain assessments are referred for administrative review.
6. The user submits a collection request.
7. The matching service identifies eligible collection partners.
8. A partner accepts the request and schedules collection.
9. The furniture is collected and physically verified.
10. The administrator completes final verification.
11. Approved reward points are credited to the user.
12. The user redeems points for available vouchers.

---

## System Architecture

Baddel follows a modular architecture that separates the frontend, backend, database, authentication, image storage, and AI inference service.

<div align="center">
<img src="Figures/baddel_final_architecture.png" alt="Baddel System Architecture" width="950">
<p><i>Overall Baddel System Architecture</i></p>
</div>

### Technology Stack

| Component | Technology | Responsibility |
|---|---|---|
| Frontend | Flutter, Dart | User, Partner, and Admin interfaces |
| Backend | Node.js, Express.js | REST APIs, validation, and business logic |
| Database | PostgreSQL | Relational data management |
| Authentication | Firebase Authentication | User identity and authentication |
| Authorization | Firebase Admin SDK | Token verification and protected access |
| Image Storage | Google Drive API | Furniture photograph storage |
| AI Service | Python, FastAPI | Deep learning inference |
| Deep Learning | PyTorch, Ultralytics | Model development and deployment |
| Furniture Recognition | YOLO11 | Furniture detection and classification |
| Condition Assessment | MobileNetV3-Large | Visible damage assessment |
| Teacher Model | DINOv2 and CLIP | Knowledge distillation |

---

## Artificial Intelligence

Baddel integrates a multi-stage AI pipeline that combines furniture detection, classification, condition assessment, and multi-image evidence processing.

### System 1 — Furniture Detection and Classification

The furniture recognition system uses YOLO11 to detect furniture and classify supported items into three categories:

- Chair
- Sofa
- Table

The detection component supports furniture localization and quantity-related validation.

<div align="center">
<img src="Figures/detection_example.png" alt="Furniture Detection Example" width="750">
<p><i>Furniture Detection and Recognition</i></p>
</div>

### System 2 — Furniture Condition Assessment

The condition assessment system uses a lightweight MobileNetV3-Large student model trained through knowledge distillation from a teacher model combining DINOv2 and CLIP features.

The model identifies two primary furniture conditions:

- **Good:** Furniture without significant visible damage.
- **Damaged:** Furniture displaying visible damage.

Uncertain predictions are referred for manual review.

The assessment focuses on visible photographic evidence rather than hidden structural damage or physical damage severity.

---

## Datasets

### Furniture Classification Dataset

The furniture classification dataset contains 10,500 labeled images distributed equally across three furniture categories.

| Category | Images |
|---|---:|
| Chair | 3,500 |
| Sofa | 3,500 |
| Table | 3,500 |
| **Total** | **10,500** |

### Dataset Split

| Subset | Images |
|---|---:|
| Training | 8,400 |
| Validation | 1,050 |
| Testing | 1,050 |

<div align="center">
<img src="Figures/dataset_counts_3class.png" alt="Furniture Dataset Distribution" width="700">
<p><i>Furniture Classification Dataset Distribution</i></p>
</div>

### Furniture Condition Dataset

The condition assessment dataset contains 1,500 labeled furniture images.

| Condition | Images |
|---|---:|
| Good | 749 |
| Damaged | 751 |
| **Total** | **1,500** |

<div align="center">
<img src="Figures/damage_split_distribution.png" alt="Condition Dataset Distribution" width="700">
<p><i>Furniture Condition Dataset Distribution</i></p>
</div>

Dataset preparation includes image cleaning, duplicate removal, label verification, and group-aware dataset splitting.

---

## Experimental Results

The developed models were evaluated using held-out test datasets.

<div align="center">

| Evaluation Metric | Result |
|---|---:|
| Furniture Classification Accuracy | **93.90%** |
| Furniture Classification Weighted F1 | **0.9391** |
| Furniture Condition Assessment Accuracy | **83.33%** |
| Condition Assessment AUROC | **0.9094** |
| Condition Assessment F1 | **0.8384** |
| Student Model Size | **11.54 MiB** |
| Student GPU Inference Latency | **8.63 ms** |
| Selective Condition Accuracy | **87.65%** |
| Selective Coverage | **76.58%** |

</div>

### Furniture Classification Results

<div align="center">
<img src="Figures/confusion_3class.png" alt="Furniture Classification Confusion Matrix" width="650">
<p><i>Furniture Classification Confusion Matrix</i></p>
</div>

### Furniture Condition Assessment Results

<div align="center">
<img src="Figures/damage_confusion_matrices.png" alt="Condition Assessment Confusion Matrices" width="850">
<p><i>Furniture Condition Assessment Confusion Matrices</i></p>
</div>

### Model Efficiency

Knowledge distillation supports the deployment of a lightweight student model while balancing predictive performance, model size, and inference latency.

<div align="center">
<img src="Figures/damage_size_latency.png" alt="Model Efficiency Comparison" width="850">
<p><i>Model Size and Inference Latency Comparison</i></p>
</div>

The reported results represent model-level performance on held-out test datasets. They do not represent measured end-to-end application accuracy or latency.

---

## Software Design

### Use Case Diagram

The use case diagram illustrates the interactions between the three main system actors: User, Partner, and Administrator.

<div align="center">
<img src="Figures/ch4_usecase_original.png" alt="Baddel Use Case Diagram" width="900">
</div>

### Database Design

Baddel uses PostgreSQL to manage application records and relationships across 19 relational tables.

The database supports account management, furniture submissions, AI assessments, partner applications, matching, collections, verification, rewards, vouchers, notifications, and support.

<div align="center">
<img src="Figures/baddel_postgres_erd.png" alt="Baddel Entity Relationship Diagram" width="950">
<p><i>PostgreSQL Entity Relationship Diagram</i></p>
</div>

### Furniture Submission and AI Analysis

<div align="center">
<img src="Figures/ch4_seq_item_analysis.png" alt="Furniture Submission Sequence Diagram" width="900">
</div>

### Partner Matching and Collection

<div align="center">
<img src="Figures/ch4_seq_matching_collection.png" alt="Matching and Collection Sequence Diagram" width="900">
</div>

---

## Application Development

### Frontend

The frontend is developed using Flutter and Dart, providing dedicated interfaces for users, partners, and administrators.

It communicates with the backend through authenticated REST API requests and presents furniture assessments, collection information, notifications, and reward operations.

### Backend

The backend is developed using Node.js and Express.js and manages the application's business logic, validation, authorization, database operations, partner matching, collection workflows, and reward processing.

It also coordinates communication between the frontend, PostgreSQL database, Firebase Authentication, Google Drive, and the AI inference service.

### Database

PostgreSQL provides structured relational storage for application records.

Database relationships and constraints support data consistency across the furniture exchange workflow.

### AI Integration

The AI models are deployed through a dedicated FastAPI service. The backend communicates with this service to obtain furniture classification and condition assessment results.

The results are stored in PostgreSQL and presented through the application interface.

---

## Security and Privacy

Baddel incorporates several security mechanisms:

- Firebase Authentication.
- Firebase ID token verification.
- Role-based authorization.
- Protected REST API endpoints.
- Restricted access to furniture and collection records.
- Private furniture image storage.
- Administrative verification of reward operations.

Sensitive configuration files, service account credentials, database passwords, and OAuth tokens are excluded from the public repository.

---

## Repository Structure

```text
Baddel/
│
├── Figures/
│   └── Logo, diagrams, graphs and screenshots
│
├── Project-Report/
│   └── Final academic project report
│
├── Source-Code/
│   ├── Frontend/
│   ├── Backend/
│   ├── Database/
│   └── AI/
│
└── README.md
```

---

## Installation and Setup

### Prerequisites

- Flutter SDK
- Dart SDK
- Node.js
- PostgreSQL
- Python 3.11
- Firebase project configuration
- Google Drive API authorization

### 1. Database Setup

Create a PostgreSQL database named `baddel`.

Import the database schema and seed data from the repository root:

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

Configure the PostgreSQL connection, authorized Firebase Admin credentials, and Google Drive API authorization.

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

- The backend and AI service must remain running while using the application.
- Authorized Firebase and Google Drive credentials must be configured separately.
- The administrator requires an authorized Firebase account and a corresponding PostgreSQL administrator record.
- Pretrained model weights are required for AI inference.
- Fresh-installation partner registration and matching issues remain under review.
- The application is an academic prototype rather than a production-ready deployment.

---

## Sustainability Impact

Baddel aims to support sustainable furniture reuse by encouraging individuals to exchange unwanted furniture rather than dispose of it.

### Saudi Vision 2030

The project supports objectives related to:

- Environmental sustainability.
- Digital transformation.
- Efficient resource utilization.
- Circular economy practices.

### United Nations Sustainable Development Goals

Baddel aligns with **SDG 12 — Responsible Consumption and Production**, particularly:

- Target 12.2: Sustainable management and efficient use of natural resources.
- Target 12.5: Waste prevention, reduction, recycling, and reuse.

Actual environmental impact and waste reduction remain subject to future real-world evaluation.

---

## Future Work

- Expand the supported furniture categories.
- Increase the diversity of furniture condition datasets.
- Improve model robustness under different lighting and background conditions.
- Expand collection partner coverage.
- Enhance automated matching and collection coordination.
- Conduct larger-scale user and partner evaluations.
- Evaluate system scalability and real-world environmental impact.

---

## Project Report

The complete academic report presents the research background, literature review, methodology, system requirements, software design, deep learning experiments, implementation, evaluation, and future work.

[View Project Report](Project-Report/)

---

## Academic Information

<div align="center">

**Effat University**

College of Engineering

Department of Computer Science

Senior Project II — CS4177

Fall 2026

Jeddah, Saudi Arabia

</div>

---

<div align="center">

<img src="Figures/logo.webp" alt="Baddel" width="100">

### Give Furniture a Second Life.

Artificial Intelligence · Sustainability · Circular Economy

**Baddel © 2026**

</div>
