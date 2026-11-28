"""Forecast features and month-end projection.

The same code is used for the London data (notebooks 02 and 03) and the
Pakistani data (notebook 07), so both are built in exactly the same way.
"""

import pandas as pd

DAY_NAMES = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
# Monday is the reference day, so it has no column (avoids the dummy variable trap).
DOW_COLUMNS = [f"dow_{name}" for name in DAY_NAMES[1:]]
FEATURE_COLUMNS = ["lag_1", "lag_7", "rolling_mean_7", "is_holiday"] + DOW_COLUMNS


def encode_day_of_week(day_of_week):
    """One-hot encode day numbers (0 = Monday ... 6 = Sunday) into the DOW_COLUMNS."""
    day_of_week = pd.Series(day_of_week).reset_index(drop=True)
    return pd.DataFrame({
        column: (day_of_week == number).astype(int)
        for number, column in enumerate(DOW_COLUMNS, start=1)
    })


def make_forecast_features(daily, id_column="LCLid"):
    """Build forecast features from a daily table.

    `daily` needs the columns: id_column, day, kwh, is_holiday.
    Each output row is one household on one forecast day. The usage features
    come only from earlier days of the same household, and target_kwh is the
    usage on the forecast day itself. Days without 7 days of history are dropped.
    """
    table = daily.sort_values([id_column, "day"]).reset_index(drop=True)
    by_house = table.groupby(id_column)["kwh"]

    table["lag_1"] = by_house.shift(1)
    table["lag_7"] = by_house.shift(7)
    # shift(1) first, so the 7-day window ends on the previous day.
    table["rolling_mean_7"] = by_house.transform(lambda s: s.shift(1).rolling(7).mean())
    table["day_of_week"] = table["day"].dt.dayofweek
    table["target_kwh"] = table["kwh"]

    table = table.dropna(subset=["lag_1", "lag_7", "rolling_mean_7"]).reset_index(drop=True)
    table = pd.concat([table, encode_day_of_week(table["day_of_week"])], axis=1)
    return table


def feature_row(last_7_days, day, holiday_dates):
    """Build one feature row for `day` from the 7 most recent daily values (oldest first)."""
    if len(last_7_days) < 7:
        raise ValueError("Need at least 7 days of history.")
    last_7_days = list(last_7_days)[-7:]
    row = {
        "lag_1": last_7_days[-1],
        "lag_7": last_7_days[0],
        "rolling_mean_7": sum(last_7_days) / 7,
        "is_holiday": int(day in holiday_dates),
    }
    day_of_week = day.dayofweek
    for number, column in enumerate(DOW_COLUMNS, start=1):
        row[column] = int(day_of_week == number)
    return pd.DataFrame([row], columns=FEATURE_COLUMNS)


def project_month_end(model, daily_kwh, cutoff_date, holiday_dates=()):
    """Project the month-end total for one household.

    daily_kwh: pd.Series of daily kWh indexed by date, for one household.
    cutoff_date: the last day we know (only days up to this date are used).

    Month-end total = units used so far this month + forecasts for the remaining days.
    Each forecast is fed back as "yesterday" for the next day (step-by-step forecasting).
    """
    cutoff_date = pd.Timestamp(cutoff_date)
    holiday_dates = set(pd.to_datetime(list(holiday_dates)))
    known = daily_kwh[daily_kwh.index <= cutoff_date].sort_index()

    month_start = cutoff_date.replace(day=1)
    month_end = month_start + pd.offsets.MonthEnd(0)
    units_so_far = float(known[known.index >= month_start].sum())

    history = list(known.values[-7:])
    forecasts = {}
    for day in pd.date_range(cutoff_date + pd.Timedelta(days=1), month_end, freq="D"):
        prediction = float(model.predict(feature_row(history, day, holiday_dates))[0])
        prediction = max(prediction, 0.0)  # usage cannot be negative
        forecasts[day] = prediction
        history.append(prediction)

    forecast_remaining = sum(forecasts.values())
    return {
        "units_so_far": units_so_far,
        "forecast_remaining": forecast_remaining,
        "projected_total": units_so_far + forecast_remaining,
        "daily_forecasts": pd.Series(forecasts, dtype=float),
    }


def forecast_next_days(model, last_7_days, first_day, days, holiday_dates=()):
    """Forecast `days` days starting at `first_day`, from the 7 most recent daily values.

    The same step-by-step method as project_month_end: each forecast is fed back as
    "yesterday" for the next day. Returns a pd.Series of kWh indexed by date.
    """
    holiday_dates = set(pd.to_datetime(list(holiday_dates)))
    history = list(last_7_days)[-7:]
    forecasts = {}
    for day in pd.date_range(pd.Timestamp(first_day), periods=days, freq="D"):
        prediction = max(float(model.predict(feature_row(history, day, holiday_dates))[0]), 0.0)
        forecasts[day] = prediction
        history.append(prediction)
    return pd.Series(forecasts, dtype=float)
