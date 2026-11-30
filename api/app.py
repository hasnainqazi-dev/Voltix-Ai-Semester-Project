"""Voltix REST API: a thin Flask layer over core.service.Voltix.

Run from the project root:
    flask --app api.app run

Flask finds the create_app() factory below. The models and tariff are loaded once,
when the app is created. All calculations happen in core/; the routes only read
the request, call core, store data in SQLite and return JSON.
"""

import calendar
import re
import sys
from pathlib import Path

import pandas as pd
from flask import Flask, abort, jsonify, request
from flask_cors import CORS
from werkzeug.exceptions import HTTPException

# core/ lives in course_project/, next to this folder.
PROJECT_ROOT = Path(__file__).resolve().parent.parent
if str(PROJECT_ROOT / "course_project") not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT / "course_project"))

from core.appliances import Appliance, appliance_breakdown  # noqa: E402
from core.service import InputError, Voltix, to_daily_series  # noqa: E402
from core.tips import saving_tips  # noqa: E402

from api.db import Database  # noqa: E402

DEFAULT_DB_FILE = Path(__file__).resolve().parent / "voltix.db"
ALERT_DAYS = 30          # insights check the last 30 days for unusual usage
ANALYSIS_DAILY_DAYS = 90  # analysis returns the last 90 daily readings for charts
MAX_NAME_LENGTH = 100


