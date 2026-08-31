/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   06 - STUDENT BASELINE PROFILE

   Purpose:
   Create the shared enrolment-level profile table used by the
   profile-adjusted benchmark analyses and Week-4 prediction.

   Grain:
   module × presentation × student

   Leakage control:
   Only registration information and pre-existing student
   characteristics are included. VLE behavior and assessment
   performance are excluded.

   Prerequisite:
   Run 01_data_preparation.sql first.
   ============================================================ */

USE oulad_user_behavior_analysis;


DROP TABLE IF EXISTS student_profile_base;

CREATE TABLE student_profile_base AS
SELECT
    sc.code_module,
    sc.code_presentation,
    sc.id_student,

    /* Registration and outcome */
    sc.date_registration,
    sc.date_unregistration,
    sc.final_result,

    CASE
        WHEN sc.final_result = 'Withdrawn' THEN 1
        ELSE 0
    END AS is_withdrawn,

    /* Baseline student characteristics */
    si.gender,
    si.region,
    si.highest_education,
    COALESCE(NULLIF(TRIM(si.imd_band), ''), 'Unknown') AS imd_band,
    si.age_band,
    si.num_of_prev_attempts,
    si.studied_credits,
    si.disability,

    /* Reusable profile groups for benchmark matching */
    CASE
        WHEN si.num_of_prev_attempts IS NULL THEN 'Unknown'
        WHEN si.num_of_prev_attempts = 0 THEN '0'
        WHEN si.num_of_prev_attempts = 1 THEN '1'
        WHEN si.num_of_prev_attempts = 2 THEN '2'
        ELSE '3+'
    END AS previous_attempts_group,

    CASE
        WHEN si.studied_credits IS NULL THEN 'Unknown'
        WHEN si.studied_credits <= 30 THEN '0-30'
        WHEN si.studied_credits <= 60 THEN '31-60'
        WHEN si.studied_credits <= 90 THEN '61-90'
        WHEN si.studied_credits <= 120 THEN '91-120'
        ELSE '120+'
    END AS studied_credits_group

FROM student_course_base sc

LEFT JOIN studentinfo si
    ON sc.code_module = si.code_module
   AND sc.code_presentation = si.code_presentation
   AND sc.id_student = si.id_student;


CREATE INDEX idx_student_profile_grain
ON student_profile_base (
    code_module,
    code_presentation,
    id_student
);


CREATE INDEX idx_student_profile_benchmark
ON student_profile_base (
    code_module,
    code_presentation,
    highest_education,
    studied_credits_group,
    disability,
    is_withdrawn
);


/* ============================================================
   VALIDATION
   ============================================================ */


/* A. Confirm one row per enrolment. */

SELECT
    COUNT(*) AS rows_total,

    COUNT(DISTINCT CONCAT_WS(
        '|',
        code_module,
        code_presentation,
        id_student
    )) AS unique_grain

FROM student_profile_base;

/* Expected: rows_total = unique_grain */


/* B. Confirm target distribution. */

SELECT
    final_result,
    is_withdrawn,
    COUNT(*) AS student_count,
    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS student_pct

FROM student_profile_base

GROUP BY
    final_result,
    is_withdrawn

ORDER BY student_count DESC;


/* C. Check missing values in required modeling fields. */

SELECT
    COUNT(*) AS rows_total,

    SUM(gender IS NULL OR TRIM(gender) = '')
        AS gender_missing,

    SUM(region IS NULL OR TRIM(region) = '')
        AS region_missing,

    SUM(highest_education IS NULL OR TRIM(highest_education) = '')
        AS education_missing,

    SUM(imd_band = 'Unknown')
        AS imd_unknown,

    SUM(age_band IS NULL OR TRIM(age_band) = '')
        AS age_missing,

    SUM(num_of_prev_attempts IS NULL)
        AS attempts_missing,

    SUM(studied_credits IS NULL)
        AS credits_missing,

    SUM(disability IS NULL OR TRIM(disability) = '')
        AS disability_missing,

    SUM(final_result IS NULL OR TRIM(final_result) = '')
        AS outcome_missing

FROM student_profile_base;


/* D. Validate derived profile groups. */

SELECT
    previous_attempts_group,
    COUNT(*) AS student_count

FROM student_profile_base

GROUP BY previous_attempts_group

ORDER BY
    CASE previous_attempts_group
        WHEN '0' THEN 1
        WHEN '1' THEN 2
        WHEN '2' THEN 3
        WHEN '3+' THEN 4
        ELSE 5
    END;


SELECT
    studied_credits_group,
    COUNT(*) AS student_count

FROM student_profile_base

GROUP BY studied_credits_group

ORDER BY
    CASE studied_credits_group
        WHEN '0-30' THEN 1
        WHEN '31-60' THEN 2
        WHEN '61-90' THEN 3
        WHEN '91-120' THEN 4
        WHEN '120+' THEN 5
        ELSE 6
    END;
