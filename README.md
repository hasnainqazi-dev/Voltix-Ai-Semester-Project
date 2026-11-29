# WattWise - Electricity Bill & Usage Analyzer

WattWise is a Programming for AI semester project. From daily meter readings it:

- calculates a household's electricity bill with Pakistan's slab-based tariff (slabs, fixed charge, tax);
- forecasts daily use with Linear Regression (next 7 days and the month-end total);
- warns before the household reaches a costlier slab (with a slab classifier as a second opinion);
- breaks the bill down by appliance and gives rule-based saving tips;
- shows monthly and daily usage charts, flags unusual days, and groups similar households with K-Means.

The models are trained on the London Smart Meters dataset (300 UK households) and tested, without retraining, on 41 Pakistani homes (PRECON). Billing is always Pakistani. Only methods from the course are used: Python, OOP, NumPy, Pandas, Matplotlib, scikit-learn and joblib (no deep learning, no XGBoost or LightGBM).

The project has three parts: the course notebooks and core code (`course_project/`), a Flask REST API (`api/`) and a Flutter app for web and Android (`app/`).

> **Tariff rates are placeholders.** Every rupee amount (bills, slab warnings, appliance costs, tips) uses `course_project/tariffs/pk_tariff.csv`, which still contains example rates, not the real Pakistani tariff. See [Updating the tariff](#updating-the-tariff) for exactly what to edit.

Results, limitations and viva preparation are in [`docs/viva/`](docs/viva/).

## Folder structure

- `course_project/notebooks/` - seven notebooks, run in order (01 to 07)
- `course_project/core/` - shared Python code (OOP): tariff, billing, forecast and slab features, appliance breakdown, saving tips, tests
- `course_project/core/service.py` - the `WattWise` class the API calls
- `course_project/tariffs/pk_tariff.csv` - Pakistani slab tariff (**placeholder rates**)
- `course_project/data/raw/` - the original datasets (not tracked by git)
- `course_project/data/processed/` - files made by the notebooks (not tracked by git)
- `course_project/models/` - saved models (`.joblib`, tracked so the API works on a fresh clone)
- `api/` - Flask REST API (see [`api/README.md`](api/README.md) for every endpoint with real example responses)
- `app/` - Flutter app (see [`app/README.md`](app/README.md))
- `docs/proposal/` - project proposal; `docs/viva/` - results summary, limitations, viva questions

## Setup

1. Create and activate a virtual environment (Python 3.14 was used):

   ```bash
   python -m venv .venv
   .venv\Scripts\activate            # Windows
   source .venv/bin/activate         # macOS / Linux
   ```

2. Install the pinned requirements (the saved models need scikit-learn 1.9.1 exactly):

   ```bash
   pip install -r requirements.txt
   ```

3. Put the data files in `course_project/data/raw/`:

   - `daily_dataset.csv`, `informations_households.csv`, `uk_bank_holidays.csv`, `weather_daily_darksky.csv`, `acorn_details.csv`
   - `hhblock_dataset/` (the folder of `block_*.csv` files)
   - `pakistan/` - the PRECON `House*.csv` files (only needed for notebook 07), and optionally `holidays.csv` with a `date` column

## Run order

| Step | Command (from the project root unless stated) | What it does |
|---|---|---|
| 1 | Run notebooks 01 to 07 in Jupyter (`jupyter notebook`, then **Kernel > Restart and Run All** in each) | Cleans the data, trains and evaluates the models, saves them to `course_project/models/` |
| 2 | `python -m api.seed_demo` | Creates a demo household (60 days of London household MAC000108) in `api/wattwise.db` |
| 3 | `flask --app api.app run` | Starts the API at http://127.0.0.1:5000 |
| 4 | `cd app` then `flutter run -d chrome` | Starts the app (see below for Android) |

The saved models are already in git, so steps 2 to 4 work without re-running the notebooks; step 2 needs `data/processed/` from notebooks 01 and 05.

### Notebooks

| # | Notebook | What it does | Saves |
|---|---|---|---|
| 01 | `01_data_loading_and_cleaning` | Loads the daily data. Picks 300 Std-tariff households with at least 99% valid days (1 Jul 2012 - 31 Jan 2014). Fills the few bad days by interpolation. Fixes swapped dates in the holiday file and adds a holiday flag. | `data/processed/clean_usage.csv` |
| 02 | `02_feature_engineering` | Builds the forecast features (previous day, previous week, 7-day average, day of week one-hot, holiday flag) with leakage checks. Also builds the monthly slab table (units by day 10, 15 and 20, plus the month-end total). | `features.csv`, `slab_dataset.csv` |
| 03 | `03_forecast_linear_regression` | Time-based split (test = last 4 months). Trains Linear Regression and compares it with "same as yesterday" (MAE, RMSE, R2, train vs test). Includes residual plots, a weather experiment (not deployed), month-end projection (compared with the average-so-far rule on MAE, RMSE, R2 and how often each puts the month in the right slab) and the unusual-day threshold (mean + 3 std). | `models/forecast_linear_regression.joblib`, `forecast_predictions.csv`, `month_end_projections.csv` |
| 04 | `04_slab_classification` | Labels each month with its Pakistani slab. Compares Logistic Regression, KNN, Decision Tree and SVM with 5-fold cross-validation grouped by household. Tests on unseen households, with a confusion matrix and an early slab warning. | `models/slab_classifier.joblib`, `slab_predictions.csv` |
| 05 | `05_household_clustering_kmeans` | Builds a 48-slot average daily profile per household from the half-hourly data. Scales the profiles, chooses k with the elbow method and silhouette score, and names the clusters low / medium / high. | `models/household_kmeans.joblib`, `household_clusters.csv`, `household_profiles.csv` |
| 06 | `06_evaluation_and_saving_models` | Puts all scores in one table and turns the forecast error into a bill error in rupees. Bundles all models and demonstrates a bill, a slab prediction and a cluster for one household. | `models/wattwise_models.joblib`, `evaluation_summary.csv` |
| 07 | `07_pakistan_test` | Tests the saved London forecast model on 41 PRECON homes, without retraining, and compares it with the baseline and with London. Section 3d (per-house adaptation) refits the same Linear Regression on each house's first 60 days, with and without zero-kWh days. | `pakistan_daily.csv`, `pakistan_test_results.csv`, `pakistan_adaptation_results.csv` |

All paths in the notebooks are relative (`../data/raw/...`), splits are time-based for forecasting and grouped by household for the classifier, and `random_state=42` is used everywhere.

## Tests

```bash
cd course_project
python -m core.test_billing
python -m core.test_service
python -m core.test_appliances
python -m core.test_tips
cd ..
python -m api.test_api
python -m api.smoke_test        # starts the real API on a temporary demo database and calls every endpoint

cd app
flutter analyze
flutter test
```

The Python tests use the saved models but no files from `data/`; the smoke test needs `data/processed/`. On Windows, `flutter test` sometimes stops early because Flutter's own test runner (`flutter_tester`) crashes (exit code -1073741819). This is not a test failure: run it again.

## Start the API

```bash
python -m api.seed_demo                       # once: the demo household
flask --app api.app run                       # http://127.0.0.1:5000, for web and the Android emulator
flask --app api.app run --host 0.0.0.0        # also reachable from a real phone on the same Wi-Fi
```

## Start the Flutter app

Start the API first. Then, from the `app` folder:

**Web (Chrome)**

```bash
flutter pub get
flutter run -d chrome
```

The default API address `http://127.0.0.1:5000` works as is. In Settings, select "Demo household (London MAC000108)".

**Android emulator** (create one in Android Studio > Device Manager; accept the SDK licenses once with `flutter doctor --android-licenses`)

```bash
flutter emulators --launch <emulator_id>
flutter run
```

In the app: Settings > tap "Android emulator" (sets `http://10.0.2.2:5000`, the emulator's name for your computer).

**Real Android phone** (same Wi-Fi as the computer, USB debugging on)

1. Start the API with `flask --app api.app run --host 0.0.0.0` and allow Python through Windows Firewall.
2. Find the computer's IPv4 address with `ipconfig`, for example `192.168.1.20`.
3. `flutter devices`, then `flutter run -d <device_id>` (or install `build/app/outputs/flutter-apk/app-release.apk` from `flutter build apk --release`).
4. In the app: Settings > API base URL = `http://192.168.1.20:5000` (your IP) > Save and test.

## Updating the tariff

The rates in `course_project/tariffs/pk_tariff.csv` are **placeholders**. Replace them with the official rates; do not change the column names.

| Row (`item` column) | Columns to edit | Meaning |
|---|---|---|
| `slab` (one row per slab, in order) | `slab_start`, `slab_end`, `rate_per_unit` | Units from `slab_start` to `slab_end` are billed at `rate_per_unit` (Rs per kWh). Leave `slab_end` empty for the last, open slab. Slabs must follow each other without gaps. |
| `fixed_charge` | `rate_per_unit` | Fixed monthly charge in Rs |
| `tax_percent` | `rate_per_unit` | Tax in percent of (energy charge + fixed charge) |

After editing, run `python -m core.test_billing` (from `course_project/`) and restart the API. Changing only the rates needs nothing else. Changing the slab limits (`slab_start` / `slab_end`) changes the slab labels, so re-run notebooks 04 and 06 to retrain the slab classifier.
