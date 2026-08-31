# OULAD Student Withdrawal Early-Warning Analysis

## Project Overview

This project develops an early-warning analysis for student withdrawal using the Open University Learning Analytics Dataset (OULAD).

It combines three complementary perspectives:

1. **Behavioral deterioration** — how VLE engagement changes before withdrawal.
2. **Profile-adjusted benchmarking** — whether withdrawn students underperform comparable non-withdrawn students in VLE activity and assessments.
3. **Week-4 prediction** — whether baseline profile and the first four weeks of VLE behavior can prioritize students for targeted support.

The final deliverables include a reproducible MySQL feature pipeline, Python logistic-regression models, operational intervention-capacity outputs, and a five-page Power BI report.

---

## Business Questions

- Does VLE engagement decline as withdrawal approaches?
- Do engagement and assessment gaps remain after adjusting for student profile and course context?
- How early does deterioration become visible?
- Does Week 1-4 VLE behavior improve prediction beyond baseline student profile?
- If support capacity is limited, how many future withdrawals can be reached by prioritizing the highest-risk students?

---

## Data

The project uses the following OULAD tables:

- `studentRegistration`
- `studentInfo`
- `studentVle`
- `vle`
- `studentAssessment`
- `assessments`
- `courses`

The main analytical grain is:

> **module × presentation × student enrolment**

This grain distinguishes separate enrolments when the same student appears in multiple modules or presentations.

![OULAD Data Model](images/oulad-data-model-erd.png)

Raw OULAD files are not stored in the repository. Place them in `data/raw/` before running the SQL pipeline.

---

## Methodology

### 1. Withdrawal-relative VLE analysis

Withdrawn students are aligned around their withdrawal week:

- Week `0` = withdrawal week
- Week `-1` = one week before withdrawal
- Week `-8` = eight weeks before withdrawal

The analysis measures clicks, active days, clicks per active day, and active-student rate across five major VLE activity types:

- `forumng`
- `homepage`
- `oucontent`
- `resource`
- `subpage`

A complete student-week-activity grid retains genuine zero-activity observations instead of excluding inactive students from the averages.

### 2. Profile-adjusted VLE benchmark

The V2 benchmark compares withdrawn students with non-withdrawn students within the same module, presentation, course week, education group, and studied-credit group.

For each course week, the non-withdrawn baseline is reweighted to match the profile composition of withdrawn students who were still enrolled during that week.

> **VLE gap = observed withdrawn-student activity − profile-adjusted expected normal activity**

A negative gap means withdrawn students showed lower engagement than the adjusted benchmark.

### 3. Profile-adjusted assessment benchmark

Assessment benchmarks use non-withdrawn students from the same module, presentation, and assessment. A hierarchical matching strategy provides progressively broader fallback levels:

| Level | Matching variables |
|---|---|
| L1 | Education + studied credits + disability |
| L2 | Education + studied credits |
| L3 | Education |
| L4 | Same module, presentation, and assessment |

The most detailed level with at least 20 benchmark students is selected; L4 is the final fallback.

> **Score gap = withdrawn-student score − profile-adjusted benchmark score**

Student-level score-gap slopes are then used to classify assessment trajectories as worsening or improving.

### 4. Week-4 landmark prediction

Prediction is made after four completed course weeks, using behavior observed during course days `0–27`.

The eligible landmark cohort includes students who:

- registered on or before course day 0; and
- had not withdrawn by the end of day 27.

This prevents students who had already withdrawn from being included in a prediction made at Week 4.

The target is withdrawal **after** the landmark date.

Three logistic-regression models are evaluated:

1. **Profile Only — Week 4 Landmark**
2. **Profile + Week 1-4 VLE**
3. **Profile + VLE + Trend**

The models use a student-grouped 80/20 split, ensuring that the same student cannot appear in both training and test data. All three models reuse the same split manifest for a fair comparison.

---

## Key Findings

### Behavioral decline before withdrawal

From eight weeks before withdrawal to the withdrawal week:

- Average clicks declined by **3.20**.
- Average active days declined by **0.48 days**.
- Active-student rate at withdrawal fell to approximately **20.9%**.
- Deterioration became increasingly visible around **4–5 weeks before withdrawal**.

### Profile-adjusted VLE gap

After adjusting the benchmark for course context and student profile:

