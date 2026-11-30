"""Tests for the Voltix API, using the Flask test client and a temporary database.

They need the saved models in course_project/models/ but no files from data/.
Run from the project root:
    python -m api.test_api
"""

import tempfile
from pathlib import Path

import pandas as pd

from api.app import create_app
from core.service import Voltix

SERVICE = Voltix.load()          # loaded once and shared by every test app
TEMP_DIR = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
_counter = [0]


def new_client(service=SERVICE):
    """A test client on a fresh, empty database."""
    _counter[0] += 1
    app = create_app(db_file=Path(TEMP_DIR.name) / f"test_{_counter[0]}.db", service=service)
    app.testing = True
    return app.test_client()


def days(start, end, kwh=10.0):
    return [{"date": str(day.date()), "kwh": kwh} for day in pd.date_range(start, end, freq="D")]


def client_with_household(readings=None):
    client = new_client()
    household_id = client.post("/households", json={"name": "Test home"}).get_json()["id"]
    if readings:
        assert client.post(f"/households/{household_id}/readings", json=readings).status_code == 200
    return client, household_id


def assert_error(response, status, text=""):
    body = response.get_json()
    assert response.status_code == status, (response.status_code, body)
    assert set(body) == {"error"} and text in body["error"], body


# ---------------------------------------------------------------- health, households

def test_health():
    response = new_client().get("/health")
    body = response.get_json()
    assert response.status_code == 200 and body["status"] == "ok" and body["database"] == "ok"
    assert body["tariff_slabs"] == SERVICE.tariff.num_slabs


def test_cors_header_for_web_app():
    response = new_client().get("/health", headers={"Origin": "http://localhost:5173"})
    # flask-cors echoes the caller's origin, which allows any origin.
    assert response.headers.get("Access-Control-Allow-Origin") == "http://localhost:5173"


def test_create_and_list_households():
    client = new_client()
    response = client.post("/households", json={"name": "  My home "})
    assert response.status_code == 201 and response.get_json() == {"id": 1, "name": "My home"}
    client.post("/households/1/readings", json=days("2024-11-01", "2024-11-03"))
    listed = client.get("/households").get_json()["households"]
    assert listed == [{"id": 1, "name": "My home", "reading_count": 3,
                       "first_date": "2024-11-01", "last_date": "2024-11-03"}]


def test_bad_household_input():
    client = new_client()
    assert_error(client.post("/households", json={"name": ""}), 400, "household name")
    assert_error(client.post("/households", json={}), 400, "household name")
    assert_error(client.post("/households", data="not json", content_type="text/plain"), 400, "must be JSON")
    assert_error(client.get("/households/99/forecast"), 404, "Household 99 was not found")
    assert_error(client.get("/no-such-page"), 404)


# ---------------------------------------------------------------- readings

def test_readings_single_list_and_upsert():
    client, hid = client_with_household()
    one = client.post(f"/households/{hid}/readings", json={"date": "2024-11-01", "kwh": 5})
    assert one.get_json() == {"household_id": hid, "saved": 1, "first_date": "2024-11-01",
                              "last_date": "2024-11-01", "total_readings": 1}
    many = client.post(f"/households/{hid}/readings", json=days("2024-11-01", "2024-11-05", kwh=7))
    assert many.get_json()["saved"] == 5 and many.get_json()["total_readings"] == 5   # 1 Nov replaced
    bill = client.get(f"/households/{hid}/bill").get_json()
    assert bill["units_so_far"] == 35.0                                                # 5 x 7, not 5 + 4 x 7


def test_bad_readings():
    client, hid = client_with_household()
    url = f"/households/{hid}/readings"
    assert_error(client.post(url, json={"date": "2024-11-01", "kwh": -1}), 400, "negative")
    assert_error(client.post(url, json={"date": "yesterday-ish", "kwh": 1}), 400, "not a valid date")
    assert_error(client.post(url, json={"date": "2024-11-01", "kwh": "ten"}), 400, "must be a number")
    assert_error(client.post(url, json=[{"date": "2024-11-01", "kwh": 1}, {"date": "2024-11-01", "kwh": 2}]),
                 400, "only once")
    assert_error(client.post(url, json=[]), 400, "No daily readings")
    assert_error(client.post(url, json=5), 400, "one reading")
    assert client.get("/households").get_json()["households"][0]["reading_count"] == 0   # nothing was saved


