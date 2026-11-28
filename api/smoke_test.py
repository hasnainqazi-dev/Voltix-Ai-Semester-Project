"""Smoke test: start the real API on a temporary demo database and call every endpoint over HTTP.

It seeds a fresh demo household (like api/seed_demo.py) into a temporary SQLite file,
so api/wattwise.db is not touched. Needs course_project/data/processed/ (notebooks 01 and 05).

Run from the project root:
    python -m api.smoke_test
Exit code 0 when every check passes.
"""

import json
import logging
import sys
import tempfile
import threading
import urllib.error
import urllib.request
from pathlib import Path

import pandas as pd
from werkzeug.serving import make_server

from api.app import PROJECT_ROOT, create_app
from api.seed_demo import seed

results = []


def call(base, method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(base + path, data=data, method=method,
                                     headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def check(name, status, body, expected_status, condition=True, detail=""):
    ok = status == expected_status and bool(condition)
    results.append((ok, name, status, detail if ok else f"{detail} | body: {str(body)[:160]}"))


def main():
    logging.getLogger("werkzeug").setLevel(logging.WARNING)  # no line per request
    temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
    db_file = Path(temp.name) / "smoke.db"
    demo_id = seed(db_file)
    app = create_app(db_file=db_file)
    server = make_server("127.0.0.1", 0, app)
    base = f"http://127.0.0.1:{server.server_port}"
    threading.Thread(target=server.serve_forever, daemon=True).start()
    d = f"/households/{demo_id}"

    s, b = call(base, "GET", "/health")
    check("GET /health", s, b, 200, b.get("status") == "ok" and b.get("database") == "ok", f"slab model {b.get('slab_model')}")
    s, b = call(base, "GET", "/households")
    check("GET /households", s, b, 200, b["households"][0]["reading_count"] == 60, f"{len(b['households'])} household(s)")
    s, b = call(base, "GET", f"{d}/bill?month=2013-11")
    check("GET bill", s, b, 200, b.get("units_so_far") == 47.346 and b["bill"]["total"] == 604.26,
          f"{b.get('units_so_far')} kWh, Rs {b.get('bill', {}).get('total')}")
    s, b = call(base, "GET", f"{d}/forecast")
    check("GET forecast", s, b, 200, b.get("projected_total") == 106.481 and b.get("method") == "linear_regression",
          f"{b.get('projected_total')} kWh ({b.get('method')})")
    s, b = call(base, "GET", f"{d}/forecast/next-days?days=7")
    check("GET forecast/next-days", s, b, 200, len(b.get("daily_forecasts", [])) == 7,
          f"{b.get('total_kwh')} kWh over 7 days ({b.get('method')})")
    s, b = call(base, "GET", f"{d}/slab-warning")
    check("GET slab-warning", s, b, 200, b.get("slab") == 2 and b.get("second_opinion", {}).get("slab") == 1,
          f"slab {b.get('slab')}, {b.get('units_to_next_slab')} to next, Rs {b.get('projected_bill')}, "
          f"second opinion {b.get('second_opinion', {}).get('slab')}")
    s, b = call(base, "GET", f"{d}/appliances")
    check("GET appliances", s, b, 200, len(b.get("appliances", [])) == 5, f"{len(b.get('appliances', []))} appliances")
    s, b = call(base, "GET", f"{d}/appliances/breakdown")
    check("GET appliances/breakdown", s, b, 200, b.get("total_bill") == 857.4, f"{b.get('total_units')} kWh, Rs {b.get('total_bill')}")
    s, b = call(base, "GET", f"{d}/analysis")
    check("GET analysis", s, b, 200, b.get("highest_month", {}).get("month") == "2013-10",
          f"{len(b.get('months', []))} months, avg {b.get('average_monthly_units')}")
    s, b = call(base, "GET", f"{d}/insights")
    check("GET insights", s, b, 200, b.get("cluster", {}).get("cluster_name") == "low",
          f"cluster {b.get('cluster', {}).get('cluster_name')}, tips {[t['id'] for t in b.get('tips', [])]}")

    # Write endpoints on a new household (the demo household stays as seeded).
    s, b = call(base, "POST", "/households", {"name": "Smoke test home"})
    check("POST /households", s, b, 201, "id" in b, f"id {b.get('id')}")
    h = f"/households/{b.get('id')}"
    s, b = call(base, "POST", f"{h}/readings", [{"date": "2024-11-01", "kwh": 8.0}, {"date": "2024-11-02", "kwh": 9.5}])
    check("POST readings (list)", s, b, 200, b.get("saved") == 2, f"saved {b.get('saved')}")
    s, b = call(base, "POST", f"{h}/readings", {"date": "2024-11-03", "kwh": -1})
    check("POST readings negative -> 400", s, b, 400, "negative" in b.get("error", ""), b.get("error", ""))
    s, b = call(base, "POST", f"{h}/readings", {"date": "2099-01-01", "kwh": 1})
    check("POST readings future -> 400", s, b, 400, "future" in b.get("error", ""), b.get("error", ""))
    s, b = call(base, "GET", f"{h}/forecast")
    check("GET forecast (short history)", s, b, 200, b.get("method") == "simple_projection", b.get("note", ""))
    profile = pd.read_csv(PROJECT_ROOT / "course_project/data/processed/household_profiles.csv").iloc[0]
    slots = [float(profile[f"hh_{i}"]) for i in range(48)]
    s, b = call(base, "PUT", f"{h}/profile", {"profile": slots})
    check("PUT profile", s, b, 200, b.get("cluster_name") in ("low", "medium", "high"), f"cluster {b.get('cluster_name')}")
    s, b = call(base, "PUT", f"{h}/profile", {"profile": [0.1, 0.2]})
    check("PUT profile wrong length -> 400", s, b, 400, "48" in b.get("error", ""), b.get("error", ""))
    s, b = call(base, "POST", f"{h}/appliances", {"name": "Ceiling fan", "watts": 80, "hours_per_day": 10})
    check("POST appliances", s, b, 201, b.get("monthly_units") == 24.0, f"{b.get('monthly_units')} kWh/month")
    s, b = call(base, "GET", "/households/9999/bill")
    check("unknown household -> 404", s, b, 404, "not found" in b.get("error", ""), b.get("error", ""))

    server.shutdown()
    width = max(len(name) for _, name, _, _ in results)
    for ok, name, status, detail in results:
        print(f"{'PASS' if ok else 'FAIL'}  {name:<{width}}  {status}  {detail}")
    failed = sum(not ok for ok, *_ in results)
    print(f"\n{len(results) - failed} of {len(results)} checks passed.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
