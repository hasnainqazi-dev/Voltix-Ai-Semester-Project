"""WattWise service: the one object the backend (API) calls.

Every public method takes plain Python values and returns a plain dictionary that
holds only str, int, float, bool, None, list and dict, so it can be sent as JSON.

Bad input raises InputError (a ValueError) with a message that is safe to show
to the user. The service never guesses: if days are missing it raises an error
instead of returning a number that would be wrong.

Daily usage can be passed in any of these forms:
    {"2024-11-01": 9.5, "2024-11-02": 10.1, ...}
    [{"date": "2024-11-01", "kwh": 9.5}, ...]
    a pandas Series of kWh indexed by date
"""

import math
import numbers
from pathlib import Path

import joblib
import numpy as np
import pandas as pd

from core.billing import BillCalculator
from core.forecast import feature_row, forecast_next_days, project_month_end
from core.slab_features import SLAB_FEATURES, slab_feature_row
from core.tariff import Tariff

PROJECT_DIR = Path(__file__).resolve().parent.parent
DEFAULT_MODELS_FILE = PROJECT_DIR / "models" / "wattwise_models.joblib"
DEFAULT_TARIFF_FILE = PROJECT_DIR / "tariffs" / "pk_tariff.csv"

HISTORY_DAYS = 7                  # the forecast model needs the last 7 days (lag_7, rolling_mean_7)
SLAB_TRAINING_DAYS = (10, 15, 20)  # cut-off days the slab classifier was trained on
NUM_PROFILE_SLOTS = 48            # half-hour slots in a day


class InputError(ValueError):
    """The caller sent input the service cannot use. The message explains why."""


# ---------------------------------------------------------------- input checks

def _check_number(value, name):
    """Return `value` as a float if it is a finite, non-negative number."""
    if isinstance(value, bool) or not isinstance(value, numbers.Real):
        raise InputError(f"{name} must be a number, got {value!r}.")
    value = float(value)
    if not math.isfinite(value):
        raise InputError(f"{name} must be a finite number, got {value}.")
    if value < 0:
        raise InputError(f"{name} cannot be negative, got {value}.")
    return value


def _parse_date(value, name="date"):
    try:
        date = pd.Timestamp(value)
    except (ValueError, TypeError):
        raise InputError(f"{name} {value!r} is not a valid date (use YYYY-MM-DD).") from None
    if pd.isna(date):
        raise InputError(f"{name} is missing.")
    return date.normalize()


def to_daily_series(daily_kwh):
    """Turn the accepted input forms into a sorted pandas Series of kWh per day."""
    if isinstance(daily_kwh, pd.Series):
        pairs = list(daily_kwh.items())
    elif isinstance(daily_kwh, dict):
        pairs = list(daily_kwh.items())
    elif isinstance(daily_kwh, (list, tuple)):
        pairs = []
        for item in daily_kwh:
            if not isinstance(item, dict) or "date" not in item or "kwh" not in item:
                raise InputError('Each reading must be a dictionary like {"date": "2024-11-01", "kwh": 9.5}.')
            pairs.append((item["date"], item["kwh"]))
    else:
        raise InputError("Daily usage must be a dictionary, a list of readings or a pandas Series.")

    if not pairs:
        raise InputError("No daily readings were given.")

    dates, values = [], []
    for date, kwh in pairs:
        date = _parse_date(date)
        dates.append(date)
        values.append(_check_number(kwh, f"kWh on {date.date()}"))

    series = pd.Series(values, index=pd.DatetimeIndex(dates), dtype=float).sort_index()
    duplicated = series.index[series.index.duplicated()].unique()
    if len(duplicated):
        raise InputError(f"Each day may appear only once; repeated: {_date_list(duplicated)}.")
    return series


def _date_list(dates, limit=5):
    text = ", ".join(str(date.date()) for date in dates[:limit])
    return text + (f" and {len(dates) - limit} more" if len(dates) > limit else "")


def _check_no_missing_days(series, start, end):
    """Raise InputError if any day from `start` to `end` has no reading."""
    expected = pd.date_range(start, end, freq="D")
    missing = expected.difference(series.index)
    if len(missing):
        raise InputError(
            f"{len(missing)} day(s) have no reading between {start.date()} and {end.date()}: "
            f"{_date_list(missing)}. Send a reading for every day.")


