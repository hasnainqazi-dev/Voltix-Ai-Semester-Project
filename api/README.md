# Voltix API

A thin Flask layer over `core.service.Voltix` (in `course_project/core/`). The routes only read the request, call `core`, store data in SQLite and return JSON. All calculations (bills, forecasts, slabs, clusters, unusual days, appliance costs, tips) happen in `core/`.

- The models and tariff are loaded **once**, when the app starts.
- CORS is enabled, so the web app can also call the API directly from another address (see `web/README.md`).
- Data is stored in `api/voltix.db` (SQLite, not tracked by git). Tables: `households`, `readings`, `appliances` and `profiles` (the optional 48-slot profile used for clustering).
- Dates are ISO strings (`YYYY-MM-DD`), months are `YYYY-MM`.
- Billing uses `course_project/tariffs/pk_tariff.csv`, which still has **placeholder rates**.

## Run

From the project root (the folder that holds `api/` and `course_project/`), with the virtual environment active:

```bash
pip install -r requirements.txt
python -m api.seed_demo          # optional: demo household with 60 days of London data
flask --app api.app run          # http://127.0.0.1:5000
```

`seed_demo` copies 60 days (2013-09-17 to 2013-11-15) of London household MAC000108 from `course_project/data/processed/clean_usage.csv`, plus its 48-slot profile and five example appliances. The appliance watts and hours are made-up demo values. It needs notebooks 01 and 05 to have been run. Running it again updates the same household.

## Tests

```bash
python -m api.test_api                         # from the project root
python -m api.smoke_test                       # starts the real API on a temporary demo database and calls every endpoint
cd course_project && python -m core.test_service   # core tests, see the main README
```

The API tests use the Flask test client and a temporary database. They need the saved models in `course_project/models/` but no files from `data/`.

## Errors

Every error is JSON with one key, `error`:

| Status | When | Example |
|---|---|---|
| 400 | Bad input (core `InputError`): bad date or number, negative kWh, repeated date, missing days, wrong profile length | `{"error": "kWh on 2024-11-04 cannot be negative, got -3.0."}` |
| 404 | Unknown household, no readings in the requested month, unknown URL | `{"error": "Household 99 was not found."}` |
| 500 | Any unexpected error; details go to the server log, not to the client | `{"error": "Something went wrong on the server. Please try again later."}` |

## Endpoints

The responses below are real responses from the demo database (household 1 = demo, household 2 = a new household). Long lists are cut to three items here (`"..."`).

### `GET /health`

```json
{"status": "ok", "database": "ok", "models_loaded": true, "slab_model": "SVM (RBF)", "tariff_slabs": 8}
```

### `GET /tariff`

The slab tariff the API bills with (from `course_project/tariffs/pk_tariff.csv`). `end` is `null` for the last, open slab. The web app uses it to draw the slab staircase.

```json
{"slabs": [
  {"slab": 1, "start": 1, "end": 100, "rate": 7.74},
  {"slab": 2, "start": 101, "end": 200, "rate": 10.06}, "...",
  {"slab": 8, "start": 701, "end": null, "rate": 30.0}],
 "fixed_charge": 150.0, "tax_percent": 17.0}
```

### `GET /bill/estimate?units=N`

The bill for any monthly total, with where it sits in the slabs (`core` `calculate_bill`). The web app's "what if" planner uses it. `units` must be a number >= 0, otherwise `400`.

`GET /bill/estimate?units=212`

```json
{"units": 212.0, "slab": 3,
 "slabs": [{"slab": 1, "units": 100, "rate": 7.74, "amount": 774.0}, {"slab": 2, "units": 100, "rate": 10.06, "amount": 1006.0},
           {"slab": 3, "units": 12.0, "rate": 12.15, "amount": 145.8}],
 "energy_charge": 1925.8, "fixed_charge": 150.0, "tax": 352.89, "total": 2428.69,
 "slab_rate": 12.15, "slab_limit": 300, "units_to_next_slab": 88.0, "at_slab_limit": false, "next_slab": 4, "next_slab_rate": 19.55}
```

### `POST /households`

Request: `{"name": "My home"}` → `201`

```json
{"id": 2, "name": "My home"}
```

### `GET /households`

```json
{"households": [
  {"id": 1, "name": "Demo household (London MAC000108)", "reading_count": 60, "first_date": "2013-09-17", "last_date": "2013-11-15"},
  {"id": 2, "name": "My home", "reading_count": 0, "first_date": null, "last_date": null}
]}
```

### `POST /households/<id>/readings`

One reading `{"date": "2024-11-01", "kwh": 9.5}` or a list of them. A date that is already stored is **replaced** (upsert). kWh must be a number >= 0, the date may not be in the future, and a date may appear only once per request; if any reading is bad, nothing is saved. Readings may be sent in any order: they are stored by date. Each reading is the kWh used on that day (not a cumulative meter total).

