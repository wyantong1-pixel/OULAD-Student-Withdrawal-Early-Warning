"""Optional explanatory analysis of baseline withdrawal associations.

This script is separate from the predictive model pipeline. Coefficients and
odds ratios describe adjusted associations; they are not causal effects and are
not used as the headline Week-4 prediction results.
"""

from pathlib import Path

import numpy as np
import pandas as pd
import statsmodels.formula.api as smf


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = PROJECT_ROOT / "data" / "processed" / "student_profile_base.csv"
OUTPUT_DIR = PROJECT_ROOT / "outputs" / "model_results"
OUTPUT_PATH = OUTPUT_DIR / "profile_odds_ratios.csv"

TARGET = "is_withdrawn"
REQUIRED_COLUMNS = [
    TARGET, "gender", "region", "highest_education", "imd_band", "age_band",
    "num_of_prev_attempts", "studied_credits", "disability", "code_module",
    "code_presentation",
]

FORMULA = """
is_withdrawn ~
C(gender)
+ C(region)
+ C(highest_education)
+ C(imd_band)
+ C(age_band)
+ num_of_prev_attempts
+ studied_credits
+ C(disability)
+ C(code_module)
+ C(code_presentation)
"""


def load_data() -> pd.DataFrame:
    """Load and validate the baseline student-profile export."""
    if not DATA_PATH.exists():
        raise FileNotFoundError(
            f"Profile data not found: {DATA_PATH}\n"
            "Export the SQL table student_profile_base to this path first."
        )
    data = pd.read_csv(DATA_PATH)
    missing = sorted(set(REQUIRED_COLUMNS) - set(data.columns))
    if missing:
        raise ValueError(f"Missing required columns: {missing}")
    if data[TARGET].isna().any() or not set(data[TARGET].unique()).issubset({0, 1}):
        raise ValueError(f"{TARGET} must contain only non-missing 0/1 values.")
    data["imd_band"] = data["imd_band"].fillna("Unknown")
    return data


def main() -> None:
    """Fit the explanatory logistic model and export odds ratios."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    data = load_data()
    fitted = smf.logit(formula=FORMULA, data=data).fit()
    intervals = fitted.conf_int()
    results = pd.DataFrame({
        "coefficient": fitted.params,
        "odds_ratio": np.exp(fitted.params),
        "ci_lower": np.exp(intervals[0]),
        "ci_upper": np.exp(intervals[1]),
        "p_value": fitted.pvalues,
    }).drop(index="Intercept", errors="ignore")
    results["significant_at_0_05"] = results["p_value"] < 0.05
    results.index.name = "feature"
    results.sort_values("p_value").to_csv(OUTPUT_PATH)

    print(fitted.summary())
    print("\nAdjusted odds ratios (associational, not causal):")
    print(results.sort_values("p_value").to_string())
    print(f"\nSaved to: {OUTPUT_PATH.resolve()}")


if __name__ == "__main__":
    main()
