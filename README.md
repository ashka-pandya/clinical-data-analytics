
# Clinical Data Analytics

A SQL-driven clinical data analytics and visualization project using MIMIC-IV electronic health records, Google BigQuery, and Python.

## Overview

This project combines two complementary clinical data analytics studies:

1. SQL-based cohort construction and comparative analysis of gynecologic malignancy admissions.
2. Temporal and event-level clinical data visualization across hospital and ICU encounters.

The project demonstrates the transformation of complex relational clinical data into interpretable analytical datasets and visualizations.

## Analytical Pipeline

```mermaid
flowchart TD
    A[MIMIC-IV Relational Tables] --> B[Google BigQuery]
    B --> C[SQL Cohort Construction]
    B --> D[Event-Level Data Processing]
    C --> E[Clinical Group Comparisons]
    D --> F[Temporal Feature Engineering]
    E --> G[Data Aggregation]
    F --> G
    G --> H[Python Analysis]
    H --> I[Statistical Summaries]
    H --> J[Static Visualizations]
    H --> K[Interactive Visualizations]
```

## Part I: SQL-Based Clinical Cohort Analysis

A retrospective analysis comparing hospital admissions associated with gynecologic malignancies.

### Cohort Overview

| Characteristic | Value |
|---|---:|
| Data source | MIMIC-IV v3.1 |
| Hospital admissions | 2,858 |
| Malignancy groups | 5 |
| Analytical SQL queries | 10 |

The cohort includes ovarian, endometrial, cervical, other uterine, and other gynecologic malignancies.

### Analytical Queries

| Query | Analysis |
|---|---|
| 1 | Cohort size and distribution |
| 2 | Age distribution |
| 3 | Race distribution |
| 4 | Hospital length of stay |
| 5 | Secondary diagnoses |
| 6 | Initial hemoglobin |
| 7 | Clinical procedures |
| 8 | ICU utilization |
| 9 | Thirty-day readmission |
| 10 | Final hospital outcomes |

### SQL Techniques

- Common table expressions (CTEs)
- Multi-table relational joins
- Conditional aggregation
- Window functions
- CASE-based cohort classification
- ICD diagnosis and procedure mapping
- Admission-level deduplication
- Temporal calculations
- Missing-data handling

## Part II: Clinical Data Visualization

This analysis investigates temporal and event-level patterns across clinical records, including laboratory results, medication starts, procedures, microbiology results, and ICU vital signs.

| Visualization | Technique | Analytical Focus |
|---|---|---|
| Laboratory abnormality | Slope chart | Changes in abnormal laboratory results between hospital days 0 and 7 |
| Medication initiation | Stacked area chart | Medication starts during the first hospital week |
| Procedure timing | Interval plot | Timing and variability of common hospital procedures |
| Microbiology resistance | Bubble matrix | Resistance patterns across organism-antibiotic combinations |
| ICU instability | Faceted line plots | Physiological instability during the first 24 ICU hours |

Both static and interactive visualizations are implemented using Matplotlib, Seaborn, and Plotly.

## Data Engineering Approach

- Identified relevant clinical event and dictionary tables.
- Joined records using admission and ICU encounter relationships.
- Converted event timestamps into relative hospital-day and ICU-hour variables.
- Aggregated clinical events in BigQuery before visualization.
- Exported compact analytical datasets for Python-based processing.
- Used consistent clinical labels and visualization-specific data transformations.

## Technologies

| Category | Technologies |
|---|---|
| Programming | Python, SQL |
| Data Engineering | Google BigQuery, MIMIC-IV |
| Data Processing | pandas, NumPy |
| Data Visualization | Matplotlib, Seaborn, Plotly |
| Experimentation | Jupyter Notebook, Google Colab |

## Limitations

- The analysis is observational and retrospective.
- Diagnosis-based cohort construction depends on coding quality and completeness.
- Clinical measurements and procedures reflect differences in care practices and patient characteristics.
- Aggregate patterns do not establish individual patient trajectories or causal relationships.
- Findings may not generalize to other healthcare institutions.

## Data Access and Privacy

This project uses credentialed MIMIC-IV v3.1 clinical data.

Access to the underlying data requires appropriate PhysioNet credentialing and acceptance of the applicable data use agreement.

Raw patient records and patient-level derived datasets are not included in this repository.

MIMIC-IV:
https://physionet.org/content/mimiciv/3.1/


## Repository Structure

```text
clinical-data-analytics/
├── README.md
├── .gitignore
├── requirements.txt
├── clinical_data_visualization.ipynb
└── sql/
    ├── cohort_analysis.sql
    └── visualization_query_notes.md
```

## Getting Started

Clone the repository:

```bash
git clone https://github.com/ashka-pandya/clinical-data-analytics.git
cd clinical-data-analytics
pip install -r requirements.txt
```

### SQL Analysis

The cohort analysis script contains ten analytical queriesreconstructed from the original project presentation.

Run the script in an authorized Google BigQuery environmentwith approved MIMIC-IV access.

### Visualization

Open `clinical_data_visualization.ipynb` in Google Colab.

Prepare the required aggregate CSV inputs privately usingthe methodology described in `sql/visualization_query_notes.md`.

### Reproducibility Note

The reconstructed cohort SQL has not been re-executed againstthe credentialed dataset. The original visualization extractionqueries and CSV exports are not included.

Reported findings reflect the original academic analysis.


## Disclaimer

This project is intended for academic research and educational purposes. The analyses are descriptive and are not intended to support individual clinical decisions.

---

Developed as part of the MS in Artificial Intelligence program at The University of Texas at Austin.
