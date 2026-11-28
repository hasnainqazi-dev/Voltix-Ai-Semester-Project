import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import 'loadable.dart';

/// App-wide settings: the API address (saved on the device), the connection
/// check, and which household is selected.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider({this._httpClient}) {
    _api = ApiClient(defaultBaseUrl, httpClient: _httpClient);
  }

  static const defaultBaseUrl = 'http://127.0.0.1:5000';
  static const _baseUrlKey = 'api_base_url';
  static const _householdKey = 'household_id';

  final http.Client? _httpClient;
  SharedPreferences? _prefs;
  late ApiClient _api;

  bool _ready = false;
  int? _householdId;
  List<Household> _households = const [];
  bool _householdsLoading = false;
  String? _householdsError;
  Loadable<Health> _health = const Loadable.idle();

  bool get ready => _ready;
  ApiClient get api => _api;
  String get baseUrl => _api.baseUrl;
  int? get householdId => _householdId;
  List<Household> get households => _households;
  bool get householdsLoading => _householdsLoading;
  String? get householdsError => _householdsError;
  Loadable<Health> get health => _health;

  /// The selected household, if it is in the loaded list.
  Household? get selectedHousehold {
    for (final household in _households) {
      if (household.id == _householdId) return household;
    }
    return null;
  }

  /// Reads the saved settings, then loads the household list.
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final savedUrl = _prefs!.getString(_baseUrlKey);
    _api = ApiClient(savedUrl ?? defaultBaseUrl, httpClient: _httpClient);
    _householdId = _prefs!.getInt(_householdKey);
    _ready = true;
    notifyListeners();
    await refreshHouseholds();
  }

  Future<void> setBaseUrl(String url) async {
    final normalized = ApiClient.normalizeBaseUrl(url);
    if (normalized == baseUrl) return;
    _api = ApiClient(normalized, httpClient: _httpClient);
    await _prefs?.setString(_baseUrlKey, normalized);
    _households = const [];
    _health = const Loadable.idle();
    notifyListeners();
    await refreshHouseholds();
  }

  Future<void> resetBaseUrl() => setBaseUrl(defaultBaseUrl);

  /// GET /health; the result is shown on the Settings screen.
  Future<void> testConnection() async {
    _health = _health.toLoading();
    notifyListeners();
    try {
      _health = Loadable.success(await _api.health());
    } on ApiException catch (error) {
      _health = const Loadable<Health>.idle().toFailure(error.message);
    }
    notifyListeners();
  }

  Future<void> refreshHouseholds() async {
    _householdsLoading = true;
    notifyListeners();
    try {
      _households = await _api.households();
      _householdsError = null;
    } on ApiException catch (error) {
      _householdsError = error.message;
    } finally {
      _householdsLoading = false;
      notifyListeners();
    }
  }

  /// Creates a household and selects it. Throws ApiException on failure.
  Future<Household> createHousehold(String name) async {
    final household = await _api.createHousehold(name.trim());
    await selectHousehold(household.id);
    await refreshHouseholds();
    return household;
  }

  Future<void> selectHousehold(int? id) async {
    _householdId = id;
    if (id == null) {
      await _prefs?.remove(_householdKey);
    } else {
      await _prefs?.setInt(_householdKey, id);
    }
    notifyListeners();
  }
}
