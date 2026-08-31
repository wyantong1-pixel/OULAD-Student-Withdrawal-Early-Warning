/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   08 - PROFILE-ADJUSTED VLE BENCHMARK

   Purpose:
   1. Build weekly VLE baselines for non-withdrawn students.
   2. Reweight those baselines to match the profile composition
      of withdrawn students who were still enrolled each week.
   3. Compare observed withdrawn-student activity with the
      profile-adjusted expected normal activity.
   4. Produce vle_gap_v2 for Power BI.

   Profile adjustment:
   module × presentation × course week × highest education
   × studied credits group

   Gap:
   Observed withdrawn-student activity
   - profile-adjusted expected normal activity

   Negative gap = lower engagement among withdrawn students.

   Prerequisites:
   Run 01_data_preparation.sql,
       02_vle_decline_analysis.sql, and
       06_student_profile_base.sql first.
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   1. COURSE-WEEK GRID

   Week numbers are limited by each presentation's duration.
   The analysis is capped at 30 course weeks.
   ============================================================ */

DROP TABLE IF EXISTS course_week;

CREATE TABLE course_week AS
WITH RECURSIVE week_numbers AS (
    SELECT 1 AS week_no

    UNION ALL

    SELECT week_no + 1
    FROM week_numbers
    WHERE week_no < 30
)
SELECT
    c.code_module,
    c.code_presentation,
    w.week_no

FROM courses c

JOIN week_numbers w
    ON w.week_no <= CEIL(c.module_presentation_length / 7.0);


CREATE INDEX idx_course_week
ON course_week (
    code_module,
    code_presentation,
    week_no
);


/* ============================================================
   2. NON-WITHDRAWN STUDENTS AVAILABLE EACH WEEK

   Denominator includes eligible students whether or not they
   recorded VLE activity during the week.
   ============================================================ */

DROP TABLE IF EXISTS normal_profile_week_count;

CREATE TABLE normal_profile_week_count AS
SELECT
    cw.code_module,
    cw.code_presentation,
    cw.week_no,
    p.highest_education,
    p.studied_credits_group,

    COUNT(*) AS normal_student_count

FROM course_week cw

JOIN student_course_base sc
    ON cw.code_module = sc.code_module
   AND cw.code_presentation = sc.code_presentation

JOIN student_profile_base p
    ON sc.id_student = p.id_student
   AND sc.code_module = p.code_module
   AND sc.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 0
  AND sc.date_registration <= (cw.week_no * 7 - 1)

GROUP BY
    cw.code_module,
    cw.code_presentation,
    cw.week_no,
    p.highest_education,
    p.studied_credits_group;


CREATE INDEX idx_normal_profile_week
ON normal_profile_week_count (
    code_module,
    code_presentation,
    week_no,
    highest_education,
    studied_credits_group
);


/* ============================================================
   3. NON-WITHDRAWN VLE ACTIVITY BY PROFILE
   ============================================================ */

DROP TABLE IF EXISTS normal_profile_vle_activity;

CREATE TABLE normal_profile_vle_activity AS
SELECT
    v.code_module,
    v.code_presentation,
    v.week_no,
    v.activity_type,
    p.highest_education,
    p.studied_credits_group,

    COUNT(DISTINCT v.id_student) AS active_student_count,
    SUM(v.active_days) AS total_active_days,
    SUM(v.clicks) AS total_clicks

FROM vle_week_activity v

JOIN student_profile_base p
    ON v.id_student = p.id_student
   AND v.code_module = p.code_module
   AND v.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 0
  AND v.week_no BETWEEN 1 AND 30

GROUP BY
    v.code_module,
    v.code_presentation,
    v.week_no,
    v.activity_type,
    p.highest_education,
    p.studied_credits_group;


CREATE INDEX idx_normal_profile_vle_activity
ON normal_profile_vle_activity (
    code_module,
    code_presentation,
    week_no,
    activity_type,
    highest_education,
    studied_credits_group
);


/* ============================================================
   4. COMPLETE NON-WITHDRAWN PROFILE BASELINE

   The complete grid retains zero-activity profile groups.
   Metrics use all eligible students as the denominator.
   ============================================================ */

DROP TABLE IF EXISTS normal_vle_profile_baseline_v2;

