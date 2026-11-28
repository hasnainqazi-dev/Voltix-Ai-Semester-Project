# WattWise - Electricity Bill & Usage Analyzer

WattWise is a Programming for AI semester project. It estimates a household's electricity bill using Pakistan's slab-based tariff, forecasts daily consumption with Linear Regression, warns before the household reaches a costlier slab, groups similar households with K-Means, and flags unusual days. The models are trained on the London Smart Meters dataset (300 UK households). Billing is always Pakistani, using `course_project/tariffs/pk_tariff.csv` (currently **placeholder rates**). The forecast model is then tested on a small Pakistani dataset (PRECON or REWD-P).

Only methods from the course are used: Python, OOP, NumPy, Pandas, Matplotlib, scikit-learn and joblib.

## Folder structure

- `course_project/notebooks/` - seven notebooks, run in order (01 to 07)
- `course_project/core/` - shared Python code (OOP): tariff, billing, forecast and slab features, tests
- `course_project/core/service.py` - the `WattWise` class the backend calls (bill, month-end forecast, slab, cluster, unusual day)
- `course_project/tariffs/pk_tariff.csv` - Pakistani slab tariff
- `course_project/data/raw/` - the original datasets (not tracked by git)
- `course_project/data/processed/` - files made by the notebooks (not tracked by git)
- `course_project/models/` - saved models (`.joblib`)
- `api/` - Flask REST API over `core.service.WattWise` (see `api/README.md`); run with `flask --app api.app run` from the project root
- `app/` - Flutter app (web and Android) that calls the API (see `app/README.md`)
- `docs/` - proposal and viva documents

## Setup

1. Create a virtual environment:

   ```bash
   python -m venv .venv
   ```

2. Activate it:

   - Windows: `.venv\Scripts\activate`
   - macOS / Linux: `source .venv/bin/activate`

3. Install the requirements:

   ```bash
   pip install -r requirements.txt
   ```

4. Put the data files in `course_project/data/raw/`:

   - `daily_dataset.csv`, `informations_households.csv`, `uk_bank_holidays.csv`, `weather_daily_darksky.csv`, `acorn_details.csv`
   - `hhblock_dataset/` (the folder of `block_*.csv` files)
   - `pakistan/` - PRECON or REWD-P CSV files (only needed for notebook 07), and optionally `holidays.csv` with a `date` column

5. Run the tests (from the `course_project` folder). The service tests need the saved models in `models/`:

   ```bash
   cd course_project
   python -m core.test_billing
   python -m core.test_service
   python -m core.test_appliances
   python -m core.test_tips
   cd ..
   python -m api.test_api
   ```

6. Start Jupyter and run the notebooks in order. In each one, use **Kernel > Restart and Run All**:

   ```bash
   jupyter notebook
   ```

## Run order and what each notebook does

| # | Notebook | What it does | Saves |
|---|---|---|---|
| 01 | `01_data_loading_and_cleaning` | Loads the daily data. Picks 300 Std-tariff households with at least 99% valid days (1 Jul 2012 - 31 Jan 2014). Fills the few bad days by interpolation. Fixes swapped dates in the holiday file and adds a holiday flag. | `data/processed/clean_usage.csv` |
| 02 | `02_feature_engineering` | Builds the forecast features (previous day, previous week, 7-day average, day of week one-hot, holiday flag) with leakage checks. Also builds the monthly slab table (units by day 10, 15 and 20, plus the month-end total). | `features.csv`, `slab_dataset.csv` |
| 03 | `03_forecast_linear_regression` | Time-based split (test = last 4 months). Trains Linear Regression and compares it with "same as yesterday" (MAE, RMSE, R2). Includes residual plots, a weather experiment (not deployed), month-end projection and the unusual-day threshold (mean + 3 std). | `models/forecast_linear_regression.joblib`, `forecast_predictions.csv`, `month_end_projections.csv` |
| 04 | `04_slab_classification` | Labels each month with its Pakistani slab. Compares Logistic Regression, KNN, Decision Tree and SVM with 5-fold cross-validation grouped by household. Tests on unseen households and shows an early slab warning. | `models/slab_classifier.joblib`, `slab_predictions.csv` |
| 05 | `05_household_clustering_kmeans` | Builds a 48-slot average daily profile per household from the half-hourly data. Scales the profiles, chooses k with the elbow method and silhouette score, and names the clusters low / medium / high. | `models/household_kmeans.joblib`, `household_clusters.csv`, `household_profiles.csv` |
| 06 | `06_evaluation_and_saving_models` | Puts all scores in one table and turns the forecast error into a bill error in rupees. Bundles all models and demonstrates a bill, a slab prediction and a cluster for one household. | `models/wattwise_models.joblib`, `evaluation_summary.csv` |
| 07 | `07_pakistan_test` | Tests the saved London forecast model on Pakistani homes, without retraining, and compares it with the baseline and with London. Section 3d (per-house adaptation) refits the same Linear Regression on each house's first 60 days and compares it with the London model and the baseline, with and without zero-kWh days. Prints download instructions if `data/raw/pakistan/` is empty. | `pakistan_daily.csv`, `pakistan_test_results.csv`, `pakistan_adaptation_results.csv` |

All paths in the notebooks are relative (`../data/raw/...`), and `random_state=42` is used everywhere.