# ---------------------------------------------------------------- bill

def test_bill():
    client, hid = client_with_household(days("2024-10-20", "2024-11-15"))
    body = client.get(f"/households/{hid}/bill?month=2024-10").get_json()
    assert body["month"] == "2024-10" and body["units_so_far"] == 120.0          # 20-31 Oct = 12 days x 10
    assert len(body["missing_dates"]) == 19 and "too low" in body["note"]        # 1-19 Oct missing
    assert body["bill"]["total"] == SERVICE.bill_calculator.total(120)
    latest = client.get(f"/households/{hid}/bill").get_json()                   # default: latest month
    assert latest["month"] == "2024-11" and latest["missing_dates"] == [] and latest["note"] is None


def test_bad_bill_requests():
    client, hid = client_with_household(days("2024-11-01", "2024-11-05"))
    assert_error(client.get(f"/households/{hid}/bill?month=2024-13"), 400, "YYYY-MM")
    assert_error(client.get(f"/households/{hid}/bill?month=Nov"), 400, "YYYY-MM")
    assert_error(client.get(f"/households/{hid}/bill?month=2023-01"), 404, "no readings in 2023-01")
    empty_client, empty_id = client_with_household()
    assert_error(empty_client.get(f"/households/{empty_id}/bill"), 400, "no readings yet")


# ---------------------------------------------------------------- forecast and slab

def test_forecast_with_model():
    client, hid = client_with_household(days("2024-10-25", "2024-11-15"))
    body = client.get(f"/households/{hid}/forecast").get_json()
    assert body["method"] == "linear_regression" and body["note"] is None
    expected = SERVICE.forecast_month_end(days("2024-10-25", "2024-11-15"))
    assert body["projected_total"] == expected["projected_total"]
    earlier = client.get(f"/households/{hid}/forecast?cutoff=2024-11-10").get_json()
    assert earlier["cutoff_date"] == "2024-11-10" and earlier["days_remaining"] == 20


def test_forecast_short_history_fallback():
    client, hid = client_with_household(days("2024-11-01", "2024-11-03", kwh=6))
    body = client.get(f"/households/{hid}/forecast").get_json()
    assert body["method"] == "simple_projection" and "Only 3 day(s)" in body["note"]
    assert body["projected_total"] == 6 * 30
    slab = client.get(f"/households/{hid}/slab-warning").get_json()
    assert slab["method"] == "simple_projection" and slab["forecast_note"] == body["note"]


def test_forecast_with_missing_days_is_rejected():
    readings = [row for row in days("2024-10-25", "2024-11-15") if row["date"] != "2024-11-12"]
    client, hid = client_with_household(readings)
    assert_error(client.get(f"/households/{hid}/forecast"), 400, "2024-11-12")
    assert_error(client.get(f"/households/{hid}/slab-warning"), 400, "2024-11-12")
    assert_error(client.get(f"/households/{hid}/forecast?cutoff=2024-12-01"), 400, "no reading")


def test_future_readings_are_rejected():
    client, hid = client_with_household()
    tomorrow = str((pd.Timestamp.today() + pd.Timedelta(days=1)).date())
    assert_error(client.post(f"/households/{hid}/readings", json={"date": tomorrow, "kwh": 3}), 400, "future")
    assert_error(client.post(f"/households/{hid}/readings", json=[{"date": "2024-11-01", "kwh": 3},
                                                                   {"date": "2099-01-01", "kwh": 3}]), 400, "2099-01-01")
    assert client.get("/households").get_json()["households"][0]["reading_count"] == 0   # nothing was saved
    # Readings may arrive in any order; they are stored by date.
    client.post(f"/households/{hid}/readings", json=list(reversed(days("2024-11-01", "2024-11-03"))))
    assert client.get("/households").get_json()["households"][0]["first_date"] == "2024-11-01"


def test_forecast_next_days():
    client, hid = client_with_household(days("2024-10-25", "2024-11-15"))
    body = client.get(f"/households/{hid}/forecast/next-days").get_json()
    assert body["days"] == 7 and len(body["daily_forecasts"]) == 7 and body["method"] == "linear_regression"
    assert body["daily_forecasts"][0]["date"] == "2024-11-16"
    three = client.get(f"/households/{hid}/forecast/next-days?days=3").get_json()
    assert three["daily_forecasts"] == body["daily_forecasts"][:3]
    assert_error(client.get(f"/households/{hid}/forecast/next-days?days=abc"), 400, "whole number")
    assert_error(client.get(f"/households/{hid}/forecast/next-days?days=50"), 400, "1 to 31")


