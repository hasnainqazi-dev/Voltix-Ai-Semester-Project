"""Tests for the appliance breakdown.

Run from the course_project folder:  python -m core.test_appliances
"""

from core.appliances import Appliance, appliance_breakdown
from core.billing import BillCalculator
from core.tariff import Tariff

# 1-100 units Rs 10, 101-200 Rs 20, 201+ Rs 30; fixed Rs 100; tax 10%
CALC = BillCalculator(Tariff([(1, 100, 10), (101, 200, 20), (201, None, 30)], fixed_charge=100, tax_percent=10))


def test_monthly_units_formula():
    assert Appliance("Fan", 100, 10).monthly_units() == 30.0        # 100 W x 10 h x 30 / 1000
    assert Appliance("Iron", 1000, 0.5).monthly_units() == 15.0


def test_breakdown_shares_and_costs():
    result = appliance_breakdown([Appliance("Fan", 100, 10), Appliance("AC", 1500, 2)], CALC)
    # AC = 90 units, fan = 30 units, total 120 -> 100 x 10 + 20 x 20 = 1400 + 100 fixed + 10% tax = 1650
    assert result["total_units"] == 120.0 and result["total_bill"] == 1650.0 and result["slab"] == 2
    ac, fan = result["appliances"]                                    # sorted largest first
    assert ac["name"] == "AC" and ac["share_percent"] == 75.0 and ac["cost"] == 1237.5
    assert fan["share_percent"] == 25.0 and fan["cost"] == 412.5
    assert abs(sum(row["cost"] for row in result["appliances"]) - result["total_bill"]) < 0.05


def test_breakdown_with_no_appliances():
    result = appliance_breakdown([], CALC)
    assert result["appliances"] == [] and result["total_units"] == 0


def test_bad_appliances_are_rejected():
    for args in [("", 100, 1), ("Fan", 0, 1), ("Fan", -5, 1), ("Fan", 100, 25), ("Fan", "100", 1), ("Fan", 100, True)]:
        try:
            Appliance(*args)
            assert False, f"Appliance{args} should have raised ValueError"
        except ValueError:
            pass


if __name__ == "__main__":
    tests = [value for name, value in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("passed:", test.__name__)
    print(f"All {len(tests)} tests passed.")
