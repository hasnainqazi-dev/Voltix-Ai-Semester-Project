/// Small helpers that read JSON values safely.
///
/// The API can return null for optional fields (for example `next_slab` in the
/// last slab), and JSON numbers may arrive as int or double. These helpers never
/// throw on a missing or null value: they return the given default instead.
library;

typedef Json = Map<String, dynamic>;

double asDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

double? asDoubleOrNull(Object? value) => value is num ? value.toDouble() : null;

int asInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? asIntOrNull(Object? value) => value is num ? value.round() : null;

String asString(Object? value, [String fallback = '']) => value is String ? value : fallback;

String? asStringOrNull(Object? value) => value is String && value.isNotEmpty ? value : null;

bool asBool(Object? value, [bool fallback = false]) => value is bool ? value : fallback;

Json asJson(Object? value) => value is Map<String, dynamic> ? value : const <String, dynamic>{};

List<Json> asJsonList(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : const <Json>[];

List<double> asDoubleList(Object? value) =>
    value is List ? value.map((item) => asDouble(item)).toList() : const <double>[];

List<String> asStringList(Object? value) =>
    value is List ? value.map((item) => item?.toString() ?? '').toList() : const <String>[];

/// Parses `YYYY-MM-DD` (or any ISO date); null if missing or invalid.
DateTime? asDate(Object? value) => value is String ? DateTime.tryParse(value) : null;
