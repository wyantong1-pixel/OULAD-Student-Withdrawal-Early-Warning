/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   05 - VALIDATION & QA
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   A. STUDENT COURSE BASE
   ============================================================ */

SELECT
    COUNT(*) AS rows_total,

    COUNT(DISTINCT CONCAT_WS(
        '|',
        code_module,
        code_presentation,
        id_student
    )) AS unique_grain

FROM student_course_base;


/* ============================================================
   B. VLE WEEK TABLE GRAIN
   ============================================================ */

SELECT
    code_module,
    code_presentation,
    id_student,
    week_no,
    activity_type,

    COUNT(*) AS row_count

FROM vle_week_activity

GROUP BY
    code_module,
    code_presentation,
    id_student,
    week_no,
    activity_type

HAVING COUNT(*) > 1

LIMIT 20;

/* Expected: 0 rows */


/* ============================================================
   C. ACTIVITY TYPES
   ============================================================ */

SELECT
    activity_type,
    COUNT(*) AS cnt

FROM activity_type_list

GROUP BY activity_type;

/*
Expected:
forumng    1
homepage   1
oucontent  1
resource   1
subpage    1
*/


/* ============================================================
   D. RELATIVE-WEEK RANGE
   ============================================================ */

SELECT
    MIN(relative_week)
        AS min_relative_week,

    MAX(relative_week)
        AS max_relative_week,

    COUNT(*) AS total_rows,

    SUM(relative_week > 0)
        AS positive_week_rows

FROM stage_c_relative_activity_full;

/*
Expected:
min = -23
max = 0
positive_week_rows = 0
*/


/* ============================================================
   E. FIVE ACTIVITY TYPES PER STUDENT-WEEK
   ============================================================ */

SELECT
    code_module,
    code_presentation,
    id_student,
    withdraw_week,
    relative_week,

    COUNT(*) AS row_count,

    COUNT(DISTINCT activity_type)
        AS type_count

FROM stage_c_relative_activity_full

GROUP BY
    code_module,
    code_presentation,
    id_student,
    withdraw_week,
    relative_week

HAVING COUNT(*) <> 5
    OR COUNT(DISTINCT activity_type) <> 5

LIMIT 20;

/* Expected: 0 rows */


/* ============================================================
   F. RELATIVE-WEEK CONTINUITY
   ============================================================ */

SELECT
    code_module,
    code_presentation,
    id_student,
    withdraw_week,

    COUNT(DISTINCT relative_week)
        AS actual_weeks,

    MIN(relative_week)
        AS min_relative_week,

    MAX(relative_week)
        AS max_relative_week

FROM stage_c_relative_activity_full

GROUP BY
    code_module,
    code_presentation,
    id_student,
    withdraw_week

HAVING
    MAX(relative_week) <> 0

    OR COUNT(DISTINCT relative_week)
       <> MAX(relative_week)
          - MIN(relative_week)
          + 1

LIMIT 20;

/* Expected: 0 rows */


/* ============================================================
   G. VLE METRIC CONSISTENCY
   ============================================================ */

SELECT
    COUNT(*) AS bad_rows

FROM stage_c_relative_activity_full

WHERE clicks < 0

   OR active_days < 0

   OR active_days > 7

   OR (
       active_days = 0
       AND clicks <> 0
   )

   OR (
       active_days > 0
       AND clicks = 0
   )

   OR (
       active_days > 0
       AND ABS(
           clicks_per_active_day
           - clicks * 1.0 / active_days
       ) > 0.000001
   );

/* Expected: bad_rows = 0 */


/* ============================================================
   H. SOURCE RECONCILIATION
   ============================================================ */

SELECT
    COUNT(*) AS mismatch_rows

FROM stage_c_relative_activity_full f

JOIN vle_week_activity v
    ON f.code_module = v.code_module
   AND f.code_presentation = v.code_presentation
   AND f.id_student = v.id_student
   AND f.week_no = v.week_no
   AND f.activity_type = v.activity_type

WHERE
    f.clicks <> v.clicks

    OR f.active_days <> v.active_days

    OR ABS(
        f.clicks_per_active_day
        - v.clicks_per_active_day
    ) > 0.000001;

/* Expected: mismatch_rows = 0 */


/* ============================================================
   I. VLE GAP WEEK COVERAGE
   ============================================================ */

SELECT
    MIN(week_no)
        AS min_week,

    MAX(week_no)
        AS max_week,

    COUNT(DISTINCT week_no)
        AS week_count

FROM vle_weekly_gap_summary;

/*
Expected:
1
35
35
*/


/* ============================================================
   J. LATE-WEEK SAMPLE INSTABILITY
   ============================================================ */

SELECT *
FROM vle_weekly_gap_summary

WHERE week_no >= 34

ORDER BY
    week_no,
    activity_type;

/*
Week 35 was excluded from Power BI trend visuals due to very
small Stage C samples and unstable mean gaps.
*/


/* ============================================================
   K. ASSESSMENT MATCH CANDIDATE DISTRIBUTION
   ============================================================ */

SELECT
    stage_student,
    id_assessment,

    COUNT(*) AS candidate_count,

    AVG(normal_score)
        AS avg_normal_score,

    STDDEV_POP(normal_score)
        AS std_normal_score

FROM benchmark_gap_candidates

GROUP BY
    stage_student,
    id_assessment

LIMIT 100;


/* ============================================================
   L. ASSESSMENT MATCHED NORMAL COUNT
   ============================================================ */

SELECT
    matched_normal_count,

    COUNT(*) AS record_count

FROM benchmark_gap_matched

GROUP BY matched_normal_count

ORDER BY matched_normal_count;


/* ============================================================
   M. ASSESSMENT DAILY SCORE GAP
   ============================================================ */

SELECT
    days_before_withdraw,

    COUNT(*) AS stage_record_count,

    AVG(score_gap)
        AS avg_score_gap,

    STDDEV_POP(score_gap)
        AS std_score_gap

FROM benchmark_gap_matched

GROUP BY days_before_withdraw

ORDER BY days_before_withdraw;


/* ============================================================
   N. STUDENTS ELIGIBLE FOR TREND ESTIMATION
   ============================================================ */

SELECT
    COUNT(*) AS trend_students,

    SUM(gap_trend_slope > 0)
        AS worsening_students,

    SUM(gap_trend_slope < 0)
        AS improving_students

FROM assessment_student_trend;


/*
Current dashboard result:

trend_students      = 2000
worsening_students  = 1294
improving_students  = 706

worsening rate      = 64.7%
*/


/* ============================================================
   O. FINAL POWER BI TABLES
   ============================================================ */

SELECT *
FROM stage_c_summary
ORDER BY
    relative_week,
    activity_type;


SELECT *
FROM vle_weekly_gap_summary
WHERE week_no < 35
ORDER BY
    week_no,
    activity_type;


SELECT *
FROM assessment_period_summary
ORDER BY period_order;


SELECT *
FROM assessment_trend_summary;