"""Tests for the WattWise service layer.

They use the saved models in models/ and the tariff in tariffs/, but no files
from data/ (those are not in git), so they run on a fresh clone after the
notebooks have saved the models.

Run from the course_project folder with either:
    python -m core.test_service
    python -m pytest core        (if pytest is installed)
"""

import json

import numpy as np
import pandas as pd

from core.forecast import project_month_end
from core.service import InputError, WattWise
from core.slab_features import SLAB_FEATURES, add_slab_features, slab_feature_row

SERVICE = WattWise.load()


def days(start, end, kwh=10.0):
    """Readings of `kwh` for every day from start to end, as {"YYYY-MM-DD": kwh}."""
    return {str(day.date()): kwh for day in pd.date_range(start, end, freq="D")}


def raises_input_error(function, *args, text=""):
    try:
        function(*args)
    except InputError as error:
        assert text in str(error), f"expected {text!r} in {error}"
        return str(error)
    raise AssertionError("InputError was not raised")


def is_json(result):
    json.dumps(result, allow_nan=False)   # fails on numpy types, NaN or inf
    return True


# ---------------------------------------------------------------- slab features

def test_slab_features_formula():
    table = pd.DataFrame({"units_so_far": [150.0], "days_elapsed": [15], "days_in_month": [30]})
    out = add_slab_features(table)
    assert out.loc[0, "avg_daily_so_far"] == 10.0
    assert out.loc[0, "simple_projection"] == 300.0
    assert "avg_daily_so_far" not in table.columns          # input table is not changed
    assert list(slab_feature_row(150, 15, 30).columns) == SLAB_FEATURES


# ---------------------------------------------------------------- bill

def test_calculate_bill_matches_bill_calculator():
    result = SERVICE.calculate_bill(250)
    assert result["total"] == SERVICE.bill_calculator.total(250)
    assert result["slab"] == 3 and is_json(result)


def test_calculate_bill_on_slab_limit():
    result = SERVICE.calculate_bill(100)
    assert result["slab"] == 1 and result["units_to_next_slab"] == 0
    assert result["at_slab_limit"] is True and result["next_slab"] == 2
    last = SERVICE.calculate_bill(5000)
    assert last["next_slab"] is None and last["slab_limit"] is None and is_json(last)


def test_calculate_bill_rejects_bad_units():
    raises_input_error(SERVICE.calculate_bill, -5, text="negative")
    raises_input_error(SERVICE.calculate_bill, float("nan"), text="finite")
    raises_input_error(SERVICE.calculate_bill, "abc", text="number")
    raises_input_error(SERVICE.calculate_bill, True, text="number")


# ---------------------------------------------------------------- forecast

def test_forecast_uses_model_with_enough_history():
    readings = days("2024-10-25", "2024-11-15")
    result = SERVICE.forecast_month_end(readings)
    assert result["method"] == "linear_regression" and result["note"] is None
    assert result["units_so_far"] == 150.0                  # 15 days x 10 kWh, October days not counted
    assert result["days_remaining"] == 15 and len(result["daily_forecasts"]) == 15
    # Same number as calling the notebook function directly.
    series = pd.Series(readings).rename(index=pd.Timestamp)
    direct = project_month_end(SERVICE.forecast_model, series, "2024-11-15")["projected_total"]
    assert abs(result["projected_total"] - direct) < 1e-3
    assert is_json(result)


def test_forecast_falls_back_with_short_history():
    result = SERVICE.forecast_month_end(days("2024-11-01", "2024-11-04", kwh=8.0))
    assert result["method"] == "simple_projection"
    assert "Only 4 day(s)" in result["note"]
    assert result["projected_total"] == 8.0 * 30
    assert len(result["daily_forecasts"]) == 26


def test_forecast_on_last_day_of_month():
    result = SERVICE.forecast_month_end(days("2024-11-01", "2024-11-30"))
    assert result["forecast_remaining"] == 0 and result["projected_total"] == 300.0


def test_forecast_rejects_missing_days():
    readings = days("2024-10-25", "2024-11-15")
    del readings["2024-11-05"], readings["2024-11-06"]
    message = raises_input_error(SERVICE.forecast_month_end, readings, text="2 day(s) have no reading")
    assert "2024-11-05" in message
    # Readings that start after the 1st would undercount units so far.
    raises_input_error(SERVICE.forecast_month_end, days("2024-11-03", "2024-11-15"), text="first day of the month")
    # Cut-off date without a reading.
    raises_input_error(SERVICE.forecast_month_end, days("2024-11-01", "2024-11-15"), "2024-11-20", text="no reading")


def test_forecast_ignores_old_gaps():
    # A gap in September does not matter for a November forecast; the result is the
    # same as sending only the days the forecast uses.
    readings = {**days("2024-09-01", "2024-09-20"), **days("2024-10-20", "2024-11-15")}
    readings["2024-11-12"] = 13.0
    used_only = {day: kwh for day, kwh in readings.items() if day >= "2024-11-01"}
    full = SERVICE.forecast_month_end(readings)
    assert full["method"] == "linear_regression"
    assert full == SERVICE.forecast_month_end(used_only)
    # But a gap inside the last 7 days is still an error.
    del readings["2024-11-13"]
    raises_input_error(SERVICE.forecast_month_end, readings, text="2024-11-13")


