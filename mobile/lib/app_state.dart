import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'i18n.dart';
import 'models.dart';
import 'social_auth_bridge.dart';

/// Session plus the data shared by every tab. Polls while the app is open so
/// that changes made on the Web show up here within a few seconds.
class AppState extends ChangeNotifier {
  AppState({
    required this.api,
    required this.prefs,
    SocialAuthBridge? socialBridge,
  }) : socialBridge = socialBridge ?? SocialAuthBridge() {
    api.baseUrl = prefs.getString(_kBaseUrl) ?? api.baseUrl;
    themeMode = prefs.getString(_kTheme) == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light;
    lang = prefs.getString(_kLang) == 'vi' ? AppLang.vi : AppLang.en;
    final token = prefs.getString(_kToken);
    final savedUser = prefs.getString(_kUser);
    if (token != null && savedUser != null) {
      api.token = token;
      user = AppUser.fromJson(jsonDecode(savedUser) as Json);
    }
  }

  static const pollInterval = Duration(seconds: 5);
  static const _kBaseUrl = 'base_url',
      _kToken = 'token',
      _kUser = 'user',
      _kTheme = 'dw_theme',
      _kLang = 'dw_lang';

  final ApiClient api;
  final SharedPreferences prefs;
  final SocialAuthBridge socialBridge;

  ThemeMode themeMode = ThemeMode.light;
  AppLang lang = AppLang.en;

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
  bool _disposed = false;

  bool get isSignedIn => user != null;
  Permissions get permissions => overview?.permissions ?? const Permissions({});

  void toggleTheme() => setThemeMode(
    themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
  );

  void setThemeMode(ThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    prefs.setString(_kTheme, mode == ThemeMode.dark ? 'dark' : 'light');
    notifyListeners();
  }

  void toggleLang() => setLang(lang == AppLang.vi ? AppLang.en : AppLang.vi);

  void setLang(AppLang next) {
    if (lang == next) return;
    lang = next;
    prefs.setString(_kLang, next == AppLang.vi ? 'vi' : 'en');
    notifyListeners();
  }

  String _applyBaseUrl(String baseUrl) {
    final url = normalizeBaseUrl(baseUrl);
    if (url == null) throw const ApiException('Enter a valid server address.');
    api.baseUrl = url;
    return url;
  }

  Future<void> _saveSession(String url, String token, AppUser signedIn) async {
    api
      ..baseUrl = url
      ..token = token;
    user = signedIn;
    signedOutReason = null;
    await prefs.setString(_kBaseUrl, url);
    await prefs.setString(_kToken, token);
    await prefs.setString(_kUser, jsonEncode(signedIn.toJson()));
    notifyListeners();
    startPolling();
  }

  Future<void> login(String baseUrl, String username, String password) async {
    final url = _applyBaseUrl(baseUrl);
    api.token = null;
    final j = await api.login(username.trim(), password);
    await _saveSession(
      url,
      j['token'] as String,
      AppUser.fromJson(j['user'] as Json),
    );
  }

  /// Launches Google, Facebook (Firebase) or Zalo OAuth v4 via the shared backend.
  Future<void> startSocialLogin(String baseUrl, String provider) async {
    final url = _applyBaseUrl(baseUrl);
    await prefs.setString(_kBaseUrl, url);
    SocialAuthStatus status;
    try {
      status = await api.socialStatus();
    } on ApiException {
      rethrow;
    }

    final vi = lang == AppLang.vi;
    if (provider == 'zalo' && !status.zaloEnabled) {
      throw ApiException(
        vi
            ? 'Chưa cấu hình Zalo OAuth: Hãy tạo file .env từ .env.example, điền ZALO_APP_ID và ZALO_APP_SECRET rồi khởi động lại server.'
            : 'Zalo OAuth not configured yet: Set ZALO_APP_ID and ZALO_APP_SECRET in .env and restart the server.',
      );
    }
    if ((provider == 'google' || provider == 'facebook') &&
        !status.firebaseEnabled) {
      throw ApiException(
        vi
            ? 'Chưa cấu hình Firebase: Hãy tạo file .env từ .env.example, điền FIREBASE_API_KEY / FIREBASE_AUTH_DOMAIN / FIREBASE_PROJECT_ID rồi khởi động lại server.'
            : 'Firebase not configured yet: Copy .env.example to .env, fill FIREBASE_API_KEY / FIREBASE_AUTH_DOMAIN / FIREBASE_PROJECT_ID, then restart the server.',
      );
    }

    final cb = Uri.encodeQueryComponent(SocialAuthBridge.callbackUri);
    // Firebase Auth & Zalo OAuth authorize "localhost" (via adb reverse) or HTTPS domains,
    // never raw emulator/loopback IPs like 10.0.2.2 or 127.0.0.1.
    final browserBase = url
        .replaceFirst('://10.0.2.2', '://localhost')
        .replaceFirst('://127.0.0.1', '://localhost');
    final authUrl = provider == 'zalo'
        ? '$browserBase/api/auth/zalo/login?mobile_callback=$cb'
        : '$browserBase/login?mobile_provider=$provider&mobile_callback=$cb';
    final opened = await socialBridge.openBrowser(authUrl);
    if (!opened) {
      throw ApiException(
        vi
            ? 'Không mở được trình duyệt để xác thực $provider.'
            : 'Could not open browser for $provider sign-in.',
      );
    }
  }

