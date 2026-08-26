/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   02 - VLE DECLINE BEFORE WITHDRAWAL

   Purpose:
   1. Compress raw VLE records to weekly student behavior.
   2. Identify each withdrawn student's withdrawal week.
   3. Align all withdrawn students by relative week.
   4. Complete missing weeks and activity types.
   5. Produce the Power BI summary.

   Relative week:
   0  = withdrawal week
   -1 = one week before withdrawal
   ...
   -23 = twenty-three weeks before withdrawal
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   1. COMPRESS RAW VLE DATA

   Grain:
   module × presentation × student × week × activity type
   ============================================================ */

DROP TABLE IF EXISTS vle_week_activity;

CREATE TABLE vle_week_activity AS
SELECT
    sv.code_module,
    sv.code_presentation,
    sv.id_student,

    FLOOR(sv.date / 7) + 1 AS week_no,

    v.activity_type,

    SUM(sv.sum_click) AS clicks,

    COUNT(DISTINCT sv.date) AS active_days,

    CAST(
        SUM(sv.sum_click) * 1.0
        / NULLIF(COUNT(DISTINCT sv.date), 0)
        AS DECIMAL(18,6)
    ) AS clicks_per_active_day

FROM studentvle sv

JOIN vle v
    ON sv.code_module = v.code_module
   AND sv.code_presentation = v.code_presentation
   AND sv.id_site = v.id_site

WHERE v.activity_type IN (
    'forumng',
    'homepage',
    'oucontent',
    'resource',
    'subpage'
)

AND sv.date >= 0

GROUP BY
    sv.code_module,
    sv.code_presentation,
    sv.id_student,
    FLOOR(sv.date / 7) + 1,
    v.activity_type;


CREATE INDEX idx_vle_week_student
ON vle_week_activity (
    code_module,
    code_presentation,
    id_student,
    week_no,
    activity_type
);


/* ============================================================
   2. WITHDRAWAL WEEK
   ============================================================ */

DROP TABLE IF EXISTS stage_c_withdraw_week;

CREATE TABLE stage_c_withdraw_week AS
SELECT
    code_module,
    code_presentation,
    id_student,
    date_registration,
    date_unregistration,

    FLOOR(date_unregistration / 7) + 1
        AS withdraw_week

FROM student_course_base

WHERE final_result = 'Withdrawn'
  AND date_unregistration IS NOT NULL;


CREATE INDEX idx_stage_c_withdraw_week
ON stage_c_withdraw_week (
    code_module,
    code_presentation,
    id_student,
    withdraw_week
);


/* ============================================================
   3. EXISTING VLE ACTIVITY BEFORE WITHDRAWAL
   ============================================================ */

DROP TABLE IF EXISTS stage_c_relative_activity;

CREATE TABLE stage_c_relative_activity AS
SELECT
    w.code_module,
    w.code_presentation,
    w.id_student,
    w.withdraw_week,

    a.week_no,

    a.week_no - w.withdraw_week
        AS relative_week,

    a.activity_type,
    a.clicks,
    a.active_days,
    a.clicks_per_active_day

FROM stage_c_withdraw_week w

JOIN vle_week_activity a
    ON w.code_module = a.code_module
   AND w.code_presentation = a.code_presentation
   AND w.id_student = a.id_student

WHERE a.week_no <= w.withdraw_week
  AND a.week_no >= w.withdraw_week - 23;


/* ============================================================
   4. ACTIVITY TYPE DICTIONARY
   ============================================================ */

DROP TABLE IF EXISTS activity_type_list;

CREATE TABLE activity_type_list AS
SELECT 'forumng' AS activity_type
UNION ALL SELECT 'homepage'
UNION ALL SELECT 'oucontent'
UNION ALL SELECT 'resource'
UNION ALL SELECT 'subpage';


