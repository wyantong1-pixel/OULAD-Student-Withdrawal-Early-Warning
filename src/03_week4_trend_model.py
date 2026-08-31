"""Evaluate whether Week 1-4 trend features improve the final VLE model."""

from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, average_precision_score, f1_score, precision_score, recall_score, roc_auc_score
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = PROJECT_ROOT / "data" / "processed" / "student_model_week4_trend.csv"
OUTPUT_DIR = PROJECT_ROOT / "outputs" / "model_results"
SPLIT_PATH = OUTPUT_DIR / "week4_split_manifest.csv"
TARGET = "is_withdrawn"
ENROLMENT_KEY = ["id_student", "code_module", "code_presentation"]
RANDOM_STATE = 42
CLASSIFICATION_THRESHOLD = 0.50

CATEGORICAL_FEATURES = [
    "code_module", "code_presentation", "gender", "region",
    "highest_education", "imd_band", "age_band", "disability",
]
BASE_NUMERIC_FEATURES = [
    "num_of_prev_attempts", "studied_credits", "week1_clicks",
    "week4_total_clicks", "week4_distinct_active_days", "week4_active_weeks",
    "week4_zero_activity_weeks", "week4_clicks_per_active_day",
]
TREND_FEATURES = ["week4_click_change", "week4_active_day_change", "week4_click_slope"]
NUMERIC_FEATURES = BASE_NUMERIC_FEATURES + TREND_FEATURES
FEATURES = CATEGORICAL_FEATURES + NUMERIC_FEATURES


def load_partitioned_data() -> tuple[pd.DataFrame, pd.DataFrame]:
    """Load trend features and reuse the Model 1 split manifest."""
    if not DATA_PATH.exists():
        raise FileNotFoundError(f"Trend modeling data not found: {DATA_PATH}")
    if not SPLIT_PATH.exists():
        raise FileNotFoundError(f"Split manifest not found: {SPLIT_PATH}\nRun script 01 first.")
    data = pd.read_csv(DATA_PATH)
    manifest = pd.read_csv(SPLIT_PATH)
    missing = sorted(set(ENROLMENT_KEY + FEATURES + [TARGET]) - set(data.columns))
    if missing:
        raise ValueError(f"Missing required columns: {missing}")
    if data.duplicated(ENROLMENT_KEY).any():
        raise ValueError("Trend data contains duplicate enrolment keys.")
    merged = data.merge(manifest, on=ENROLMENT_KEY, how="left", validate="one_to_one")
    if merged["split"].isna().any():
        raise ValueError("Some trend rows are missing from the split manifest.")
    return (
        merged.loc[merged["split"] == "train"].copy(),
        merged.loc[merged["split"] == "test"].copy(),
    )


def build_pipeline() -> Pipeline:
    """Build the Profile + VLE + Trend logistic-regression model."""
    categorical = Pipeline(steps=[
        ("imputer", SimpleImputer(strategy="constant", fill_value="Unknown")),
        ("onehot", OneHotEncoder(handle_unknown="ignore")),
    ])
    numeric = Pipeline(steps=[
        ("imputer", SimpleImputer(strategy="median")),
        ("scaler", StandardScaler()),
    ])
    preprocessor = ColumnTransformer(transformers=[
        ("categorical", categorical, CATEGORICAL_FEATURES),
        ("numeric", numeric, NUMERIC_FEATURES),
    ])
    return Pipeline(steps=[
        ("preprocessor", preprocessor),
        ("classifier", LogisticRegression(max_iter=2000, random_state=RANDOM_STATE)),
    ])


def extract_trend_coefficients(model: Pipeline) -> pd.DataFrame:
    """Extract standardized logistic coefficients for trend features."""
    preprocessor = model.named_steps["preprocessor"]
    classifier = model.named_steps["classifier"]
    coefficients = pd.DataFrame({
        "feature": preprocessor.get_feature_names_out(),
        "coefficient": classifier.coef_[0],
    })
    mask = coefficients["feature"].apply(
        lambda name: any(feature in name for feature in TREND_FEATURES)
    )
    return coefficients.loc[mask].reset_index(drop=True)


def main() -> None:
    """Train the trend model and export its metrics and coefficients."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    train_data, test_data = load_partitioned_data()
    model = build_pipeline()
    model.fit(train_data[FEATURES], train_data[TARGET])
    probability = model.predict_proba(test_data[FEATURES])[:, 1]
    predicted = (probability >= CLASSIFICATION_THRESHOLD).astype(int)
    actual = test_data[TARGET]

    metrics = {
        "model": "Profile + VLE + Trend",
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
    pd.DataFrame([metrics]).to_csv(OUTPUT_DIR / "week4_trend_metrics.csv", index=False)

    predictions = test_data[ENROLMENT_KEY + [TARGET]].copy()
    predictions = predictions.rename(columns={TARGET: "actual_withdrawal"})
    predictions["predicted_probability"] = probability
    predictions.to_csv(OUTPUT_DIR / "week4_trend_test_predictions.csv", index=False)

    coefficients = extract_trend_coefficients(model)
    coefficients.to_csv(OUTPUT_DIR / "week4_trend_coefficients.csv", index=False)

    print("=" * 68)
    print("PROFILE + VLE + TREND MODEL")
    print("=" * 68)
    for name in ["roc_auc", "pr_auc", "accuracy", "precision", "recall", "f1"]:
        print(f"{name:<12}: {float(metrics[name]):.4f}")
    print("\nStandardized trend coefficients:")
    print(coefficients.to_string(index=False))
    print(f"\nFiles saved to: {OUTPUT_DIR.resolve()}")


if __name__ == "__main__":
    main()