def test_forecast_next_days_matches_month_end_method():
    # Same model and method: the first 7 days equal the month-end forecast's first 7 days.
    readings = days("2024-10-25", "2024-11-10")
    readings["2024-11-08"] = 14.0
    week = SERVICE.forecast_next_days(readings)
    month = SERVICE.forecast_month_end(readings)
    assert week["method"] == "linear_regression" and week["days"] == 7 and is_json(week)
    assert [row["date"] for row in week["daily_forecasts"]] == [f"2024-11-{d}" for d in range(11, 18)]
    assert week["daily_forecasts"] == month["daily_forecasts"][:7]
    # Unlike the month-end forecast, it continues into the next month.
    late = SERVICE.forecast_next_days(days("2024-11-01", "2024-11-28"))
    assert late["daily_forecasts"][-1]["date"] == "2024-12-05"


def test_forecast_next_days_short_history_and_bad_input():
    result = SERVICE.forecast_next_days(days("2024-11-01", "2024-11-03", kwh=6.0), days=3)
    assert result["method"] == "simple_average" and "Only 3 day(s)" in result["note"]
    assert result["total_kwh"] == 18.0
    raises_input_error(SERVICE.forecast_next_days, days("2024-11-01", "2024-11-10"), 0, text="1 to 31")
    raises_input_error(SERVICE.forecast_next_days, days("2024-11-01", "2024-11-10"), 40, text="1 to 31")
    gap = days("2024-11-01", "2024-11-10")
    del gap["2024-11-07"]
    raises_input_error(SERVICE.forecast_next_days, gap, text="2024-11-07")


def test_forecast_rejects_bad_readings():
    raises_input_error(SERVICE.forecast_month_end, {}, text="No daily readings")
    raises_input_error(SERVICE.forecast_month_end, {"2024-11-01": -1}, text="negative")
    raises_input_error(SERVICE.forecast_month_end, {"not a date": 3}, text="not a valid date")
    raises_input_error(SERVICE.forecast_month_end, [{"date": "2024-11-01"}], text="dictionary like")
    raises_input_error(SERVICE.forecast_month_end, {"2024-11-01": 3, "2024-11-01 00:00": 4}, text="only once")


def test_all_input_forms_give_the_same_answer():
    readings = days("2024-10-25", "2024-11-15")
    readings["2024-11-10"] = 14.0
    as_list = [{"date": day, "kwh": kwh} for day, kwh in readings.items()]
    as_series = pd.Series(readings).rename(index=pd.Timestamp)
    answers = [SERVICE.forecast_month_end(form)["projected_total"] for form in (readings, as_list, as_series)]
    assert answers[0] == answers[1] == answers[2]


# ---------------------------------------------------------------- slab

def test_predict_slab_uses_forecast_total():
    result = SERVICE.predict_slab(days("2024-10-25", "2024-11-15", kwh=6.0))
    assert result["slab"] == SERVICE.tariff.slab_number(result["projected_total"])
    assert result["projected_bill"] == SERVICE.bill_calculator.total(result["projected_total"])
    opinion = result["second_opinion"]
    assert opinion["slab"] in range(1, SERVICE.tariff.num_slabs + 1)
    assert opinion["agrees"] == (opinion["slab"] == result["slab"]) and opinion["note"] is None
    assert is_json(result)


def test_predict_slab_warns_outside_classifier_days():
    result = SERVICE.predict_slab(days("2024-10-25", "2024-11-03"))
    assert "trained on cut-off days" in result["second_opinion"]["note"]


# ---------------------------------------------------------------- cluster

def test_assign_cluster_without_profile():
    result = SERVICE.assign_cluster()
    assert result["cluster"] is None and result["cluster_name"] is None and "48" in result["reason"]


def test_assign_cluster_on_cluster_centres():
    # Each cluster centre, turned back into kWh, must be assigned to its own cluster.
    centres = SERVICE.cluster_scaler.inverse_transform(SERVICE.cluster_model.cluster_centers_)
    centres = np.clip(centres, 0, None)
    for number, centre in enumerate(centres):
        as_list = SERVICE.assign_cluster(list(centre))
        as_dict = SERVICE.assign_cluster(dict(zip(SERVICE.slot_columns, centre)))
        assert as_list["cluster"] == as_dict["cluster"] == number
        assert as_list["cluster_name"] == SERVICE.cluster_names[number] and is_json(as_list)


def test_assign_cluster_rejects_bad_profile():
    raises_input_error(SERVICE.assign_cluster, [0.1] * 47, text="48 values")
    raises_input_error(SERVICE.assign_cluster, [0.1] * 47 + [-1], text="negative")
    raises_input_error(SERVICE.assign_cluster, {"hh_0": 0.1}, text="missing 47")


# ---------------------------------------------------------------- unusual day

def test_is_unusual():
    readings = days("2024-11-01", "2024-11-08")
    normal = SERVICE.is_unusual(readings)
    assert normal["date"] == "2024-11-08" and normal["is_unusual"] is False
    readings["2024-11-08"] = 10.0 + SERVICE.unusual_threshold + 5
    spike = SERVICE.is_unusual(readings)
    assert spike["is_unusual"] is True and spike["difference_kwh"] > spike["threshold_kwh"]
    assert is_json(spike)


def test_is_unusual_needs_seven_days_before():
    raises_input_error(SERVICE.is_unusual, days("2024-11-01", "2024-11-05"), text="needs readings")
    readings = days("2024-11-01", "2024-11-10")
    del readings["2024-11-06"]
    raises_input_error(SERVICE.is_unusual, readings, text="no reading")


if __name__ == "__main__":
    tests = [value for name, value in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("passed:", test.__name__)
    print(f"All {len(tests)} tests passed.")
