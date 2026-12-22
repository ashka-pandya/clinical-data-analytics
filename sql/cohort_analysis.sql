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
SELECT cancer_group, COUNT(DISTINCT subject_id) AS patient_count,
  COUNT(DISTINCT hadm_id) AS admission_count, ROUND(AVG(age_at_admission),1) AS average_age,
  MIN(age_at_admission) AS minimum_age, MAX(age_at_admission) AS maximum_age,
  APPROX_QUANTILES(age_at_admission,100)[OFFSET(50)] AS median_age
FROM admission_ages WHERE age_at_admission >= 18
GROUP BY cancer_group ORDER BY average_age DESC;

-- 3. Race distribution (recorded race, grouped for descriptive analysis)
WITH race_groups AS (
  SELECT c.*, CASE
    WHEN UPPER(TRIM(a.race)) LIKE '%WHITE%' THEN 'White'
    WHEN UPPER(TRIM(a.race)) LIKE '%BLACK%' OR UPPER(TRIM(a.race)) LIKE '%AFRICAN%' THEN 'Black or African American'
    WHEN UPPER(TRIM(a.race)) LIKE '%ASIAN%' THEN 'Asian'
    WHEN UPPER(TRIM(a.race)) LIKE '%HISPANIC%' OR UPPER(TRIM(a.race)) LIKE '%LATINO%' THEN 'Hispanic or Latino'
    WHEN a.race IS NULL OR UPPER(TRIM(a.race)) IN ('UNKNOWN','UNABLE TO OBTAIN','PATIENT DECLINED TO ANSWER') THEN 'Unknown or not reported'
    ELSE 'Other' END AS race_group
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.admissions` a USING (subject_id, hadm_id)
)
SELECT cancer_group, race_group, COUNT(DISTINCT hadm_id) AS admission_count,
  ROUND(100 * SAFE_DIVIDE(COUNT(DISTINCT hadm_id),
    SUM(COUNT(DISTINCT hadm_id)) OVER (PARTITION BY cancer_group)),1) AS percent_within_cancer_group
FROM race_groups GROUP BY cancer_group, race_group ORDER BY cancer_group, admission_count DESC;

-- 4. Length of stay
WITH hospital_stays AS (
  SELECT c.*, DATETIME_DIFF(a.dischtime,a.admittime,HOUR)/24.0 AS length_of_stay_days
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.admissions` a USING (subject_id, hadm_id)
  WHERE a.admittime IS NOT NULL AND a.dischtime IS NOT NULL AND a.dischtime >= a.admittime
)
SELECT cancer_group, COUNT(DISTINCT hadm_id) AS admission_count,
  ROUND(AVG(length_of_stay_days),1) AS average_length_of_stay_days,
  ROUND(APPROX_QUANTILES(length_of_stay_days,100)[OFFSET(50)],1) AS median_length_of_stay_days,
  ROUND(MIN(length_of_stay_days),1) AS minimum_length_of_stay_days,
  ROUND(MAX(length_of_stay_days),1) AS maximum_length_of_stay_days
FROM hospital_stays WHERE length_of_stay_days >= 0
GROUP BY cancer_group ORDER BY average_length_of_stay_days DESC;

