/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   07 - PROFILE-ADJUSTED ASSESSMENT BENCHMARK

   Purpose:
   1. Build non-withdrawn assessment benchmarks using baseline
      student characteristics.
   2. Apply hierarchical fallback when a detailed profile group
      contains fewer than 20 benchmark students.
   3. Measure withdrawn students' score gaps before withdrawal.
   4. Produce period and trend summaries for Power BI.

   Benchmark hierarchy:
   L1 = module × presentation × assessment × education
        × studied credits × disability
   L2 = module × presentation × assessment × education
        × studied credits
   L3 = module × presentation × assessment × education
   L4 = module × presentation × assessment

   A benchmark level is selected when it contains at least
   20 distinct non-withdrawn students. L4 is the final fallback.

   Score gap:
   Withdrawn student score - profile-adjusted benchmark score

   Prerequisites:
   Run 01_data_preparation.sql,
       04_assessment_analysis.sql, and
       06_student_profile_base.sql first.
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   1. LEVEL 1 BENCHMARK
   ============================================================ */

DROP TABLE IF EXISTS assessment_benchmark_l1;

CREATE TABLE assessment_benchmark_l1 AS
SELECT
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    p.highest_education,
    p.studied_credits_group,
    p.disability,

    COUNT(DISTINCT p.id_student) AS benchmark_count,
    AVG(a.score) AS benchmark_avg_score

FROM assessment_behavior_base a

JOIN student_profile_base p
    ON a.id_student = p.id_student
   AND a.code_module = p.code_module
   AND a.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 0
  AND a.score IS NOT NULL

GROUP BY
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    p.highest_education,
    p.studied_credits_group,
    p.disability;


CREATE INDEX idx_assessment_benchmark_l1
ON assessment_benchmark_l1 (
    code_module,
    code_presentation,
    id_assessment,
    highest_education,
    studied_credits_group,
    disability
);


/* ============================================================
   2. LEVEL 2 BENCHMARK
   ============================================================ */

DROP TABLE IF EXISTS assessment_benchmark_l2;

CREATE TABLE assessment_benchmark_l2 AS
SELECT
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    p.highest_education,
    p.studied_credits_group,

    COUNT(DISTINCT p.id_student) AS benchmark_count,
    AVG(a.score) AS benchmark_avg_score

FROM assessment_behavior_base a

JOIN student_profile_base p
    ON a.id_student = p.id_student
   AND a.code_module = p.code_module
   AND a.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 0
  AND a.score IS NOT NULL

GROUP BY
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    p.highest_education,
    p.studied_credits_group;


CREATE INDEX idx_assessment_benchmark_l2
ON assessment_benchmark_l2 (
    code_module,
    code_presentation,
    id_assessment,
    highest_education,
    studied_credits_group
);


/* ============================================================
   3. LEVEL 3 BENCHMARK
   ============================================================ */

DROP TABLE IF EXISTS assessment_benchmark_l3;

CREATE TABLE assessment_benchmark_l3 AS
SELECT
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    p.highest_education,

    COUNT(DISTINCT p.id_student) AS benchmark_count,
    AVG(a.score) AS benchmark_avg_score

FROM assessment_behavior_base a

JOIN student_profile_base p
    ON a.id_student = p.id_student
   AND a.code_module = p.code_module
   AND a.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 0
  AND a.score IS NOT NULL

GROUP BY
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    p.highest_education;


CREATE INDEX idx_assessment_benchmark_l3
ON assessment_benchmark_l3 (
    code_module,
    code_presentation,
    id_assessment,
    highest_education
);


/* ============================================================
   4. LEVEL 4 BENCHMARK
   ============================================================ */

DROP TABLE IF EXISTS assessment_benchmark_l4;

CREATE TABLE assessment_benchmark_l4 AS
SELECT
    a.code_module,
    a.code_presentation,
    a.id_assessment,

    COUNT(DISTINCT p.id_student) AS benchmark_count,
    AVG(a.score) AS benchmark_avg_score

FROM assessment_behavior_base a

JOIN student_profile_base p
    ON a.id_student = p.id_student
   AND a.code_module = p.code_module
   AND a.code_presentation = p.code_presentation

WHERE p.is_withdrawn = 0
  AND a.score IS NOT NULL

GROUP BY
    a.code_module,
    a.code_presentation,
    a.id_assessment;


CREATE INDEX idx_assessment_benchmark_l4
ON assessment_benchmark_l4 (
    code_module,
    code_presentation,
    id_assessment
);


/* ============================================================
   5. SELECT THE BEST AVAILABLE BENCHMARK

   Only assessments submitted on or before withdrawal are kept.
   ============================================================ */

DROP TABLE IF EXISTS assessment_benchmark_v2;