CREATE TABLE normal_vle_profile_baseline_v2 AS
SELECT
    w.code_module,
    w.code_presentation,
    w.week_no,
    a.activity_type,
    w.highest_education,
    w.studied_credits_group,
    w.normal_student_count,

    COALESCE(v.active_student_count, 0)
        AS active_student_count,

    COALESCE(v.total_active_days, 0)
        AS total_active_days,

    COALESCE(v.total_clicks, 0)
        AS total_clicks,

    COALESCE(v.active_student_count, 0) * 1.0
        / NULLIF(w.normal_student_count, 0)
        AS normal_active_student_rate,

    COALESCE(v.total_active_days, 0) * 1.0
        / NULLIF(w.normal_student_count, 0)
        AS normal_avg_active_days,

    COALESCE(v.total_clicks, 0) * 1.0
        / NULLIF(w.normal_student_count, 0)
        AS normal_avg_clicks

FROM normal_profile_week_count w

CROSS JOIN activity_type_list a

LEFT JOIN normal_profile_vle_activity v
    ON w.code_module = v.code_module
   AND w.code_presentation = v.code_presentation
   AND w.week_no = v.week_no
   AND a.activity_type = v.activity_type
   AND w.highest_education = v.highest_education
   AND w.studied_credits_group = v.studied_credits_group;


CREATE INDEX idx_normal_vle_profile_v2
ON normal_vle_profile_baseline_v2 (
    code_module,
    code_presentation,
    week_no,
    activity_type,
    highest_education,
    studied_credits_group
);


/* ============================================================
   5. WITHDRAWN STUDENTS STILL ENROLLED EACH WEEK

   A student is included when registered by the end of the week
   and not withdrawn before the start of that week.
   ============================================================ */

DROP TABLE IF EXISTS withdrawn_profile_week_count;

CREATE TABLE withdrawn_profile_week_count AS
SELECT
    cw.code_module,
    cw.code_presentation,
    cw.week_no,
    p.highest_education,
    p.studied_credits_group,

    COUNT(*) AS withdrawn_student_count

FROM course_week cw

JOIN student_course_base sc
    ON cw.code_module = sc.code_module
   AND cw.code_presentation = sc.code_presentation

JOIN student_profile_base p
    ON sc.id_student = p.id_student
   AND sc.code_module = p.code_module
   AND sc.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 1
  AND sc.date_registration <= (cw.week_no * 7 - 1)
  AND sc.date_unregistration IS NOT NULL
  AND sc.date_unregistration >= ((cw.week_no - 1) * 7)

GROUP BY
    cw.code_module,
    cw.code_presentation,
    cw.week_no,
    p.highest_education,
    p.studied_credits_group;


CREATE INDEX idx_withdrawn_profile_week
ON withdrawn_profile_week_count (
    code_module,
    code_presentation,
    week_no,
    highest_education,
    studied_credits_group
);


/* ============================================================
   6. WEEK-SPECIFIC WITHDRAWN PROFILE WEIGHTS
   ============================================================ */

DROP TABLE IF EXISTS withdrawn_profile_weights;

CREATE TABLE withdrawn_profile_weights AS
SELECT
    w.*,

    CAST(w.withdrawn_student_count AS DECIMAL(18,6))
    / NULLIF(
        SUM(w.withdrawn_student_count) OVER (
            PARTITION BY
                w.code_module,
                w.code_presentation,
                w.week_no
        ),
        0
    ) AS profile_weight

FROM withdrawn_profile_week_count w;


CREATE INDEX idx_withdrawn_profile_weights
ON withdrawn_profile_weights (
    code_module,
    code_presentation,
    week_no,
    highest_education,
    studied_credits_group
);


/* ============================================================
   7. PROFILE-ADJUSTED EXPECTED NORMAL VLE ACTIVITY

   Expected normal activity is the weighted average of normal
   profile baselines using that week's withdrawn-student profile
   composition. matched_weight records benchmark coverage.
   ============================================================ */

DROP TABLE IF EXISTS vle_expected_normal_v2;