-- 5. Secondary diagnoses, excluding qualifying gynecologic malignancy diagnoses
WITH secondary_diagnosis_counts AS (
  SELECT c.cancer_group, d2.icd_code, d2.icd_version, TRIM(dd.long_title) AS secondary_diagnosis,
    COUNT(DISTINCT c.hadm_id) AS admission_count
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.diagnoses_icd` d2 USING (subject_id, hadm_id)
  JOIN `physionet-data.mimiciv_3_1_hosp.d_icd_diagnoses` dd
    ON d2.icd_code = dd.icd_code AND d2.icd_version = dd.icd_version
  WHERE d2.seq_num > 1 AND NOT (
    STARTS_WITH(UPPER(TRIM(dd.long_title)),'MALIGNANT NEOPLASM') AND (
      UPPER(dd.long_title) LIKE '%OVARY%' OR UPPER(dd.long_title) LIKE '%ENDOMETRI%'
      OR UPPER(dd.long_title) LIKE '%CERVIX UTERI%' OR UPPER(dd.long_title) LIKE '%UTERUS%'
      OR UPPER(dd.long_title) LIKE '%UTERINE%' OR UPPER(dd.long_title) LIKE '%VULVA%'
      OR UPPER(dd.long_title) LIKE '%VAGINA%'))
  GROUP BY c.cancer_group, d2.icd_code, d2.icd_version, secondary_diagnosis
), ranked AS (
  SELECT *, DENSE_RANK() OVER (PARTITION BY cancer_group ORDER BY admission_count DESC) AS diagnosis_rank
  FROM secondary_diagnosis_counts
)
SELECT cancer_group, diagnosis_rank, icd_code, icd_version, secondary_diagnosis, admission_count
FROM ranked WHERE diagnosis_rank <= 5 ORDER BY cancer_group, diagnosis_rank, admission_count DESC;

-- 6. Initial hemoglobin (earliest valid recorded blood hemoglobin assigned to admission)
WITH hemoglobin_results AS (
  SELECT c.subject_id, c.hadm_id, le.valuenum AS hemoglobin_g_dl,
    ROW_NUMBER() OVER (PARTITION BY c.hadm_id ORDER BY le.charttime, le.labevent_id) AS result_rank
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.labevents` le USING (subject_id, hadm_id)
  JOIN `physionet-data.mimiciv_3_1_hosp.d_labitems` dl ON le.itemid = dl.itemid
  WHERE UPPER(TRIM(dl.label)) = 'HEMOGLOBIN' AND UPPER(TRIM(dl.fluid)) = 'BLOOD'
    AND le.valuenum BETWEEN 3 AND 25
), first_hemoglobin AS (
  SELECT subject_id, hadm_id, hemoglobin_g_dl FROM hemoglobin_results WHERE result_rank = 1
)
SELECT c.cancer_group, COUNT(DISTINCT c.hadm_id) AS total_admissions,
  COUNT(DISTINCT fh.hadm_id) AS admissions_with_hemoglobin,
  ROUND(100 * SAFE_DIVIDE(COUNT(DISTINCT fh.hadm_id), COUNT(DISTINCT c.hadm_id)),1) AS measurement_coverage_percent,
  ROUND(AVG(fh.hemoglobin_g_dl),1) AS average_initial_hemoglobin,
  ROUND(APPROX_QUANTILES(fh.hemoglobin_g_dl,100)[OFFSET(50)],1) AS median_initial_hemoglobin,
  COUNTIF(fh.hemoglobin_g_dl < 12.0) AS admissions_below_12,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(fh.hemoglobin_g_dl < 12.0),COUNT(fh.hemoglobin_g_dl)),1) AS percent_below_12
FROM cancer_cohort c LEFT JOIN first_hemoglobin fh
  ON c.subject_id = fh.subject_id AND c.hadm_id = fh.hadm_id
WHERE c.hadm_id IS NOT NULL
GROUP BY c.cancer_group ORDER BY percent_below_12 DESC;

