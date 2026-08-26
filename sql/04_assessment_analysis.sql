/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   04 - ASSESSMENT PERFORMANCE ANALYSIS
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   1. ASSESSMENT BEHAVIOR BASE
   ============================================================ */

DROP TABLE IF EXISTS assessment_behavior_base;

CREATE TABLE assessment_behavior_base AS
SELECT
    a.id_student,
    a.id_assessment,
    a.date_submitted,
    a.score,

    b.code_module,
    b.code_presentation,

    c.date_registration,
    c.date_unregistration,
    c.final_result,

    a.date_submitted - c.date_registration
        AS submit_day,

    CASE
        WHEN c.final_result = 'Withdrawn'
         AND c.date_unregistration IS NOT NULL
         AND a.date_submitted <= c.date_unregistration
        THEN 1
        ELSE 0
    END AS is_stage_c_before_withdraw

FROM studentassessment a

LEFT JOIN assessments b
    ON a.id_assessment = b.id_assessment

LEFT JOIN student_course_base c
    ON a.id_student = c.id_student
   AND b.code_module = c.code_module
   AND b.code_presentation = c.code_presentation

WHERE a.is_banked = 0;


CREATE INDEX idx_assessment_match
ON assessment_behavior_base (
    is_stage_c_before_withdraw,
    code_module,
    code_presentation,
    id_assessment,
    submit_day
);


/* ============================================================
   2. BENCHMARK MATCHING CANDIDATES

   Match:
   - same module
   - same presentation
   - same assessment
   - normal submission within ±14 days
   ============================================================ */

DROP TABLE IF EXISTS benchmark_gap_candidates;

CREATE TABLE benchmark_gap_candidates AS
SELECT
    s.id_student
        AS stage_student,

    s.id_assessment,

    s.score
        AS stage_score,

    n.id_student
        AS normal_student,

    n.score
        AS normal_score,

    s.date_registration,
    s.date_unregistration,

    s.date_unregistration - s.date_submitted
        AS days_before_withdraw,

    s.submit_day
        AS stage_submit_day,

    n.submit_day
        AS normal_submit_day,

    ABS(
        s.submit_day - n.submit_day
    ) AS day_gap

FROM assessment_behavior_base s

JOIN assessment_behavior_base n
    ON s.code_module = n.code_module
   AND s.code_presentation = n.code_presentation
   AND s.id_assessment = n.id_assessment
   AND n.submit_day BETWEEN
       s.submit_day - 14
       AND s.submit_day + 14

WHERE s.is_stage_c_before_withdraw = 1

/* Preserves the version used for the current dashboard. */
AND n.is_stage_c_before_withdraw = 0;


/* ============================================================
   IMPORTANT METHODOLOGICAL NOTE

   n.is_stage_c_before_withdraw = 0 is the original version
   used to generate the current Power BI results.

   Before final publication, consider validating the stricter:

       AND n.final_result <> 'Withdrawn'

   definition for a pure non-withdrawn benchmark.

   Re-running with the stricter definition may change the
   dashboard values and therefore requires full QA.
   ============================================================ */


/* ============================================================
   3. NEAREST BENCHMARK MATCH
   ============================================================ */

DROP TABLE IF EXISTS benchmark_gap_matched;

CREATE TABLE benchmark_gap_matched AS

WITH min_gap AS (

    SELECT
        stage_student,
        id_assessment,

        MIN(day_gap)
            AS min_day_gap

    FROM benchmark_gap_candidates

    GROUP BY
        stage_student,
        id_assessment
)

SELECT
    c.stage_student,
    c.id_assessment,

    MAX(c.stage_score)
        AS stage_score,

    MAX(c.days_before_withdraw)
        AS days_before_withdraw,

    MAX(c.stage_submit_day)
        AS stage_submit_day,

    MAX(m.min_day_gap)
        AS min_day_gap,

    COUNT(*)
        AS matched_normal_count,

    AVG(c.normal_score)
        AS benchmark_score,

    MAX(c.stage_score)
        - AVG(c.normal_score)
        AS score_gap

FROM benchmark_gap_candidates c

