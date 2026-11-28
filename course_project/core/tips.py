"""Rule-based saving tips in plain English.

Each rule looks at results the service already produced (slab prediction,
appliance breakdown, unusual days, cluster) and adds a tip when it applies.
No model is involved: the rules are simple so they are easy to explain.

    slab_saving        - the forecast just crosses a slab limit, so a small daily
                         saving keeps the month in the cheaper slab
    near_next_slab     - the forecast ends just below the next slab
    big_appliance      - one appliance uses a large share of the appliance units
                         (always-on appliances such as a fridge are skipped,
                         because "use it one hour less" does not apply to them)
    unusual_days       - recent days were far above the forecast
    high_usage_group   - the household's daily pattern is in the high-usage cluster
    no_issues          - none of the rules above applied
"""

CLOSE_TO_LIMIT_UNITS = 20    # "just over" / "just below" a slab limit
BIG_APPLIANCE_PERCENT = 30   # an appliance using this share or more gets a tip
ALWAYS_ON_WORDS = ("refrigerator", "fridge", "freezer")


def _tip(tip_id, message):
    return {"id": tip_id, "message": message}


def is_always_on(name):
    """True for appliances that run all day and cannot simply be used less (fridge, freezer)."""
    name = name.lower()
    return any(word in name for word in ALWAYS_ON_WORDS)


def saving_tips(bill_calculator, slab=None, breakdown=None, unusual_days=(), cluster=None):
    """Return a list of {"id", "message"} tips.

    slab        : result of WattWise.predict_slab (or None)
    breakdown   : result of appliance_breakdown (or None)
    unusual_days: results of WattWise.is_unusual where is_unusual is True
    cluster     : result of WattWise.assign_cluster (or None)
    """
    tariff = bill_calculator.tariff
    tips = []

    if slab is not None:
        projected = slab["projected_total"]
        number = slab["slab"]
        days_left = slab.get("days_remaining", 0)

        # Just over the limit of the slab below: a small saving keeps the cheaper slab.
        if number > 1 and days_left > 0:
            lower_limit = tariff.slab_upper_limit(number - 1)
            over = projected - lower_limit
            if 0 < over <= CLOSE_TO_LIMIT_UNITS:
                saving = bill_calculator.total(projected) - bill_calculator.total(lower_limit)
                tips.append(_tip("slab_saving",
                    f"You are on track for {projected:.0f} units, only {over:.0f} above the slab {number - 1} "
                    f"limit of {lower_limit:.0f}. Using about {over / days_left:.1f} kWh less per day for the "
                    f"remaining {days_left} days keeps you in slab {number - 1} and saves about Rs {saving:.0f}."))

        # Just below the next slab: warn before crossing.
        left = slab.get("units_to_next_slab")
        if left is not None and left <= CLOSE_TO_LIMIT_UNITS:
            tips.append(_tip("near_next_slab",
                f"You are expected to finish only {left:.1f} units below slab {slab['next_slab']}. Units above "
                f"{tariff.slab_upper_limit(number):.0f} would cost Rs {slab['next_slab_rate']:.2f} per unit "
                f"instead of Rs {slab['slab_rate']:.2f}."))

    if breakdown is not None:
        # The largest appliance that can be used less (the list is sorted largest first).
        top = next((row for row in breakdown["appliances"] if not is_always_on(row["name"])), None)
        if top is not None and top["share_percent"] >= BIG_APPLIANCE_PERCENT and top["hours_per_day"] >= 1:
            saved_units = top["watts"] * 1 * breakdown["days"] / 1000
            month_units = slab["projected_total"] if slab is not None else breakdown["total_units"]
            saved_units = min(saved_units, month_units)
            saving = bill_calculator.total(month_units) - bill_calculator.total(month_units - saved_units)
            tips.append(_tip("big_appliance",
                f"{top['name']} uses {top['share_percent']:.0f}% of your appliance units. Using it one hour less "
                f"per day saves about {saved_units:.0f} units and Rs {saving:.0f} a month."))

    unusual_days = [day for day in unusual_days if day.get("is_unusual")]
    if unusual_days:
        dates = ", ".join(day["date"] for day in unusual_days[:3])
        more = f" and {len(unusual_days) - 3} more" if len(unusual_days) > 3 else ""
        tips.append(_tip("unusual_days",
            f"On {len(unusual_days)} recent day(s) ({dates}{more}) you used much more than expected "
            f"(over {unusual_days[0]['threshold_kwh']:.1f} kWh above the forecast). Check for an appliance "
            f"left on or a faulty device."))

    if cluster is not None and cluster.get("cluster_name") == "high":
        tips.append(_tip("high_usage_group",
            "Your daily usage pattern is in the high-usage group of similar homes. Look at heating, cooling "
            "and water heating first, as they usually use the most units."))

    if not tips:
        tips.append(_tip("no_issues", "No problems found: your usage looks steady and is not close to a slab limit."))
    return tips
