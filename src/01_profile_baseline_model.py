"""Train the profile-only Week-4 landmark baseline model.

The script uses the same Week-4 eligible cohort as the VLE and trend models.
Students, rather than enrolment rows, are assigned to the train or test set so
the same student cannot appear in both partitions.

Outputs
-------
outputs/model_results/week4_split_manifest.csv
    Reusable enrolment-level train/test assignments for Models 1-3.
outputs/model_results/profile_baseline_metrics.csv
    Held-out performance for the profile-only baseline.
outputs/model_results/profile_baseline_test_predictions.csv
    Test-cohort probabilities used for QA and later comparison.
"""

from pathlib import Path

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
from sklearn.model_selection import GroupShuffleSplit
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = (
    PROJECT_ROOT
    / "data"
    / "processed"
    / "student_model_week4_landmark_final.csv"
)
OUTPUT_DIR = PROJECT_ROOT / "outputs" / "model_results"

TARGET = "is_withdrawn"
GROUP_COLUMN = "id_student"
ENROLMENT_KEY = ["id_student", "code_module", "code_presentation"]

TEST_SIZE = 0.20
RANDOM_STATE = 42
CLASSIFICATION_THRESHOLD = 0.50

CATEGORICAL_FEATURES = [
    "code_module",
    "code_presentation",
    "gender",
    "region",
    "highest_education",
    "imd_band",
    "age_band",
    "disability",
]

NUMERIC_FEATURES = [
    "num_of_prev_attempts",
    "studied_credits",
]

PROFILE_FEATURES = CATEGORICAL_FEATURES + NUMERIC_FEATURES
REQUIRED_COLUMNS = ENROLMENT_KEY + PROFILE_FEATURES + [TARGET]


def load_data(path: Path) -> pd.DataFrame:
    """Load and validate the Week-4 landmark modeling cohort."""
    if not path.exists():
        raise FileNotFoundError(
            f"Modeling data not found: {path}\n"
            "Export student_model_week4_landmark_final before running this script."
        )

    data = pd.read_csv(path)

    missing_columns = sorted(set(REQUIRED_COLUMNS) - set(data.columns))
    if missing_columns:
        raise ValueError(f"Missing required columns: {missing_columns}")

    duplicate_count = int(data.duplicated(ENROLMENT_KEY).sum())
    if duplicate_count:
        raise ValueError(
            f"Expected one row per enrolment; found {duplicate_count} duplicates."
        )

    target_values = set(data[TARGET].dropna().unique())
    if not target_values.issubset({0, 1}) or data[TARGET].isna().any():
        raise ValueError(f"{TARGET} must contain only non-missing 0/1 values.")

    if data[TARGET].nunique() != 2:
        raise ValueError(f"{TARGET} must contain both outcome classes.")

    return data