CREATE TABLE assessment_benchmark_v2 AS
SELECT
    a.id_student,
    a.code_module,
    a.code_presentation,
    a.id_assessment,
    a.date_submitted,
    a.date_unregistration,
    a.score AS stage_c_score,

    p.highest_education,
    p.studied_credits_group,
    p.disability,

    CASE
        WHEN l1.benchmark_count >= 20 THEN 'L1'
        WHEN l2.benchmark_count >= 20 THEN 'L2'
        WHEN l3.benchmark_count >= 20 THEN 'L3'
        ELSE 'L4'
    END AS benchmark_level,

    CASE
        WHEN l1.benchmark_count >= 20 THEN l1.benchmark_count
        WHEN l2.benchmark_count >= 20 THEN l2.benchmark_count
        WHEN l3.benchmark_count >= 20 THEN l3.benchmark_count
        ELSE l4.benchmark_count
    END AS benchmark_count,

    CASE
        WHEN l1.benchmark_count >= 20 THEN l1.benchmark_avg_score
        WHEN l2.benchmark_count >= 20 THEN l2.benchmark_avg_score
        WHEN l3.benchmark_count >= 20 THEN l3.benchmark_avg_score
        ELSE l4.benchmark_avg_score
    END AS benchmark_avg_score,

    a.date_unregistration - a.date_submitted
        AS days_before_withdraw,

    a.score -
    CASE
        WHEN l1.benchmark_count >= 20 THEN l1.benchmark_avg_score
        WHEN l2.benchmark_count >= 20 THEN l2.benchmark_avg_score
        WHEN l3.benchmark_count >= 20 THEN l3.benchmark_avg_score
        ELSE l4.benchmark_avg_score
    END AS score_gap

FROM assessment_behavior_base a

JOIN student_profile_base p
    ON a.id_student = p.id_student
   AND a.code_module = p.code_module
   AND a.code_presentation = p.code_presentation

LEFT JOIN assessment_benchmark_l1 l1
    ON a.code_module = l1.code_module
   AND a.code_presentation = l1.code_presentation
   AND a.id_assessment = l1.id_assessment
   AND p.highest_education = l1.highest_education
   AND p.studied_credits_group = l1.studied_credits_group
   AND p.disability = l1.disability

LEFT JOIN assessment_benchmark_l2 l2
    ON a.code_module = l2.code_module
   AND a.code_presentation = l2.code_presentation
   AND a.id_assessment = l2.id_assessment
   AND p.highest_education = l2.highest_education
   AND p.studied_credits_group = l2.studied_credits_group

LEFT JOIN assessment_benchmark_l3 l3
    ON a.code_module = l3.code_module
   AND a.code_presentation = l3.code_presentation
   AND a.id_assessment = l3.id_assessment
   AND p.highest_education = l3.highest_education

LEFT JOIN assessment_benchmark_l4 l4
    ON a.code_module = l4.code_module
   AND a.code_presentation = l4.code_presentation
   AND a.id_assessment = l4.id_assessment

WHERE a.is_stage_c_before_withdraw = 1
  AND a.score IS NOT NULL;


CREATE INDEX idx_assessment_benchmark_v2_student
ON assessment_benchmark_v2 (
    code_module,
    code_presentation,
    id_student,
    days_before_withdraw
);


/* ============================================================
   6. STUDENT SCORE-GAP TREND

   days_before_withdraw decreases as withdrawal approaches.
   Therefore, a positive slope means the score gap becomes more
   negative toward withdrawal and is classified as worsening.
   ============================================================ */

DROP TABLE IF EXISTS assessment_trend_v2;

CREATE TABLE assessment_trend_v2 AS
SELECT
    id_student,
    code_module,
    code_presentation,

    COUNT(*) AS assessment_count,
    COUNT(DISTINCT days_before_withdraw) AS distinct_time_points,

    (
        COUNT(*) * SUM(days_before_withdraw * score_gap)
        - SUM(days_before_withdraw) * SUM(score_gap)
    )
    /
    NULLIF(
        COUNT(*) * SUM(
            days_before_withdraw * days_before_withdraw
        )
        - SUM(days_before_withdraw)
          * SUM(days_before_withdraw),
        0
    ) AS score_gap_slope

FROM assessment_benchmark_v2

WHERE days_before_withdraw >= 0
  AND score_gap IS NOT NULL

GROUP BY
    id_student,
    code_module,
    code_presentation

HAVING COUNT(*) >= 2
   AND COUNT(DISTINCT days_before_withdraw) >= 2;


