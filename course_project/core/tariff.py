"""Slab-based electricity tariff (Pakistan style).

A tariff is a list of slabs. Each slab has a start unit, an end unit and a
rate (rupees per unit). The last slab has no end (it covers all higher units).
On top of the energy charge there is a fixed monthly charge and a tax percent.
"""

import math

import pandas as pd


class Tariff:
    """Holds the slabs, fixed charge and tax percent of one tariff."""

    def __init__(self, slabs, fixed_charge=0.0, tax_percent=0.0):
        """
        slabs: list of (slab_start, slab_end, rate_per_unit) tuples, in order.
               Use None as slab_end for the last (open) slab.
        """
        if len(slabs) == 0:
            raise ValueError("A tariff needs at least one slab.")

        self.slabs = []
        for i, (start, end, rate) in enumerate(slabs):
            is_last = i == len(slabs) - 1
            if end is None and not is_last:
                raise ValueError("Only the last slab can have an empty slab_end.")
            if end is not None and end < start:
                raise ValueError(f"Slab {i + 1}: slab_end is smaller than slab_start.")
            if i > 0:
                previous_end = self.slabs[-1][1]
                if start != previous_end + 1:
                    raise ValueError(f"Slab {i + 1} does not start right after slab {i}.")
            self.slabs.append((start, end, float(rate)))

        self.fixed_charge = float(fixed_charge)
        self.tax_percent = float(tax_percent)

    @classmethod
    def from_csv(cls, path):
        """Load a tariff from a CSV with columns: item, slab_start, slab_end, rate_per_unit.

        Rows with item == 'slab' are slabs. The rows item == 'fixed_charge' and
        item == 'tax_percent' keep their value in the rate_per_unit column.
        """
        table = pd.read_csv(path)
        table["item"] = table["item"].str.strip()

        slab_rows = table[table["item"] == "slab"].sort_values("slab_start")
        slabs = []
        for _, row in slab_rows.iterrows():
            end = None if pd.isna(row["slab_end"]) else int(row["slab_end"])
            slabs.append((int(row["slab_start"]), end, row["rate_per_unit"]))

        fixed_charge = cls._single_value(table, "fixed_charge")
        tax_percent = cls._single_value(table, "tax_percent")
        return cls(slabs, fixed_charge, tax_percent)

    @staticmethod
    def _single_value(table, item_name):
        """Return the rate_per_unit value of a one-row item (0 if the row is missing)."""
        rows = table[table["item"] == item_name]
        if len(rows) == 0:
            return 0.0
        return float(rows["rate_per_unit"].iloc[0])

    @property
    def num_slabs(self):
        return len(self.slabs)

    def slab_number(self, units):
        """Return the slab number (1, 2, 3, ...) that a monthly total of `units` falls in.

        A slab covers every value up to and including its slab_end, so with
        slabs 1-100 and 101-200: 100 units is slab 1, 100.5 units is slab 2.
        """
        if units < 0:
            raise ValueError("Units cannot be negative.")
        for number, (_, end, _) in enumerate(self.slabs, start=1):
            if end is None or units <= end:
                return number
        return self.num_slabs  # not reached, the last slab is always open

    def slab_upper_limit(self, number):
        """Return the slab_end of a slab number (math.inf for the open last slab)."""
        end = self.slabs[number - 1][1]
        return math.inf if end is None else end

    def __repr__(self):
        return (f"Tariff({self.num_slabs} slabs, fixed_charge={self.fixed_charge}, "
                f"tax_percent={self.tax_percent})")
