import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'models.dart';

/// Session plus the data shared by every tab. Polls while the app is open so
/// that changes made on the Web show up here within a few seconds.
class AppState extends ChangeNotifier {
  AppState({required this.api, required this.prefs}) {
    api.baseUrl = prefs.getString(_kBaseUrl) ?? api.baseUrl;
    final token = prefs.getString(_kToken);
    final savedUser = prefs.getString(_kUser);
    if (token != null && savedUser != null) {
      api.token = token;
      user = AppUser.fromJson(jsonDecode(savedUser) as Json);
    }
  }

  static const pollInterval = Duration(seconds: 5);
  static const _kBaseUrl = 'base_url', _kToken = 'token', _kUser = 'user';

  final ApiClient api;
  final SharedPreferences prefs;

  AppUser? user;
  Overview? overview;
  List<RiskEvent> cases = const [];
  List<TimelinePoint> timeline = const [];
  DateTime? lastSync;
  String? error;

  /// Why the user was sent back to the login screen, if it was not their choice.
  String? signedOutReason;

  /// Increases on every successful sync; open screens use it to reload.
  int revision = 0;

  Timer? _timer;
  int _requestSeq = 0;
  bool _busy = false;

  bool get isSignedIn => user != null;
  Permissions get permissions => overview?.permissions ?? const Permissions({});

  Future<void> login(String baseUrl, String username, String password) async {
    final url = normalizeBaseUrl(baseUrl);
    if (url == null) throw const ApiException('Enter a valid server address.');
    api
      ..baseUrl = url
      ..token = null;
    final j = await api.login(username.trim(), password);
    api.token = j['token'] as String;
    user = AppUser.fromJson(j['user'] as Json);
    signedOutReason = null;
    await prefs.setString(_kBaseUrl, url);
    await prefs.setString(_kToken, api.token!);
    await prefs.setString(_kUser, jsonEncode(user!.toJson()));
    notifyListeners();
    startPolling();
  }

  Future<void> logout({String? reason}) async {
    stopPolling();
    _requestSeq++; // discard responses that belong to the old session
    _busy = false;
    api.token = null;
    user = null;
    overview = null;
    cases = const [];
    timeline = const [];
    lastSync = null;
    error = null;
    signedOutReason = reason;
    notifyListeners();
    await prefs.remove(_kToken);
    await prefs.remove(_kUser);
  }

  void startPolling() {
    if (!isSignedIn) return;
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) {
      if (!_busy) refresh();
    });
    refresh();
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> refresh() async {
    if (!isSignedIn) return;
    final seq = ++_requestSeq;
    _busy = true;
    try {
      // One at a time: the backend writes on every read, so parallel calls fail
      // with "database is locked" when the team runs it on SQLite.
      final o = await api.overview();
      final c = await api.cases();
      final t = await api.activityTimeline();
      if (seq != _requestSeq) return; // a newer refresh or a logout won
      overview = o;
      cases = c;
      timeline = t;
      lastSync = DateTime.now();
      error = null;
      revision++;
    } on ApiException catch (e) {
      if (seq != _requestSeq) return;
      if (_isExpired(e)) {
        await _expire();
        return;
      }
      error = e.message;
    } finally {
      if (seq == _requestSeq) _busy = false;
    }
    notifyListeners();
  }

  Future<CaseDetail> loadCase(String id) => _guard(() => api.caseDetail(id));

  Future<UserBehavior> loadBehavior(String userId, int window) =>
      _guard(() => api.behavior(userId, window));

  Future<AuditTrail> loadAudit() => _guard(api.audit);

  /// Starts a new run for everyone; the server issues the next run ID.
  Future<void> startReplay(String scenario) async {
    final window = overview!.state.windowDays;
    await _guard(() => api.startReplay(scenario, window));
    await refresh();
  }

  Future<Overview> preview(int threshold, int window) =>
      _guard(() => api.overview(threshold: threshold, window: window));

  /// Records a decision. The note is mandatory; the server enforces it too.
  Future<void> decide(String id, String action, String note) async {
    if (note.trim().isEmpty) {
      throw const ApiException('Decision note is required.');
    }
    await _guard(() => api.decide(id, action, note.trim()));
    await refresh();
  }

  Future<void> applyPolicy(int threshold, int window) async {
    await _guard(() => api.updatePolicy(threshold, window));
    await refresh();
  }

  static bool _isExpired(Object e) => e is ApiException && e.status == 401;

  Future<void> _expire() =>
      logout(reason: 'Your session has ended. Please sign in again.');

  Future<T> _guard<T>(Future<T> Function() call) async {
    final token = api.token;
    try {
      return await call();
    } on ApiException catch (e) {
      if (_isExpired(e) && token != null && token == api.token) await _expire();
      rethrow;
    }
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