CREATE TABLE vle_expected_normal_v2 AS
SELECT
    w.code_module,
    w.code_presentation,
    w.week_no,
    a.activity_type,

    SUM(
        CASE
            WHEN n.normal_student_count IS NOT NULL
            THEN w.profile_weight
            ELSE 0
        END
    ) AS matched_weight,

    SUM(
        CASE
            WHEN n.normal_student_count IS NOT NULL
            THEN w.profile_weight * n.normal_active_student_rate
            ELSE 0
        END
    )
    / NULLIF(
        SUM(
            CASE
                WHEN n.normal_student_count IS NOT NULL
                THEN w.profile_weight
                ELSE 0
            END
        ),
        0
    ) AS expected_normal_active_student_rate,

    SUM(
        CASE
            WHEN n.normal_student_count IS NOT NULL
            THEN w.profile_weight * n.normal_avg_active_days
            ELSE 0
        END
    )
    / NULLIF(
        SUM(
            CASE
                WHEN n.normal_student_count IS NOT NULL
                THEN w.profile_weight
                ELSE 0
            END
        ),
        0
    ) AS expected_normal_avg_active_days,

    SUM(
        CASE
            WHEN n.normal_student_count IS NOT NULL
            THEN w.profile_weight * n.normal_avg_clicks
            ELSE 0
        END
    )
    / NULLIF(
        SUM(
            CASE
                WHEN n.normal_student_count IS NOT NULL
                THEN w.profile_weight
                ELSE 0
            END
        ),
        0
    ) AS expected_normal_avg_clicks

FROM withdrawn_profile_weights w

CROSS JOIN activity_type_list a

LEFT JOIN normal_vle_profile_baseline_v2 n
    ON w.code_module = n.code_module
   AND w.code_presentation = n.code_presentation
   AND w.week_no = n.week_no
   AND a.activity_type = n.activity_type
   AND w.highest_education = n.highest_education
   AND w.studied_credits_group = n.studied_credits_group

GROUP BY
    w.code_module,
    w.code_presentation,
    w.week_no,
    a.activity_type;


CREATE INDEX idx_vle_expected_normal_v2
ON vle_expected_normal_v2 (
    code_module,
    code_presentation,
    week_no,
    activity_type
);


/* ============================================================
   8. OBSERVED WITHDRAWN-STUDENT VLE ACTIVITY
   ============================================================ */

DROP TABLE IF EXISTS withdrawn_vle_activity_v2;

CREATE TABLE withdrawn_vle_activity_v2 AS
SELECT
    v.code_module,
    v.code_presentation,
    v.week_no,
    v.activity_type,

    COUNT(DISTINCT v.id_student) AS active_student_count,
    SUM(v.active_days) AS total_active_days,
    SUM(v.clicks) AS total_clicks

FROM vle_week_activity v

JOIN student_course_base sc
    ON v.id_student = sc.id_student
   AND v.code_module = sc.code_module
   AND v.code_presentation = sc.code_presentation

WHERE sc.final_result = 'Withdrawn'
  AND v.week_no BETWEEN 1 AND 30
  AND sc.date_unregistration IS NOT NULL
  AND sc.date_unregistration >= ((v.week_no - 1) * 7)

GROUP BY
    v.code_module,
    v.code_presentation,
    v.week_no,
    v.activity_type;


CREATE INDEX idx_withdrawn_vle_activity_v2
ON withdrawn_vle_activity_v2 (
    code_module,
    code_presentation,
    week_no,
    activity_type
);


/* ============================================================
   9. TOTAL WITHDRAWN-STUDENT DENOMINATOR BY WEEK
   ============================================================ */

DROP TABLE IF EXISTS withdrawn_week_total;

CREATE TABLE withdrawn_week_total AS
SELECT
    code_module,
    code_presentation,
    week_no,
    SUM(withdrawn_student_count) AS withdrawn_student_count

FROM withdrawn_profile_week_count

GROUP BY
    code_module,
    code_presentation,
    week_no;


CREATE INDEX idx_withdrawn_week_total
ON withdrawn_week_total (
    code_module,
    code_presentation,
    week_no
);


/* ============================================================
   10. FINAL PROFILE-ADJUSTED VLE GAP
   ============================================================ */

DROP TABLE IF EXISTS vle_gap_v2;

CREATE TABLE vle_gap_v2 AS
SELECT
    e.code_module,
    e.code_presentation,
    e.week_no,
    e.activity_type,
    w.withdrawn_student_count,

    COALESCE(a.active_student_count, 0) * 1.0
        / NULLIF(w.withdrawn_student_count, 0)
        AS withdrawn_active_student_rate,

    COALESCE(a.total_active_days, 0) * 1.0
        / NULLIF(w.withdrawn_student_count, 0)
        AS withdrawn_avg_active_days,

    COALESCE(a.total_clicks, 0) * 1.0
        / NULLIF(w.withdrawn_student_count, 0)
        AS withdrawn_avg_clicks,

    e.expected_normal_active_student_rate,
    e.expected_normal_avg_active_days,
    e.expected_normal_avg_clicks,
    e.matched_weight,

    (
        COALESCE(a.active_student_count, 0) * 1.0
        / NULLIF(w.withdrawn_student_count, 0)
    ) - e.expected_normal_active_student_rate
        AS active_student_rate_gap,

    (
        COALESCE(a.total_active_days, 0) * 1.0
        / NULLIF(w.withdrawn_student_count, 0)
    ) - e.expected_normal_avg_active_days
        AS active_days_gap,

    (
        COALESCE(a.total_clicks, 0) * 1.0
        / NULLIF(w.withdrawn_student_count, 0)
    ) - e.expected_normal_avg_clicks
        AS clicks_gap