JOIN min_gap m
    ON c.stage_student = m.stage_student
   AND c.id_assessment = m.id_assessment
   AND c.day_gap = m.min_day_gap

GROUP BY
    c.stage_student,
    c.id_assessment;


/* ============================================================
   4. STUDENT-LEVEL SCORE-GAP TREND

   score_gap =
   stage score - benchmark score

   days_before_withdraw decreases toward withdrawal.

   Positive slope therefore indicates worsening performance
   as withdrawal approaches.
   ============================================================ */

DROP TABLE IF EXISTS assessment_student_trend;

CREATE TABLE assessment_student_trend AS
SELECT
    stage_student,

    COUNT(*)
        AS assessment_count,

    MIN(days_before_withdraw)
        AS nearest_day,

    MAX(days_before_withdraw)
        AS farthest_day,

    (
        AVG(days_before_withdraw * score_gap)
        - AVG(days_before_withdraw)
          * AVG(score_gap)
    )
    /
    NULLIF(
        AVG(days_before_withdraw * days_before_withdraw)
        - AVG(days_before_withdraw)
          * AVG(days_before_withdraw),
        0
    ) AS gap_trend_slope

FROM benchmark_gap_matched

GROUP BY stage_student

HAVING COUNT(*) >= 3
   AND COUNT(DISTINCT days_before_withdraw) >= 2;


/* ============================================================
   5. ASSESSMENT PERIOD SUMMARY FOR POWER BI
   ============================================================ */

DROP TABLE IF EXISTS assessment_period_summary;

CREATE TABLE assessment_period_summary AS
SELECT
    CASE
        WHEN days_before_withdraw BETWEEN 0 AND 7
            THEN '0-7 days'

        WHEN days_before_withdraw BETWEEN 8 AND 14
            THEN '8-14 days'

        WHEN days_before_withdraw BETWEEN 15 AND 30
            THEN '15-30 days'

        WHEN days_before_withdraw BETWEEN 31 AND 60
            THEN '31-60 days'

        WHEN days_before_withdraw BETWEEN 61 AND 90
            THEN '61-90 days'

        ELSE '91+ days'
    END AS withdraw_period,

    CASE
        WHEN days_before_withdraw BETWEEN 0 AND 7 THEN 6
        WHEN days_before_withdraw BETWEEN 8 AND 14 THEN 5
        WHEN days_before_withdraw BETWEEN 15 AND 30 THEN 4
        WHEN days_before_withdraw BETWEEN 31 AND 60 THEN 3
        WHEN days_before_withdraw BETWEEN 61 AND 90 THEN 2
        ELSE 1
    END AS period_order,

    COUNT(*)
        AS assessment_records,

    COUNT(DISTINCT stage_student)
        AS student_count,

    ROUND(
        AVG(score_gap),
        2
    ) AS avg_score_gap,

    ROUND(
        STDDEV_POP(score_gap),
        2
    ) AS std_score_gap,

    ROUND(
        AVG(stage_score),
        2
    ) AS avg_stage_score,

    ROUND(
        AVG(benchmark_score),
        2
    ) AS avg_benchmark_score

FROM benchmark_gap_matched

GROUP BY
    withdraw_period,
    period_order;


/* ============================================================
   6. TREND SUMMARY FOR POWER BI
   ============================================================ */

DROP TABLE IF EXISTS assessment_trend_summary;

CREATE TABLE assessment_trend_summary AS

SELECT
    trend_type,

    COUNT(*) AS student_count,

    ROUND(
        COUNT(*) * 1.0
        / SUM(COUNT(*)) OVER (),
        4
    ) AS student_ratio

FROM (

    SELECT
        stage_student,

        CASE
            WHEN gap_trend_slope > 0
                THEN 'worsening'

            WHEN gap_trend_slope < 0
                THEN 'improving'

            ELSE 'stable'
        END AS trend_type

    FROM assessment_student_trend

) t

GROUP BY trend_type;


/* ============================================================
   7. OUTPUT
   ============================================================ */

SELECT *
FROM assessment_period_summary
ORDER BY period_order;


SELECT *
FROM assessment_trend_summary;