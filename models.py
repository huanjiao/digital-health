from IPython.display import display

# %%
# Core libraries are available in Google Colab. Install only if missing.
import importlib.util
import subprocess
import sys
for package in ["statsmodels", "patsy"]:
    if importlib.util.find_spec(package) is None:
        subprocess.check_call([sys.executable, "-m", "pip", "install", "-q", package])

import json
from pathlib import Path
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns
import statsmodels.api as sm

from sklearn.base import BaseEstimator, TransformerMixin, clone
from sklearn.pipeline import Pipeline
from sklearn.linear_model import LinearRegression
from sklearn.ensemble import RandomForestRegressor
from sklearn.dummy import DummyRegressor
from sklearn.metrics import r2_score, mean_squared_error, mean_absolute_error
from sklearn.model_selection import train_test_split, KFold, cross_val_score
from sklearn.inspection import permutation_importance

RANDOM_STATE = 42
OUTPUT_DIR = Path("Hannah_Dong_Week10_outputs")
DATA_DIR = OUTPUT_DIR / "data"
DATA_DIR.mkdir(parents=True, exist_ok=True)
sns.set_theme(style="whitegrid", context="notebook")
pd.set_option("display.max_columns", 20)
pd.set_option("display.precision", 4)
print("Output directory:", OUTPUT_DIR.resolve())


# %%
BASE_URL = "https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2017/DataFiles"
FILENAMES = ["DEMO_J.XPT", "PAQ_J.XPT", "BMX_J.XPT"]

def load_nhanes(filename):
    """Download/cache a public XPT file, then validate it by parsing as SAS transport."""
    path = DATA_DIR / filename
    if not path.exists():
        urllib.request.urlretrieve(f"{BASE_URL}/{filename}", path)
    frame = pd.read_sas(path, format="xport")
    if frame["SEQN"].duplicated().any():
        raise ValueError(f"Duplicate participant IDs in {filename}")
    return frame

with ThreadPoolExecutor(max_workers=4) as pool:
    demo, paq, bmx = list(pool.map(load_nhanes, FILENAMES))

merged = (
    demo[["SEQN", "RIDAGEYR", "RIAGENDR", "DMDEDUC2"]]
    .merge(paq[["SEQN", "PAD680", "PAQ650"]], on="SEQN", validate="one_to_one")
    .merge(bmx[["SEQN", "BMXBMI"]], on="SEQN", validate="one_to_one")
    .rename(columns={"RIDAGEYR":"Age", "RIAGENDR":"SexCode",
                     "DMDEDUC2":"Education", "PAD680":"SedentaryMinutes",
                     "PAQ650":"VigorousCode", "BMXBMI":"BMI"})
)
print("Merged respondents:", f"{len(merged):,}")


# %%
# Record the NHANES special response codes before converting them to missing values.
SPECIAL_CODES = {
    "Education": {7: "refused", 9: "don't know"},
    "VigorousCode": {7: "refused", 9: "don't know"},
    "SedentaryMinutes": {7777: "refused", 9999: "don't know"},
}

audit_rows = []
for column, code_map in SPECIAL_CODES.items():
    for code_value, meaning in code_map.items():
        audit_rows.append({
            "Variable": column,
            "Special code": code_value,
            "Meaning": meaning,
            "Records coded": int((merged[column] == code_value).sum()),
        })
    audit_rows.append({
        "Variable": column,
        "Special code": "blank/NaN",
        "Meaning": "not recorded or not available",
        "Records coded": int(merged[column].isna().sum()),
    })

missing_audit = pd.DataFrame(audit_rows)
display(missing_audit)

# Recode special values to NaN; do not treat them as valid measurements.
for column, code_map in SPECIAL_CODES.items():
    merged[column] = merged[column].replace(list(code_map), np.nan)

print("Missing values after special-code recoding:")
display(merged[["BMI", "Education", "VigorousCode", "SedentaryMinutes"]]
        .isna().sum().rename("Missing N").to_frame())
missing_audit.to_csv(OUTPUT_DIR / "missing_special_code_audit.csv", index=False)


