import 'package:intl/intl.dart';

/// Formatting used across the screens.
class Format {
  static final _rupees = NumberFormat('#,##0.00');
  static final _rupeesWhole = NumberFormat('#,##0');
  static final _units = NumberFormat('#,##0.0');
  static final _date = DateFormat('d MMM yyyy');
  static final _shortDate = DateFormat('d MMM');
  static final _month = DateFormat('MMM yyyy');
  static final _shortMonth = DateFormat("MMM ''yy");

  static String rupees(double? value) => value == null ? '-' : 'Rs ${_rupees.format(value)}';
  static String rupeesWhole(double? value) => value == null ? '-' : 'Rs ${_rupeesWhole.format(value)}';
  static String units(double? value) => value == null ? '-' : '${_units.format(value)} kWh';
  static String number(double? value) => value == null ? '-' : _units.format(value);

  /// Up to two decimals, without trailing zeros: 150 -> "150", 0.5 -> "0.5".
  static String compact(double? value) => value == null ? '-' : _compact.format(value);
  static final _compact = NumberFormat('#,##0.##');
  static String percent(double? value) => value == null ? '-' : '${value.toStringAsFixed(1)}%';
  static String date(DateTime? value) => value == null ? '-' : _date.format(value);
  static String shortDate(DateTime? value) => value == null ? '-' : _shortDate.format(value);
  static String weekday(DateTime? value) => value == null ? '-' : _weekday.format(value);
  static final _weekday = DateFormat('EEE');

  /// "2013-11" -> "Nov 2013" (returns the input if it is not YYYY-MM).
  static String month(String value, {bool short = false}) {
    final date = DateTime.tryParse('$value-01');
    if (date == null) return value;
    return short ? _shortMonth.format(date) : _month.format(date);
  }

  /// A date's month in the API's format: 2013-11-15 -> "2013-11".
  static String apiMonth(DateTime value) => '${value.year}-${value.month.toString().padLeft(2, '0')}';

  /// "low" -> "Low".
  static String capitalize(String value) => value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
}
