# OULAD Student Withdrawal Early-Warning Analysis

## 1. Project Overview

This project analyzes student withdrawal behavior using the Open University Learning Analytics Dataset (OULAD).

The objective is to identify behavioral and academic signals that emerge before student withdrawal and explore how these signals could support early-risk identification and targeted student intervention.

The project focuses on two major dimensions:

1. VLE engagement behavior
2. Assessment performance

The analysis is descriptive and exploratory. The identified signals should not be interpreted as causal drivers of withdrawal or as a validated prediction model.

---

## 2. Business Questions

The project addresses the following questions:

- Does student engagement decline before withdrawal?
- Do withdrawn students behave differently from benchmark students?
- Which VLE activity types show the strongest engagement gaps?
- Does academic performance deteriorate as withdrawal approaches?
- Can behavioral and academic signals be combined into an early-warning framework?

---

## 3. Data Sources

Core OULAD tables used:

- `studentRegistration`
- `studentInfo`
- `studentVle`
- `vle`
- `studentAssessment`
- `assessments`

### Data Model

The project integrates student registration, course outcomes, VLE interaction records, and assessment performance at the student-course-presentation level.

The analytical base connects student registration records with course outcomes, VLE behavior, and assessment activity to support withdrawal-relative and benchmark-based analysis.

![OULAD Data Model](images/oulad-data-model-erd.png)

---

## 4. Analytical Framework

### 4.1 VLE Withdrawal-Relative Analysis

Withdrawn students are aligned around their withdrawal week:

- Week 0 = withdrawal week
- Week -1 = one week before withdrawal
- ...
- Week -23 = twenty-three weeks before withdrawal

The final dashboard focuses on the eight weeks immediately preceding withdrawal to highlight short-term behavioral deterioration.

The analysis focuses on five major VLE activity types:

- `forumng`
- `homepage`
- `oucontent`
- `resource`
- `subpage`

Core metrics include:

- Clicks
- Active days
- Clicks per active day
- Active student rate

This analysis examines whether engagement systematically declines as students approach withdrawal.

### 4.2 VLE Benchmark Gap Analysis

Withdrawn students are compared with benchmark students within the same:

- Module
- Presentation
- Course week
- Activity type

The benchmark group consists of non-withdrawn students who remain valid participants in the corresponding course period.

Gap definition:

**Gap = Withdrawn Students - Benchmark Students**

Therefore:

- Negative gap = withdrawn students show lower engagement
- Positive gap = withdrawn students show higher engagement

The comparison is based on standardized per-student engagement measures to reduce distortion caused by differences in group size.

### 4.3 Assessment Benchmark Analysis

For each pre-withdrawal assessment record, benchmark students are matched based on:

- Same module
- Same presentation
- Same assessment
- Similar submission timing

Benchmark candidates are restricted to students submitting within a comparable time window, and the closest submission-day benchmark group is selected.

Score gap definition:

**Score Gap = Withdrawn Student Score - Benchmark Score**

A more negative score gap indicates weaker academic performance relative to comparable benchmark students.

Assessment performance is further grouped by time remaining before withdrawal to examine whether relative academic performance deteriorates as withdrawal approaches.

---

## 5. Key Findings

### 5.1 VLE Engagement Decline

From eight weeks before withdrawal to the withdrawal week:

- Average clicks declined by **3.20**
- Average active days declined by **0.48**
- Active student rate at withdrawal fell to approximately **20.9%**

The decline was visible across all five major VLE activity types.

Engagement deterioration became increasingly evident around **4–5 weeks before withdrawal**, suggesting a potential early-warning window before withdrawal occurs.

### 5.2 VLE Benchmark Gap

Across comparable course weeks, withdrawn students generally showed lower VLE engagement than benchmark students.

Key results:

- Average active-days gap: approximately **-0.48**
- Average clicks gap: approximately **-3.40**
- `homepage` showed the largest average active-days gap
- `oucontent` showed a particularly pronounced click deficit
- `resource` activity remained relatively close to the benchmark in active-day terms

The persistent negative gaps indicate that lower online engagement is not limited to the final withdrawal period but is observable across multiple course weeks.

Week 35 was excluded from the final trend visualization because the withdrawn-student sample became extremely small, producing unstable average gaps.

### 5.3 Assessment Performance

Withdrawn students consistently underperformed benchmark students before withdrawal.

The average score gap widened as withdrawal approached:

- **91+ days before withdrawal:** approximately **-8.33 points**
- **0–7 days before withdrawal:** approximately **-18.33 points**

Benchmark scores remained relatively stable at approximately **75–77 points**, while withdrawn students' average scores declined substantially.

This suggests that the widening performance gap was primarily driven by deterioration among withdrawn students rather than deterioration in the benchmark group.

Among students with sufficient assessment history for trend estimation:

- **64.7%** showed a worsening score-gap trend
- **35.3%** showed an improving score-gap trend

Assessment deterioration therefore provides a complementary signal alongside declining VLE engagement.

