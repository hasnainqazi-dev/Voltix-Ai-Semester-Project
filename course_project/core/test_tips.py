"""Tests for the rule-based saving tips.

Run from the course_project folder:  python -m core.test_tips
"""

from core.appliances import Appliance, appliance_breakdown
from core.billing import BillCalculator
from core.tariff import Tariff
from core.tips import saving_tips

# 1-100 units Rs 10, 101-200 Rs 20, 201+ Rs 30; fixed Rs 100; tax 10%
CALC = BillCalculator(Tariff([(1, 100, 10), (101, 200, 20), (201, None, 30)], fixed_charge=100, tax_percent=10))


def slab_result(projected, days_remaining=10):
    """A slab result shaped like WattWise.predict_slab, built from the small tariff."""
    status = CALC.slab_status(projected)
    return {"projected_total": projected, "days_remaining": days_remaining, **status}


def ids(tips):
    return [tip["id"] for tip in tips]


def test_slab_saving_when_just_over_a_limit():
    tips = saving_tips(CALC, slab=slab_result(110))
    assert ids(tips) == ["slab_saving"]
    # 10 units over the 100 limit, 10 days left -> 1.0 kWh/day; bill 1430 vs 1210 -> Rs 220
    assert "1.0 kWh less per day" in tips[0]["message"] and "Rs 220" in tips[0]["message"]


def test_no_slab_saving_on_the_last_day():
    assert "slab_saving" not in ids(saving_tips(CALC, slab=slab_result(110, days_remaining=0)))


def test_near_next_slab():
    tips = saving_tips(CALC, slab=slab_result(190))
    assert ids(tips) == ["near_next_slab"]
    assert "10.0 units below slab 3" in tips[0]["message"] and "Rs 30.00" in tips[0]["message"]


def test_big_appliance():
    breakdown = appliance_breakdown([Appliance("Fan", 100, 10), Appliance("AC", 1500, 2)], CALC)
    tips = saving_tips(CALC, breakdown=breakdown)
    assert ids(tips) == ["big_appliance"]
    # One hour less of a 1500 W AC = 45 units; bill 1650 for 120 units vs 935 for 75 units -> Rs 715
    assert "AC uses 75%" in tips[0]["message"] and "45 units and Rs 715" in tips[0]["message"]


def test_big_appliance_skips_always_on():
    # The fridge is the largest (72 units, 64%) but cannot be used less, so the tip goes
    # to the next appliance that has a large enough share: the heater (36 units, 32%).
    breakdown = appliance_breakdown([Appliance("Refrigerator", 300, 8), Appliance("Heater", 1200, 1),
                                     Appliance("Fan", 50, 3)], CALC)
    tips = saving_tips(CALC, breakdown=breakdown)
    assert ids(tips) == ["big_appliance"] and tips[0]["message"].startswith("Heater uses 32%")
    # Only always-on appliances (or none big enough to matter): no appliance tip.
    only_fridges = appliance_breakdown([Appliance("Fridge", 150, 8), Appliance("Deep freezer", 200, 8)], CALC)
    assert ids(saving_tips(CALC, breakdown=only_fridges)) == ["no_issues"]
    small_rest = appliance_breakdown([Appliance("Refrigerator", 150, 24), Appliance("Fan", 50, 2)], CALC)
    assert ids(saving_tips(CALC, breakdown=small_rest)) == ["no_issues"]


def test_unusual_days_and_high_cluster():
    unusual = [{"date": "2024-11-03", "is_unusual": True, "threshold_kwh": 8.87},
               {"date": "2024-11-04", "is_unusual": False, "threshold_kwh": 8.87}]
    tips = saving_tips(CALC, unusual_days=unusual, cluster={"cluster": 0, "cluster_name": "high"})
    assert ids(tips) == ["unusual_days", "high_usage_group"]
    assert "On 1 recent day(s) (2024-11-03)" in tips[0]["message"]


def test_no_issues():
    tips = saving_tips(CALC, slab=slab_result(150), cluster={"cluster": None, "cluster_name": None})
    assert ids(tips) == ["no_issues"]


if __name__ == "__main__":
    tests = [value for name, value in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("passed:", test.__name__)
    print(f"All {len(tests)} tests passed.")