Request: `[{"date": "2024-11-02", "kwh": 8.0}, {"date": "2024-11-03", "kwh": 11.2}]`

```json
{"household_id": 2, "saved": 2, "first_date": "2024-11-02", "last_date": "2024-11-03", "total_readings": 3}
```

Bad request: `{"date": "2024-11-04", "kwh": -3}` → `400`

```json
{"error": "kWh on 2024-11-04 cannot be negative, got -3.0."}
```

### `GET /households/<id>/readings[?month=YYYY-MM]`

The stored readings in date order, optionally only one month.

```json
{"household_id": 1, "readings": [{"date": "2013-11-01", "kwh": 3.306}, {"date": "2013-11-02", "kwh": 3.275}, "..."]}
```

### `DELETE /households/<id>/readings/<YYYY-MM-DD>`

Deletes one day's reading. No reading on that day → `404`.

```json
{"household_id": 2, "deleted": "2024-11-02", "total_readings": 2}
```

### `PUT /households/<id>/profile`

Optional. Stores the household's 48-slot average daily profile (kWh for each half hour, `hh_0` .. `hh_47`) so `/insights` can assign a cluster. Request: `{"profile": [0.033, 0.029, 0.026, ..., 0.044]}` (48 numbers; this is MAC000108 from `household_profiles.csv`).

```json
{"household_id": 1, "profile_saved": true, "cluster": 2, "cluster_name": "low", "reason": null}
```

Wrong length → `400` `{"error": "The profile must have 48 values, got 2."}`

### `GET /households/<id>/bill?month=YYYY-MM`

Units recorded in that month and the bill for them. Without `month`, the month of the latest reading is used. `missing_dates` lists days from the 1st to the last reading that have no reading (then units so far are too low, and `note` says so).

`GET /households/1/bill?month=2013-11`

```json
{"household_id": 1, "month": "2013-11", "days_recorded": 15, "days_in_month": 30, "last_reading": "2013-11-15",
 "missing_dates": [], "note": null, "units_so_far": 47.346,
 "bill": {"units": 47.346, "slab": 1, "slabs": [{"slab": 1, "units": 47.346, "rate": 7.74, "amount": 366.46}],
          "energy_charge": 366.46, "fixed_charge": 150.0, "tax": 87.8, "total": 604.26,
          "slab_rate": 7.74, "slab_limit": 100, "units_to_next_slab": 52.654, "at_slab_limit": false,
          "next_slab": 2, "next_slab_rate": 10.06}}
```

`month=2013-13` → `400`. A month with no readings → `404`.

### `GET /households/<id>/forecast[?cutoff=YYYY-MM-DD]`

Month-end projection from `Voltix.forecast_month_end`. The cut-off defaults to the latest reading. The month so far and the 7 days before the cut-off must all have readings, otherwise `400` names the missing days.

`GET /households/1/forecast` (Linear Regression, 7+ days of history):

```json
{"household_id": 1, "cutoff_date": "2013-11-15", "month": "2013-11", "days_elapsed": 15, "days_in_month": 30,
 "days_remaining": 15, "units_so_far": 47.346, "forecast_remaining": 59.135, "projected_total": 106.481,
 "method": "linear_regression", "note": null,
 "daily_forecasts": [{"date": "2013-11-16", "kwh": 3.799}, {"date": "2013-11-17", "kwh": 4.074}, {"date": "2013-11-18", "kwh": 3.562}, "..."]}
```

`GET /households/2/forecast` (only 3 days, so the simple projection is used):

```json
{"household_id": 2, "cutoff_date": "2024-11-03", "month": "2024-11", "days_elapsed": 3, "days_in_month": 30,
 "days_remaining": 27, "units_so_far": 28.7, "forecast_remaining": 258.3, "projected_total": 287.0,
 "method": "simple_projection",
 "note": "Only 3 day(s) of history; the forecast model needs 7. Used the simple projection (average so far x days in month) instead.",
 "daily_forecasts": [{"date": "2024-11-04", "kwh": 9.567}, "..."]}
```

### `GET /households/<id>/forecast/next-days[?days=7&cutoff=YYYY-MM-DD]`

Forecast for each of the next `days` days (1 to 31, default 7) after the cut-off, from `Voltix.forecast_next_days`. It uses the same model and day-by-day method as the month-end forecast, but continues into the next month. The 7 days before the cut-off must all have readings; with fewer than 7 days of history, `method` is `simple_average` and `note` says so.

```json
{"household_id": 1, "cutoff_date": "2013-11-15", "days": 7, "method": "linear_regression", "note": null, "total_kwh": 25.985,
 "daily_forecasts": [{"date": "2013-11-16", "kwh": 3.799}, {"date": "2013-11-17", "kwh": 4.074}, {"date": "2013-11-18", "kwh": 3.562}, "..."]}
```

`days=abc` or `days=50` → `400`.

### `GET /households/<id>/slab-warning[?cutoff=YYYY-MM-DD]`