---

## 6. Early-Warning Framework

The combined analysis suggests a progressive withdrawal-risk pattern:

**VLE Behavioral Signals → Persistent Engagement Gap → Academic Deterioration → Elevated Withdrawal Risk**

Potential behavioral signals include:

- Declining clicks
- Declining active days
- Declining active student participation
- Persistent negative engagement gaps relative to benchmark students

Potential academic signals include:

- Widening assessment score gaps
- Declining assessment performance
- Persistent worsening score-gap trends

Students exhibiting multiple persistent signals may represent a higher-priority group for targeted support.

A practical monitoring framework could therefore follow three stages:

1. **Monitor**  
   Track sustained deterioration in clicks and active days rather than isolated weekly fluctuations.

2. **Combine**  
   Combine behavioral and academic signals, prioritizing students who show both persistent VLE gaps and worsening assessment performance.

3. **Intervene**  
   Use sustained deterioration as an early-warning trigger for targeted student support before withdrawal becomes imminent.

---

## 7. Power BI Dashboard

The Power BI report contains four analytical pages:

1. **Assessment Performance Before Withdrawal**
2. **VLE Engagement Gap Before Withdrawal**
3. **Student Engagement Decline Before Withdrawal**
4. **Student Withdrawal Early-Warning Summary**

### Assessment Performance

![Assessment Dashboard](images/Assessment.png)

### VLE Engagement Gap

![VLE Gap Dashboard](images/Vle-Gap.png)

### VLE Engagement Decline

![VLE Decline Dashboard](images/Vle-Decline.png)

### Early-Warning Summary

![Executive Summary Dashboard](images/Executive-Summary.png)

---

## 8. Tools

- MySQL 8.0
- SQL
- Power BI
- DAX
- Visual Studio Code

---

## 9. Repository Structure

```text
OULAD_Student_Withdrawal/
│
├── dashboard/
│   ├── measures.dax
│   └── oulad_user_behavior_analysis.pbix
│
├── data/
│   ├── raw/
│   └── processed/
│       ├── assessment_period_summary.csv
│       ├── assessment_trend_summary.csv
│       ├── stage_c_summary.csv
│       └── vle_weekly_gap_summary.csv
│
├── docs/
│   └── project_summary.pdf
│
├── imgs/
│   ├── oulad-data-model-erd.png
│   ├── oulad-data-model-erd.svg
│   ├── Assessment.png
│   ├── Executive_Summary.png
│   ├── Vle-Decline.png
│   └── Vle-Gap.png
│
├── sql/
│   ├── 01_data_preparation.sql
│   ├── 02_vle_decline_analysis.sql
│   ├── 03_vle_benchmark_gap.sql
│   ├── 04_assessment_analysis.sql
│   └── 05_validation_queries.sql
│
└── README.md
```

---

## 10. Methodology Notes

Several design decisions were used to improve analytical consistency.

### Student-Course Grain

The core analytical base is constructed at:

**module × presentation × student**

This ensures registration status, final result, VLE behavior, and assessment performance can be consistently connected.

### Withdrawal-Relative Time

For behavioral decline analysis, calendar course weeks are converted into withdrawal-relative weeks so students withdrawing at different points in their courses can be compared on a common timeline.

### Benchmark Comparison

Benchmark comparisons are performed within comparable course contexts rather than comparing withdrawn students with the entire student population.

For VLE behavior, comparison is performed within the same course presentation, week, and activity type.

For assessment performance, comparison is performed within the same assessment and similar submission timing.

### Zero-Activity Treatment

Expected student-week-activity combinations are explicitly constructed so that genuine inactivity can be represented as zero rather than disappearing from the dataset.

This prevents engagement averages from being calculated only among students who were already active.

---

## 11. Limitations

- The analysis is observational rather than causal.
- The project identifies potential risk signals but does not validate a predictive model.
- Benchmark students are analytical comparison groups and should not automatically be interpreted as perfect counterfactual controls.
- Late-course VLE weeks contain smaller withdrawn-student samples and therefore greater statistical instability.
- Assessment observations occur less frequently than VLE events.
- Students have different withdrawal timing and course exposure lengths, which may affect the amount of available behavioral history.
- The identified early-warning window should be validated on additional cohorts before operational deployment.
- Benchmark definitions and intervention thresholds would require further validation before the framework could be used in a real student-support system.

---

## 12. Conclusion

The analysis identifies a consistent pattern of deterioration before student withdrawal.

Withdrawn students showed declining VLE engagement, persistent engagement deficits relative to benchmark students, and increasingly weaker assessment performance as withdrawal approached.

Behavioral deterioration became particularly visible several weeks before withdrawal, while assessment score gaps widened substantially closer to withdrawal.

Taken together, these findings suggest that combining behavioral engagement and academic performance signals may provide a stronger basis for early identification of students at increasing withdrawal risk.

The framework developed in this project should be interpreted as an exploratory early-warning approach rather than a validated predictive system.