def create_split(data: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Create a reproducible student-grouped train/test split."""
    splitter = GroupShuffleSplit(
        n_splits=1,
        test_size=TEST_SIZE,
        random_state=RANDOM_STATE,
    )

    train_index, test_index = next(
        splitter.split(
            data[PROFILE_FEATURES],
            data[TARGET],
            groups=data[GROUP_COLUMN],
        )
    )

    train_data = data.iloc[train_index].copy()
    test_data = data.iloc[test_index].copy()

    overlap = set(train_data[GROUP_COLUMN]) & set(test_data[GROUP_COLUMN])
    if overlap:
        raise RuntimeError(
            f"Student leakage detected across partitions: {len(overlap)} students."
        )

    return train_data, test_data


def build_pipeline() -> Pipeline:
    """Build the preprocessing and logistic-regression pipeline."""
    categorical_transformer = Pipeline(
        steps=[
            (
                "imputer",
                SimpleImputer(strategy="constant", fill_value="Unknown"),
            ),
            (
                "onehot",
                OneHotEncoder(handle_unknown="ignore"),
            ),
        ]
    )

    numeric_transformer = Pipeline(
        steps=[
            ("imputer", SimpleImputer(strategy="median")),
            ("scaler", StandardScaler()),
        ]
    )

    preprocessor = ColumnTransformer(
        transformers=[
            ("categorical", categorical_transformer, CATEGORICAL_FEATURES),
            ("numeric", numeric_transformer, NUMERIC_FEATURES),
        ]
    )

    return Pipeline(
        steps=[
            ("preprocessor", preprocessor),
            (
                "classifier",
                LogisticRegression(
                    max_iter=2000,
                    random_state=RANDOM_STATE,
                ),
            ),
        ]
    )


def calculate_metrics(
    actual: pd.Series,
    probability: pd.Series,
) -> tuple[dict[str, float | int | str], list[list[int]]]:
    """Calculate held-out discrimination and threshold metrics."""
    predicted = (probability >= CLASSIFICATION_THRESHOLD).astype(int)
    matrix = confusion_matrix(actual, predicted)

    metrics: dict[str, float | int | str] = {
        "model": "Profile Only - Week 4 Landmark",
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

    return metrics, matrix.tolist()


def export_split_manifest(
    train_data: pd.DataFrame,
    test_data: pd.DataFrame,
) -> Path:
    """Export enrolment assignments for reuse by subsequent models."""
    train_manifest = train_data[ENROLMENT_KEY].copy()
    train_manifest["split"] = "train"

    test_manifest = test_data[ENROLMENT_KEY].copy()
    test_manifest["split"] = "test"

    manifest = pd.concat(
        [train_manifest, test_manifest],
        ignore_index=True,
    ).sort_values(ENROLMENT_KEY, ignore_index=True)

    output_path = OUTPUT_DIR / "week4_split_manifest.csv"
    manifest.to_csv(output_path, index=False)
    return output_path


def main() -> None:
    """Train, evaluate, and export the profile-only baseline."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    data = load_data(DATA_PATH)
    train_data, test_data = create_split(data)

    model = build_pipeline()
    model.fit(train_data[PROFILE_FEATURES], train_data[TARGET])

    probabilities = pd.Series(
        model.predict_proba(test_data[PROFILE_FEATURES])[:, 1],
        index=test_data.index,
        name="predicted_probability",
    )

    metrics, matrix = calculate_metrics(test_data[TARGET], probabilities)

    metrics_path = OUTPUT_DIR / "profile_baseline_metrics.csv"
    pd.DataFrame([metrics]).to_csv(metrics_path, index=False)

    predictions = test_data[ENROLMENT_KEY + [TARGET]].copy()
    predictions = predictions.rename(columns={TARGET: "actual_withdrawal"})
    predictions["predicted_probability"] = probabilities

    predictions_path = OUTPUT_DIR / "profile_baseline_test_predictions.csv"
    predictions.to_csv(predictions_path, index=False)

    manifest_path = export_split_manifest(train_data, test_data)

    print("=" * 64)
    print("PROFILE-ONLY WEEK-4 LANDMARK BASELINE")
    print("=" * 64)
    print(f"Cohort rows:          {len(data):,}")
    print(f"Unique students:      {data[GROUP_COLUMN].nunique():,}")
    print(f"Train rows:           {len(train_data):,}")
    print(f"Test rows:            {len(test_data):,}")
    print(f"Train withdrawal rate:{train_data[TARGET].mean():.4f}")
    print(f"Test withdrawal rate: {test_data[TARGET].mean():.4f}")

    print("\nHeld-out metrics:")
    for name in ["roc_auc", "pr_auc", "accuracy", "precision", "recall", "f1"]:
        print(f"{name:<12}: {float(metrics[name]):.4f}")

    print("\nConfusion matrix at threshold 0.50:")
    print(pd.DataFrame(matrix, index=["actual_0", "actual_1"], columns=["pred_0", "pred_1"]))

    print("\nFiles saved:")
    print(metrics_path)
    print(predictions_path)
    print(manifest_path)


if __name__ == "__main__":
    main()
