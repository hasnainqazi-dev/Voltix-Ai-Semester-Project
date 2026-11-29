# Voltix - Results summary

All numbers come from `course_project/data/processed/evaluation_summary.csv` and the notebook outputs (notebooks 01 to 07, re-run from scratch on 29 Nov 2026 with identical results). `random_state=42` everywhere. Bill amounts use the **placeholder** tariff in `course_project/tariffs/pk_tariff.csv`, so rupee figures will change when the real rates are added; kWh figures will not.

## Data (notebook 01)

| Item | Value |
|---|---|
| Source | London Smart Meters, `daily_dataset.csv` (5,566 households) |
| Window | 1 Jul 2012 to 31 Jan 2014 (580 days) |
| Candidates | 2,329 Std-tariff households with at least 99% valid days |
| Selected | 300 households (random sample, `random_state=42`) |
| Rows | 174,000 (300 households x 580 days) |
| Filled days | 770 days (0.44%) filled by interpolation |

## 1. Daily forecast - Linear Regression (notebook 03)

Features: `lag_1`, `lag_7`, `rolling_mean_7`, day of week (one-hot), `is_holiday`. Time-based split: train up to 30 Sep 2013 (135,000 rows), test from 1 Oct 2013 (36,900 rows).

| Model | MAE (kWh/day) | RMSE (kWh/day) | R2 |
|---|---|---|---|
| Linear Regression (test) | **1.998** | **3.857** | **0.833** |
| Naive baseline "same as yesterday" (test) | 2.290 | 4.075 | 0.813 |

- 12.8% lower MAE than the baseline.
- Train R2 0.847 vs test R2 0.833: a small gap, so no sign of overfitting.
- Weather experiment (temperature + month added): MAE changed by +0.0037 kWh/day, slightly worse, so weather is **not** used in the deployed model.
- Unusual-day threshold: training residual mean + 3 std = **8.87 kWh** above the forecast; 701 test days flagged.

## 2. Month-end projection (notebooks 03 and 06)

1,200 household-months, cut-off on day 15.

| Method | MAE (units/month) | RMSE | R2 | Right slab |
|---|---|---|---|---|
| Linear Regression, day by day to month end | 22.58 | **47.24** | **0.97** | 80.8% |
| Simple rule: average so far x days in month | **21.57** | 69.02 | 0.93 | **82.2%** |

**Honest result: the model has a much lower RMSE (47.2 vs 69.0), so it makes fewer very large errors, but the simple rule is slightly better on MAE and on slab accuracy** (right slab in 82.2% of months vs 80.8%). The model is kept for the month-end and rupee estimate, where large errors matter most. For slab warnings the simple rule is a strong baseline, and we report it as such. This comparison used the test months, so it is not a fully held-out result. The app uses the model's projection, and falls back to the simple rule when there are fewer than 7 days of history.

Bill error at day 15 (notebook 06): MAE Rs 528 on an average bill of Rs 5,441 (9.7%), median error Rs 176, same slab as the real bill in 80.8% of months; best case Rs 231 (4.2%).

## 3. Slab classifier (notebook 04)

8 slabs (none merged). Split by household: 240 training households (13,680 rows), 60 unseen test households (3,420 rows). 5-fold cross-validation grouped by household.

| Model | CV accuracy |
|---|---|
| Logistic Regression | 0.817 |
| KNN (k=15) | 0.830 |
| Decision Tree (depth 6) | 0.823 |
| SVM (RBF) - chosen for the best macro recall | 0.819 |

| Test (60 unseen households) | Value |
|---|---|
| SVM accuracy | 0.831 |
| Macro precision / macro recall | 0.760 / 0.792 |
| Within one slab | 0.994 |
| Rule baseline (slab of the simple projection) | **0.843** |

**Honest result: the simple rule beats the classifier** (0.843 vs 0.831), so the classifier is shown only as a "second opinion". The app's main slab comes from the forecast's month-end total, but that is not more accurate than the simple rule either (80.8% vs 82.2% right slab in notebook 03, section 2 above).

## 4. Household clustering - K-Means (notebook 05)

48-slot average daily profile per household (half-hourly data), scaled with StandardScaler.

| k | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|
| Silhouette | 0.455 | **0.416** | 0.445 | 0.369 | 0.302 | 0.264 | 0.272 |

k = 3 was chosen (elbow plot and three groups that are easy to name), although k = 2 and k = 4 have slightly higher silhouette scores; k = 4 mainly splits off 8 night-heating households.

| Cluster | Households | Average use |
|---|---|---|
| low | 174 | 5.5 kWh/day |
| medium | 113 | 13.4 kWh/day |
| high | 13 | 28.9 kWh/day |

## 5. Pakistan test - PRECON (notebook 07)

41 houses (House35 is missing from the dataset), 14,792 days, 14,505 rows with full history. No Pakistani holiday file, so `is_holiday` = 0.

**London model without retraining, all days:**

| Data | MAE | RMSE | R2 |
|---|---|---|---|
| Pakistan - London model | 3.474 | 6.227 | 0.889 |
| Pakistan - naive baseline | **3.439** | 6.276 | 0.887 |
| London test - London model | 1.998 | 3.857 | 0.833 |

**Honest result: in Pakistan the London model does not beat the baseline on MAE** (-1.0%); it is better in 24 of 41 houses. Relative to average use the error is similar (17.0% in Pakistan vs 18.9% in London).

**Per-house adaptation (section 3d):** the same Linear Regression refitted on each house's first 60 days, tested on the rest.

| Run | Per-house model MAE | London model MAE | Baseline MAE | Per-house beats baseline | London beats baseline |
|---|---|---|---|---|---|
| All days (41 houses, 12,045 test days) | 9.041 | 2.889 | 2.908 | **0 of 41** | 29 of 41 |
| Without zero-kWh days (38 houses, 10,855 test days) | 8.479 | 2.876 | 2.931 | **0 of 38** | 28 of 38 |

**Honest result: per-house retraining did not beat the baseline in any house.** 38 of 41 houses start on 8 June 2018, so the 60 training days are all summer (air-conditioning season); the refitted models learn a large constant (for example 17.1 kWh for House27, with lag weights summing to only 0.26) and over-predict autumn and winter by +5.01 kWh/day on average (London model: -0.22). 344 zero-kWh days (2.3%, 9 houses) were removed in the robustness run; House14, House24 and House30 were skipped because too few non-zero training days were left.

## 6. Application checks (28 Nov 2026)

| Check | Result |
|---|---|
| Python tests (core and API) | 8 + 20 + 4 + 7 + 21 = 60 tests pass |
| API smoke test (real HTTP, every endpoint, seeded demo household) | 19 of 19 checks pass |
| Demo household (MAC000108, 60 days to 15 Nov 2013) | 47.3 kWh / Rs 604.26 so far; forecast 106.5 kWh; slab 2; estimated bill Rs 1,157.36; classifier says slab 1; cluster "low" |
| Web app (TypeScript) | strict `tsc` type check: no errors; `vitest`: 12 tests pass; every page checked in Chrome against the live API, in light and dark mode and at 375 px wide |