def create_app(db_file=None, service=None):
    """Build the Flask app. Tests pass a temporary db_file and a shared service."""
    app = Flask(__name__)
    app.json.sort_keys = False   # keep the key order of the core results
    CORS(app)                    # allow the web app on another origin (VITE_API_URL) to call the API

    db = Database(db_file or DEFAULT_DB_FILE)
    voltix = service or Voltix.load()

    # ------------------------------------------------------------ errors

    @app.errorhandler(InputError)
    def bad_input(error):
        return jsonify({"error": str(error)}), 400

    @app.errorhandler(HTTPException)
    def http_error(error):
        return jsonify({"error": error.description}), error.code

    @app.errorhandler(Exception)
    def unexpected_error(error):
        app.logger.exception("Unexpected error")
        return jsonify({"error": "Something went wrong on the server. Please try again later."}), 500

    # ------------------------------------------------------------ helpers

    def json_body():
        body = request.get_json(silent=True)
        if body is None:
            raise InputError("The request body must be JSON.")
        return body

    def household_or_404(household_id):
        household = db.get_household(household_id)
        if household is None:
            abort(404, description=f"Household {household_id} was not found.")
        return household

    def readings_or_error(household_id):
        series = db.readings_series(household_id)
        if series.empty:
            raise InputError(f"Household {household_id} has no readings yet. "
                             f"Send some with POST /households/{household_id}/readings.")
        return series

    def appliances_of(household_id):
        return [Appliance(row["name"], row["watts"], row["hours_per_day"]) for row in db.list_appliances(household_id)]

    # ------------------------------------------------------------ health

    @app.get("/health")
    def health():
        return jsonify({
            "status": "ok",
            "database": "ok" if db.ping() else "error",
            "models_loaded": True,
            "slab_model": voltix.slab_model_name,
            "tariff_slabs": voltix.tariff.num_slabs,
        })

    # ------------------------------------------------------------ tariff

    @app.get("/tariff")
    def tariff():
        return jsonify({
            "slabs": [{"slab": number, "start": start, "end": end, "rate": rate}
                      for number, (start, end, rate) in enumerate(voltix.tariff.slabs, start=1)],
            "fixed_charge": voltix.tariff.fixed_charge,
            "tax_percent": voltix.tariff.tax_percent,
        })

    @app.get("/bill/estimate")
    def bill_estimate():
        units = request.args.get("units", "")
        try:
            value = float(units)
        except ValueError:
            raise InputError(f"units must be a number of 0 or more, got {units!r}.") from None
        return jsonify(voltix.calculate_bill(value))   # core checks that units >= 0

    # ------------------------------------------------------------ households

    @app.post("/households")
    def create_household():
        body = json_body()
        name = body.get("name") if isinstance(body, dict) else None
        if not isinstance(name, str) or not name.strip():
            raise InputError('Send a household name, for example {"name": "My home"}.')
        if len(name.strip()) > MAX_NAME_LENGTH:
            raise InputError(f"The name must be at most {MAX_NAME_LENGTH} characters.")
        return jsonify(db.create_household(name.strip())), 201

    @app.get("/households")
    def list_households():
        return jsonify({"households": db.list_households()})

    # ------------------------------------------------------------ readings

    @app.post("/households/<int:household_id>/readings")
    def add_readings(household_id):
        household_or_404(household_id)
        body = json_body()
        readings = [body] if isinstance(body, dict) else body
        if not isinstance(readings, list):
            raise InputError('Send one reading {"date": "2024-11-01", "kwh": 9.5} or a list of them.')
        series = to_daily_series(readings)   # checks dates, kWh >= 0 and repeated dates
        future = series.index[series.index > pd.Timestamp.today().normalize()]
        if len(future):
            raise InputError(f"Readings cannot be in the future: {', '.join(str(d.date()) for d in future[:5])}.")
        saved = db.upsert_readings(household_id, [(str(day.date()), kwh) for day, kwh in series.items()])
        return jsonify({
            "household_id": household_id,
            "saved": saved,
            "first_date": str(series.index.min().date()),
            "last_date": str(series.index.max().date()),
            "total_readings": db.reading_count(household_id),
        })

    @app.get("/households/<int:household_id>/readings")
    def list_readings(household_id):
        household_or_404(household_id)
        month = request.args.get("month")
        if month is not None and not re.fullmatch(r"\d{4}-(0[1-9]|1[0-2])", month):
            raise InputError(f"month must look like YYYY-MM, got {month!r}.")
        return jsonify({"household_id": household_id, "readings": db.list_readings(household_id, month)})

    @app.delete("/households/<int:household_id>/readings/<date>")
    def delete_reading(household_id, date):
        household_or_404(household_id)
        if not db.delete_reading(household_id, date):
            abort(404, description=f"Household {household_id} has no reading on {date}.")
        return jsonify({"household_id": household_id, "deleted": date,
                        "total_readings": db.reading_count(household_id)})

    @app.put("/households/<int:household_id>/profile")
    def set_profile(household_id):
        household_or_404(household_id)
        body = json_body()
        profile = body.get("profile") if isinstance(body, dict) else None
        if profile is None:
            raise InputError('Send {"profile": [48 numbers]} (average kWh for each half hour of the day).')
        cluster = voltix.assign_cluster(profile)   # validates the 48 values
        db.set_profile(household_id, profile)
        return jsonify({"household_id": household_id, "profile_saved": True, **cluster})

    # ------------------------------------------------------------ bill, forecast, slab

    @app.get("/households/<int:household_id>/bill")
    def bill(household_id):
        household_or_404(household_id)
        series = readings_or_error(household_id)
        month = request.args.get("month") or series.index.max().strftime("%Y-%m")
        if not re.fullmatch(r"\d{4}-(0[1-9]|1[0-2])", month):
            raise InputError(f"month must look like YYYY-MM, got {month!r}.")

        in_month = series[series.index.strftime("%Y-%m") == month]
        if in_month.empty:
            abort(404, description=f"Household {household_id} has no readings in {month}.")
        year, number = map(int, month.split("-"))
        days_in_month = calendar.monthrange(year, number)[1]
        expected = pd.date_range(f"{month}-01", in_month.index.max(), freq="D")
        missing = [str(day.date()) for day in expected.difference(in_month.index)]

        return jsonify({
            "household_id": household_id,
            "month": month,
            "days_recorded": len(in_month),
            "days_in_month": days_in_month,
            "last_reading": str(in_month.index.max().date()),
            "missing_dates": missing,
            "note": (f"{len(missing)} day(s) have no reading, so units so far are too low." if missing else None),
            "units_so_far": round(float(in_month.sum()), 3),
            "bill": voltix.calculate_bill(float(in_month.sum())),
        })

    @app.get("/households/<int:household_id>/forecast")
    def forecast(household_id):
        household_or_404(household_id)
        result = voltix.forecast_month_end(readings_or_error(household_id), request.args.get("cutoff"))
        return jsonify({"household_id": household_id, **result})

    @app.get("/households/<int:household_id>/forecast/next-days")
    def forecast_next_days(household_id):
        household_or_404(household_id)
        days = request.args.get("days", "7")
        if not days.isdigit():
            raise InputError(f"days must be a whole number from 1 to 31, got {days!r}.")
        result = voltix.forecast_next_days(readings_or_error(household_id), int(days), request.args.get("cutoff"))
        return jsonify({"household_id": household_id, **result})

    @app.get("/households/<int:household_id>/slab-warning")
    def slab_warning(household_id):
        household_or_404(household_id)
        result = voltix.predict_slab(readings_or_error(household_id), request.args.get("cutoff"))
        return jsonify({"household_id": household_id, **result})

    # ------------------------------------------------------------ appliances

    @app.post("/households/<int:household_id>/appliances")
    def add_appliance(household_id):
        household_or_404(household_id)
        body = json_body()
        if not isinstance(body, dict):
            raise InputError('Send {"name": "Fan", "watts": 80, "hours_per_day": 10}.')
        try:
            appliance = Appliance(body.get("name"), body.get("watts"), body.get("hours_per_day"))
        except ValueError as error:
            raise InputError(str(error)) from None
        saved = db.add_appliance(household_id, appliance.name, appliance.watts, appliance.hours_per_day)
        saved["monthly_units"] = round(appliance.monthly_units(), 3)
        return jsonify({"household_id": household_id, **saved}), 201

    @app.get("/households/<int:household_id>/appliances")
    def list_appliances(household_id):
        household_or_404(household_id)
        return jsonify({"household_id": household_id, "appliances": db.list_appliances(household_id)})

    @app.delete("/households/<int:household_id>/appliances/<int:appliance_id>")
    def delete_appliance(household_id, appliance_id):
        household_or_404(household_id)
        if not db.delete_appliance(household_id, appliance_id):
            abort(404, description=f"Household {household_id} has no appliance {appliance_id}.")
        return jsonify({"household_id": household_id, "deleted": appliance_id})

    @app.get("/households/<int:household_id>/appliances/breakdown")
    def appliances_breakdown(household_id):
        household_or_404(household_id)
        result = appliance_breakdown(appliances_of(household_id), voltix.bill_calculator)
        return jsonify({"household_id": household_id, **result})

    # ------------------------------------------------------------ analysis

    @app.get("/households/<int:household_id>/analysis")
    def analysis(household_id):
        household_or_404(household_id)
        series = readings_or_error(household_id)

        months = []
        for period, values in series.groupby(series.index.to_period("M")):
            months.append({
                "month": str(period),
                "units": round(float(values.sum()), 3),
                "days_recorded": len(values),
                "days_in_month": period.days_in_month,
                "complete": len(values) == period.days_in_month,
            })
        complete = [month for month in months if month["complete"]]
        basis = complete if complete else months
        highest = max(basis, key=lambda month: month["units"])
        lowest = min(basis, key=lambda month: month["units"])
        recent = series.iloc[-ANALYSIS_DAILY_DAYS:]

        return jsonify({
            "household_id": household_id,
            "months": months,
            "based_on": "complete months" if complete else "all months (no complete month yet)",
            "average_monthly_units": round(sum(month["units"] for month in basis) / len(basis), 3),
            "average_daily_kwh": round(float(series.mean()), 3),
            "highest_month": {"month": highest["month"], "units": highest["units"]},
            "lowest_month": {"month": lowest["month"], "units": lowest["units"]},
            "chart": {
                "monthly": {"labels": [month["month"] for month in months],
                            "units": [month["units"] for month in months]},
                "daily": {"dates": [str(day.date()) for day in recent.index],
                          "kwh": [round(float(kwh), 3) for kwh in recent.values]},
            },
        })

    # ------------------------------------------------------------ insights

    @app.get("/households/<int:household_id>/insights")
    def insights(household_id):
        household_or_404(household_id)
        series = readings_or_error(household_id)
        notes = []

        cluster = voltix.assign_cluster(db.get_profile(household_id))

        # Unusual days: check each of the last ALERT_DAYS readings that has 7 complete days before it.
        checked, skipped, alerts = 0, 0, []
        for day in series.index[-ALERT_DAYS:]:
            window = series[(series.index >= day - pd.Timedelta(days=7)) & (series.index <= day)]
            try:
                result = voltix.is_unusual(window, day)
            except InputError:
                skipped += 1
                continue
            checked += 1
            if result["is_unusual"]:
                alerts.append(result)
        if skipped:
            notes.append(f"{skipped} day(s) were not checked for unusual usage because the 7 days before them "
                         f"are not all recorded.")

        try:
            slab = voltix.predict_slab(series)
        except InputError as error:
            slab = None
            notes.append(f"No slab tips: {error}")

        appliances = appliances_of(household_id)
        breakdown = appliance_breakdown(appliances, voltix.bill_calculator) if appliances else None

        return jsonify({
            "household_id": household_id,
            "cluster": cluster,
            "unusual_days": {
                "checked_days": checked,
                "skipped_days": skipped,
                "threshold_kwh": round(voltix.unusual_threshold, 3),
                "alerts": alerts,
            },
            "tips": saving_tips(voltix.bill_calculator, slab=slab, breakdown=breakdown,
                                unusual_days=alerts, cluster=cluster),
            "notes": notes,
        })

    return app
