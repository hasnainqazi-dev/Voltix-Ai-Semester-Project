import 'json_utils.dart';

/// An appliance from GET/POST /households/{id}/appliances.
class Appliance {
  const Appliance({required this.name, required this.watts, required this.hoursPerDay, this.id, this.monthlyUnits});

  final int? id;
  final String name;
  final double watts;
  final double hoursPerDay;

  /// Returned by POST only; otherwise computed with the same formula as core/appliances.py.
  final double? monthlyUnits;

  double get unitsPerMonth => monthlyUnits ?? watts * hoursPerDay * 30 / 1000;

  factory Appliance.fromJson(Json json) => Appliance(
        id: asIntOrNull(json['id']),
        name: asString(json['name'], 'Appliance'),
        watts: asDouble(json['watts']),
        hoursPerDay: asDouble(json['hours_per_day']),
        monthlyUnits: asDoubleOrNull(json['monthly_units']),
      );
}

/// One row of the appliance breakdown.
class BreakdownRow {
  const BreakdownRow({
    required this.name,
    required this.watts,
    required this.hoursPerDay,
    required this.monthlyUnits,
    required this.sharePercent,
    required this.cost,
  });

  final String name;
  final double watts;
  final double hoursPerDay;
  final double monthlyUnits;
  final double sharePercent;
  final double cost;

  factory BreakdownRow.fromJson(Json json) => BreakdownRow(
        name: asString(json['name'], 'Appliance'),
        watts: asDouble(json['watts']),
        hoursPerDay: asDouble(json['hours_per_day']),
        monthlyUnits: asDouble(json['monthly_units']),
        sharePercent: asDouble(json['share_percent']),
        cost: asDouble(json['cost']),
      );
}

/// GET /households/{id}/appliances/breakdown
class ApplianceBreakdown {
  const ApplianceBreakdown({
    required this.days,
    required this.rows,
    required this.totalUnits,
    required this.slab,
    required this.totalBill,
    this.note,
  });

  final int days;
  final List<BreakdownRow> rows;
  final double totalUnits;
  final int slab;
  final double totalBill;
  final String? note;

  factory ApplianceBreakdown.fromJson(Json json) => ApplianceBreakdown(
        days: asInt(json['days'], 30),
        rows: asJsonList(json['appliances']).map(BreakdownRow.fromJson).toList(),
        totalUnits: asDouble(json['total_units']),
        slab: asInt(json['slab'], 1),
        totalBill: asDouble(json['total_bill']),
        note: asStringOrNull(json['note']),
      );
}
