import 'json_utils.dart';

/// One slab line of a bill: units billed in that slab at its rate.
class SlabLine {
  const SlabLine({required this.slab, required this.units, required this.rate, required this.amount});

  final int slab;
  final double units;
  final double rate;
  final double amount;

  factory SlabLine.fromJson(Json json) => SlabLine(
        slab: asInt(json['slab']),
        units: asDouble(json['units']),
        rate: asDouble(json['rate']),
        amount: asDouble(json['amount']),
      );
}

/// The bill breakdown from WattWise.calculate_bill (the `bill` part of GET .../bill).
class BillBreakdown {
  const BillBreakdown({
    required this.units,
    required this.slab,
    required this.slabs,
    required this.energyCharge,
    required this.fixedCharge,
    required this.tax,
    required this.total,
    required this.slabRate,
    required this.atSlabLimit,
    this.slabLimit,
    this.unitsToNextSlab,
    this.nextSlab,
    this.nextSlabRate,
  });

  final double units;
  final int slab;
  final List<SlabLine> slabs;
  final double energyCharge;
  final double fixedCharge;
  final double tax;
  final double total;
  final double slabRate;
  final bool atSlabLimit;
  final double? slabLimit; // null in the last (open) slab
  final double? unitsToNextSlab; // null in the last slab
  final int? nextSlab; // null in the last slab
  final double? nextSlabRate; // null in the last slab

  factory BillBreakdown.fromJson(Json json) => BillBreakdown(
        units: asDouble(json['units']),
        slab: asInt(json['slab'], 1),
        slabs: asJsonList(json['slabs']).map(SlabLine.fromJson).toList(),
        energyCharge: asDouble(json['energy_charge']),
        fixedCharge: asDouble(json['fixed_charge']),
        tax: asDouble(json['tax']),
        total: asDouble(json['total']),
        slabRate: asDouble(json['slab_rate']),
        atSlabLimit: asBool(json['at_slab_limit']),
        slabLimit: asDoubleOrNull(json['slab_limit']),
        unitsToNextSlab: asDoubleOrNull(json['units_to_next_slab']),
        nextSlab: asIntOrNull(json['next_slab']),
        nextSlabRate: asDoubleOrNull(json['next_slab_rate']),
      );
}

/// GET /households/{id}/bill?month=YYYY-MM
class MonthBill {
  const MonthBill({
    required this.month,
    required this.daysRecorded,
    required this.daysInMonth,
    required this.missingDates,
    required this.unitsSoFar,
    required this.bill,
    this.lastReading,
    this.note,
  });

  final String month;
  final int daysRecorded;
  final int daysInMonth;
  final List<String> missingDates;
  final double unitsSoFar;
  final BillBreakdown bill;
  final DateTime? lastReading;
  final String? note;

  factory MonthBill.fromJson(Json json) => MonthBill(
        month: asString(json['month']),
        daysRecorded: asInt(json['days_recorded']),
        daysInMonth: asInt(json['days_in_month'], 30),
        missingDates: asStringList(json['missing_dates']),
        unitsSoFar: asDouble(json['units_so_far']),
        bill: BillBreakdown.fromJson(asJson(json['bill'])),
        lastReading: asDate(json['last_reading']),
        note: asStringOrNull(json['note']),
      );
}