# %%
"""Reusable preprocessing and metrics for the customized BMI analysis."""
import numpy as np
import pandas as pd
from sklearn.base import BaseEstimator, TransformerMixin
from sklearn.metrics import r2_score, mean_squared_error, mean_absolute_error


def prepare_sample(raw):
    """Reproduce the original adult filter and return the common comparison sample."""
    baseline = raw.loc[
        (raw['Age'] >= 20)
        & raw['SexCode'].isin([1, 2])
        & raw['Education'].isin([1, 2, 3, 4, 5])
        & raw['BMI'].notna() & (raw['BMI'] > 0)
        & raw['SedentaryMinutes'].between(0, 1440)
    ].copy()
    baseline['Female'] = (baseline['SexCode'] == 2).astype(float)
    baseline['SedentaryHours'] = baseline['SedentaryMinutes'] / 60.0
    common = baseline.loc[baseline['VigorousCode'].isin([1, 2])].copy()
    common['VigorousActive'] = common['VigorousCode'].map({1: 1., 2: 0.})
    return baseline, common


class ModelFeatures(BaseEstimator, TransformerMixin):
    """Keep preprocessing inside the pipeline so CV uses only fold-training means."""
    def __init__(self, mode='updated'):
        self.mode = mode

    def fit(self, X, y=None):
        if self.mode not in ['baseline', 'updated']:
            raise ValueError('mode must be baseline or updated')
        self.age_center_ = float(X['Age'].mean())
        self.sedentary_center_ = float(X['SedentaryHours'].mean())
        return self

    def transform(self, X):
        if self.mode == 'baseline':
            return X[['Age', 'Female', 'Education', 'SedentaryHours']].astype(float).copy()
        out = pd.DataFrame(index=X.index)
        # Centering aids interpretation; the added squares/interactions change model fit.
        out['Age_c10'] = (X['Age'] - self.age_center_) / 10.0
        out['Female'] = X['Female'].astype(float)
        out['Sedentary_c'] = X['SedentaryHours'] - self.sedentary_center_
        out['VigorousActive'] = X['VigorousActive'].astype(float)
        out['Age_c10_sq'] = out['Age_c10'] ** 2
        out['Sedentary_c_sq'] = out['Sedentary_c'] ** 2
        out['Sedentary_x_Vigorous'] = out['Sedentary_c'] * out['VigorousActive']
        # Official education codes define the categories; code 1 is the reference.
        for level in [2, 3, 4, 5]:
            out[f'Education_{level}'] = (X['Education'] == level).astype(float)
        return out


def regression_metrics(y_true, predictions):
    """Report errors on the BMI scale; lower RMSE/MAE and higher R2 are preferred."""
    return {
        'R2': float(r2_score(y_true, predictions)),
        'RMSE': float(np.sqrt(mean_squared_error(y_true, predictions))),
        'MAE': float(mean_absolute_error(y_true, predictions)),
    }


# %%
original_sample, analytic = prepare_sample(merged)
baseline_columns = ["Age", "Female", "Education", "SedentaryHours"]
raw_columns = baseline_columns + ["VigorousActive"]
full_X = sm.add_constant(original_sample[baseline_columns], has_constant="add")
original_fit = sm.OLS(original_sample["BMI"], full_X).fit()

sample_table = pd.DataFrame({
    "Stage":["Original progress-report sample", "Common model-comparison sample",
             "Removed for invalid vigorous-activity response"],
    "N":[len(original_sample), len(analytic), len(original_sample)-len(analytic)]
})
display(sample_table)
display(pd.DataFrame({"Original full-sample N":[int(original_fit.nobs)],
    "R2":[original_fit.rsquared], "Adjusted R2":[original_fit.rsquared_adj]}))
display(analytic[raw_columns + ["BMI"]].describe().T)

