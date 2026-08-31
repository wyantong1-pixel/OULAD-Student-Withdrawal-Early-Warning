/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   09 - WEEK-4 PREDICTION FEATURES

   Purpose:
   1. Create the baseline profile feature table.
   2. Aggregate VLE behavior observed during course days 0-27.
   3. Apply a Week-4 landmark so every included student is still
      enrolled when the prediction is made.
   4. Add optional Week 1-4 trend features for model comparison.

   Prediction point:
   End of course day 27 (four completed course weeks).

   Eligible population:
   - registered on or before course day 0; and
   - not withdrawn on or before course day 27.

   Target:
   Withdrawal after the Week-4 prediction point.

   Leakage control:
   All behavioral features use only course days 0-27.

   Prerequisites:
   Run 01_data_preparation.sql,
       02_vle_decline_analysis.sql, and
       06_student_profile_base.sql first.
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   1. PROFILE-ONLY MODEL TABLE
   ============================================================ */

DROP TABLE IF EXISTS student_model_profile;

CREATE TABLE student_model_profile AS
SELECT
    id_student,
    code_module,
    code_presentation,
    gender,
    region,
    highest_education,
    imd_band,
    age_band,
    num_of_prev_attempts,
    studied_credits,
    disability,
    is_withdrawn

FROM student_profile_base;