- Average clicks gap: **−3.12**.
- Average active-days gap: **−0.44**.
- `homepage` showed the largest active-days deficit.
- `oucontent` showed the largest click deficit.

The remaining negative gaps suggest that lower engagement was not explained only by differences in course presentation or baseline profile composition.

### Profile-adjusted assessment deterioration

The average score gap widened as withdrawal approached:

| Time before withdrawal | Withdrawn avg. score | Benchmark avg. score | Score gap |
|---|---:|---:|---:|
| 91+ days | 68.21 | 76.60 | **−8.39** |
| 0–7 days | 56.94 | 75.74 | **−18.80** |

Among students with sufficient assessment history:

- **62.7%** showed a worsening score-gap trend.
- **37.3%** showed an improving trend.

The benchmark remained relatively stable while withdrawn-student performance declined, indicating that the widening gap was driven primarily by deterioration among withdrawn students.

---

## Week-4 Prediction Results

The full Week-4 landmark cohort contained:

- **27,322** eligible enrolments.
- **5,084** subsequent withdrawals.
- **18.61%** future withdrawal rate.

Model performance was evaluated on the common held-out student group:

| Model | ROC-AUC | PR-AUC | Δ ROC-AUC vs profile | Δ PR-AUC vs profile |
|---|---:|---:|---:|---:|
| Profile Only — Week 4 Landmark | 0.6385 | 0.2805 | — | — |
| **Profile + Week 1-4 VLE** | **0.6701** | **0.3062** | **+0.0316** | **+0.0257** |
| Profile + VLE + Trend | 0.6714 | 0.3076 | +0.0329 | +0.0271 |

The second model was selected as the final model because it captured nearly all of the available improvement without the additional trend-feature complexity. Trend features produced only marginal incremental gain.

### Risk stratification

Observed withdrawal rates in the held-out cohort differed substantially across risk groups:

| Risk group | Students | Observed withdrawal rate |
|---|---:|---:|
| Low Risk | 3,286 | 11.99% |
| Moderate Risk | 1,095 | 21.64% |
| Elevated Risk | 548 | 29.20% |
| High Risk | 274 | 27.37% |
| Very High Risk | 274 | 43.43% |

The Very High Risk group had approximately **3.6×** the withdrawal rate of the Low Risk group. The middle groups were not strictly monotonic, so the scores are best used for prioritization rather than as rigid diagnostic categories.

### Intervention capacity

| Support capacity | Students flagged | Withdrawals captured | Precision | Lift |
|---:|---:|---:|---:|---:|
| 5% | 274 | 12.08% | 43.43% | 2.41× |
| 10% | 548 | 19.70% | 35.40% | 1.97× |
| 15% | 822 | 27.82% | 33.33% | 1.85× |
| **20%** | **1,096** | **35.94%** | **32.30%** | **1.80×** |
| 25% | 1,370 | 42.74% | 30.73% | 1.71× |
| 30% | 1,644 | 48.83% | 29.26% | 1.63× |
| 40% | 2,191 | 60.00% | 26.97% | 1.50× |

This analysis allows an institution to align its intervention threshold with available support capacity instead of relying on a single arbitrary probability cutoff.

---

## Power BI Report

The updated Power BI report is stored at:

`dashboard/oulad_user_behavior_analysis_v2_updated.pbix`

It contains five pages:

1. **Assessment Performance Before Withdrawal**
2. **VLE Engagement Gap Before Withdrawal**
3. **Student Engagement Decline Before Withdrawal**
4. **Student Withdrawal Early-Warning Summary**
5. **Week-4 Withdrawal Risk Prediction**

### Assessment Performance

![Assessment Dashboard](images/Assessment.png)

### Profile-Adjusted VLE Gap

![VLE Gap Dashboard](images/Vle-Gap.png)

### VLE Engagement Decline

![VLE Decline Dashboard](images/Vle-Decline.png)

### Executive Summary

![Executive Summary Dashboard](images/Executive-Summary.png)

### Week-4 Withdrawal Risk Prediction

![Week-4 Withdrawal Risk Prediction Dashboard](images/Early-Warning%20Prediction.png)

The prediction page compares the three models, shows withdrawals captured at different intervention capacities, and displays observed withdrawal rates across operational risk groups.

---

## Repository Structure

