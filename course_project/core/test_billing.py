"""Simple tests for Tariff and BillCalculator.

Run from the course_project folder with either:
    python -m core.test_billing
    python -m pytest core        (if pytest is installed)
"""

import math
from pathlib import Path

from core.billing import BillCalculator
from core.tariff import Tariff

# A small hand-made tariff so the expected numbers are easy to check by hand:
#   1-100 units  : Rs 10 per unit
#   101-200 units: Rs 20 per unit
#   201+ units   : Rs 30 per unit
#   fixed charge Rs 100, tax 10%
SMALL_TARIFF = Tariff(
    slabs=[(1, 100, 10), (101, 200, 20), (201, None, 30)],
    fixed_charge=100,
    tax_percent=10,
)


def test_slab_number():
    assert SMALL_TARIFF.slab_number(0) == 1
    assert SMALL_TARIFF.slab_number(50) == 1
    assert SMALL_TARIFF.slab_number(100) == 1
    assert SMALL_TARIFF.slab_number(100.5) == 2
    assert SMALL_TARIFF.slab_number(200) == 2
    assert SMALL_TARIFF.slab_number(5000) == 3


def test_bill_inside_first_slab():
    bill = BillCalculator(SMALL_TARIFF).calculate(50)
    assert bill["energy_charge"] == 500           # 50 x 10
    assert bill["tax"] == 60                      # 10% of (500 + 100)
    assert bill["total"] == 660
    assert len(bill["slabs"]) == 1


def test_bill_crossing_two_slabs():
    # 250 units = 100 x 10 + 100 x 20 + 50 x 30 = 1000 + 2000 + 1500 = 4500
    bill = BillCalculator(SMALL_TARIFF).calculate(250)
    assert [row["units"] for row in bill["slabs"]] == [100, 100, 50]
    assert [row["amount"] for row in bill["slabs"]] == [1000, 2000, 1500]
    assert bill["energy_charge"] == 4500
    assert bill["fixed_charge"] == 100
    assert bill["tax"] == 460                     # 10% of 4600
    assert bill["total"] == 5060
    assert bill["slab"] == 3


def test_zero_units_pays_fixed_charge_and_tax():
    bill = BillCalculator(SMALL_TARIFF).calculate(0)
    assert bill["energy_charge"] == 0
    assert bill["total"] == 110


def test_units_to_next_slab():
    calc = BillCalculator(SMALL_TARIFF)
    assert calc.units_to_next_slab(80) == 20
    assert calc.units_to_next_slab(150) == 50
    assert calc.units_to_next_slab(250) is None   # already in the last slab


def test_slab_status_on_the_slab_limit():
    calc = BillCalculator(SMALL_TARIFF)
    status = calc.slab_status(100)                 # exactly on the slab 1 limit
    assert status["slab"] == 1 and status["units_to_next_slab"] == 0
    assert status["at_slab_limit"] is True
    assert status["next_slab"] == 2 and status["next_slab_rate"] == 20
    assert calc.slab_status(99)["at_slab_limit"] is False
    assert calc.slab_status(100.5)["slab"] == 2    # any part of a unit above 100 is slab 2
    last = calc.slab_status(250)
    assert last["next_slab"] is None and last["units_to_next_slab"] is None and last["at_slab_limit"] is False


def test_bad_tariffs_are_rejected():
    for bad_slabs in ([(1, 100, 10), (150, None, 20)],      # gap between slabs
                      [(1, None, 10), (101, None, 20)]):    # open slab not last
        try:
            Tariff(bad_slabs)
            assert False, "Tariff should have raised ValueError"
        except ValueError:
            pass


def test_load_project_tariff_csv():
    path = Path(__file__).resolve().parent.parent / "tariffs" / "pk_tariff.csv"
    tariff = Tariff.from_csv(path)
    assert tariff.num_slabs >= 2
    assert tariff.slab_upper_limit(tariff.num_slabs) == math.inf
    assert tariff.fixed_charge >= 0 and tariff.tax_percent >= 0


if __name__ == "__main__":
    tests = [value for name, value in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("passed:", test.__name__)
    print(f"All {len(tests)} tests passed.")