  /// Completes sign-in when Android redirects back to `datawatch://auth?token=...`.
  Future<void> completeSocialCallback(Uri uri) async {
    final err = uri.queryParameters['error'];
    if (err != null && err.isNotEmpty) {
      signedOutReason = _formatSocialError(err);
      if (!_disposed) notifyListeners();
      return;
    }
    final token = (uri.queryParameters['token'] ?? '').trim();
    if (token.isEmpty) return;
    try {
      api.token = token;
      final j = await api.me();
      await _saveSession(
        api.baseUrl,
        token,
        AppUser.fromJson(j['user'] as Json),
      );
    } on ApiException catch (e) {
      api.token = null;
      signedOutReason = e.message;
      if (!_disposed) notifyListeners();
    }
  }

  String _formatSocialError(String code) {
    final vi = lang == AppLang.vi;
    return switch (code) {
      'zalo_not_configured' => vi
          ? 'Chưa cấu hình ZALO_APP_ID / ZALO_APP_SECRET trong file .env.'
          : 'ZALO_APP_ID / ZALO_APP_SECRET are not configured in .env.',
      'zalo_cancelled' =>
        vi ? 'Bạn đã hủy đăng nhập Zalo.' : 'Zalo sign-in was cancelled.',
      'zalo_ip_outside_vn' => vi
          ? 'Zalo chặn truy cập hồ sơ vì IP ngoài Việt Nam (-501). Vui lòng tắt VPN.'
          : 'Zalo blocked profile access because IP is outside Vietnam (-501).',
      'account_locked' => vi
          ? 'Tài khoản này đã bị Quản trị viên khóa.'
          : 'This portal account is locked by Administrator.',
      _ => code,
    };
  }

  Future<void> register({
    required String baseUrl,
    required String username,
    required String displayName,
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    final url = _applyBaseUrl(baseUrl);
    api.token = null;
    final j = await api.register(
      username: username.trim(),
      displayName: displayName.trim(),
      email: email.trim(),
      password: password,
      confirmPassword: confirmPassword,
    );
    await _saveSession(
      url,
      j['token'] as String,
      AppUser.fromJson(j['user'] as Json),
    );
  }

  Future<PasswordResetRequestResult> requestPasswordReset(
    String baseUrl,
    String identifier,
  ) async {
    final url = _applyBaseUrl(baseUrl);
    await prefs.setString(_kBaseUrl, url);
    return api.requestPasswordReset(identifier.trim());
  }

  Future<void> verifyPasswordReset(
    String baseUrl,
    String identifier,
    String code,
  ) async {
    _applyBaseUrl(baseUrl);
    await api.verifyPasswordReset(identifier.trim(), code.trim());
  }

  Future<void> resetPassword({
    required String baseUrl,
    required String identifier,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    _applyBaseUrl(baseUrl);
    await api.resetPassword(
      identifier: identifier.trim(),
      code: code.trim(),
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) => _guard(
    () => api.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    ),
  );

  Future<void> renameOwnAccount({
    required String displayName,
    required String username,
  }) async {
    final id = user?.id;
    if (id == null) {
      throw const ApiException('Sign out and sign in again to rename account.');
    }
    final j = await _guard(
      () => api.renameAccount(
        userId: id,
        displayName: displayName.trim(),
        username: username.trim(),
      ),
    );
    if (j['token'] is String) {
      api.token = j['token'] as String;
      await prefs.setString(_kToken, api.token!);
    }
    if (j['user'] is Json) {
      user = AppUser.fromJson(j['user'] as Json);
      await prefs.setString(_kUser, jsonEncode(user!.toJson()));
    }
    notifyListeners();
    await refresh();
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
    if (!_disposed) notifyListeners();
  }

  Future<CaseDetail> loadCase(String id) => _guard(() => api.caseDetail(id));

  Future<RawLogDetail> loadRawLogDetail(int logId) =>
      _guard(() => api.logRawDetail(logId));

  Future<List<MonitoredUserItem>> loadMonitoredUsers({String? query}) =>
      _guard(() => api.monitoredUsers(query: query));

  Future<UserBehavior> loadBehavior(String userId, int window) =>
      _guard(() => api.behavior(userId, window));

  Future<AuditTrail> loadAudit() => _guard(api.audit);

  /// Starts a new run for everyone; the server issues the next run ID.
  Future<void> startReplay(String scenario) async {
    final window = overview!.state.windowDays;
    await _guard(() => api.startReplay(scenario, window));
    await refresh();
  }

  Future<void> resetSandbox(String scenario) async {
    await _guard(() => api.resetSandbox(scenario));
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
    _disposed = true;
    _requestSeq++;
    stopPolling();
    super.dispose();
  }
}
