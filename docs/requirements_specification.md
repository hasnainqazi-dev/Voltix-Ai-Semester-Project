# Voltix - Project Requirements Specification

**Course:** Artificial Intelligence (BSAI, Fall 2026), Riphah International University
**Deliverable 1:** problem statement, objectives, requirements, constraints, assumptions, dataset justification and expected outcomes.

## 1. Problem statement

Pakistani households pay for electricity with a **slab tariff**: the price per unit rises in steps as the monthly total grows. A home that ends the month a few units above a slab limit can pay much more than a home just below it. Today a household only learns its bill after the month has ended, when nothing can be changed.

Households need to know, **during** the month:

1. how much they have used and what that costs so far;
2. how much they will use by the end of the month, and in which slab that puts them;
3. which days were unusual and which appliances drive the bill;
4. what they can do to stay in a cheaper slab.

The forecasting part is not obvious: usage depends on the household, the day of the week, holidays and the season, and there is no large public Pakistani smart-meter dataset to learn it from.

## 2. Objectives

| # | Objective | Measured by |
|---|---|---|
| O1 | Forecast a household's daily use from its recent readings | MAE, RMSE, R2 against a "same as yesterday" baseline |
| O2 | Project the month-end total and bill from a partial month | MAE in units and in rupees, share of months in the right slab |
| O3 | Warn early when a household will cross into a costlier slab | Accuracy, macro precision and recall on unseen households |
| O4 | Group households with similar daily usage patterns | Silhouette score, interpretable cluster names |
| O5 | Flag unusual days | Threshold from training residuals, number of flagged test days |
| O6 | Check whether the models transfer to Pakistani homes | Same forecast metrics on PRECON, compared with London |
| O7 | Deliver the models through a working API and web app | Automated tests and an end-to-end smoke test |

## 3. Functional requirements

| ID | The system shall... | Implemented in |
|---|---|---|
| FR1 | create households and store daily kWh readings (one value per day, upsert by date) | `POST /households`, `POST /households/<id>/readings` |
| FR2 | calculate a month's bill with the slab tariff, fixed charge and tax | `core/billing.py`, `GET /bill` |
| FR3 | forecast the next 1-31 days and the month-end total | `core/service.py`, `GET /forecast`, `GET /forecast/next-days` |
| FR4 | report the projected slab, the units left before the next slab and the projected bill, with a classifier second opinion | `GET /slab-warning` |
| FR5 | flag unusual days among the last 30 readings | `GET /insights` |
| FR6 | assign a household to a usage cluster from its 48-slot daily profile | `PUT /profile`, `GET /insights` |
| FR7 | estimate each appliance's monthly units and share of the bill | `core/appliances.py`, `GET /appliances/breakdown` |
| FR8 | give rule-based saving tips from the slab warning, appliances and unusual days | `core/tips.py`, `GET /insights` |
| FR9 | show monthly and daily usage history ready for charts | `GET /analysis` |
| FR10 | reject bad input with a clear message (negative kWh, future dates, missing days, wrong profile length) | `InputError` in `core`, HTTP 400 |
| FR11 | fall back to a simple projection, and say so, when there are fewer than 7 days of history | `method` and `note` fields |

## 4. Non-functional requirements

| ID | Requirement |
|---|---|
| NFR1 | **Explainable:** every prediction can be traced to simple features (recent days, weekday, holiday). |
| NFR2 | **Reproducible:** fixed `random_state=42`, pinned package versions, relative paths, notebooks run top to bottom. |
| NFR3 | **Light:** trains on a normal laptop CPU in minutes; a prediction takes milliseconds. |
| NFR4 | **Correct:** billing and services covered by unit tests; every API endpoint covered by tests and a smoke test. |
| NFR5 | **Honest:** every model is compared with a simple baseline, and results are reported even when the baseline wins. |
| NFR6 | **Configurable:** tariff rates live in a CSV file and can change without retraining or code changes. |

## 5. Constraints