/* ============================================================
   5. COMPLETE RELATIVE-WEEK GRID

   The grid is generated independently from VLE activity.

   This is essential because a completely inactive week must
   appear as a zero-activity observation instead of disappearing.
   ============================================================ */

DROP TABLE IF EXISTS stage_c_relative_week;

CREATE TABLE stage_c_relative_week AS
SELECT
    s.code_module,
    s.code_presentation,
    s.id_student,
    s.withdraw_week,

    s.withdraw_week - n.n
        AS week_no,

    -n.n
        AS relative_week

FROM stage_c_withdraw_week s

CROSS JOIN (
    SELECT 0 AS n
    UNION ALL SELECT 1
    UNION ALL SELECT 2
    UNION ALL SELECT 3
    UNION ALL SELECT 4
    UNION ALL SELECT 5
    UNION ALL SELECT 6
    UNION ALL SELECT 7
    UNION ALL SELECT 8
    UNION ALL SELECT 9
    UNION ALL SELECT 10
    UNION ALL SELECT 11
    UNION ALL SELECT 12
    UNION ALL SELECT 13
    UNION ALL SELECT 14
    UNION ALL SELECT 15
    UNION ALL SELECT 16
    UNION ALL SELECT 17
    UNION ALL SELECT 18
    UNION ALL SELECT 19
    UNION ALL SELECT 20
    UNION ALL SELECT 21
    UNION ALL SELECT 22
    UNION ALL SELECT 23
) AS n

WHERE (s.withdraw_week - n.n) >= 1;


/* ============================================================
   6. COMPLETE ACTIVITY GRID

   Missing activity:
   clicks      = 0
   active_days = 0

   clicks_per_active_day remains NULL when active_days = 0.
   ============================================================ */

DROP TABLE IF EXISTS stage_c_relative_activity_full;

CREATE TABLE stage_c_relative_activity_full AS
SELECT
    w.code_module,
    w.code_presentation,
    w.id_student,
    w.withdraw_week,
    w.week_no,
    w.relative_week,

    t.activity_type,

    COALESCE(a.clicks, 0)
        AS clicks,

    COALESCE(a.active_days, 0)
        AS active_days,

    CASE
        WHEN a.active_days IS NULL
          OR a.active_days = 0
        THEN NULL

        ELSE CAST(
            a.clicks_per_active_day
            AS DECIMAL(18,6)
        )
    END AS clicks_per_active_day

FROM stage_c_relative_week w

CROSS JOIN activity_type_list t

LEFT JOIN stage_c_relative_activity a
    ON w.code_module = a.code_module
   AND w.code_presentation = a.code_presentation
   AND w.id_student = a.id_student
   AND w.week_no = a.week_no
   AND t.activity_type = a.activity_type;


/* ============================================================
   7. POWER BI SUMMARY

   Final dashboard focuses on the final 8 weeks plus withdrawal
   week: relative_week -8 to 0.
   ============================================================ */

DROP TABLE IF EXISTS stage_c_summary;

CREATE TABLE stage_c_summary AS
SELECT
    relative_week,
    activity_type,

    COUNT(DISTINCT id_student)
        AS student_count,

    ROUND(
        AVG(clicks),
        2
    ) AS avg_clicks,

    ROUND(
        AVG(active_days),
        2
    ) AS avg_active_days,

    COUNT(
        DISTINCT CASE
            WHEN clicks > 0
            THEN id_student
        END
    ) AS active_student_count,

    ROUND(
        COUNT(
            DISTINCT CASE
                WHEN clicks > 0
                THEN id_student
            END
        ) * 1.0
        / COUNT(DISTINCT id_student),
        4
    ) AS active_student_rate

FROM stage_c_relative_activity_full

WHERE relative_week BETWEEN -8 AND 0

GROUP BY
    relative_week,
    activity_type

ORDER BY
    relative_week,
    activity_type;


/* ============================================================
   8. OUTPUT
   ============================================================ */

SELECT *
FROM stage_c_summary

ORDER BY
    relative_week,
    activity_type;