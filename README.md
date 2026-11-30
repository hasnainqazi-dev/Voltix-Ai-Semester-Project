# Voltix - Electricity Bill & Usage Analyzer

**An AI-powered electricity bill and usage analyzer for Pakistani households.**
Artificial Intelligence course project, 3rd semester, BS Artificial Intelligence, Riphah International University.

## Overview

Pakistani electricity bills use a slab-based tariff: a few extra units at the end of the month can move a household into a much costlier slab. Voltix helps a household see this coming. From daily meter readings it:

- calculates the electricity bill with Pakistan's slab-based tariff (slabs, fixed charge, tax);
- forecasts daily use with Linear Regression (next 7 days and the month-end total);
- warns before the household reaches a costlier slab (with a slab classifier as a second opinion);
- breaks the bill down by appliance and gives rule-based saving tips;
- shows monthly and daily usage charts, flags unusual days, and groups similar households with K-Means.

The models are trained on the London Smart Meters dataset (300 UK households) and tested, without retraining, on 41 Pakistani homes (PRECON). Billing is always Pakistani. The project uses classical, explainable machine learning (no deep learning).

The project has three parts: the notebooks and core code (`course_project/`), a Flask REST API (`api/`) and a TypeScript web app (`web/`).

> **Tariff rates are placeholders.** Every rupee amount (bills, slab warnings, appliance costs, tips) uses `course_project/tariffs/pk_tariff.csv`, which still contains example rates, not the real Pakistani tariff. See [Updating the tariff](#updating-the-tariff) for exactly what to edit.

## Contents

- [Tech stack](#tech-stack)
- [Datasets](#datasets)
- [Documentation](#documentation)
- [Folder structure](#folder-structure)
- [Setup](#setup)
- [Run order](#run-order)
- [Tests](#tests)
- [Start the API](#start-the-api)
- [Start the web app](#start-the-web-app)
- [Updating the tariff](#updating-the-tariff)
- [Course and license](#course-and-license)

## Tech stack

| Part | Technologies |
|---|---|
| Machine learning and analysis | Python 3.14, NumPy, Pandas, Matplotlib, scikit-learn, joblib, Jupyter |
| Models | Linear Regression (forecast), Logistic Regression / KNN / Decision Tree / SVM (slab classifier), K-Means (household clustering) |
| API | Flask, Flask-CORS, SQLite |
| Web app | TypeScript, React, Vite, Vitest |

## Datasets

The datasets are not included in this repository (see [Setup](#setup) for where to put them).

| Dataset | Used for |
|---|---|
| [Smart Meters in London](https://www.kaggle.com/datasets/jeanmidev/smart-meters-in-london) (UK Power Networks, Low Carbon London project) | Training and evaluating all models (300 households, 1 Jul 2012 - 31 Jan 2014) |
| PRECON - Pakistan Residential Electricity Consumption (LUMS) | Testing the London forecast model on 41 Pakistani homes, without retraining |

## Documentation

| Document | Contents |
|---|---|
| [Requirements specification](docs/requirements_specification.md) | Problem, objectives, functional and non-functional requirements, constraints, assumptions, dataset justification, performance criteria |
| [Technical report](docs/technical_report.md) | Architecture, methodology, design trade-offs, evaluation, limitations, ethical considerations, future improvements |
| [Results summary](docs/viva/results_summary.md) | Every number from the notebooks |
| [Limitations](docs/viva/limitations.md) | Full list of 20 limitations |
| [Viva questions](docs/viva/viva_questions.md) | Likely questions with short answers |
| [API reference](api/README.md) | Every endpoint with real example responses |
| [Web app](web/README.md) | Pages, structure and commands |

## Folder structure

- `course_project/notebooks/` - eight notebooks, run in order (01, 01b, 02 to 07)
- `course_project/core/` - shared Python code (OOP): tariff, billing, forecast and slab features, appliance breakdown, saving tips, tests
- `course_project/core/service.py` - the `Voltix` class the API calls
- `course_project/tariffs/pk_tariff.csv` - Pakistani slab tariff (**placeholder rates**)
- `course_project/data/raw/` - the original datasets (not tracked by git)
- `course_project/data/processed/` - files made by the notebooks (not tracked by git)
- `course_project/models/` - saved models (`.joblib`, tracked so the API works on a fresh clone)
- `api/` - Flask REST API
- `web/` - TypeScript web app (React + Vite)
- `docs/` - requirements specification, technical report, proposal, results, limitations, viva questions

## Setup

1. Create and activate a virtual environment (Python 3.14 was used):

   ```bash
   python -m venv .venv --prompt Voltix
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

4. For the web app, install [Node.js](https://nodejs.org/) 20 or newer.

## Run order

| Step | Command (from the project root unless stated) | What it does |
|---|---|---|
| 1 | Run the notebooks in Jupyter (`jupyter notebook`, then **Kernel > Restart and Run All** in each) | Cleans and explores the data, trains and evaluates the models, saves them to `course_project/models/` |
| 2 | `python -m api.seed_demo` | Creates a demo household (60 days of London household MAC000108) in `api/voltix.db` |
| 3 | `flask --app api.app run` | Starts the API at http://127.0.0.1:5000 |
| 4 | `cd web`, `npm install`, `npm run dev` | Starts the web app at http://localhost:5173 |

The saved models are already in git, so steps 2 to 4 work without re-running the notebooks; step 2 needs `data/processed/` from notebooks 01 and 05.

### Notebooks

| # | Notebook | What it does | Saves |
|---|---|---|---|
| 01 | `01_data_loading_and_cleaning` | Loads the daily data. Picks 300 Std-tariff households with at least 99% valid days (1 Jul 2012 - 31 Jan 2014). Fills the few bad days by interpolation. Fixes swapped dates in the holiday file and adds a holiday flag. | `data/processed/clean_usage.csv` |
| 01b | `01b_exploratory_data_analysis` | Explores the clean data: distribution, differences between homes, correlation with past days, weekday, holiday, season and temperature effects, social groups. Links each finding to a design decision. | nothing (read only) |
| 02 | `02_feature_engineering` | Builds the forecast features (previous day, previous week, 7-day average, day of week one-hot, holiday flag) with leakage checks. Also builds the monthly slab table (units by day 10, 15 and 20, plus the month-end total). | `features.csv`, `slab_dataset.csv` |
| 03 | `03_forecast_linear_regression` | Time-based split (test = last 4 months). Trains Linear Regression and compares it with "same as yesterday" (MAE, RMSE, R2, train vs test). Includes residual plots, a weather experiment (not deployed), month-end projection (compared with the average-so-far rule on MAE, RMSE, R2 and how often each puts the month in the right slab) and the unusual-day threshold (mean + 3 std). | `models/forecast_linear_regression.joblib`, `forecast_predictions.csv`, `month_end_projections.csv` |
| 04 | `04_slab_classification` | Labels each month with its Pakistani slab. Compares Logistic Regression, KNN, Decision Tree and SVM with 5-fold cross-validation grouped by household. Tests on unseen households, with a confusion matrix and an early slab warning. | `models/slab_classifier.joblib`, `slab_predictions.csv` |
| 05 | `05_household_clustering_kmeans` | Builds a 48-slot average daily profile per household from the half-hourly data. Scales the profiles, chooses k with the elbow method and silhouette score, and names the clusters low / medium / high. | `models/household_kmeans.joblib`, `household_clusters.csv`, `household_profiles.csv` |
| 06 | `06_evaluation_and_saving_models` | Puts all scores in one table and turns the forecast error into a bill error in rupees. Bundles all models and demonstrates a bill, a slab prediction and a cluster for one household. | `models/voltix_models.joblib`, `evaluation_summary.csv` |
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

cd web
npm test                        # web app unit tests
npm run typecheck               # strict TypeScript
```

The Python tests use the saved models but no files from `data/`; the smoke test needs `data/processed/`.

## Start the API

```bash
python -m api.seed_demo                       # once: the demo household
flask --app api.app run                       # http://127.0.0.1:5000
flask --app api.app run --host 0.0.0.0        # also reachable from other devices on the same Wi-Fi
```

## Start the web app

Start the API first. Then, from the `web` folder:

```bash
npm install
npm run dev                                   # http://localhost:5173
```

Choose "Demo household (London MAC000108)" in the household menu, or create your own household and add readings. To open the app on a phone on the same Wi-Fi, run `npm run dev -- --host` and open the "Network" address it prints. See [`web/README.md`](web/README.md) for the production build.

## Updating the tariff

The rates in `course_project/tariffs/pk_tariff.csv` are **placeholders**. Replace them with the official rates; do not change the column names.

| Row (`item` column) | Columns to edit | Meaning |
|---|---|---|
| `slab` (one row per slab, in order) | `slab_start`, `slab_end`, `rate_per_unit` | Units from `slab_start` to `slab_end` are billed at `rate_per_unit` (Rs per kWh). Leave `slab_end` empty for the last, open slab. Slabs must follow each other without gaps. |
| `fixed_charge` | `rate_per_unit` | Fixed monthly charge in Rs |
| `tax_percent` | `rate_per_unit` | Tax in percent of (energy charge + fixed charge) |

After editing, run `python -m core.test_billing` (from `course_project/`) and restart the API. Changing only the rates needs nothing else. Changing the slab limits (`slab_start` / `slab_end`) changes the slab labels, so re-run notebooks 04 and 06 to retrain the slab classifier.

## Course and license

Voltix was built as the semester project for the Artificial Intelligence course (3rd semester, BS Artificial Intelligence) at Riphah International University. The project team is listed in the [project proposal](docs/proposal/Voltix_Project_Proposal.pdf).

All rights reserved. The code is shared for viewing and academic evaluation; no license is granted to copy, modify or redistribute it.
