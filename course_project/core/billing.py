"""Bill calculation using a slab tariff.

Slabs are charged step by step: the first 100 units at the slab 1 rate, the
next 100 units at the slab 2 rate, and so on. Tax is a percent of
(energy charge + fixed charge).
"""

from core.tariff import Tariff


class BillCalculator:
    """Turns a monthly number of units into a bill breakdown."""

    def __init__(self, tariff):
        if not isinstance(tariff, Tariff):
            raise TypeError("BillCalculator needs a Tariff object.")
        self.tariff = tariff

    def calculate(self, units):
        """Return a dictionary with the full bill breakdown for `units` (kWh)."""
        if units < 0:
            raise ValueError("Units cannot be negative.")

        slab_rows = []
        remaining = units
        for number, (start, end, rate) in enumerate(self.tariff.slabs, start=1):
            # Size of this slab in units (slab 1-100 holds 100 units, the last slab is open).
            slab_size = float("inf") if end is None else end - start + 1
            units_here = min(remaining, slab_size)
            if units_here <= 0:
                break
            slab_rows.append({
                "slab": number,
                "units": units_here,
                "rate": rate,
                "amount": round(units_here * rate, 2),
            })
            remaining -= units_here

        energy_charge = round(sum(row["amount"] for row in slab_rows), 2)
        fixed_charge = self.tariff.fixed_charge
        tax = round((energy_charge + fixed_charge) * self.tariff.tax_percent / 100, 2)
        total = round(energy_charge + fixed_charge + tax, 2)

        return {
            "units": units,
            "slab": self.tariff.slab_number(units),
            "slabs": slab_rows,
            "energy_charge": energy_charge,
            "fixed_charge": fixed_charge,
            "tax": tax,
            "total": total,
        }

    def total(self, units):
        """Shortcut: return only the total bill in rupees."""
        return self.calculate(units)["total"]

    def units_to_next_slab(self, units):
        """Return how many more units can be used while staying in the current slab.

        Exactly on a slab limit (for example 100 units) this is 0: there is no room
        left, and the next unit is billed in the next slab. Use `slab_status` to get
        that stated explicitly. Returns None when `units` is in the last (open) slab.
        """
        number = self.tariff.slab_number(units)
        if number == self.tariff.num_slabs:
            return None
        return self.tariff.slab_upper_limit(number) - units

    def slab_status(self, units):
        """Return where `units` sits in the tariff, as a plain dictionary.

        at_slab_limit is True when the units are exactly on the slab limit, so the
        next unit is already billed at next_slab_rate.
        """
        if units < 0:
            raise ValueError("Units cannot be negative.")
        number = self.tariff.slab_number(units)
        in_last_slab = number == self.tariff.num_slabs
        left = self.units_to_next_slab(units)
        return {
            "slab": number,
            "slab_rate": self.tariff.slabs[number - 1][2],
            "slab_limit": None if in_last_slab else self.tariff.slab_upper_limit(number),
            "units_to_next_slab": left,
            "at_slab_limit": (not in_last_slab) and left == 0,
            "next_slab": None if in_last_slab else number + 1,
            "next_slab_rate": None if in_last_slab else self.tariff.slabs[number][2],
        }
