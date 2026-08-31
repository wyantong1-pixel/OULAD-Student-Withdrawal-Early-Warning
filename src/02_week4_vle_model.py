"""Train and evaluate the selected Profile + Week 1-4 VLE model.

Run ``01_profile_baseline_model.py`` first. This script reuses its split
manifest so the profile baseline and Week-4 VLE model are evaluated on exactly
the same held-out students.
"""

from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    average_precision_score,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = PROJECT_ROOT / "data" / "processed" / "student_model_week4_landmark_final.csv"
OUTPUT_DIR = PROJECT_ROOT / "outputs" / "model_results"
SPLIT_PATH = OUTPUT_DIR / "week4_split_manifest.csv"

TARGET = "is_withdrawn"
ENROLMENT_KEY = ["id_student", "code_module", "code_presentation"]
CLASSIFICATION_THRESHOLD = 0.50
RANDOM_STATE = 42

CATEGORICAL_FEATURES = [
    "code_module", "code_presentation", "gender", "region",
    "highest_education", "imd_band", "age_band", "disability",
]
NUMERIC_FEATURES = [
    "num_of_prev_attempts", "studied_credits", "week1_clicks",
    "week4_total_clicks", "week4_distinct_active_days",
    "week4_active_weeks", "week4_zero_activity_weeks",
    "week4_clicks_per_active_day",
]
FEATURES = CATEGORICAL_FEATURES + NUMERIC_FEATURES
THRESHOLDS = [0.50, 0.40, 0.35, 0.30, 0.25, 0.20, 0.15, 0.10]
CAPACITY_RATES = [0.05, 0.10, 0.15, 0.20, 0.25, 0.30, 0.40]


def load_partitioned_data() -> tuple[pd.DataFrame, pd.DataFrame]:
    """Load modeling data and apply the split created by Model 1."""
    if not DATA_PATH.exists():
        raise FileNotFoundError(f"Modeling data not found: {DATA_PATH}")
    if not SPLIT_PATH.exists():
        raise FileNotFoundError(
            f"Split manifest not found: {SPLIT_PATH}\n"
            "Run 01_profile_baseline_model.py first."
        )
    data = pd.read_csv(DATA_PATH)
    manifest = pd.read_csv(SPLIT_PATH)
    missing = sorted(set(ENROLMENT_KEY + FEATURES + [TARGET]) - set(data.columns))
    if missing:
        raise ValueError(f"Missing required columns: {missing}")
    if data.duplicated(ENROLMENT_KEY).any():
        raise ValueError("Modeling data contains duplicate enrolment keys.")
    if manifest.duplicated(ENROLMENT_KEY).any():
        raise ValueError("Split manifest contains duplicate enrolment keys.")
    if not set(manifest["split"].unique()).issubset({"train", "test"}):
        raise ValueError("Split manifest must contain only train/test labels.")

    merged = data.merge(manifest, on=ENROLMENT_KEY, how="left", validate="one_to_one")
    if merged["split"].isna().any():
        raise ValueError("Some modeling rows are missing from the split manifest.")
    train_data = merged.loc[merged["split"] == "train"].copy()
    test_data = merged.loc[merged["split"] == "test"].copy()
    overlap = set(train_data["id_student"]) & set(test_data["id_student"])
    if overlap:
        raise RuntimeError(f"Student leakage detected: {len(overlap)} students.")
    return train_data, test_data


def build_pipeline() -> Pipeline:
    """Build the final logistic-regression pipeline."""
    categorical_transformer = Pipeline(steps=[
        ("imputer", SimpleImputer(strategy="constant", fill_value="Unknown")),
        ("onehot", OneHotEncoder(handle_unknown="ignore")),
    ])
    numeric_transformer = Pipeline(steps=[
        ("imputer", SimpleImputer(strategy="median")),
        ("scaler", StandardScaler()),
    ])
    preprocessor = ColumnTransformer(transformers=[
        ("categorical", categorical_transformer, CATEGORICAL_FEATURES),
        ("numeric", numeric_transformer, NUMERIC_FEATURES),
    ])
    return Pipeline(steps=[
        ("preprocessor", preprocessor),
        ("classifier", LogisticRegression(max_iter=2000, random_state=RANDOM_STATE)),
    ])


def model_metrics(actual: pd.Series, probability: np.ndarray) -> dict[str, object]:
    """Calculate held-out metrics at the documented 0.50 threshold."""
    predicted = (probability >= CLASSIFICATION_THRESHOLD).astype(int)
    return {
        "model": "Profile + Week 1-4 VLE",
        "roc_auc": roc_auc_score(actual, probability),
        "pr_auc": average_precision_score(actual, probability),
        "accuracy": accuracy_score(actual, predicted),
        "precision": precision_score(actual, predicted, zero_division=0),
        "recall": recall_score(actual, predicted, zero_division=0),
        "f1": f1_score(actual, predicted, zero_division=0),
        "classification_threshold": CLASSIFICATION_THRESHOLD,
        "test_rows": len(actual),
        "test_withdrawals": int(actual.sum()),
        "test_withdrawal_rate": actual.mean(),
    }


