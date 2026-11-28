import 'json_utils.dart';

/// A date with a kWh value (daily forecasts and daily readings).
class DailyValue {
  const DailyValue({required this.date, required this.kwh});

  final DateTime date;
  final double kwh;

  factory DailyValue.fromJson(Json json) =>
      DailyValue(date: asDate(json['date']) ?? DateTime(1970), kwh: asDouble(json['kwh']));
}

/// GET /households/{id}/forecast
class Forecast {
  const Forecast({
    required this.month,
    required this.daysElapsed,
    required this.daysInMonth,
    required this.daysRemaining,
    required this.unitsSoFar,
    required this.forecastRemaining,
    required this.projectedTotal,
    required this.method,
    required this.dailyForecasts,
    this.cutoffDate,
    this.note,
  });

  final String month;
  final int daysElapsed;
  final int daysInMonth;
  final int daysRemaining;
  final double unitsSoFar;
  final double forecastRemaining;
  final double projectedTotal;

  /// "linear_regression" or "simple_projection".
  final String method;
  final List<DailyValue> dailyForecasts;
  final DateTime? cutoffDate;
  final String? note;

  bool get usedSimpleProjection => method == 'simple_projection';

  String get methodLabel => switch (method) {
    'linear_regression' => 'Linear Regression forecast',
    'simple_projection' => 'Simple projection (average so far x days in month)',
    _ => method,
  };

  factory Forecast.fromJson(Json json) => Forecast(
    month: asString(json['month']),
    daysElapsed: asInt(json['days_elapsed']),
    daysInMonth: asInt(json['days_in_month'], 30),
    daysRemaining: asInt(json['days_remaining']),
    unitsSoFar: asDouble(json['units_so_far']),
    forecastRemaining: asDouble(json['forecast_remaining']),
    projectedTotal: asDouble(json['projected_total']),
    method: asString(json['method'], 'unknown'),
    dailyForecasts: asJsonList(json['daily_forecasts']).map(DailyValue.fromJson).toList(),
    cutoffDate: asDate(json['cutoff_date']),
    note: asStringOrNull(json['note']),
  );
}

/// The slab classifier's answer inside a slab warning.
class SecondOpinion {
  const SecondOpinion({required this.slab, required this.model, required this.agrees, this.note});

  final int? slab;
  final String model;
  final bool agrees;
  final String? note;

  factory SecondOpinion.fromJson(Json json) => SecondOpinion(
    slab: asIntOrNull(json['slab']),
    model: asString(json['model'], 'classifier'),
    agrees: asBool(json['agrees'], true),
    note: asStringOrNull(json['note']),
  );
}

/// GET /households/{id}/slab-warning
class SlabWarning {
  const SlabWarning({
    required this.daysRemaining,
    required this.unitsSoFar,
    required this.projectedTotal,
    required this.method,
    required this.slab,
    required this.slabRate,
    required this.atSlabLimit,
    required this.projectedBill,
    required this.secondOpinion,
    this.cutoffDate,
    this.forecastNote,
    this.unitsToNextSlab,
    this.nextSlab,
    this.nextSlabRate,
  });

  final int daysRemaining;
  final double unitsSoFar;
  final double projectedTotal;
  final String method;
  final int slab;
  final double slabRate;
  final bool atSlabLimit;
  final double projectedBill;
  final SecondOpinion secondOpinion;
  final DateTime? cutoffDate;
  final String? forecastNote;
  final double? unitsToNextSlab; // null in the last slab
  final int? nextSlab;
  final double? nextSlabRate;

  bool get inLastSlab => nextSlab == null;

  factory SlabWarning.fromJson(Json json) => SlabWarning(
    daysRemaining: asInt(json['days_remaining']),
    unitsSoFar: asDouble(json['units_so_far']),
    projectedTotal: asDouble(json['projected_total']),
    method: asString(json['method'], 'unknown'),
    slab: asInt(json['slab'], 1),
    slabRate: asDouble(json['slab_rate']),
    atSlabLimit: asBool(json['at_slab_limit']),
    projectedBill: asDouble(json['projected_bill']),
    secondOpinion: SecondOpinion.fromJson(asJson(json['second_opinion'])),
    cutoffDate: asDate(json['cutoff_date']),
    forecastNote: asStringOrNull(json['forecast_note']),
    unitsToNextSlab: asDoubleOrNull(json['units_to_next_slab']),
    nextSlab: asIntOrNull(json['next_slab']),
    nextSlabRate: asDoubleOrNull(json['next_slab_rate']),
  );
}

/// GET /households/{id}/forecast/next-days
class NextDaysForecast {
  const NextDaysForecast({
    required this.days,
    required this.method,
    required this.totalKwh,
    required this.dailyForecasts,
    this.cutoffDate,
    this.note,
  });

  final int days;

  /// "linear_regression" or "simple_average".
  final String method;
  final double totalKwh;
  final List<DailyValue> dailyForecasts;
  final DateTime? cutoffDate;
  final String? note;

  factory NextDaysForecast.fromJson(Json json) => NextDaysForecast(
    days: asInt(json['days'], 7),
    method: asString(json['method'], 'unknown'),
    totalKwh: asDouble(json['total_kwh']),
    dailyForecasts: asJsonList(json['daily_forecasts']).map(DailyValue.fromJson).toList(),
    cutoffDate: asDate(json['cutoff_date']),
    note: asStringOrNull(json['note']),
  );
}