# Reproduction checks identify changed files or an accidental filter change.
assert len(original_sample) == 5128
assert len(analytic) == len(original_sample)
assert np.isclose(original_fit.rsquared, 0.02099626460335613, atol=1e-7)
assert analytic["SEQN"].is_unique
assert analytic[raw_columns + ["BMI"]].notna().all().all()
sample_table.to_csv(OUTPUT_DIR / "sample_flow.csv", index=False)
print("Original full-sample baseline reproduced. Main held-out comparison follows.")


# %%
X = analytic[raw_columns].copy()
y = analytic["BMI"].copy()
X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.20, random_state=RANDOM_STATE)
assert set(X_train.index).isdisjoint(X_test.index)

models = {
    "Baseline OLS": Pipeline([("features", ModelFeatures("baseline")),
                               ("model", LinearRegression())]),
    "Updated OLS": Pipeline([("features", ModelFeatures("updated")),
                              ("model", LinearRegression())]),
    "Random forest": Pipeline([("features", ModelFeatures("updated")),
        ("model", RandomForestRegressor(n_estimators=300, min_samples_leaf=15,
                    max_features=0.8, random_state=RANDOM_STATE, n_jobs=-1))]),
}
# This supplementary forest is fixed in advance, not tuned on test outcomes.
benchmark = DummyRegressor(strategy="mean")

print(f"Training sample: {len(X_train):,}; held-out test sample: {len(X_test):,}")
feature_preview = ModelFeatures("updated").fit(X_train).transform(X_train)
display(pd.DataFrame({"Updated model term":feature_preview.columns}))
display(feature_preview.head())
feature_preview.head().to_csv(OUTPUT_DIR / "engineered_feature_preview.csv", index=False)


# %%
cv = KFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)
cv_rows = []
for name, model in models.items():
    rmse_folds = -cross_val_score(model, X_train, y_train, cv=cv,
        scoring="neg_root_mean_squared_error", n_jobs=1)
    cv_rows.append({"Model":name, "CV_RMSE_mean":rmse_folds.mean(),
                   "CV_RMSE_SD":rmse_folds.std(ddof=1),
                   "CV_RMSE_SE":rmse_folds.std(ddof=1)/np.sqrt(len(rmse_folds))})
cv_table = pd.DataFrame(cv_rows).set_index("Model")
best_cv_name = cv_table["CV_RMSE_mean"].idxmin()
cv_limit = cv_table.loc[best_cv_name, "CV_RMSE_mean"] + cv_table.loc[best_cv_name, "CV_RMSE_SE"]
selected_name = next(name for name in models if cv_table.loc[name, "CV_RMSE_mean"] <= cv_limit)
display(cv_table)
print("Lowest mean CV RMSE:", best_cv_name)
print("One-SE selection threshold:", round(cv_limit, 4))
print("Provisional recommended model:", selected_name)
cv_table.to_csv(OUTPUT_DIR / "training_cv_comparison.csv")


# %%
comparison_rows, predictions, ols_fits = [], {}, {}
for name, model in models.items():
    model.fit(X_train, y_train)
    predictions[name] = model.predict(X_test)
    row = {"Model":name, **regression_metrics(y_test, predictions[name])}
    if name.endswith("OLS"):
        transformed = model.named_steps["features"].transform(X_train)
        fit = sm.OLS(y_train, sm.add_constant(transformed, has_constant="add")).fit()
        ols_fits[name] = fit
        row["Training_AIC"] = float(fit.aic)
        row["Training_adjusted_R2"] = float(fit.rsquared_adj)
        # Verify the sklearn OLS and statsmodels OLS predictions agree.
        test_design = sm.add_constant(model.named_steps["features"].transform(X_test), has_constant="add")
        assert np.allclose(fit.predict(test_design), predictions[name], atol=1e-7)
    else:
        row["Training_AIC"] = np.nan
        row["Training_adjusted_R2"] = np.nan
    comparison_rows.append(row)

benchmark.fit(X_train, y_train)
comparison_rows.append({"Model":"Mean-only benchmark",
    **regression_metrics(y_test, benchmark.predict(X_test)),
    "Training_AIC":np.nan, "Training_adjusted_R2":np.nan})
