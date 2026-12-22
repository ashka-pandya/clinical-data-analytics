-- GoogleSQL / BigQuery
-- Reconstructed from the ten A2 MIMIC SQL presentation queries.
-- Repeated cohort CTEs are factored into a temporary table for readability.
-- Not re-executed against MIMIC-IV; results must be verified by an authorized user.
-- Run as a single script in an authorized project. Querying may incur charges.
-- Temporary patient-level intermediate data must remain in the credentialed environment.
-- Review aggregate output for disclosure risk before publishing.

CREATE TEMP TABLE cancer_cohort AS
WITH diagnosis_matches AS (
  SELECT DISTINCT dx.subject_id, dx.hadm_id, dx.seq_num,
    TRIM(d.long_title) AS diagnosis_title,
    CASE
      WHEN UPPER(d.long_title) LIKE '%OVARY%' THEN 'Ovarian malignancy'
      WHEN UPPER(d.long_title) LIKE '%ENDOMETRI%' THEN 'Endometrial malignancy'
      WHEN UPPER(d.long_title) LIKE '%CERVIX UTERI%' THEN 'Cervical malignancy'
      WHEN UPPER(d.long_title) LIKE '%UTERUS%' OR UPPER(d.long_title) LIKE '%UTERINE%' THEN 'Other uterine malignancy'
      WHEN UPPER(d.long_title) LIKE '%VULVA%' OR UPPER(d.long_title) LIKE '%VAGINA%' THEN 'Other gynecologic malignancy'
    END AS cancer_group
  FROM `physionet-data.mimiciv_3_1_hosp.diagnoses_icd` dx
  JOIN `physionet-data.mimiciv_3_1_hosp.d_icd_diagnoses` d
    ON dx.icd_code = d.icd_code AND dx.icd_version = d.icd_version
  WHERE STARTS_WITH(UPPER(TRIM(d.long_title)), 'MALIGNANT NEOPLASM')
), ranked_admissions AS (
  SELECT *, ROW_NUMBER() OVER (
    PARTITION BY hadm_id ORDER BY CASE WHEN seq_num = 1 THEN 0 ELSE 1 END,
    seq_num, cancer_group) AS category_rank
  FROM diagnosis_matches
  WHERE cancer_group IS NOT NULL
)
SELECT subject_id, hadm_id, cancer_group
FROM ranked_admissions WHERE category_rank = 1;

-- 1. Cohort size and distribution
SELECT c.cancer_group, COUNT(DISTINCT c.subject_id) AS patient_count,
  COUNT(DISTINCT c.hadm_id) AS admission_count,
  ROUND(SAFE_DIVIDE(COUNT(DISTINCT c.hadm_id), COUNT(DISTINCT c.subject_id)), 2) AS admissions_per_patient,
  ROUND(100 * SAFE_DIVIDE(COUNT(DISTINCT c.hadm_id),
    SUM(COUNT(DISTINCT c.hadm_id)) OVER ()), 1) AS percent_of_admissions
FROM cancer_cohort c
JOIN `physionet-data.mimiciv_3_1_hosp.admissions` a USING (subject_id, hadm_id)
GROUP BY c.cancer_group ORDER BY admission_count DESC;

-- 2. Age distribution
WITH admission_ages AS (
  SELECT c.*, p.anchor_age + EXTRACT(YEAR FROM a.admittime) - p.anchor_year AS age_at_admission
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.admissions` a USING (subject_id, hadm_id)
  JOIN `physionet-data.mimiciv_3_1_hosp.patients` p USING (subject_id)
  WHERE a.admittime IS NOT NULL AND p.anchor_age IS NOT NULL AND p.anchor_year IS NOT NULL
)