CREATE INDEX idx_assessment_trend_v2_student
ON assessment_trend_v2 (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   7. POWER BI PERIOD SUMMARY
   ============================================================ */

DROP TABLE IF EXISTS assessment_period_summary_v2;

CREATE TABLE assessment_period_summary_v2 AS
SELECT
    CASE
        WHEN days_before_withdraw > 90 THEN '91+'
        WHEN days_before_withdraw BETWEEN 61 AND 90 THEN '61-90'
        WHEN days_before_withdraw BETWEEN 31 AND 60 THEN '31-60'
        WHEN days_before_withdraw BETWEEN 15 AND 30 THEN '15-30'
        WHEN days_before_withdraw BETWEEN 8 AND 14 THEN '8-14'
        WHEN days_before_withdraw BETWEEN 0 AND 7 THEN '0-7'
    END AS period,

    CASE
        WHEN days_before_withdraw > 90 THEN 1
        WHEN days_before_withdraw BETWEEN 61 AND 90 THEN 2
        WHEN days_before_withdraw BETWEEN 31 AND 60 THEN 3
        WHEN days_before_withdraw BETWEEN 15 AND 30 THEN 4
        WHEN days_before_withdraw BETWEEN 8 AND 14 THEN 5
        WHEN days_before_withdraw BETWEEN 0 AND 7 THEN 6
    END AS period_order,

    COUNT(*) AS assessment_records,

    COUNT(DISTINCT CONCAT_WS(
        '|',
        code_module,
        code_presentation,
        id_student
    )) AS student_count,

    AVG(stage_c_score) AS avg_stage_c_score,
    AVG(benchmark_avg_score) AS avg_benchmark_score,
    AVG(score_gap) AS avg_score_gap

FROM assessment_benchmark_v2

WHERE days_before_withdraw >= 0

GROUP BY
    CASE
        WHEN days_before_withdraw > 90 THEN '91+'
        WHEN days_before_withdraw BETWEEN 61 AND 90 THEN '61-90'
        WHEN days_before_withdraw BETWEEN 31 AND 60 THEN '31-60'
        WHEN days_before_withdraw BETWEEN 15 AND 30 THEN '15-30'
        WHEN days_before_withdraw BETWEEN 8 AND 14 THEN '8-14'
        WHEN days_before_withdraw BETWEEN 0 AND 7 THEN '0-7'
    END,

    CASE
        WHEN days_before_withdraw > 90 THEN 1
        WHEN days_before_withdraw BETWEEN 61 AND 90 THEN 2
        WHEN days_before_withdraw BETWEEN 31 AND 60 THEN 3
        WHEN days_before_withdraw BETWEEN 15 AND 30 THEN 4
        WHEN days_before_withdraw BETWEEN 8 AND 14 THEN 5
        WHEN days_before_withdraw BETWEEN 0 AND 7 THEN 6
    END;


/* ============================================================
   8. POWER BI TREND SUMMARY
   ============================================================ */

DROP TABLE IF EXISTS assessment_trend_summary_v2;

CREATE TABLE assessment_trend_summary_v2 AS
SELECT
    CASE
        WHEN score_gap_slope > 0 THEN 'Worsening'
        WHEN score_gap_slope < 0 THEN 'Improving'
        ELSE 'Unchanged'
    END AS trend_group,

    COUNT(*) AS student_count,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS student_pct

FROM assessment_trend_v2

GROUP BY
    CASE
        WHEN score_gap_slope > 0 THEN 'Worsening'
        WHEN score_gap_slope < 0 THEN 'Improving'
        ELSE 'Unchanged'
    END;


/* ============================================================
   9. VALIDATION
   ============================================================ */


/* A. Benchmark coverage and missing gaps. */

SELECT
    COUNT(*) AS assessment_records,

    COUNT(DISTINCT CONCAT_WS(
        '|',
        code_module,
        code_presentation,
        id_student
    )) AS students,

    SUM(benchmark_avg_score IS NULL) AS missing_benchmark,
    SUM(score_gap IS NULL) AS missing_score_gap

FROM assessment_benchmark_v2;


/* B. Selected benchmark levels and sample sizes. */

SELECT
    benchmark_level,
    COUNT(*) AS assessment_records,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS assessment_pct,

    ROUND(AVG(benchmark_count), 2) AS avg_benchmark_count,
    MIN(benchmark_count) AS min_benchmark_count

FROM assessment_benchmark_v2

GROUP BY benchmark_level

ORDER BY benchmark_level;


/* C. Period summary in reporting order. */

SELECT *
FROM assessment_period_summary_v2
ORDER BY period_order;


/* D. Student trend distribution. */

SELECT *
FROM assessment_trend_summary_v2
ORDER BY
    CASE trend_group
        WHEN 'Worsening' THEN 1
        WHEN 'Improving' THEN 2
        ELSE 3
    END;
