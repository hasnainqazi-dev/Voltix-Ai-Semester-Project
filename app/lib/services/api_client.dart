import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../models/models.dart';

/// An error the user can read. For a 400 or 404 the message comes from the API's
/// {"error": ...} body; for network problems it explains what to check.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode; // null when the server could not be reached

  bool get isNetworkError => statusCode == null;

  @override
  String toString() => message;
}

/// Every call to the WattWise Flask API goes through this class (see api/README.md),
/// so changing the base URL changes it everywhere.
class ApiClient {
  ApiClient(String baseUrl, {http.Client? httpClient, this.timeout = const Duration(seconds: 15)})
    : baseUrl = normalizeBaseUrl(baseUrl),
      _http = httpClient ?? http.Client();

  final String baseUrl;
  final Duration timeout;
  final http.Client _http;

  static final DateFormat _isoDate = DateFormat('yyyy-MM-dd');

  /// Trims spaces and trailing slashes, and adds http:// when no scheme is given.
  static String normalizeBaseUrl(String url) {
    var value = url.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.isNotEmpty && !value.contains('://')) value = 'http://$value';
    return value;
  }

  static String isoDate(DateTime date) => _isoDate.format(date);

  void close() => _http.close();

  // ---------------------------------------------------------------- endpoints

  Future<Health> health() async => Health.fromJson(await _get('/health'));

  Future<List<Household>> households() async =>
      asJsonList((await _get('/households'))['households']).map(Household.fromJson).toList();

  Future<Household> createHousehold(String name) async =>
      Household.fromJson(await _send('POST', '/households', {'name': name}));

  Future<ReadingSaveResult> addReading(int householdId, DateTime date, double kwh) async => ReadingSaveResult.fromJson(
    await _send('POST', '/households/$householdId/readings', {'date': isoDate(date), 'kwh': kwh}),
  );

  /// Month as YYYY-MM; null means the month of the latest reading.
  Future<MonthBill> bill(int householdId, {String? month}) async =>
      MonthBill.fromJson(await _get('/households/$householdId/bill', {'month': month}));

  Future<Forecast> forecast(int householdId) async =>
      Forecast.fromJson(await _get('/households/$householdId/forecast'));

  /// Forecast for each of the next [days] days (1 to 31).
  Future<NextDaysForecast> nextDays(int householdId, {int days = 7}) async =>
      NextDaysForecast.fromJson(await _get('/households/$householdId/forecast/next-days', {'days': '$days'}));

  Future<SlabWarning> slabWarning(int householdId) async =>
      SlabWarning.fromJson(await _get('/households/$householdId/slab-warning'));

  Future<List<Appliance>> appliances(int householdId) async =>
      asJsonList((await _get('/households/$householdId/appliances'))['appliances']).map(Appliance.fromJson).toList();

  Future<Appliance> addAppliance(int householdId, String name, double watts, double hoursPerDay) async =>
      Appliance.fromJson(
        await _send('POST', '/households/$householdId/appliances', {
          'name': name,
          'watts': watts,
          'hours_per_day': hoursPerDay,
        }),
      );

  Future<ApplianceBreakdown> applianceBreakdown(int householdId) async =>
      ApplianceBreakdown.fromJson(await _get('/households/$householdId/appliances/breakdown'));

  Future<Analysis> analysis(int householdId) async =>
      Analysis.fromJson(await _get('/households/$householdId/analysis'));

  Future<Insights> insights(int householdId) async =>
      Insights.fromJson(await _get('/households/$householdId/insights'));

  // ---------------------------------------------------------------- plumbing

  Uri _uri(String path, [Map<String, String?>? query]) {
    final parameters = {
      for (final entry in (query ?? const <String, String?>{}).entries)
        if (entry.value != null) entry.key: entry.value!,
    };
    final uri = Uri.tryParse('$baseUrl$path');
    if (baseUrl.isEmpty || uri == null || !uri.hasAuthority) {
      throw ApiException(
        'The API address "$baseUrl" is not valid. Set it in Settings, for example http://127.0.0.1:5000.',
      );
    }
    return parameters.isEmpty ? uri : uri.replace(queryParameters: parameters);
  }

  Future<Json> _get(String path, [Map<String, String?>? query]) =>
      _run(() => _http.get(_uri(path, query), headers: const {'Accept': 'application/json'}));

  Future<Json> _send(String method, String path, Object body) => _run(() {
    final uri = _uri(path);
    final headers = const {'Content-Type': 'application/json', 'Accept': 'application/json'};
    final encoded = jsonEncode(body);
    return method == 'PUT'
        ? _http.put(uri, headers: headers, body: encoded)
        : _http.post(uri, headers: headers, body: encoded);
  });

  Future<Json> _run(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('The API at $baseUrl did not answer within ${timeout.inSeconds} seconds.');
    } catch (_) {
      throw ApiException(
        'Could not reach the API at $baseUrl. Check that the server is running and the '
        'address in Settings is right.',
      );
    }
    return _decode(response);
  }

  Json _decode(http.Response response) {
    Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      body = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (body is Map<String, dynamic>) return body;
      throw ApiException('The API sent a reply the app does not understand.', statusCode: response.statusCode);
    }
    final message = body is Map<String, dynamic> ? asStringOrNull(body['error']) : null;
    throw ApiException(
      message ?? 'The API answered with error ${response.statusCode}.',
      statusCode: response.statusCode,
    );
  }
}
