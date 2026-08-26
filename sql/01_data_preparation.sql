/* ============================================================
   OULAD Student Withdrawal Early-Warning Analysis
   01 - DATA PREPARATION
   ============================================================ */

USE oulad_user_behavior_analysis;


/* ============================================================
   1. FIRST VLE ACTIVE DATE

   Reproducible definition:
   First VLE activity date for each
   module × presentation × student.
   ============================================================ */

DROP TABLE IF EXISTS firstactivedate;

CREATE TABLE firstactivedate AS
SELECT
    code_module,
    code_presentation,
    id_student,
    MIN(date) AS first_active_date
FROM studentvle
GROUP BY
    code_module,
    code_presentation,
    id_student;


CREATE INDEX idx_first_active_grain
ON firstactivedate (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   2. FIRST ASSESSMENT DATE

   is_banked = 0 is used to exclude transferred/banked scores.
   ============================================================ */

DROP TABLE IF EXISTS firstassessdate;

CREATE TABLE firstassessdate AS
SELECT
    a.code_module,
    a.code_presentation,
    s.id_student,
    MIN(s.date_submitted) AS first_assess_date
FROM studentassessment s
JOIN assessments a
    ON s.id_assessment = a.id_assessment
WHERE s.is_banked = 0
GROUP BY
    a.code_module,
    a.code_presentation,
    s.id_student;


CREATE INDEX idx_first_assess_grain
ON firstassessdate (
    code_module,
    code_presentation,
    id_student
);


/* ============================================================
   3. STUDENT COURSE BASE

   Grain:
   module × presentation × student
   ============================================================ */

DROP TABLE IF EXISTS student_course_base;

CREATE TABLE student_course_base AS
SELECT
    a.code_module,
    a.code_presentation,
    a.id_student,
    a.date_registration,
    a.date_unregistration,

    b.final_result,

    c.first_active_date,
    d.first_assess_date

FROM studentregistration a

LEFT JOIN studentinfo b
    ON a.id_student = b.id_student
   AND a.code_module = b.code_module
   AND a.code_presentation = b.code_presentation

LEFT JOIN firstactivedate c
    ON a.id_student = c.id_student
   AND a.code_module = c.code_module
   AND a.code_presentation = c.code_presentation

LEFT JOIN firstassessdate d
    ON a.id_student = d.id_student
   AND a.code_module = d.code_module
   AND a.code_presentation = d.code_presentation;


CREATE INDEX idx_student_course_grain
ON student_course_base (
    code_module,
    code_presentation,
    id_student
);