-- 7. Most frequently documented procedures
WITH procedure_counts AS (
  SELECT c.cancer_group, p.icd_code, p.icd_version, TRIM(dp.long_title) AS procedure_name,
    COUNT(DISTINCT c.hadm_id) AS admission_count
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.procedures_icd` p USING (subject_id, hadm_id)
  JOIN `physionet-data.mimiciv_3_1_hosp.d_icd_procedures` dp
    ON p.icd_code = dp.icd_code AND p.icd_version = dp.icd_version
  WHERE p.icd_code IS NOT NULL AND TRIM(dp.long_title) != ''
  GROUP BY c.cancer_group, p.icd_code, p.icd_version, procedure_name
), ranked AS (
  SELECT *, DENSE_RANK() OVER (PARTITION BY cancer_group ORDER BY admission_count DESC) AS procedure_rank
  FROM procedure_counts
)
SELECT cancer_group, procedure_rank, icd_code, icd_version, procedure_name, admission_count
FROM ranked WHERE procedure_rank <= 5
ORDER BY cancer_group, procedure_rank, admission_count DESC, procedure_name;

-- 8. ICU utilization
WITH icu_by_admission AS (
  SELECT c.subject_id, c.hadm_id, c.cancer_group, COUNT(DISTINCT i.stay_id) AS number_of_icu_stays,
    SUM(i.los) AS total_icu_days
  FROM cancer_cohort c LEFT JOIN `physionet-data.mimiciv_3_1_icu.icustays` i
    USING (subject_id, hadm_id)
  WHERE c.hadm_id IS NOT NULL
  GROUP BY c.subject_id, c.hadm_id, c.cancer_group
)
SELECT cancer_group, COUNT(DISTINCT hadm_id) AS total_admissions,
  COUNTIF(number_of_icu_stays > 0) AS admissions_with_icu_stay,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(number_of_icu_stays > 0),COUNT(DISTINCT hadm_id)),1) AS icu_utilization_percent,
  ROUND(AVG(IF(number_of_icu_stays > 0,total_icu_days,NULL)),1) AS average_icu_days_among_icu_admissions,
  ROUND(APPROX_QUANTILES(IF(number_of_icu_stays > 0,total_icu_days,NULL),100 IGNORE NULLS)[OFFSET(50)],1) AS median_icu_days_among_icu_admissions
FROM icu_by_admission WHERE total_icu_days IS NULL OR total_icu_days >= 0
GROUP BY cancer_group ORDER BY icu_utilization_percent DESC;

-- 9. Thirty-day readmission (observed next hospital admission, not necessarily complete follow-up)
WITH complete_admission_history AS (
  SELECT subject_id, hadm_id, admittime, dischtime, hospital_expire_flag,
    LEAD(hadm_id) OVER (PARTITION BY subject_id ORDER BY admittime, hadm_id) AS next_hadm_id,
    LEAD(admittime) OVER (PARTITION BY subject_id ORDER BY admittime, hadm_id) AS next_admittime
  FROM `physionet-data.mimiciv_3_1_hosp.admissions`
  WHERE admittime IS NOT NULL
), readmission_records AS (
  SELECT c.*, DATETIME_DIFF(a.next_admittime,a.dischtime,HOUR)/24.0 AS days_to_next_admission,
    IF(DATETIME_DIFF(a.next_admittime,a.dischtime,HOUR) BETWEEN 1 AND 30*24,1,0) AS readmitted_within_30_days
  FROM cancer_cohort c JOIN complete_admission_history a USING (subject_id, hadm_id)
  WHERE a.dischtime IS NOT NULL AND a.hospital_expire_flag = 0
)
SELECT cancer_group, COUNT(DISTINCT hadm_id) AS eligible_discharges,
  COUNTIF(readmitted_within_30_days = 1) AS readmissions_within_30_days,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(readmitted_within_30_days = 1),COUNT(DISTINCT hadm_id)),1) AS readmission_rate_percent,
  ROUND(AVG(IF(readmitted_within_30_days = 1,days_to_next_admission,NULL)),1) AS average_days_to_readmission,
  ROUND(APPROX_QUANTILES(IF(readmitted_within_30_days = 1,days_to_next_admission,NULL),100 IGNORE NULLS)[OFFSET(50)],1) AS median_days_to_readmission
FROM readmission_records WHERE hadm_id IS NOT NULL
GROUP BY cancer_group ORDER BY readmission_rate_percent DESC;

-- 10. Final hospital outcomes
WITH icu_by_admission AS (
  SELECT c.subject_id, c.hadm_id, COUNT(DISTINCT i.stay_id) AS number_of_icu_stays
  FROM cancer_cohort c LEFT JOIN `physionet-data.mimiciv_3_1_icu.icustays` i USING (subject_id,hadm_id)
  WHERE c.hadm_id IS NOT NULL GROUP BY c.subject_id,c.hadm_id
), admission_outcomes AS (
  SELECT c.*, a.hospital_expire_flag,
    p.anchor_age + EXTRACT(YEAR FROM a.admittime) - p.anchor_year AS age_at_admission,
    DATETIME_DIFF(a.dischtime,a.admittime,HOUR)/24.0 AS length_of_stay_days,
    IF(COALESCE(i.number_of_icu_stays,0)>0,1,0) AS had_icu_stay
  FROM cancer_cohort c
  JOIN `physionet-data.mimiciv_3_1_hosp.admissions` a USING (subject_id,hadm_id)
  JOIN `physionet-data.mimiciv_3_1_hosp.patients` p USING (subject_id)
  LEFT JOIN icu_by_admission i ON c.subject_id=i.subject_id AND c.hadm_id=i.hadm_id
  WHERE a.admittime IS NOT NULL AND a.dischtime IS NOT NULL AND a.dischtime >= a.admittime
    AND p.anchor_age IS NOT NULL AND p.anchor_year IS NOT NULL
)
SELECT cancer_group, COUNT(DISTINCT hadm_id) AS total_admissions,
  SUM(hospital_expire_flag) AS in_hospital_deaths,
  ROUND(100 * SAFE_DIVIDE(SUM(hospital_expire_flag),COUNT(DISTINCT hadm_id)),1) AS in_hospital_mortality_percent,
  ROUND(100 * SAFE_DIVIDE(SUM(had_icu_stay),COUNT(DISTINCT hadm_id)),1) AS icu_utilization_percent,
  ROUND(AVG(length_of_stay_days),1) AS average_length_of_stay_days,
  ROUND(AVG(age_at_admission),1) AS average_age_at_admission
FROM admission_outcomes WHERE age_at_admission >= 18 AND length_of_stay_days >= 0
GROUP BY cancer_group ORDER BY in_hospital_mortality_percent DESC, cancer_group;