```text
OULAD_Student_Withdrawal_Early_Warning/
│
├── dashboard/
│   ├── measures.dax
│   └── oulad_user_behavior_analysis_v2_updated.pbix
│
├── data/
│   ├── raw/                         # Original OULAD files; not committed
│   └── processed/                   # SQL exports used by Python/Power BI
│
├── images/
│   ├── Assessment.png
│   ├── Early-Warning Prediction.png
│   ├── Executive-Summary.png
│   ├── Vle-Decline.png
│   ├── Vle-Gap.png
│   └── oulad-data-model-erd.png
│
├── outputs/
│   └── model_results/
│       ├── intervention_capacity.csv
│       ├── model_comparison.csv
│       ├── prediction_summary.csv
│       └── week4_student_risk_scores.csv
│
├── sql/
│   ├── 01_data_preparation.sql
│   ├── 02_vle_decline_analysis.sql
│   ├── 03_vle_benchmark_gap.sql
│   ├── 04_assessment_analysis.sql
│   ├── 05_validation_queries.sql
│   ├── 06_student_profile_base.sql
│   ├── 07_assessment_profile_adjusted_benchmark.sql
│   ├── 08_vle_profile_adjusted_benchmark.sql
│   └── 09_week4_prediction_features.sql
│
├── src/
│   ├── 01_profile_baseline_model.py
│   ├── 02_week4_vle_model.py
│   ├── 03_week4_trend_model.py
│   ├── 04_export_model_results.py
│   └── profile_analysis.py          # Optional explanatory analysis
│
└── README.md
```

---

## Reproducing the Analysis

### Requirements

- MySQL 8.0+
- Python 3.10+
- Power BI Desktop
- Python packages: `pandas`, `numpy`, `scikit-learn`, and `statsmodels`

### 1. Prepare the database

Load the original OULAD tables into the MySQL database:

```sql
USE oulad_user_behavior_analysis;
```

### 2. Run SQL scripts in order

```text
01_data_preparation.sql
02_vle_decline_analysis.sql
03_vle_benchmark_gap.sql
04_assessment_analysis.sql
05_validation_queries.sql
06_student_profile_base.sql
07_assessment_profile_adjusted_benchmark.sql
08_vle_profile_adjusted_benchmark.sql
09_week4_prediction_features.sql
```

Export the final SQL tables required by Python and Power BI into `data/processed/`.

### 3. Run the prediction pipeline

From the project root:

```bash
python src/01_profile_baseline_model.py
python src/02_week4_vle_model.py
python src/03_week4_trend_model.py
python src/04_export_model_results.py
```

The first script creates a shared student-level train/test split. Scripts 2 and 3 reuse that split, and script 4 builds the final dashboard-ready result tables from the actual model outputs.

The optional baseline association analysis can be run separately:

```bash
python src/profile_analysis.py
```

### 4. Open the Power BI report

Open `dashboard/oulad_user_behavior_analysis_v2_updated.pbix` and refresh the processed CSV sources if their local paths have changed.

---

## Tools

- MySQL 8.0
- SQL
- Python
- pandas and NumPy
- scikit-learn
- statsmodels
- Power BI and DAX
- Visual Studio Code

---

## Limitations

- The benchmark analyses and profile odds ratios are observational and should not be interpreted as causal effects.
- Model discrimination is moderate; predictions should support human prioritization, not automatic decisions about students.
- Performance is based on one student-grouped holdout split and should be validated with additional cohorts or grouped cross-validation.
- Probability calibration and fairness across demographic groups require further evaluation before operational deployment.
- OULAD is historical data from a specific distance-learning context, so results may not generalize directly to other institutions.
- Assessment events are less frequent than VLE interactions, limiting trend estimation for some students.
- Risk groups are operational bands and are not perfectly monotonic in the held-out sample.
- Intervention-capacity results estimate prioritization performance; they do not measure whether an intervention would prevent withdrawal.

---

## Conclusion

The project shows a consistent progression from early disengagement to withdrawal risk.

Withdrawn students displayed declining VLE activity, persistent engagement deficits relative to profile-adjusted benchmarks, and widening assessment score gaps as withdrawal approached. A Week-4 model combining baseline profile with early VLE behavior improved held-out ROC-AUC from **0.6385 to 0.6701** and PR-AUC from **0.2805 to 0.3062**.

The model is most useful as a capacity-aware prioritization tool: support teams can select the highest-risk share of the cohort according to available resources and understand the corresponding trade-off between withdrawal coverage and precision.