comparison = pd.DataFrame(comparison_rows).set_index("Model")
display(comparison)
delta = comparison.loc["Updated OLS", ["R2","RMSE","MAE","Training_AIC"]] - comparison.loc["Baseline OLS", ["R2","RMSE","MAE","Training_AIC"]]
display(delta.to_frame("Updated minus baseline"))
comparison.to_csv(OUTPUT_DIR / "model_comparison.csv")
delta.to_csv(OUTPUT_DIR / "updated_minus_baseline.csv")

fig, axes = plt.subplots(1, 3, figsize=(12, 4.1))
for ax, metric, title in zip(axes, ["R2","RMSE","MAE"],
    ["Test R² — higher is better", "Test RMSE — lower is better", "Test MAE — lower is better"]):
    values = comparison.loc[list(models), metric]
    ax.bar(values.index, values.values, color=["#527DA8","#308B79","#D18B45"])
    ax.set_title(title, fontsize=11)
    ax.tick_params(axis="x", rotation=20)
    for i, value in enumerate(values):
        ax.text(i, value, f"{value:.3f}", ha="center", va="bottom", fontsize=9)
fig.suptitle("BMI prediction on identical held-out participants", fontweight="bold")
fig.tight_layout()
fig.savefig(OUTPUT_DIR / "model_comparison.png", dpi=220, bbox_inches="tight")
plt.show()


# %%
fig, axes = plt.subplots(1, 2, figsize=(11, 4.4), sharey=True)
for ax, name, color in zip(axes, ["Baseline OLS","Updated OLS"], ["#527DA8","#308B79"]):
    pred = predictions[name]
    residuals = y_test.to_numpy() - pred
    ax.scatter(pred, residuals, s=17, alpha=0.36, color=color, edgecolor="none")
    ax.axhline(0, color="#9E433A", linestyle="--")
    bins = pd.DataFrame({"prediction":pred, "residual":residuals})
    bins["bin"] = pd.qcut(bins["prediction"], q=10, duplicates="drop")
    trend = bins.groupby("bin", observed=True)[["prediction","residual"]].mean()
    ax.plot(trend["prediction"], trend["residual"], color="#222222", marker="o", linewidth=1.5, label="Decile mean residual")
    ax.set_title(name)
    ax.set_xlabel("Predicted BMI")
    ax.set_ylabel("Residual in BMI units")
    ax.legend(fontsize=8)
fig.suptitle("OLS residual diagnostics on the test sample", fontweight="bold")
fig.tight_layout()
fig.savefig(OUTPUT_DIR / "residual_diagnostics.png", dpi=220, bbox_inches="tight")
plt.show()

fig, ax = plt.subplots(figsize=(6.4, 5.1))
for name, color in [("Baseline OLS","#527DA8"),("Updated OLS","#308B79")]:
    ax.scatter(y_test, predictions[name], alpha=0.24, s=17, label=name, color=color, edgecolor="none")
limits = [min(y_test.min(), min(v.min() for v in predictions.values()))-1,
          max(y_test.max(), max(v.max() for v in predictions.values()))+1]
ax.plot(limits, limits, "--", color="#444444", label="Perfect predictions")
ax.set(xlim=limits, ylim=limits, xlabel="Observed BMI", ylabel="Predicted BMI",
       title="Observed versus predicted BMI")
ax.legend(fontsize=9)
fig.tight_layout()
fig.savefig(OUTPUT_DIR / "observed_vs_predicted.png", dpi=220, bbox_inches="tight")
plt.show()


# %%
source_labels = {
    "Age":"Age including squared term",
    "Female":"Recorded sex (female indicator)",
    "Education":"Education including all indicators",
    "SedentaryHours":"Sedentary time including square and interaction",
    "VigorousActive":"Vigorous recreation including interaction",
}
importance_tables = {}
for name in ["Baseline OLS", "Updated OLS"]:
    permutation = permutation_importance(models[name], X_test, y_test,
        scoring="neg_root_mean_squared_error", n_repeats=30,
        random_state=RANDOM_STATE, n_jobs=1)
    table = pd.DataFrame({"Source":raw_columns,
        "Importance_RMSE":permutation.importances_mean,
        "Permutation_SD":permutation.importances_std})
    importance_tables[name] = table
    table.to_csv(OUTPUT_DIR / (name.lower().replace(" ","_")+"_source_importance.csv"), index=False)