def threshold_analysis(actual: np.ndarray, probability: np.ndarray) -> pd.DataFrame:
    """Evaluate common probability thresholds."""
    rows = []
    for threshold in THRESHOLDS:
        predicted = (probability >= threshold).astype(int)
        _, _, _, true_positive = confusion_matrix(actual, predicted).ravel()
        rows.append({
            "threshold": threshold,
            "students_flagged": int(predicted.sum()),
            "intervention_rate": predicted.mean(),
            "withdrawals_caught": int(true_positive),
            "precision": precision_score(actual, predicted, zero_division=0),
            "recall": recall_score(actual, predicted, zero_division=0),
            "f1": f1_score(actual, predicted, zero_division=0),
        })
    return pd.DataFrame(rows)


def capacity_analysis(actual: np.ndarray, probability: np.ndarray) -> pd.DataFrame:
    """Measure recall, precision, and lift at fixed support capacities."""
    ranked = pd.DataFrame({"actual": actual, "probability": probability})
    ranked = ranked.sort_values("probability", ascending=False).reset_index(drop=True)
    total_withdrawals = int(ranked["actual"].sum())
    baseline_rate = float(ranked["actual"].mean())
    if total_withdrawals == 0:
        raise ValueError("Capacity analysis requires withdrawals in the test cohort.")

    rows = []
    for capacity in CAPACITY_RATES:
        students_flagged = int(np.ceil(len(ranked) * capacity))
        withdrawals_caught = int(ranked.iloc[:students_flagged]["actual"].sum())
        precision = withdrawals_caught / students_flagged
        recall = withdrawals_caught / total_withdrawals
        rows.append({
            "capacity_pct": capacity * 100,
            "students_flagged": students_flagged,
            "withdrawals_caught": withdrawals_caught,
            "recall_pct": recall * 100,
            "precision_pct": precision * 100,
            "lift": precision / baseline_rate,
        })
    return pd.DataFrame(rows)


def build_risk_scores(test_data: pd.DataFrame, probability: np.ndarray) -> pd.DataFrame:
    """Create the student-level operational risk output."""
    scores = test_data[ENROLMENT_KEY + [TARGET]].copy()
    scores = scores.rename(columns={TARGET: "actual_withdrawal"})
    scores["predicted_probability"] = probability
    scores["risk_percentile"] = scores["predicted_probability"].rank(
        pct=True, method="average"
    )
    scores["risk_group"] = pd.cut(
        scores["risk_percentile"],
        bins=[0, 0.60, 0.80, 0.90, 0.95, 1.00],
        labels=["Low Risk", "Moderate Risk", "Elevated Risk", "High Risk", "Very High Risk"],
        include_lowest=True,
    )
    scores = scores.sort_values("predicted_probability", ascending=False, ignore_index=True)
    scores["risk_rank"] = np.arange(1, len(scores) + 1)
    return scores


def main() -> None:
    """Train the final model and export all model-derived results."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    train_data, test_data = load_partitioned_data()
    model = build_pipeline()
    model.fit(train_data[FEATURES], train_data[TARGET])
    probability = model.predict_proba(test_data[FEATURES])[:, 1]
    actual = test_data[TARGET].to_numpy()

    metrics = model_metrics(test_data[TARGET], probability)
    thresholds = threshold_analysis(actual, probability)
    capacities = capacity_analysis(actual, probability)
    risk_scores = build_risk_scores(test_data, probability)

    pd.DataFrame([metrics]).to_csv(OUTPUT_DIR / "week4_vle_metrics.csv", index=False)
    thresholds.to_csv(OUTPUT_DIR / "threshold_analysis.csv", index=False)
    capacities.to_csv(OUTPUT_DIR / "intervention_capacity.csv", index=False)
    risk_scores.to_csv(OUTPUT_DIR / "week4_student_risk_scores.csv", index=False)

    print("=" * 68)
    print("PROFILE + WEEK 1-4 VLE MODEL")
    print("=" * 68)
    for name in ["roc_auc", "pr_auc", "accuracy", "precision", "recall", "f1"]:
        print(f"{name:<12}: {float(metrics[name]):.4f}")
    print("\nIntervention capacity:")
    print(capacities.round(2).to_string(index=False))
    print(f"\nFiles saved to: {OUTPUT_DIR.resolve()}")


if __name__ == "__main__":
    main()
