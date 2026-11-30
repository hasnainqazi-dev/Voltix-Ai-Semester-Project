# Voltix - Technical Report

**Course:** Artificial Intelligence (BSAI, Fall 2026), Riphah International University
**Deliverables 2 and 3:** dataset analysis and model design, implementation, evaluation, limitations, ethical considerations and future improvements.

Related documents: [requirements specification](requirements_specification.md) (deliverable 1), [results summary](viva/results_summary.md) (all numbers), [limitations](viva/limitations.md) (full list), [viva questions](viva/viva_questions.md).

## 1. Overview

Voltix helps Pakistani households control their electricity bill during the month. From daily meter readings it calculates the bill with the slab tariff, forecasts the month-end total, warns before a costlier slab, flags unusual days, groups similar households and gives saving tips.

Three machine-learning models do the AI work:

| Task | Type | Algorithm | Notebook |
|---|---|---|---|
| Daily and month-end forecast | Regression | Linear Regression on lag features | 03 |
| Slab warning (second opinion) | Multi-class classification | SVM (RBF), chosen from four models | 04 |
| Household groups | Clustering | K-Means (k = 3) on 48-slot daily profiles | 05 |

## 2. System architecture

```
 Raw data ──> notebooks 01-07 ──> models/*.joblib
                                     │
                                     ▼
 course_project/core/   (Tariff, BillCalculator, forecast and slab features,
                         appliances, tips, Voltix service: all logic, tested)
                                     │
                                     ▼
 api/   Flask REST API + SQLite  (reads requests, calls core, returns JSON)
                                     │
                                     ▼
 web/   TypeScript web app       (shows the results, sends readings)
```