importance = importance_tables["Updated OLS"].copy()
importance["Label"] = importance["Source"].map(source_labels)
importance = importance.sort_values("Importance_RMSE", ascending=False)
display(importance)
baseline_imp = importance_tables["Baseline OLS"].set_index("Source")["Importance_RMSE"]
importance_comparison = importance.set_index("Source")[["Importance_RMSE"]].rename(columns={"Importance_RMSE":"Updated"})
importance_comparison["Baseline"] = baseline_imp
display(importance_comparison)

fig, ax = plt.subplots(figsize=(10, 4.9))
plot_data = importance.sort_values("Importance_RMSE")
ax.barh(plot_data["Label"], plot_data["Importance_RMSE"],
        xerr=plot_data["Permutation_SD"], color="#308B79", alpha=0.9)
ax.axvline(0, color="#444444", linewidth=0.8)
ax.set_title("Updated OLS source-predictor importance", fontweight="bold")
ax.set_xlabel("Increase in held-out RMSE after permutation (BMI units)")
fig.tight_layout()
fig.savefig(OUTPUT_DIR / "updated_feature_importance.png", dpi=220, bbox_inches="tight")
plt.show()

# The coefficient table identifies engineered terms separately, but raw
# coefficients are not ranked as importance because units differ.
coefficients = pd.DataFrame({"Term":ols_fits["Updated OLS"].params.index,
    "Coefficient":ols_fits["Updated OLS"].params.values})
display(coefficients)
coefficients.to_csv(OUTPUT_DIR / "updated_ols_coefficients.csv", index=False)


# %%
print("ORIGINAL PROGRESS-REPORT BASELINE")
print(f"N={len(original_sample):,}; full-sample R²={original_fit.rsquared:.4f}")
print("\nUPDATED MINUS BASELINE ON HELD-OUT DATA")
print(delta.round(4).to_string())
print("\nPROVISIONAL MODEL RECOMMENDATION")
print(selected_name, "was selected using training CV and the one-SE simplicity rule.")
print("Test-set metrics:", regression_metrics(y_test, predictions[selected_name]))
print("\nMost influential updated OLS source predictors:")
print(importance[["Label","Importance_RMSE"]].head(3).to_string(index=False))
print("\nLimitations: unweighted, cross-sectional, self-reported behaviors, low explained variance.")
print("BMI alone is not a complete health assessment; no clinical or AI-effectiveness claim is made.")

result_bundle = {
    "n_original":len(original_sample), "n_common":len(analytic),
    "n_train":len(X_train), "n_test":len(X_test),
    "original_r2":float(original_fit.rsquared),
    "original_adjusted_r2":float(original_fit.rsquared_adj),
    "recommended_model":selected_name, "best_cv_model":best_cv_name,
    "one_se_threshold":float(cv_limit),
    "metrics":comparison.reset_index().replace({np.nan:None}).to_dict(orient="records"),
    "cv":cv_table.reset_index().to_dict(orient="records"),
    "delta":{key:float(value) for key,value in delta.items()},
    "importance":importance.to_dict(orient="records"),
    "coefficients":coefficients.to_dict(orient="records"),
}
(OUTPUT_DIR / "results.json").write_text(json.dumps(result_bundle, indent=2))
analytic.to_csv(OUTPUT_DIR / "common_analytic_sample.csv", index=False)
pd.DataFrame({"SEQN":analytic.loc[X_test.index,"SEQN"], "Observed_BMI":y_test,
    **{name:pred for name,pred in predictions.items()}}).to_csv(OUTPUT_DIR / "test_predictions.csv", index=False)
print("\nSaved files:")
for file in sorted(OUTPUT_DIR.iterdir()):
    if file.is_file():
        print(file.name)
