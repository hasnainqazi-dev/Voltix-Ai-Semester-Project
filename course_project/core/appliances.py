"""Appliance breakdown: how many units each appliance uses in a month, and what it costs.

    monthly units = watts x hours per day x 30 / 1000

Because the tariff is slab-based, an appliance has no fixed price per unit. We
bill the total of all appliances with BillCalculator and give each appliance a
share of that bill equal to its share of the units. The costs therefore add up
to the bill (give or take rounding to the paisa).
"""

import math
import numbers

DAYS_PER_MONTH = 30


class Appliance:
    """One appliance with its power (watts) and daily use (hours)."""

    def __init__(self, name, watts, hours_per_day):
        if not isinstance(name, str) or not name.strip():
            raise ValueError("Appliance name must be a non-empty text.")
        if len(name.strip()) > 100:
            raise ValueError("Appliance name must be at most 100 characters.")
        self.name = name.strip()
        self.watts = _number(watts, "watts")
        self.hours_per_day = _number(hours_per_day, "hours_per_day")
        if self.watts <= 0:
            raise ValueError("watts must be more than 0.")
        if self.hours_per_day > 24:
            raise ValueError("hours_per_day cannot be more than 24.")

    def monthly_units(self, days=DAYS_PER_MONTH):
        """kWh used in a month of `days` days."""
        return self.watts * self.hours_per_day * days / 1000

    def to_dict(self):
        return {"name": self.name, "watts": self.watts, "hours_per_day": self.hours_per_day}

    def __repr__(self):
        return f"Appliance({self.name!r}, {self.watts} W, {self.hours_per_day} h/day)"


def _number(value, name):
    if isinstance(value, bool) or not isinstance(value, numbers.Real) or not math.isfinite(value):
        raise ValueError(f"{name} must be a number, got {value!r}.")
    if value < 0:
        raise ValueError(f"{name} cannot be negative.")
    return float(value)


def appliance_breakdown(appliances, bill_calculator, days=DAYS_PER_MONTH):
    """Monthly units, share of units (%) and share of the bill (Rs) for each appliance.

    Returns a plain dictionary. The appliances are sorted from largest to smallest use.
    """
    rows = [{**appliance.to_dict(), "monthly_units": appliance.monthly_units(days)} for appliance in appliances]
    total_units = sum(row["monthly_units"] for row in rows)
    bill = bill_calculator.calculate(total_units)

    for row in rows:
        share = row["monthly_units"] / total_units if total_units > 0 else 0.0
        row["share_percent"] = round(100 * share, 1)
        row["cost"] = round(bill["total"] * share, 2)
        row["monthly_units"] = round(row["monthly_units"], 3)
    rows.sort(key=lambda row: row["monthly_units"], reverse=True)

    return {
        "days": days,
        "appliances": rows,
        "total_units": round(total_units, 3),
        "slab": bill["slab"],
        "total_bill": bill["total"],
        "note": "Each appliance's cost is its share of the units times the whole slab bill "
                "(including fixed charge and tax).",
    }