def test_slab_warning():
    client, hid = client_with_household(days("2024-10-25", "2024-11-15", kwh=6))
    body = client.get(f"/households/{hid}/slab-warning").get_json()
    for key in ["slab", "units_to_next_slab", "at_slab_limit", "projected_bill", "second_opinion"]:
        assert key in body
    assert body["slab"] == SERVICE.tariff.slab_number(body["projected_total"])
    assert set(body["second_opinion"]) == {"slab", "model", "agrees", "note"}


# ---------------------------------------------------------------- appliances

def test_appliances_and_breakdown():
    client, hid = client_with_household()
    response = client.post(f"/households/{hid}/appliances", json={"name": "AC", "watts": 1500, "hours_per_day": 2})
    assert response.status_code == 201 and response.get_json()["monthly_units"] == 90.0
    client.post(f"/households/{hid}/appliances", json={"name": "Fan", "watts": 100, "hours_per_day": 10})
    listed = client.get(f"/households/{hid}/appliances").get_json()["appliances"]
    assert [row["name"] for row in listed] == ["AC", "Fan"]
    body = client.get(f"/households/{hid}/appliances/breakdown").get_json()
    assert body["total_units"] == 120.0 and body["total_bill"] == SERVICE.bill_calculator.total(120)
    assert [row["share_percent"] for row in body["appliances"]] == [75.0, 25.0]


def test_delete_appliance():
    client, hid = client_with_household()
    appliance_id = client.post(f"/households/{hid}/appliances",
                               json={"name": "Iron", "watts": 1000, "hours_per_day": 0.5}).get_json()["id"]
    response = client.delete(f"/households/{hid}/appliances/{appliance_id}")
    assert response.status_code == 200 and response.get_json()["deleted"] == appliance_id
    assert client.get(f"/households/{hid}/appliances").get_json()["appliances"] == []
    assert_error(client.delete(f"/households/{hid}/appliances/{appliance_id}"), 404, "no appliance")


def test_bad_appliances():
    client, hid = client_with_household()
    url = f"/households/{hid}/appliances"
    assert_error(client.post(url, json={"name": "Fan", "watts": 0, "hours_per_day": 2}), 400, "watts")
    assert_error(client.post(url, json={"name": "Fan", "watts": 80, "hours_per_day": 30}), 400, "24")
    assert_error(client.post(url, json={"watts": 80, "hours_per_day": 3}), 400, "name")
    assert client.get(url).get_json()["appliances"] == []


# ---------------------------------------------------------------- tariff, estimate, reading list and delete

def test_tariff():
    body = new_client().get("/tariff").get_json()
    assert len(body["slabs"]) == SERVICE.tariff.num_slabs
    assert body["slabs"][0] == {"slab": 1, "start": 1, "end": 100, "rate": SERVICE.tariff.slabs[0][2]}
    assert body["slabs"][-1]["end"] is None
    assert body["fixed_charge"] == SERVICE.tariff.fixed_charge and body["tax_percent"] == SERVICE.tariff.tax_percent


def test_bill_estimate():
    client = new_client()
    body = client.get("/bill/estimate?units=250").get_json()
    assert body["total"] == SERVICE.bill_calculator.total(250) and body["slab"] == SERVICE.tariff.slab_number(250)
    assert_error(client.get("/bill/estimate?units=abc"), 400, "units")
    assert_error(client.get("/bill/estimate"), 400, "units")
    assert_error(client.get("/bill/estimate?units=-5"), 400)


def test_list_and_delete_readings():
    client, hid = client_with_household(days("2024-10-30", "2024-11-02", kwh=5))
    november = client.get(f"/households/{hid}/readings?month=2024-11").get_json()["readings"]
    assert november == [{"date": "2024-11-01", "kwh": 5.0}, {"date": "2024-11-02", "kwh": 5.0}]
    assert len(client.get(f"/households/{hid}/readings").get_json()["readings"]) == 4
    assert_error(client.get(f"/households/{hid}/readings?month=2024-13"), 400, "YYYY-MM")

    response = client.delete(f"/households/{hid}/readings/2024-11-01")
    assert response.status_code == 200 and response.get_json()["total_readings"] == 3
    assert_error(client.delete(f"/households/{hid}/readings/2024-11-01"), 404, "no reading")


