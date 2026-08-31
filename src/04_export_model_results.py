"""Combine scripts 01-03 outputs into final Power BI result tables."""

from pathlib import Path

import pandas as pd


PROJECT_ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = PROJECT_ROOT / "outputs" / "model_results"
BASELINE_METRICS_PATH = OUTPUT_DIR / "profile_baseline_metrics.csv"
VLE_METRICS_PATH = OUTPUT_DIR / "week4_vle_metrics.csv"
TREND_METRICS_PATH = OUTPUT_DIR / "week4_trend_metrics.csv"
CAPACITY_PATH = OUTPUT_DIR / "intervention_capacity.csv"
SELECTED_FINAL_MODEL = "Profile + Week 1-4 VLE"
RECOMMENDED_CAPACITY_PCT = 20.0


def read_single_row(path: Path) -> pd.Series:
    """Read a one-row metrics file."""
    if not path.exists():
        raise FileNotFoundError(f"Required model output not found: {path}")
    data = pd.read_csv(path)
    if len(data) != 1:
        raise ValueError(f"Expected one row in {path}; found {len(data)}.")
    return data.iloc[0]


def build_model_comparison() -> pd.DataFrame:
    """Combine the three held-out model results."""
    rows = [
        read_single_row(BASELINE_METRICS_PATH),
        read_single_row(VLE_METRICS_PATH),
        read_single_row(TREND_METRICS_PATH),
    ]
    comparison = pd.DataFrame(rows)[["model", "roc_auc", "pr_auc"]].copy()
    profile_roc = float(comparison.iloc[0]["roc_auc"])
    profile_pr = float(comparison.iloc[0]["pr_auc"])
    comparison["delta_roc_auc_vs_profile"] = comparison["roc_auc"] - profile_roc
    comparison["delta_pr_auc_vs_profile"] = comparison["pr_auc"] - profile_pr
    comparison["selected_final_model"] = (
        comparison["model"] == SELECTED_FINAL_MODEL
    ).astype(int)
    return comparison


def build_prediction_summary(comparison: pd.DataFrame, capacity: pd.DataFrame) -> pd.DataFrame:
    """Build the one-row numeric executive summary."""
    baseline = comparison.iloc[0]
    final = comparison.loc[comparison["model"] == SELECTED_FINAL_MODEL].iloc[0]
    recommended = capacity.loc[
        capacity["capacity_pct"].round(8) == RECOMMENDED_CAPACITY_PCT
    ]
    if len(recommended) != 1:
        raise ValueError(f"Expected one {RECOMMENDED_CAPACITY_PCT:g}% capacity row.")
    recommended = recommended.iloc[0]
    final_metrics = read_single_row(VLE_METRICS_PATH)
    return pd.DataFrame([{
        "landmark_week": 4,
        "test_cohort_size": int(final_metrics["test_rows"]),
        "test_future_withdrawals": int(final_metrics["test_withdrawals"]),
        "test_future_withdrawal_rate": float(final_metrics["test_withdrawal_rate"]),
        "profile_roc_auc": float(baseline["roc_auc"]),
        "profile_pr_auc": float(baseline["pr_auc"]),
        "final_roc_auc": float(final["roc_auc"]),
        "final_pr_auc": float(final["pr_auc"]),
        "roc_auc_improvement": float(final["delta_roc_auc_vs_profile"]),
        "pr_auc_improvement": float(final["delta_pr_auc_vs_profile"]),
        "recommended_capacity_pct": float(recommended["capacity_pct"]),
        "withdrawal_recall_pct": float(recommended["recall_pct"]),
        "precision_pct": float(recommended["precision_pct"]),
        "lift": float(recommended["lift"]),
    }])


def main() -> None:
    """Create the final dashboard-ready model result files."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    if not CAPACITY_PATH.exists():
        raise FileNotFoundError(f"Capacity output not found: {CAPACITY_PATH}\nRun script 02 first.")
    capacity = pd.read_csv(CAPACITY_PATH)
    comparison = build_model_comparison()
    summary = build_prediction_summary(comparison, capacity)
    comparison.to_csv(OUTPUT_DIR / "model_comparison.csv", index=False)
    summary.to_csv(OUTPUT_DIR / "prediction_summary.csv", index=False)

    print("=" * 68)
    print("FINAL MODEL RESULTS EXPORTED")
    print("=" * 68)
    print("\nModel comparison:")
    print(comparison.round(4).to_string(index=False))
    print("\nPrediction summary:")
    print(summary.round(4).to_string(index=False))
    print(f"\nFiles saved to: {OUTPUT_DIR.resolve()}")


if __name__ == "__main__":
    main()
