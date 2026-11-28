import 'forecast.dart';
import 'json_utils.dart';

/// One month of GET .../analysis.
class MonthTotal {
  const MonthTotal({
    required this.month,
    required this.units,
    required this.daysRecorded,
    required this.daysInMonth,
    required this.complete,
  });

  final String month; // YYYY-MM
  final double units;
  final int daysRecorded;
  final int daysInMonth;
  final bool complete;

  factory MonthTotal.fromJson(Json json) => MonthTotal(
        month: asString(json['month']),
        units: asDouble(json['units']),
        daysRecorded: asInt(json['days_recorded']),
        daysInMonth: asInt(json['days_in_month'], 30),
        complete: asBool(json['complete']),
      );
}

/// A month and its units (highest / lowest month).
class MonthValue {
  const MonthValue({required this.month, required this.units});

  final String month;
  final double units;

  static MonthValue? fromJson(Object? value) {
    final json = asJson(value);
    if (json.isEmpty) return null;
    return MonthValue(month: asString(json['month']), units: asDouble(json['units']));
  }
}

/// GET /households/{id}/analysis
class Analysis {
  const Analysis({
    required this.months,
    required this.basedOn,
    required this.averageMonthlyUnits,
    required this.averageDailyKwh,
    required this.daily,
    this.highestMonth,
    this.lowestMonth,
  });

  final List<MonthTotal> months;
  final String basedOn;
  final double averageMonthlyUnits;
  final double averageDailyKwh;

  /// The last (up to) 90 daily readings, oldest first, from chart.daily.
  final List<DailyValue> daily;
  final MonthValue? highestMonth;
  final MonthValue? lowestMonth;

  factory Analysis.fromJson(Json json) {
    final daily = asJson(asJson(json['chart'])['daily']);
    final dates = asStringList(daily['dates']);
    final kwh = asDoubleList(daily['kwh']);
    final count = dates.length < kwh.length ? dates.length : kwh.length;
    return Analysis(
      months: asJsonList(json['months']).map(MonthTotal.fromJson).toList(),
      basedOn: asString(json['based_on']),
      averageMonthlyUnits: asDouble(json['average_monthly_units']),
      averageDailyKwh: asDouble(json['average_daily_kwh']),
      daily: [
        for (var i = 0; i < count; i++)
          if (asDate(dates[i]) != null) DailyValue(date: asDate(dates[i])!, kwh: kwh[i]),
      ],
      highestMonth: MonthValue.fromJson(json['highest_month']),
      lowestMonth: MonthValue.fromJson(json['lowest_month']),
    );
  }
}
