# Visualization extraction methodology

The original five BigQuery extraction statements were not retained. This document records the methodology from the original A1 presentation and the input schemas required by the original visualization notebook; it does not claim to reproduce the original SQL or exact variable selection.

All extractions must occur in an authorized MIMIC-IV v3.1 environment. The notebook reads aggregated CSV inputs prepared privately, not raw clinical records. Review aggregates for disclosure risk before distribution.

| CSV filename | Columns used by notebook | Source tables and processing |
|---|---|---|
| lab_abnormality.csv | lab_label, hospital_day, percent_abnormal (fraction in [0,1]) | Join labevents, d_labitems, admissions; align charttime to admittime; group selected lab tests by hospital day and compute fraction of results flagged abnormal. Plot compares days 0 and 7. |
| medication_starts_heatmap.csv | drug, hospital_day, medication_starts | Join prescriptions to admissions; compute relative hospital day of prescription start; count starts by drug and hospital day 0–7. |
| procedure_timing_summary.csv | procedure_name, admissions_with_procedure (or total_procedures), q1_day, median_day, q3_day | Join procedures_icd, d_icd_procedures, admissions; compute first procedure day per admission and procedure; report distinct admission counts and quartiles by selected procedure. |
| microbiology_resistance_matrix.csv | org_name, ab_name, total_tests, percent_resistant (fraction in [0,1]) | Group microbiologyevents by organism and antibiotic among susceptibility results; count tests and calculate proportion resistant. |
| icu_vitals_abnormal_24hr.csv | vital_label, icu_hour, percent_outside_range (fraction in [0,1]) | Join chartevents, d_items, icustays; align charttime to ICU intime and aggregate selected vital measurements during first 24 hours; compute fraction outside chosen ranges. |

Exact variable lists, susceptibility denominator definitions, vital sign threshold values and some filtering details are not recoverable from the slide deck alone. Reconstructed extraction queries would require explicit selection of these details and validation against the original results. No new queries were executed for this reconstruction.
