import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.status});
  final String message;

  /// HTTP status, or null when the server could not be reached.
  final int? status;

  @override
  String toString() => message;
}

/// Accepts what people type on demo day ("192.168.1.5:8000") and returns a
/// clean base URL, or null if it is not usable.
String? normalizeBaseUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) return null;
  if (!s.contains('://')) s = 'http://$s';
  final uri = Uri.tryParse(s);
  if (uri == null ||
      uri.host.isEmpty ||
      !{'http', 'https'}.contains(uri.scheme)) {
    return null;
  }
  return s.replaceAll(RegExp(r'/+$'), '');
}

class ApiClient {
  ApiClient({required this.baseUrl, http.Client? client})
    : _http = client ?? http.Client();

  static const _timeout = Duration(seconds: 10);

  final http.Client _http;
  String baseUrl;
  String? token;

  Future<Json> login(String username, String password) => _send(
    'POST',
    '/api/auth/login',
    body: {'username': username, 'password': password},
  );

  Future<Overview> overview({int? threshold, int? window}) async {
    final query = {
      if (threshold != null) 'threshold': '$threshold',
      if (window != null) 'window': '$window',
    };
    return Overview.fromJson(await _send('GET', '/api/overview', query: query));
  }

  Future<List<TimelinePoint>> activityTimeline() async {
    final j = await _send('GET', '/api/mobile/overview');
    return (j['activity_timeline'] as List)
        .cast<Json>()
        .map(TimelinePoint.fromJson)
        .toList();
  }

  Future<List<RiskEvent>> cases() async {
    final j = await _send('GET', '/api/cases');
    return (j['cases'] as List).cast<Json>().map(RiskEvent.fromJson).toList();
  }

  Future<CaseDetail> caseDetail(String id) async => CaseDetail.fromJson(
    await _send('GET', '/api/cases/${Uri.encodeComponent(id)}'),
  );

  Future<UserBehavior> behavior(String userId, int window) async =>
      UserBehavior.fromJson(
        await _send(
          'GET',
          '/api/timeline/${Uri.encodeComponent(userId)}',
          query: {'window': '$window'},
        ),
      );

  Future<AuditTrail> audit() async =>
      AuditTrail.fromJson(await _send('GET', '/api/audit'));

  Future<void> startReplay(String scenario, int windowDays) => _send(
    'POST',
    '/api/replay/start',
    body: {
      'scenario': scenario,
      'window_days': windowDays,
      'platform': 'Mobile',
    },
  );

  Future<void> decide(String id, String action, String note) => _send(
    'POST',
    '/api/cases/${Uri.encodeComponent(id)}/decision',
    body: {'action': action, 'reason_note': note, 'platform': 'Mobile'},
  );

  Future<void> updatePolicy(int threshold, int windowDays) => _send(
    'POST',
    '/api/threshold',
    body: {
      'threshold': threshold,
      'window_days': windowDays,
      'platform': 'Mobile',
    },
  );

  Future<Json> _send(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
  }) async {
    try {
      var uri = Uri.parse('$baseUrl$path');
      if (query != null && query.isNotEmpty) {
        uri = uri.replace(queryParameters: query);
      }
      final request = http.Request(method, uri);
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);

      final isJson =
          response.headers['content-type']?.contains('application/json') ??
          false;
      if (response.statusCode >= 500 && !isJson) {
        throw ApiException(
          'Server error (${response.statusCode}).',
          status: response.statusCode,
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Json) throw const FormatException();
      if (response.statusCode >= 400) {
        throw ApiException(
          decoded['error']?.toString() ??
              'Server error (${response.statusCode}).',
          status: response.statusCode,
        );
      }
      return decoded;
    } on TimeoutException {
      throw const ApiException('The server did not respond in time.');
    } on http.ClientException {
      throw ApiException('Cannot reach the server at $baseUrl.');
    } on FormatException {
      throw const ApiException(
        'Unexpected response. Check the server address.',
      );
    }
  }
}