From `Voltix.predict_slab`. `slab` is the slab of the forecast month-end total; `second_opinion` is the slab classifier (SVM). They can disagree: the classifier was less accurate than the simple rule in notebook 04 (0.831 vs 0.843), so the app should show `slab` first. Note that `slab` is not more accurate than the simple rule either: in notebook 03 the model projection gave the right slab in 80.8% of months and the average-so-far rule in 82.2%.

```json
{"household_id": 1, "cutoff_date": "2013-11-15", "days_remaining": 15, "units_so_far": 47.346,
 "projected_total": 106.481, "method": "linear_regression", "forecast_note": null,
 "slab": 2, "slab_rate": 10.06, "units_to_next_slab": 93.519, "at_slab_limit": false,
 "next_slab": 3, "next_slab_rate": 12.15, "projected_bill": 1157.36,
 "second_opinion": {"slab": 1, "model": "SVM (RBF)", "agrees": false, "note": null}}
```

### `POST /households/<id>/appliances`

Request: `{"name": "Ceiling fan", "watts": 80, "hours_per_day": 10}` → `201`. watts must be > 0, hours_per_day 0 to 24.

```json
{"household_id": 2, "id": 6, "name": "Ceiling fan", "watts": 80.0, "hours_per_day": 10.0, "monthly_units": 24.0}
```

### `GET /households/<id>/appliances`

```json
{"household_id": 1, "appliances": [
  {"id": 1, "name": "Refrigerator", "watts": 150.0, "hours_per_day": 8.0},
  {"id": 2, "name": "LED lights", "watts": 60.0, "hours_per_day": 6.0}, "..."]}
```

### `DELETE /households/<id>/appliances/<appliance_id>`

Deletes one appliance. Unknown appliance → `404`.

```json
{"household_id": 2, "deleted": 6}
```

### `GET /households/<id>/appliances/breakdown`

Monthly units = watts x hours x 30 / 1000. The total is billed with the slab tariff and each appliance gets its share of that bill.

```json
{"household_id": 1, "days": 30,
 "appliances": [
   {"name": "Refrigerator", "watts": 150.0, "hours_per_day": 8.0, "monthly_units": 36.0, "share_percent": 47.8, "cost": 409.91},
   {"name": "Television", "watts": 100.0, "hours_per_day": 4.0, "monthly_units": 12.0, "share_percent": 15.9, "cost": 136.64}, "..."],
 "total_units": 75.3, "slab": 1, "total_bill": 857.4,
 "note": "Each appliance's cost is its share of the units times the whole slab bill (including fixed charge and tax)."}
```

### `GET /households/<id>/analysis`

Monthly totals, average, highest and lowest month, and chart-ready arrays (all months, last 90 days). Average, highest and lowest use complete months only (`based_on`), unless there is no complete month yet.

```json
{"household_id": 1,
 "months": [{"month": "2013-09", "units": 45.44, "days_recorded": 14, "days_in_month": 30, "complete": false},
            {"month": "2013-10", "units": 101.184, "days_recorded": 31, "days_in_month": 31, "complete": true},
            {"month": "2013-11", "units": 47.346, "days_recorded": 15, "days_in_month": 30, "complete": false}],
 "based_on": "complete months", "average_monthly_units": 101.184, "average_daily_kwh": 3.233,
 "highest_month": {"month": "2013-10", "units": 101.184}, "lowest_month": {"month": "2013-10", "units": 101.184},
 "chart": {"monthly": {"labels": ["2013-09", "2013-10", "2013-11"], "units": [45.44, 101.184, 47.346]},
           "daily": {"dates": ["2013-09-17", "2013-09-18", "2013-09-19", "..."], "kwh": [3.024, 3.383, 3.111, "..."]}}}
```

### `GET /households/<id>/insights`

- `cluster`: from the stored profile, or `null` with a `reason` if there is none.
- `unusual_days`: each of the last 30 readings is checked with `Voltix.is_unusual`. Days without 7 complete days before them are skipped and counted.
- `tips`: rule-based tips from `core/tips.py`. The "use it less" appliance tip skips always-on appliances (refrigerator, fridge, freezer); in the demo the next-largest appliance has only 16% of the units, so there is no appliance tip.

```json
{"household_id": 1,
 "cluster": {"cluster": 2, "cluster_name": "low", "reason": null},
 "unusual_days": {"checked_days": 30, "skipped_days": 0, "threshold_kwh": 8.87, "alerts": []},
 "tips": [
   {"id": "slab_saving", "message": "You are on track for 106 units, only 6 above the slab 1 limit of 100. Using about 0.4 kWh less per day for the remaining 15 days keeps you in slab 1 and saves about Rs 76."}],
 "notes": []}
```

Without a profile, `cluster` is:

```json
{"cluster": null, "cluster_name": null, "reason": "No half-hourly profile was given. Clustering needs the average kWh for each of the 48 half-hour slots of a day (hh_0 .. hh_47)."}
```