All calculations live in `core/`. The notebooks, the API and the tests import the same code, so a feature is computed the same way in training and in use. The API only validates the request shape, stores data and calls `core`. The web app never computes bills, forecasts, slabs or model outputs itself; it only does display arithmetic on API results (running totals for the month chart, weekday averages, an appliance's watts × hours preview before it is saved).

## 3. Methodology

### 3.1 Data preparation (notebook 01)

1. Load 3.5 million daily rows for 5,566 London homes (Nov 2011 - Feb 2014).
2. Keep 1 Jul 2012 - 31 Jan 2014: 19 whole months for monthly bills, two winters and one summer.
3. Keep standard-tariff homes only, because the time-of-use trial changed behaviour.
4. Mark a day invalid if it has fewer than 48 half-hour readings or a total of 0 or below.
5. Keep homes with at least 99% valid days (2,329) and sample 300 with `random_state=42`.
6. Fill the 770 invalid days (0.44%) by linear interpolation within each home and flag them (`was_filled`).
7. Find and fix swapped day and month values in the holiday file, checked against weekdays.

### 3.2 Exploratory analysis (notebook 01b)

| Finding | Design decision |
|---|---|
| Daily use is right-skewed (skewness 3.93, max 321.7 kWh) | Report MAE and RMSE; keep extreme days for the unusual-day check |
| The 90th-percentile home uses 4.9x the 10th | Per-home lag features; clustering |
| Correlation with yesterday r = 0.901, with the 7-day mean r = 0.903 | Lag features; "same as yesterday" as the baseline |
| Sunday +6.4%, weekdays -1 to -2% | One-hot day of week |
| Holidays look like Sundays | Holiday flag |
| Winter months use 1.60x the summer months; r = -0.883 with temperature | Time-based split; weather tested as an experiment |
| ACORN groups differ (8.2 to 10.4 kWh/day) | ACORN not used as a feature; fairness noted (section 7) |

### 3.3 Feature engineering (notebook 02)

- **Forecast features:** `lag_1`, `lag_7`, `rolling_mean_7` (of the 7 days **before** the target day), day of week one-hot with Monday as reference, `is_holiday`. All lags are built with `groupby` and `shift` inside each home. A leakage check recomputes them independently and they match exactly.
- **Slab features** (per household-month at cut-off day 10, 15 and 20): `units_so_far`, `days_elapsed`, `days_in_month`, `avg_daily_so_far`, `simple_projection`. They are defined once in `core/slab_features.py` and shared by the notebook and the service.

### 3.4 Models

**Forecast (notebook 03).** Linear Regression, time-based split: training to 30 Sep 2013 (135,000 rows), test from 1 Oct 2013 (36,900 rows). The month-end total is the units so far plus a day-by-day forecast for the rest of the month, where each forecast is fed back as "yesterday". Unusual days are those more than the training residual mean + 3 standard deviations (8.87 kWh) above the forecast.

**Slab classifier (notebook 04).** Logistic Regression, KNN (k = 15), Decision Tree (depth 6) and SVM (RBF), each in a pipeline with `StandardScaler` where needed. Homes are split into 240 for training and 60 unseen for testing (`GroupShuffleSplit`). The models are compared with 5-fold `GroupKFold`, so one home is never in both training and validation.

**Clustering (notebook 05).** Each home's average kWh for each of the 48 half-hour slots, scaled with `StandardScaler`. k from 2 to 8 is compared with the elbow plot and silhouette score. Clusters are named low, medium and high by average use.

**Evaluation and packaging (notebook 06).** All scores go into one table, the forecast error is converted into a bill error in rupees, and the models are bundled into `models/voltix_models.joblib`.

**Pakistan test (notebook 07).** The London forecast model is applied to 41 PRECON homes without retraining, then compared with retraining on each home's first 60 days.

## 4. Design decisions and trade-offs

| Decision | Alternatives | Why this choice | What it costs |
|---|---|---|---|
| Linear Regression for the forecast | Random Forest, gradient boosting, LSTM | The lags explain most of the variance (r ≈ 0.90). It is explainable, trains in seconds and is robust when moved to another country | It cannot model non-linear effects such as heating thresholds |
| No weather in the deployed model | Temperature and month as features | Tested: MAE was 0.0037 kWh/day worse. The lags already carry the season, and the app would need a live weather service | It may react a day late to a sudden cold spell |
| SVM as the classifier | Logistic Regression, KNN, Decision Tree | Best macro recall, which matters because the expensive high slabs are rare | Slightly lower CV accuracy than KNN (0.819 vs 0.830); less explainable |
| Classifier only as a "second opinion" | Classifier as the main slab | The simple rule beat it on unseen homes (0.843 vs 0.831) | Two answers can disagree, so the interface must explain this |
| Model projection for the month-end bill | Average so far x days in month | Much lower RMSE (47.2 vs 69.0): fewer very large rupee errors | Slightly worse MAE (22.58 vs 21.57) and slab accuracy (80.8% vs 82.2%) |
| k = 3 clusters | k = 2 or 4 (higher silhouette) | Three groups that users understand; k = 4 only splits off 8 night-heating homes | Silhouette 0.416 instead of 0.455 |
| Train on London, test on Pakistan | Train on PRECON | PRECON is 41 homes, mostly one summer: per-home retraining beat the baseline in 0 of 41 homes | The model does not know Pakistani summer peaks |
| One global unusual-day threshold | Per-home threshold | Simple and explainable, and new users have no history | Easier for heavy users to cross (section 7) |
| Tariff in a CSV file | Rates in code | Rates change often; updating needs no retraining | The rates must be maintained by hand |

## 5. Evaluation

Full tables are in [`viva/results_summary.md`](viva/results_summary.md). Every model is compared with a simple baseline.

| Model | Metric | Model | Baseline |
|---|---|---|---|
| Daily forecast (London test) | MAE / RMSE / R2 | **1.998** / **3.857** / **0.833** | 2.290 / 4.075 / 0.813 (same as yesterday) |
| Month-end projection (day 15) | MAE / RMSE / right slab | 22.58 / **47.24** / 80.8% | **21.57** / 69.02 / **82.2%** (average so far) |
| Slab classifier (60 unseen homes) | Accuracy / within one slab | 0.831 / 0.994 | **0.843** (slab of the simple projection) |
| K-Means | Silhouette (k = 3) | 0.416 | - |
| Forecast in Pakistan (41 homes) | MAE / R2 | 3.474 / 0.889 | **3.439** / 0.887 |

**Interpretation.** The forecast clearly beats the baseline in London, and the small gap between train and test R2 (0.847 vs 0.833) shows no overfitting. For slab decisions, simple rules are as good as or better than the models, and the project reports this openly instead of hiding it: the models are kept where they help (fewer large bill errors) and demoted where they do not (the classifier). In Pakistan the London model is about as accurate as the baseline, and better in 24 of 41 homes, so it transfers only partly.

**Software testing.** 60 unit tests (billing, service, appliances, tips, API) and a smoke test that starts the real API and calls every endpoint (19 checks) all pass.

## 6. Limitations

The most important ones (the full list of 20 is in [`viva/limitations.md`](viva/limitations.md)):

1. The models learn from UK homes (winter heating peak), but the users are Pakistani (summer cooling peak).
2. The Pakistani test covers only 41 homes, mostly one year from June 2018.
3. Simple rules match or beat the slab models.
4. Tariff rates are placeholders, and real bills have more parts (fuel price adjustment, several taxes, protected and unprotected categories).
5. Forecasts are single numbers without an uncertainty range.
6. The API has no login or HTTPS and is meant for a local demo.

## 7. Ethical considerations

**Privacy.** Half-hourly smart-meter data reveals when people wake, sleep, cook and leave home. The project uses only the public, anonymised London dataset (homes are identified by codes such as `MAC000108`) and PRECON. The application stores only a household name chosen by the user, daily kWh values and optional appliance and profile data, in a local SQLite file. It stores no names of people, addresses, phone numbers or meter numbers. It must not be put on the internet without login, HTTPS and a privacy notice.

**Fairness.** No model uses income, social group (ACORN) or location as a feature, so no prediction is made from who a household is. Two effects remain. (1) One fixed unusual-day threshold of 8.87 kWh is crossed more easily by large households, so they get more alerts; a per-home threshold would be fairer. (2) The models learn UK habits, so their errors may be larger for Pakistani homes with very different patterns (air-conditioning, load-shedding). This is why the Pakistan test is reported separately.

**Transparency and honest use.** Every response says which method produced it (`linear_regression` or `simple_projection`) and adds a note when data is thin. The interface marks the rupee amounts as estimates from placeholder rates. Results where a baseline beat a model are reported, not hidden. Voltix estimates bills; it is not an official bill, and users should not make payment decisions from it alone.

**Social and environmental impact.** The goal is lower bills and lower consumption, which helps low-income households most, because they feel slab jumps hardest. The models are small and run on a normal CPU, so the system itself uses very little energy.

## 8. Future improvements

1. **Real tariff:** load the official NEPRA/DISCO rates, including fuel price adjustment, taxes and protected and unprotected categories.
2. **Pakistani data:** collect a year of readings from more homes and retrain with a seasonal feature, so the model learns the summer peak.
3. **Uncertainty:** show a range (for example from the training residuals) instead of one number.
4. **Per-home unusual-day threshold** based on each home's own residuals, once it has enough history.
5. **Stronger models:** compare gradient boosting with the same features and the same honest baselines.
6. **Better input:** accept cumulative meter readings and photos of the meter, and add editing and deleting of readings.
7. **Deployment:** login, HTTPS and a production server (for example Gunicorn behind a reverse proxy).

## 9. Reproducibility

- Python 3.14.7 with the pinned versions in `requirements.txt`. The saved models need scikit-learn 1.9.1 exactly.
- `random_state=42` everywhere; all paths are relative to the project.
- Run notebooks 01, 01b and 02 to 07 in order, then the tests (see the main README).