# ---------------------------------------------------------------- analysis and insights

def test_analysis():
    readings = days("2024-09-01", "2024-09-30", kwh=10) + days("2024-10-01", "2024-10-31", kwh=12) \
        + days("2024-11-01", "2024-11-10", kwh=20)
    client, hid = client_with_household(readings)
    body = client.get(f"/households/{hid}/analysis").get_json()
    assert [month["units"] for month in body["months"]] == [300.0, 372.0, 200.0]
    assert [month["complete"] for month in body["months"]] == [True, True, False]
    assert body["based_on"] == "complete months" and body["average_monthly_units"] == 336.0
    assert body["highest_month"] == {"month": "2024-10", "units": 372.0}
    assert body["lowest_month"] == {"month": "2024-09", "units": 300.0}   # partial November is not used
    assert body["chart"]["monthly"]["labels"] == ["2024-09", "2024-10", "2024-11"]
    assert len(body["chart"]["daily"]["dates"]) == 71 == len(body["chart"]["daily"]["kwh"])


def test_insights_without_profile():
    # 5 kWh a day -> about 150 units, far from any slab limit, so no slab tips.
    client, hid = client_with_household(days("2024-10-25", "2024-11-15", kwh=5))
    body = client.get(f"/households/{hid}/insights").get_json()
    assert body["cluster"]["cluster"] is None and "48" in body["cluster"]["reason"]
    assert body["unusual_days"]["alerts"] == [] and body["unusual_days"]["checked_days"] == 15
    assert body["unusual_days"]["skipped_days"] == 7      # the first 7 days have no full week before them
    assert [tip["id"] for tip in body["tips"]] == ["no_issues"]


def test_insights_with_profile_spike_and_appliances():
    readings = days("2024-10-25", "2024-11-15", kwh=3)
    readings[-1]["kwh"] = 3 + SERVICE.unusual_threshold + 5            # spike on 15 Nov
    client, hid = client_with_household(readings)
    centre = SERVICE.cluster_scaler.inverse_transform(SERVICE.cluster_model.cluster_centers_)[0].clip(0)
    saved = client.put(f"/households/{hid}/profile", json={"profile": centre.tolist()}).get_json()
    assert saved["profile_saved"] is True and saved["cluster"] == 0
    client.post(f"/households/{hid}/appliances", json={"name": "Heater", "watts": 2000, "hours_per_day": 2})
    body = client.get(f"/households/{hid}/insights").get_json()
    assert body["cluster"]["cluster"] == 0 and body["cluster"]["reason"] is None
    assert [alert["date"] for alert in body["unusual_days"]["alerts"]] == ["2024-11-15"]
    tip_ids = [tip["id"] for tip in body["tips"]]
    assert "unusual_days" in tip_ids and "big_appliance" in tip_ids


def test_bad_profile():
    client, hid = client_with_household()
    assert_error(client.put(f"/households/{hid}/profile", json={"profile": [0.1] * 10}), 400, "48 values")
    assert_error(client.put(f"/households/{hid}/profile", json={}), 400, "profile")


# ---------------------------------------------------------------- unexpected errors

class BrokenService(Voltix):
    def forecast_month_end(self, daily_kwh, cutoff_date=None):
        raise RuntimeError("secret internal detail")


def test_unexpected_error_returns_safe_500():
    broken = BrokenService.__new__(BrokenService)
    broken.__dict__.update(SERVICE.__dict__)
    client = new_client(service=broken)
    hid = client.post("/households", json={"name": "x"}).get_json()["id"]
    client.post(f"/households/{hid}/readings", json=days("2024-11-01", "2024-11-08"))
    response = client.get(f"/households/{hid}/forecast")
    assert_error(response, 500, "Something went wrong")
    assert "secret" not in response.get_data(as_text=True)


if __name__ == "__main__":
    import logging
    logging.disable(logging.CRITICAL)   # hide the expected traceback from the 500 test
    tests = [value for name, value in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("passed:", test.__name__)
    print(f"All {len(tests)} tests passed.")