CREATE INDEX idx_model_student
ON student_model_profile (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   2. WEEK 1-4 VLE TOTALS

   vle_week_activity contains the five activity types used by
   the project's VLE analysis. Summing across them reproduces
   the feature definition used in the final model results.
   ============================================================ */

DROP TABLE IF EXISTS student_vle_week4;

CREATE TABLE student_vle_week4 AS
SELECT
    id_student,
    code_module,
    code_presentation,

    SUM(clicks) AS week4_total_clicks,
    COUNT(DISTINCT week_no) AS week4_active_weeks

FROM vle_week_activity

WHERE week_no BETWEEN 1 AND 4

GROUP BY
    id_student,
    code_module,
    code_presentation;


CREATE INDEX idx_student_vle_week4
ON student_vle_week4 (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   3. WEEKLY CLICK FEATURES
   ============================================================ */

DROP TABLE IF EXISTS student_week4_clicks;

CREATE TABLE student_week4_clicks AS
SELECT
    p.id_student,
    p.code_module,
    p.code_presentation,

    COALESCE(SUM(
        CASE WHEN v.week_no = 1 THEN v.clicks ELSE 0 END
    ), 0) AS week1_clicks,

    COALESCE(SUM(
        CASE WHEN v.week_no = 2 THEN v.clicks ELSE 0 END
    ), 0) AS week2_clicks,

    COALESCE(SUM(
        CASE WHEN v.week_no = 3 THEN v.clicks ELSE 0 END
    ), 0) AS week3_clicks,

    COALESCE(SUM(
        CASE WHEN v.week_no = 4 THEN v.clicks ELSE 0 END
    ), 0) AS week4_clicks

FROM student_model_profile p

LEFT JOIN vle_week_activity v
    ON p.id_student = v.id_student
   AND p.code_module = v.code_module
   AND p.code_presentation = v.code_presentation
   AND v.week_no BETWEEN 1 AND 4

GROUP BY
    p.id_student,
    p.code_module,
    p.code_presentation;


CREATE INDEX idx_student_week4_clicks
ON student_week4_clicks (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   4. DISTINCT ACTIVE DAYS DURING DAYS 0-27

   This is calculated from raw studentvle so a calendar day is
   counted once even when several activity types were used.
   ============================================================ */

DROP TABLE IF EXISTS student_week4_active_days;

CREATE TABLE student_week4_active_days AS
SELECT
    p.id_student,
    p.code_module,
    p.code_presentation,

    COUNT(DISTINCT sv.date) AS week4_distinct_active_days

FROM student_model_profile p

LEFT JOIN studentvle sv
    ON p.id_student = sv.id_student
   AND p.code_module = sv.code_module
   AND p.code_presentation = sv.code_presentation
   AND sv.date BETWEEN 0 AND 27

GROUP BY
    p.id_student,
    p.code_module,
    p.code_presentation;


CREATE INDEX idx_student_week4_active_days
ON student_week4_active_days (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   5. PROFILE + WEEK 1-4 VLE FEATURES
   ============================================================ */

DROP TABLE IF EXISTS student_model_final_week4;

CREATE TABLE student_model_final_week4 AS
SELECT
    p.id_student,
    p.code_module,
    p.code_presentation,

    /* Baseline profile */
    p.gender,
    p.region,
    p.highest_education,
    p.imd_band,
    p.age_band,
    p.num_of_prev_attempts,
    p.studied_credits,
    p.disability,

    /* Early VLE behavior */
    COALESCE(w.week1_clicks, 0) AS week1_clicks,
    COALESCE(v.week4_total_clicks, 0) AS week4_total_clicks,

    COALESCE(a.week4_distinct_active_days, 0)
        AS week4_distinct_active_days,

    COALESCE(v.week4_active_weeks, 0)
        AS week4_active_weeks,

    4 - COALESCE(v.week4_active_weeks, 0)
        AS week4_zero_activity_weeks,

    CAST(
        CASE
            WHEN COALESCE(a.week4_distinct_active_days, 0) > 0
            THEN COALESCE(v.week4_total_clicks, 0) * 1.0
                 / a.week4_distinct_active_days
            ELSE 0
        END
        AS DECIMAL(18,4)
    ) AS week4_clicks_per_active_day,

    /* Outcome */
    p.is_withdrawn

FROM student_model_profile p

LEFT JOIN student_vle_week4 v
    ON p.id_student = v.id_student
   AND p.code_module = v.code_module
   AND p.code_presentation = v.code_presentation

LEFT JOIN student_week4_active_days a
    ON p.id_student = a.id_student
   AND p.code_module = a.code_module
   AND p.code_presentation = a.code_presentation

LEFT JOIN student_week4_clicks w
    ON p.id_student = w.id_student
   AND p.code_module = w.code_module
   AND p.code_presentation = w.code_presentation;


CREATE INDEX idx_student_model_final_week4
ON student_model_final_week4 (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   6. WEEK-4 LANDMARK POPULATION

   Students who registered late or withdrew by day 27 are not
   eligible for a prediction made at the end of Week 4.
   ============================================================ */

DROP TABLE IF EXISTS student_model_week4_landmark_final;

CREATE TABLE student_model_week4_landmark_final AS
SELECT
    m.*

FROM student_model_final_week4 m

JOIN student_course_base sc
    ON m.id_student = sc.id_student
   AND m.code_module = sc.code_module
   AND m.code_presentation = sc.code_presentation

WHERE sc.date_registration <= 0
  AND (
        sc.date_unregistration IS NULL
        OR sc.date_unregistration > 27
      );


CREATE INDEX idx_student_model_week4_landmark
ON student_model_week4_landmark_final (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   7. OPTIONAL WEEK 1-4 TREND FEATURES

   These features support the Profile + VLE + Trend comparison.
   They are retained even though the final results showed only
   marginal improvement over Profile + Week 1-4 VLE.
   ============================================================ */

DROP TABLE IF EXISTS student_week4_trend_features;

CREATE TABLE student_week4_trend_features AS
SELECT
    id_student,
    code_module,
    code_presentation,

    SUM(CASE WHEN week_no = 1 THEN clicks ELSE 0 END)
        AS week1_clicks,

    SUM(CASE WHEN week_no = 2 THEN clicks ELSE 0 END)
        AS week2_clicks,

    SUM(CASE WHEN week_no = 3 THEN clicks ELSE 0 END)
        AS week3_clicks,

    SUM(CASE WHEN week_no = 4 THEN clicks ELSE 0 END)
        AS week4_clicks,

    SUM(CASE WHEN week_no = 1 THEN active_days ELSE 0 END)
        AS week1_active_days,

    SUM(CASE WHEN week_no = 2 THEN active_days ELSE 0 END)
        AS week2_active_days,

    SUM(CASE WHEN week_no = 3 THEN active_days ELSE 0 END)
        AS week3_active_days,

    SUM(CASE WHEN week_no = 4 THEN active_days ELSE 0 END)
        AS week4_active_days

FROM vle_week_activity

WHERE week_no BETWEEN 1 AND 4

GROUP BY
    id_student,
    code_module,
    code_presentation;


CREATE INDEX idx_student_week4_trend_features
ON student_week4_trend_features (
    code_module,
    code_presentation,
    id_student
);


DROP TABLE IF EXISTS student_week4_trend_features_final;

CREATE TABLE student_week4_trend_features_final AS
SELECT
    *,

    (week3_clicks + week4_clicks)
    - (week1_clicks + week2_clicks)
        AS week4_click_change,

    (week3_active_days + week4_active_days)
    - (week1_active_days + week2_active_days)
        AS week4_active_day_change,

    (
        -1.5 * week1_clicks
        -0.5 * week2_clicks
        +0.5 * week3_clicks
        +1.5 * week4_clicks
    ) / 5.0 AS week4_click_slope

FROM student_week4_trend_features;


CREATE INDEX idx_student_week4_trend_final
ON student_week4_trend_features_final (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   8. PROFILE + VLE + TREND MODEL TABLE
   ============================================================ */

DROP TABLE IF EXISTS student_model_week4_trend;

CREATE TABLE student_model_week4_trend AS
SELECT
    m.*,

    COALESCE(t.week4_click_change, 0)
        AS week4_click_change,

    COALESCE(t.week4_active_day_change, 0)
        AS week4_active_day_change,

    COALESCE(t.week4_click_slope, 0)
        AS week4_click_slope

FROM student_model_week4_landmark_final m

LEFT JOIN student_week4_trend_features_final t
    ON m.id_student = t.id_student
   AND m.code_module = t.code_module
   AND m.code_presentation = t.code_presentation;


CREATE INDEX idx_student_model_week4_trend
ON student_model_week4_trend (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   9. VALIDATION
   ============================================================ */


/* A. Quantify records excluded by the Week-4 landmark. */

SELECT
    COUNT(*) AS total_enrollments,

    SUM(date_registration > 0)
        AS late_registrations,

    ROUND(
        100.0 * SUM(date_registration > 0) / COUNT(*),
        2
    ) AS late_registration_pct,

    SUM(
        date_unregistration IS NOT NULL
        AND date_unregistration <= 27
    ) AS withdrawn_by_week4,

    ROUND(
        100.0 * SUM(
            date_unregistration IS NOT NULL
            AND date_unregistration <= 27
        ) / COUNT(*),
        2
    ) AS withdrawn_by_week4_pct

FROM student_course_base;


/* B. Confirm one row per eligible enrolment and target rate. */

SELECT
    COUNT(*) AS rows_total,

    COUNT(DISTINCT CONCAT_WS(
        '|',
        code_module,
        code_presentation,
        id_student
    )) AS unique_enrollments,

    SUM(is_withdrawn = 1) AS future_withdrawn,
    SUM(is_withdrawn = 0) AS future_non_withdrawn,

    ROUND(
        100.0 * SUM(is_withdrawn = 1) / COUNT(*),
        2
    ) AS future_withdrawal_rate

FROM student_model_week4_landmark_final;

/* Expected: rows_total = unique_enrollments */


/* C. Validate Week-4 feature ranges and missing values. */

SELECT
    SUM(imd_band IS NULL OR TRIM(imd_band) = '')
        AS imd_missing,

    SUM(week4_active_weeks + week4_zero_activity_weeks <> 4)
        AS invalid_week_count,

    MIN(week4_distinct_active_days) AS min_active_days,
    MAX(week4_distinct_active_days) AS max_active_days,
    MIN(week4_active_weeks) AS min_active_weeks,
    MAX(week4_active_weeks) AS max_active_weeks,
    MIN(week4_zero_activity_weeks) AS min_zero_weeks,
    MAX(week4_zero_activity_weeks) AS max_zero_weeks

FROM student_model_week4_landmark_final;


/* D. Compare Week 1-4 VLE behavior by future outcome. */

SELECT
    is_withdrawn,
    COUNT(*) AS students,
    ROUND(AVG(week1_clicks), 2) AS avg_week1_clicks,
    ROUND(AVG(week4_total_clicks), 2) AS avg_total_clicks,

    ROUND(AVG(week4_distinct_active_days), 2)
        AS avg_distinct_active_days,

    ROUND(AVG(week4_active_weeks), 2)
        AS avg_active_weeks,

    ROUND(AVG(week4_zero_activity_weeks), 2)
        AS avg_zero_activity_weeks,

    ROUND(AVG(week4_clicks_per_active_day), 2)
        AS avg_clicks_per_active_day

FROM student_model_week4_landmark_final

GROUP BY is_withdrawn;


/* E. Confirm trend-table grain and target rate. */

SELECT
    COUNT(*) AS rows_total,

    COUNT(DISTINCT CONCAT_WS(
        '|',
        code_module,
        code_presentation,
        id_student
    )) AS unique_enrollments,

    SUM(is_withdrawn = 1) AS future_withdrawn,

    ROUND(
        100.0 * SUM(is_withdrawn = 1) / COUNT(*),
        2
    ) AS future_withdrawal_rate

FROM student_model_week4_trend;

/* Expected: rows_total = unique_enrollments */


/* F. Review trend features by future outcome. */

SELECT
    is_withdrawn,
    COUNT(*) AS students,

    ROUND(AVG(week4_click_change), 2)
        AS avg_click_change,

    ROUND(AVG(week4_active_day_change), 2)
        AS avg_active_day_change,

    ROUND(AVG(week4_click_slope), 2)
        AS avg_click_slope,

    ROUND(
        100.0 * AVG(week4_click_slope < 0),
        2
    ) AS negative_click_slope_pct

FROM student_model_week4_trend

GROUP BY is_withdrawn;