FROM vle_expected_normal_v2 e

JOIN withdrawn_week_total w
    ON e.code_module = w.code_module
   AND e.code_presentation = w.code_presentation
   AND e.week_no = w.week_no

LEFT JOIN withdrawn_vle_activity_v2 a
    ON e.code_module = a.code_module
   AND e.code_presentation = a.code_presentation
   AND e.week_no = a.week_no
   AND e.activity_type = a.activity_type;


CREATE INDEX idx_vle_gap_v2
ON vle_gap_v2 (
    code_module,
    code_presentation,
    week_no,
    activity_type
);


/* ============================================================
   11. VALIDATION
   ============================================================ */


/* A. Final-table completeness and benchmark coverage. */

SELECT
    COUNT(*) AS rows_total,
    SUM(withdrawn_avg_clicks IS NULL) AS missing_actual_clicks,
    SUM(expected_normal_avg_clicks IS NULL) AS missing_expected_clicks,
    SUM(clicks_gap IS NULL) AS missing_click_gap,
    SUM(active_days_gap IS NULL) AS missing_active_days_gap,
    ROUND(AVG(matched_weight), 4) AS avg_matched_weight,
    ROUND(MIN(matched_weight), 4) AS min_matched_weight

FROM vle_gap_v2;


/* B. Profile weights should sum to one per course week. */

SELECT
    code_module,
    code_presentation,
    week_no,
    SUM(profile_weight) AS weight_sum

FROM withdrawn_profile_weights

GROUP BY
    code_module,
    code_presentation,
    week_no

HAVING ABS(SUM(profile_weight) - 1) > 0.0001;

/* Expected: 0 rows */


/* C. Active-student rates must remain between zero and one. */

SELECT *
FROM vle_gap_v2
WHERE withdrawn_active_student_rate < 0
   OR withdrawn_active_student_rate > 1;

/* Expected: 0 rows */


/* D. Overall adjusted gaps used in the dashboard. */

SELECT
    ROUND(AVG(clicks_gap), 4)
        AS adjusted_avg_click_gap,

    ROUND(AVG(active_days_gap), 4)
        AS adjusted_avg_active_days_gap,

    ROUND(AVG(active_student_rate_gap), 4)
        AS adjusted_avg_active_rate_gap,

    ROUND(AVG(withdrawn_avg_clicks), 4)
        AS withdrawn_avg_clicks,

    ROUND(AVG(expected_normal_avg_clicks), 4)
        AS expected_normal_avg_clicks,

    ROUND(AVG(withdrawn_avg_active_days), 4)
        AS withdrawn_avg_active_days,

    ROUND(AVG(expected_normal_avg_active_days), 4)
        AS expected_normal_avg_active_days

FROM vle_gap_v2;


/* E. Adjusted gaps by activity type. */

SELECT
    activity_type,
    COUNT(*) AS course_week_count,

    ROUND(AVG(clicks_gap), 4)
        AS adjusted_click_gap,

    ROUND(AVG(active_days_gap), 4)
        AS adjusted_active_days_gap,

    ROUND(AVG(active_student_rate_gap), 4)
        AS adjusted_active_rate_gap

FROM vle_gap_v2

GROUP BY activity_type

ORDER BY adjusted_click_gap;


/* F. Adjusted gaps by course week. */

SELECT
    week_no,

    ROUND(AVG(clicks_gap), 4)
        AS adjusted_click_gap,

    ROUND(AVG(active_days_gap), 4)
        AS adjusted_active_days_gap,

    ROUND(AVG(active_student_rate_gap), 4)
        AS adjusted_active_rate_gap,

    SUM(withdrawn_student_count)
        AS withdrawn_sample

FROM vle_gap_v2

GROUP BY week_no

ORDER BY week_no;