- **Data:** no large, open Pakistani smart-meter dataset covering hundreds of homes for more than a year exists. Training must use a foreign dataset, and Pakistani data can only be used for testing.
- **Methods:** classical machine learning with scikit-learn (regression, classification, clustering). No deep learning: the data has only a few strong features, the models must be explainable, and they must run without a GPU.
- **Input from users:** most households can only read their meter once a day, so the deployed forecast may only use daily kWh, not half-hourly data or live weather.
- **Tariff:** the official tariff changes often and has many special cases. The project uses a configurable slab table with placeholder rates.
- **Time and scope:** one semester and a local deployment (one computer or local Wi-Fi), not a public service.

## 6. Assumptions

- A day's use depends mostly on the same home's recent days, the day of the week and holidays. The EDA confirms this (correlation with yesterday r = 0.901).
- Usage patterns learned from London homes partly transfer to Pakistani homes. This is tested, not assumed blindly (notebook 07).
- Users enter one kWh value per day, the energy used that day (not the cumulative meter total).
- The bill is telescopic: each slab's units are charged at that slab's rate, plus one fixed charge and one tax percentage.
- Very high days are real usage, not meter errors, unless the meter reported fewer than 48 half-hour readings.

## 7. Dataset selection and justification

| Dataset | Use | Why it was chosen |
|---|---|---|
| **London Smart Meters** (Low Carbon London, UK Power Networks; 5,566 homes, Nov 2011 - Feb 2014) | Training and testing all models | Large, public, well documented; it has daily totals and half-hourly readings for the same homes over more than two years, so it supports forecasting, slab classification and profile clustering together |
| **UK bank holidays** | Holiday flag | Holidays change daily use (EDA: holidays look like Sundays) |
| **London daily weather** (Dark Sky) | Weather experiment only | Tests whether temperature improves the forecast |
| **PRECON** (42 homes in Lahore, 2018-2019) | Testing transfer to Pakistan | The only public Pakistani household dataset with per-home daily use; used without retraining |
| **Pakistani slab tariff** (`tariffs/pk_tariff.csv`) | Billing | The target users are billed with slabs |

**Alternatives considered:** UCI "Individual household electric power consumption" has only one home, so it cannot teach differences between homes or support clustering. REFIT and UK-DALE have about 20 homes each. Pakistani utility data is not public.

**Selection and preprocessing (notebook 01):** study period 1 Jul 2012 - 31 Jan 2014 (19 whole months), standard-tariff homes only (the time-of-use trial changed behaviour), at least 99% valid days, 300 homes sampled with `random_state=42`. 770 invalid days (0.44%) are filled by interpolation within each home and flagged. A date bug in the holiday file (day and month swapped) is found and fixed.

## 8. Measurable performance criteria and results

These criteria were set before the final evaluation. The results come from [`viva/results_summary.md`](viva/results_summary.md).

| Criterion | Target | Result | Met? |
|---|---|---|---|
| Daily forecast beats "same as yesterday" on London test MAE | lower MAE | 1.998 vs 2.290 kWh (12.8% lower) | Yes |
| No overfitting in the forecast | train R2 - test R2 < 0.05 | 0.847 - 0.833 = 0.014 | Yes |
| Month-end bill error at day 15 | under 15% of the average bill | Rs 528 on Rs 5,441 (9.7%) | Yes |
| Slab classifier beats the simple-rule baseline | higher accuracy than 0.843 | 0.831 | **No** - kept only as a second opinion |
| Slab classifier is rarely far off | within one slab >= 95% | 99.4% | Yes |
| Clusters show real structure | silhouette > 0.25 | 0.416 (k = 3) | Yes |
| London model beats the baseline in Pakistan | lower MAE | 3.474 vs 3.439 kWh | **No** - better in 24 of 41 homes |
| Software works end to end | all tests pass | 64 unit tests and 19 of 19 smoke checks | Yes |

## 9. Expected outcomes

1. A cleaned, documented dataset and an exploratory analysis that explains each design decision.
2. Three trained and saved models: a daily forecast (Linear Regression), a slab classifier (chosen from four), and a household clustering (K-Means).
3. An honest evaluation against baselines, including a test on Pakistani homes.
4. A Flask API and a web app that turn the models into a monthly bill assistant.
5. Technical documentation: methodology, limitations, ethical considerations and future improvements ([`technical_report.md`](technical_report.md)).
