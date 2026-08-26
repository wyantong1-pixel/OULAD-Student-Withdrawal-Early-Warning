/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   03 - VLE BENCHMARK GAP ANALYSIS

   Purpose:
   Compare withdrawn students with non-withdrawn benchmark
   students at the same:

   module × presentation × course week × activity type

   Gap:
   Stage C - Benchmark

   Negative gap = lower Stage C engagement.
   ============================================================ */

USE oulad_user_behavior_analysis;


DROP TABLE IF EXISTS vle_weekly_gap_summary;


CREATE TABLE vle_weekly_gap_summary AS

WITH


/* ============================================================
   1. MAP VLE ACTIVITY TO COURSE WEEK
   ============================================================ */

vle_week_activity AS (

    SELECT
        sv.code_module,
        sv.code_presentation,
        sv.id_student,
        sv.id_site,

        v.activity_type,

        FLOOR(sv.date / 7) + 1
            AS week_no,

        sv.date,
        sv.sum_click,

        CASE
            WHEN sc.final_result = 'Withdrawn'
            THEN 1
            ELSE 0
        END AS is_stage_c

    FROM studentvle sv

    JOIN student_course_base sc
        ON sv.code_module = sc.code_module
       AND sv.code_presentation = sc.code_presentation
       AND sv.id_student = sc.id_student

    JOIN vle v
        ON sv.code_module = v.code_module
       AND sv.code_presentation = v.code_presentation
       AND sv.id_site = v.id_site

    WHERE
        sc.final_result <> 'Withdrawn'

        OR (
            sc.final_result = 'Withdrawn'
            AND sc.date_unregistration IS NOT NULL
            AND sv.date <= sc.date_unregistration
        )
),


/* ============================================================
   2. STUDENT WEEK ACTIVITY
   ============================================================ */

student_week_activity AS (

    SELECT
        code_module,
        code_presentation,
        week_no,
        activity_type,
        is_stage_c,
        id_student,

        COUNT(DISTINCT date)
            AS active_days,

        SUM(sum_click)
            AS total_clicks

    FROM vle_week_activity

    GROUP BY
        code_module,
        code_presentation,
        week_no,
        activity_type,
        is_stage_c,
        id_student
),


/* ============================================================
   3. GROUP ACTIVITY SUMMARY
   ============================================================ */

activity_summary AS (

    SELECT
        code_module,
        code_presentation,
        week_no,
        activity_type,
        is_stage_c,

        SUM(active_days)
            AS total_active_days,

        SUM(total_clicks)
            AS total_clicks

    FROM student_week_activity

    GROUP BY
        code_module,
        code_presentation,
        week_no,
        activity_type,
        is_stage_c
),


/* ============================================================
   4. COURSE-WEEK GRID
   ============================================================ */

course_week AS (

    SELECT DISTINCT
        code_module,
        code_presentation,
        week_no

    FROM vle_week_activity

    WHERE week_no >= 1
),


/* ============================================================
   5. VALID REGISTERED STUDENT COUNTS
   ============================================================ */

student_week_count AS (

    SELECT
        cw.code_module,
        cw.code_presentation,
        cw.week_no,

        CASE
            WHEN sc.final_result = 'Withdrawn'
            THEN 1
            ELSE 0
        END AS is_stage_c,

        COUNT(*) AS student_count

    FROM course_week cw

    JOIN student_course_base sc
        ON cw.code_module = sc.code_module
       AND cw.code_presentation = sc.code_presentation

    WHERE

        /* Student registered by the end of this week */
        sc.date_registration <= cw.week_no * 7 - 1

        AND (

            /* Benchmark students */
            sc.final_result <> 'Withdrawn'

            OR (

                /* Stage C still enrolled at beginning of week */
                sc.date_unregistration IS NOT NULL

                AND sc.date_unregistration
                    >= (cw.week_no - 1) * 7
            )
        )

    GROUP BY
        cw.code_module,
        cw.code_presentation,
        cw.week_no,
        is_stage_c
),


/* ============================================================
   6. STANDARDIZED WEEKLY METRICS
   ============================================================ */

weekly_result AS (

    SELECT
        a.code_module,
        a.code_presentation,
        a.week_no,
        a.activity_type,
        a.is_stage_c,

        c.student_count,

        a.total_active_days,
        a.total_clicks,

        a.total_active_days / c.student_count
            AS active_days_per_student,

        a.total_clicks / c.student_count
            AS clicks_per_student,

        a.total_clicks
            / NULLIF(a.total_active_days, 0)
            AS clicks_per_active_day

    FROM activity_summary a

    JOIN student_week_count c
        ON a.code_module = c.code_module
       AND a.code_presentation = c.code_presentation
       AND a.week_no = c.week_no
       AND a.is_stage_c = c.is_stage_c

    WHERE a.week_no >= 1
),


/* ============================================================
   7. SPLIT GROUPS
   ============================================================ */

normal_weekly AS (

    SELECT *
    FROM weekly_result
    WHERE is_stage_c = 0
),

stage_c_weekly AS (

    SELECT *
    FROM weekly_result
    WHERE is_stage_c = 1
),


/* ============================================================
   8. CALCULATE GAPS
   ============================================================ */

gap_result AS (

    SELECT
        s.code_module,
        s.code_presentation,
        s.week_no,
        s.activity_type,

        s.student_count
            AS stage_c_students,

        n.student_count
            AS normal_students,

        s.active_days_per_student
            AS stage_c_active_days,

        n.active_days_per_student
            AS normal_active_days,

        s.clicks_per_student
            AS stage_c_clicks,

        n.clicks_per_student
            AS normal_clicks,

        s.clicks_per_active_day
            AS stage_c_clicks_per_active_day,

        n.clicks_per_active_day
            AS normal_clicks_per_active_day,

        /* Gap = Stage C - Benchmark */

        s.active_days_per_student
            - n.active_days_per_student
            AS active_days_gap,

        s.clicks_per_student
            - n.clicks_per_student
            AS clicks_gap,

        s.clicks_per_active_day
            - n.clicks_per_active_day
            AS clicks_per_active_day_gap

    FROM stage_c_weekly s

    JOIN normal_weekly n
        ON s.code_module = n.code_module
       AND s.code_presentation = n.code_presentation
       AND s.week_no = n.week_no
       AND s.activity_type = n.activity_type
)


/* ============================================================
   9. FINAL CROSS-COURSE SUMMARY
   ============================================================ */

SELECT
    activity_type,
    week_no,

    COUNT(*)
        AS course_presentation_count,

    SUM(stage_c_students)
        AS stage_c_student_count,

    SUM(normal_students)
        AS normal_student_count,

    AVG(active_days_gap)
        AS avg_active_days_gap,

    AVG(clicks_gap)
        AS avg_clicks_gap,

    AVG(clicks_per_active_day_gap)
        AS avg_clicks_per_active_day_gap

FROM gap_result

WHERE activity_type IN (
    'forumng',
    'homepage',
    'oucontent',
    'resource',
    'subpage'
)

AND week_no BETWEEN 1 AND 35

GROUP BY
    activity_type,
    week_no

ORDER BY
    activity_type,
    week_no;