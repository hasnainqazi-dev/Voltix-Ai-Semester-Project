"""Features for the slab classifier (one shared copy for notebook 04 and the service).

On a cut-off day of the month we know three things:
    units_so_far  - kWh used from day 1 up to the cut-off day
    days_elapsed  - the cut-off day itself (for example 15)
    days_in_month - 28 to 31

From these we build two more:
    avg_daily_so_far  = units_so_far / days_elapsed
    simple_projection = avg_daily_so_far x days_in_month  (a first guess of the month total)
"""

import pandas as pd

SLAB_FEATURES = ["units_so_far", "days_elapsed", "days_in_month", "avg_daily_so_far", "simple_projection"]


def add_slab_features(table):
    """Return a copy of `table` with avg_daily_so_far and simple_projection added.

    `table` must have the columns units_so_far, days_elapsed and days_in_month.
    """
    missing = [column for column in ["units_so_far", "days_elapsed", "days_in_month"] if column not in table.columns]
    if missing:
        raise ValueError(f"Missing columns for slab features: {missing}")
    table = table.copy()
    table["avg_daily_so_far"] = table["units_so_far"] / table["days_elapsed"]
    table["simple_projection"] = table["avg_daily_so_far"] * table["days_in_month"]
    return table


def slab_feature_row(units_so_far, days_elapsed, days_in_month):
    """Build the one-row feature table for a single household-month."""
    if days_elapsed < 1 or days_elapsed > days_in_month:
        raise ValueError("days_elapsed must be between 1 and days_in_month.")
    row = pd.DataFrame([{
        "units_so_far": units_so_far,
        "days_elapsed": days_elapsed,
        "days_in_month": days_in_month,
    }])
    return add_slab_features(row)[SLAB_FEATURES]
