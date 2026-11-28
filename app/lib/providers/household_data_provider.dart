import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import 'loadable.dart';

/// Loads and caches the data of the selected household for each screen.
///
/// When the API address or the household changes, everything is cleared.
/// After a new reading or appliance, the affected data is marked as not loaded,
/// so each screen loads fresh data the next time it opens.
class HouseholdDataProvider extends ChangeNotifier {
  ApiClient? _api;
  int? _householdId;

  Loadable<MonthBill> bill = const Loadable.idle();
  Loadable<Forecast> forecast = const Loadable.idle();
  Loadable<SlabWarning> slabWarning = const Loadable.idle();
  Loadable<NextDaysForecast> nextDays = const Loadable.idle();
  Loadable<Analysis> analysis = const Loadable.idle();
  Loadable<Insights> insights = const Loadable.idle();
  Loadable<List<Appliance>> appliances = const Loadable.idle();
  Loadable<ApplianceBreakdown> breakdown = const Loadable.idle();

  int? get householdId => _householdId;

  /// Called by the ProxyProvider whenever the settings change.
  void attach(ApiClient api, int? householdId) {
    if (identical(api, _api) && householdId == _householdId) return;
    _api = api;
    _householdId = householdId;
    _clear();
    scheduleMicrotask(notifyListeners); // not during the provider's build
  }

  void _clear() {
    bill = const Loadable.idle();
    forecast = const Loadable.idle();
    slabWarning = const Loadable.idle();
    nextDays = const Loadable.idle();
    analysis = const Loadable.idle();
    insights = const Loadable.idle();
    appliances = const Loadable.idle();
    breakdown = const Loadable.idle();
  }

  // ---------------------------------------------------------------- loading

  /// Runs one request and stores the result, unless the household or API changed meanwhile.
  Future<void> _load<T>(
    Loadable<T> Function() read,
    void Function(Loadable<T>) write,
    Future<T> Function(ApiClient api, int householdId) fetch,
  ) async {
    final api = _api;
    final id = _householdId;
    if (api == null || id == null) return;
    write(read().toLoading());
    notifyListeners();
    Loadable<T> result;
    try {
      result = Loadable.success(await fetch(api, id));
    } on ApiException catch (error) {
      result = read().toFailure(error.message);
    } catch (error) {
      result = read().toFailure('Something went wrong: $error');
    }
    if (!identical(api, _api) || id != _householdId) return; // stale answer
    write(result);
    notifyListeners();
  }

  Future<void> loadDashboard({bool force = false}) => Future.wait([
    if (force || bill.isIdle) _load(() => bill, (v) => bill = v, (api, id) => api.bill(id)),
    if (force || forecast.isIdle) _load(() => forecast, (v) => forecast = v, (api, id) => api.forecast(id)),
    if (force || slabWarning.isIdle) _load(() => slabWarning, (v) => slabWarning = v, (api, id) => api.slabWarning(id)),
    if (force || nextDays.isIdle) _load(() => nextDays, (v) => nextDays = v, (api, id) => api.nextDays(id)),
  ]);

  Future<void> loadAnalysis({bool force = false}) async {
    if (force || analysis.isIdle) {
      await _load(() => analysis, (v) => analysis = v, (api, id) => api.analysis(id));
    }
  }

  Future<void> loadInsights({bool force = false}) async {
    if (force || insights.isIdle) {
      await _load(() => insights, (v) => insights = v, (api, id) => api.insights(id));
    }
  }

  Future<void> loadAppliances({bool force = false}) async {
    if (force || appliances.isIdle) {
      await _load(() => appliances, (v) => appliances = v, (api, id) => api.appliances(id));
    }
  }

  Future<void> loadBreakdown({bool force = false}) async {
    if (force || breakdown.isIdle) {
      await _load(() => breakdown, (v) => breakdown = v, (api, id) => api.applianceBreakdown(id));
    }
  }

  // ---------------------------------------------------------------- changes

  /// Saves a reading. Throws ApiException (for example the API's 400 message).
  Future<ReadingSaveResult> addReading(DateTime date, double kwh) async {
    final api = _api, id = _householdId;
    if (api == null || id == null) throw const ApiException('Select a household in Settings first.');
    final result = await api.addReading(id, date, kwh);
    bill = const Loadable.idle();
    forecast = const Loadable.idle();
    slabWarning = const Loadable.idle();
    nextDays = const Loadable.idle();
    insights = const Loadable.idle();
    await loadAnalysis(force: true); // the recent readings list comes from the analysis
    return result;
  }

  /// Saves an appliance. Throws ApiException on bad input.
  Future<Appliance> addAppliance(String name, double watts, double hoursPerDay) async {
    final api = _api, id = _householdId;
    if (api == null || id == null) throw const ApiException('Select a household in Settings first.');
    final appliance = await api.addAppliance(id, name, watts, hoursPerDay);
    breakdown = const Loadable.idle();
    insights = const Loadable.idle();
    await loadAppliances(force: true);
    return appliance;
  }
}