def _round(value, digits=3):
    return None if value is None else round(float(value), digits)


def _plain(value):
    """Convert numpy numbers (and inf) inside dicts/lists into JSON-friendly Python values."""
    if isinstance(value, dict):
        return {key: _plain(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [_plain(item) for item in value]
    if isinstance(value, (bool, np.bool_)):
        return bool(value)
    if isinstance(value, numbers.Integral):
        return int(value)
    if isinstance(value, numbers.Real):
        value = float(value)
        return None if math.isinf(value) else value
    return value


# ---------------------------------------------------------------- the service

class WattWise:
    """Loads the saved models and the tariff once, then answers requests."""

    def __init__(self, bundle, tariff, holiday_dates=()):
        for key in ["forecast", "slab", "clustering"]:
            if key not in bundle:
                raise ValueError(f"The model bundle has no '{key}' part.")
        if list(bundle["slab"]["feature_columns"]) != SLAB_FEATURES:
            raise ValueError("The slab classifier was trained on different features than core.slab_features.")

        self.forecast_model = bundle["forecast"]["model"]
        self.unusual_threshold = float(bundle["forecast"]["unusual_threshold"])
        self.slab_model = bundle["slab"]["model"]
        self.slab_model_name = bundle["slab"]["model_name"]
        self.cluster_scaler = bundle["clustering"]["scaler"]
        self.cluster_model = bundle["clustering"]["kmeans"]
        self.cluster_names = {int(k): v for k, v in bundle["clustering"]["cluster_names"].items()}
        self.slot_columns = list(bundle["clustering"]["slot_columns"])

        self.tariff = tariff
        self.bill_calculator = BillCalculator(tariff)
        self.holiday_dates = {_parse_date(day) for day in holiday_dates}

    @classmethod
    def load(cls, models_file=DEFAULT_MODELS_FILE, tariff_file=DEFAULT_TARIFF_FILE, holidays_file=None):
        """Load the model bundle, the tariff CSV and (optionally) a holidays CSV with a `date` column."""
        for path in [models_file, tariff_file] + ([holidays_file] if holidays_file else []):
            if not Path(path).exists():
                raise FileNotFoundError(f"File not found: {path}")
        holidays = []
        if holidays_file:
            table = pd.read_csv(holidays_file)
            if "date" not in table.columns:
                raise ValueError(f"{holidays_file} needs a 'date' column.")
            holidays = table["date"].tolist()
        return cls(joblib.load(models_file), Tariff.from_csv(tariff_file), holidays)

    # ------------------------------------------------------------ bill

    def calculate_bill(self, units):
        """Bill breakdown for `units` kWh, plus where the units sit in the slabs."""
        units = _check_number(units, "units")
        bill = self.bill_calculator.calculate(units)
        status = self.bill_calculator.slab_status(units)
        status["units_to_next_slab"] = _round(status["units_to_next_slab"])
        return _plain({**bill, **status})

    # ------------------------------------------------------------ forecast

    def _forecast(self, daily_kwh, cutoff_date=None):
        """Month-end forecast with unrounded numbers (used by the public methods)."""
        series = to_daily_series(daily_kwh)
        cutoff = series.index.max() if cutoff_date is None else _parse_date(cutoff_date, "cutoff_date")
        if cutoff not in series.index:
            raise InputError(f"There is no reading for the cut-off date {cutoff.date()}.")

        # Only the current month and the last 7 days are used, so an old gap in a long
        # history does not block the forecast. These days must be complete.
        month_start = cutoff.replace(day=1)
        window_start = min(month_start, cutoff - pd.Timedelta(days=HISTORY_DAYS - 1))
        known = series[(series.index >= window_start) & (series.index <= cutoff)]
        first_day = known.index.min()
        if first_day > month_start:
            raise InputError(
                f"Readings must start on or before {month_start.date()} (the first day of the month), "
                f"otherwise units used so far are incomplete. The first reading is {first_day.date()}.")
        _check_no_missing_days(known, first_day, cutoff)

        days_elapsed = cutoff.day
        days_in_month = cutoff.days_in_month
        units_so_far = float(known[known.index >= month_start].sum())
        remaining_days = pd.date_range(cutoff + pd.Timedelta(days=1), periods=days_in_month - days_elapsed, freq="D")

        if len(known) >= HISTORY_DAYS:
            result = project_month_end(self.forecast_model, known, cutoff, self.holiday_dates)
            daily = result["daily_forecasts"]
            method, note = "linear_regression", None
        else:
            average = units_so_far / days_elapsed
            daily = pd.Series(average, index=remaining_days, dtype=float)
            method = "simple_projection"
            note = (f"Only {len(known)} day(s) of history; the forecast model needs {HISTORY_DAYS}. "
                    f"Used the simple projection (average so far x days in month) instead.")

        forecast_remaining = float(daily.sum())
        return {
            "cutoff_date": str(cutoff.date()),
            "month": cutoff.strftime("%Y-%m"),
            "days_elapsed": days_elapsed,
            "days_in_month": days_in_month,
            "days_remaining": days_in_month - days_elapsed,
            "units_so_far": units_so_far,
            "forecast_remaining": forecast_remaining,
            "projected_total": units_so_far + forecast_remaining,
            "method": method,
            "note": note,
            "daily_forecasts": [{"date": str(day.date()), "kwh": float(kwh)} for day, kwh in daily.items()],
        }

    def forecast_month_end(self, daily_kwh, cutoff_date=None):
        """Project the month-end units from the daily readings up to `cutoff_date` (default: last reading)."""
        result = self._forecast(daily_kwh, cutoff_date)
        for key in ["units_so_far", "forecast_remaining", "projected_total"]:
            result[key] = _round(result[key])
        result["daily_forecasts"] = [{"date": row["date"], "kwh": _round(row["kwh"])} for row in result["daily_forecasts"]]
        return _plain(result)

    def forecast_next_days(self, daily_kwh, days=7, cutoff_date=None):
        """Forecast each of the next `days` days (1 to 31) after the cut-off (default: last reading).

        Uses the forecast model with the 7 days before the cut-off. With fewer than 7
        days of history it repeats the average so far and says so in `note`.
        """
        if isinstance(days, bool) or not isinstance(days, int) or not 1 <= days <= 31:
            raise InputError(f"days must be a whole number from 1 to 31, got {days!r}.")
        series = to_daily_series(daily_kwh)
        cutoff = series.index.max() if cutoff_date is None else _parse_date(cutoff_date, "cutoff_date")
        if cutoff not in series.index:
            raise InputError(f"There is no reading for the cut-off date {cutoff.date()}.")
        known = series[(series.index > cutoff - pd.Timedelta(days=HISTORY_DAYS)) & (series.index <= cutoff)]
        _check_no_missing_days(known, known.index.min(), cutoff)

        first_day = cutoff + pd.Timedelta(days=1)
        if len(known) >= HISTORY_DAYS:
            daily = forecast_next_days(self.forecast_model, known.values, first_day, days, self.holiday_dates)
            method, note = "linear_regression", None
        else:
            daily = pd.Series(float(known.mean()), index=pd.date_range(first_day, periods=days, freq="D"))
            method = "simple_average"
            note = (f"Only {len(known)} day(s) of history; the forecast model needs {HISTORY_DAYS}. "
                    f"Each day uses the average so far instead.")
        return _plain({
            "cutoff_date": str(cutoff.date()),
            "days": days,
            "method": method,
            "note": note,
            "total_kwh": _round(daily.sum()),
            "daily_forecasts": [{"date": str(day.date()), "kwh": _round(kwh)} for day, kwh in daily.items()],
        })

    # ------------------------------------------------------------ slab

    def predict_slab(self, daily_kwh, cutoff_date=None):
        """Expected slab at month end.

        The main answer is the slab of the forecast month-end total. The slab
        classifier's answer is added as `second_opinion`.
        """
        forecast = self._forecast(daily_kwh, cutoff_date)
        # Slab and bill use the same rounded total that is returned, so they always match it.
        projected = _round(forecast["projected_total"])
        status = self.bill_calculator.slab_status(projected)

        features = slab_feature_row(forecast["units_so_far"], forecast["days_elapsed"], forecast["days_in_month"])
        classifier_slab = int(self.slab_model.predict(features)[0])
        classifier_note = None
        if not SLAB_TRAINING_DAYS[0] <= forecast["days_elapsed"] <= SLAB_TRAINING_DAYS[-1]:
            classifier_note = (f"The classifier was trained on cut-off days {', '.join(map(str, SLAB_TRAINING_DAYS))}; "
                               f"its answer on day {forecast['days_elapsed']} is less reliable.")

        return _plain({
            "cutoff_date": forecast["cutoff_date"],
            "days_remaining": forecast["days_remaining"],
            "units_so_far": _round(forecast["units_so_far"]),
            "projected_total": _round(projected),
            "method": forecast["method"],
            "forecast_note": forecast["note"],
            "slab": status["slab"],
            "slab_rate": status["slab_rate"],
            "units_to_next_slab": _round(status["units_to_next_slab"]),
            "at_slab_limit": status["at_slab_limit"],
            "next_slab": status["next_slab"],
            "next_slab_rate": status["next_slab_rate"],
            "projected_bill": self.bill_calculator.total(projected),
            "second_opinion": {
                "slab": classifier_slab,
                "model": self.slab_model_name,
                "agrees": classifier_slab == status["slab"],
                "note": classifier_note,
            },
        })

    # ------------------------------------------------------------ cluster

    def assign_cluster(self, profile=None):
        """Cluster of a household from its 48-slot average daily profile (kWh per half hour).

        `profile` may be a list of 48 numbers or a dict with keys hh_0 .. hh_47.
        Without a profile the cluster is None and `reason` says why.
        """
        if profile is None:
            return {"cluster": None, "cluster_name": None,
                    "reason": f"No half-hourly profile was given. Clustering needs the average kWh for each of "
                              f"the {NUM_PROFILE_SLOTS} half-hour slots of a day ({self.slot_columns[0]} .. {self.slot_columns[-1]})."}

        if isinstance(profile, dict):
            missing = [column for column in self.slot_columns if column not in profile]
            if missing:
                raise InputError(f"The profile is missing {len(missing)} slot(s), for example {missing[0]}.")
            values = [profile[column] for column in self.slot_columns]
        elif isinstance(profile, (list, tuple, np.ndarray)):
            values = list(profile)
        else:
            raise InputError(f"The profile must be a list of {NUM_PROFILE_SLOTS} numbers or a dict hh_0 .. hh_47.")
        if len(values) != NUM_PROFILE_SLOTS:
            raise InputError(f"The profile must have {NUM_PROFILE_SLOTS} values, got {len(values)}.")
        values = [_check_number(value, f"slot {number}") for number, value in enumerate(values)]

        table = pd.DataFrame([values], columns=self.slot_columns)
        cluster = int(self.cluster_model.predict(self.cluster_scaler.transform(table))[0])
        return {"cluster": cluster, "cluster_name": self.cluster_names[cluster], "reason": None}

    # ------------------------------------------------------------ unusual day

    def is_unusual(self, daily_kwh, day=None):
        """Check one day (default: the last reading) against the model's forecast for it.

        The forecast uses the 7 days before `day`. A day is unusual when the actual
        usage is more than the threshold above the forecast (mean + 3 std of the
        training residuals, saved in notebook 03).
        """
        series = to_daily_series(daily_kwh)
        day = series.index.max() if day is None else _parse_date(day, "day")
        if day not in series.index:
            raise InputError(f"There is no reading for {day.date()}.")
        start = day - pd.Timedelta(days=HISTORY_DAYS)
        if series.index.min() > start:
            raise InputError(f"Checking {day.date()} needs readings for the {HISTORY_DAYS} days before it "
                             f"(from {start.date()}).")
        _check_no_missing_days(series, start, day)

        history = series[(series.index >= start) & (series.index < day)].values
        predicted = float(self.forecast_model.predict(feature_row(history, day, self.holiday_dates))[0])
        actual = float(series[day])
        difference = actual - predicted
        return _plain({
            "date": str(day.date()),
            "actual_kwh": _round(actual),
            "predicted_kwh": _round(predicted),
            "difference_kwh": _round(difference),
            "threshold_kwh": _round(self.unusual_threshold),
            "is_unusual": difference > self.unusual_threshold,
        })
