"""Create a demo household so the app has data to show.

It copies about 60 days of one London household from
course_project/data/processed/clean_usage.csv (made by notebook 01), plus its
48-slot profile from household_profiles.csv (notebook 05) if it is there, and a
few example appliances. The appliance watts and hours are made-up examples for
the demo, not measured data.

Run from the project root (running it again updates the same demo household):
    python -m api.seed_demo
    python -m api.seed_demo --household MAC000108 --end 2013-11-15 --days 60
"""

import argparse
from pathlib import Path

import pandas as pd

from api.app import DEFAULT_DB_FILE, PROJECT_ROOT
from api.db import Database

PROCESSED_DIR = PROJECT_ROOT / "course_project" / "data" / "processed"

# Example appliances for the demo (typical ratings; hours are a guess for a small home).
DEMO_APPLIANCES = [
    ("Refrigerator", 150, 8),
    ("LED lights", 60, 6),
    ("Television", 100, 4),
    ("Laptop", 60, 5),
    ("Washing machine", 500, 0.5),
]


def seed(db_file=DEFAULT_DB_FILE, household="MAC000108", end="2013-11-15", days=60):
    usage_file = PROCESSED_DIR / "clean_usage.csv"
    if not usage_file.exists():
        raise SystemExit(f"{usage_file} not found. Run notebook 01 first.")

    usage = pd.read_csv(usage_file, parse_dates=["day"])
    end = pd.Timestamp(end)
    start = end - pd.Timedelta(days=days - 1)
    rows = usage[(usage["LCLid"] == household) & (usage["day"] >= start) & (usage["day"] <= end)]
    if rows.empty:
        raise SystemExit(f"No readings for {household} between {start.date()} and {end.date()}.")

    db = Database(db_file)
    name = f"Demo household (London {household})"
    existing = db.find_household_by_name(name)
    record = existing or db.create_household(name)
    household_id = record["id"]

    saved = db.upsert_readings(household_id, [(str(day.date()), kwh) for day, kwh in zip(rows["day"], rows["kwh"])])

    if not db.list_appliances(household_id):
        for appliance_name, watts, hours in DEMO_APPLIANCES:
            db.add_appliance(household_id, appliance_name, watts, hours)

    profile_note = "no profile file"
    profiles_file = PROCESSED_DIR / "household_profiles.csv"
    if profiles_file.exists():
        profiles = pd.read_csv(profiles_file).set_index("LCLid")
        if household in profiles.index:
            slots = [f"hh_{number}" for number in range(48)]
            db.set_profile(household_id, profiles.loc[household, slots].tolist())
            profile_note = "48-slot profile saved"
        else:
            profile_note = "household not in profile file"

    print(f"{'Updated' if existing else 'Created'} household {household_id}: {name}")
    print(f"  readings : {saved} days, {rows['day'].min().date()} to {rows['day'].max().date()}, "
          f"{rows['kwh'].sum():.1f} kWh in total")
    print(f"  appliances: {len(db.list_appliances(household_id))} (example values)")
    print(f"  profile  : {profile_note}")
    print(f"  database : {db_file}")
    return household_id


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Create the WattWise demo household.")
    parser.add_argument("--db", default=str(DEFAULT_DB_FILE), help="SQLite file (default: api/wattwise.db)")
    parser.add_argument("--household", default="MAC000108", help="London LCLid to copy")
    parser.add_argument("--end", default="2013-11-15", help="last day to copy (YYYY-MM-DD)")
    parser.add_argument("--days", type=int, default=60, help="number of days to copy")
    args = parser.parse_args()
    seed(args.db, args.household, args.end, args.days)
