import 'dart:convert';

import 'package:datawatch_mobile/api_client.dart';
import 'package:datawatch_mobile/app_state.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal stand-in for the Django API, using the same JSON shape.
class FakeServer {
  FakeServer(this.role);
  final String role;

  int threshold = 70, window = 5;
  String status = 'Pending';
  bool expired = false, offline = false, crashed = false;
  int inFlight = 0, maxInFlight = 0;
  final decisions = <Map<String, dynamic>>[];
  final policies = <Map<String, dynamic>>[];

  bool get _reviewer => role == 'analyst' || role == 'manager';

  Map<String, dynamic> get permissions => {
    'role': role,
    'can_decide_review_monitor': _reviewer,
    'can_close_case': role == 'manager',
    'can_drag_threshold': role != 'viewer',
    'can_view_log_metadata': role != 'viewer',
    'can_view_audit': role != 'viewer',
    'is_anonymized_overview': role == 'viewer',
  };

  Map<String, dynamic> _event(String id, String user, int score, int limit) {
    final risk = score >= limit
        ? 'High'
        : score >= limit - 20
        ? 'Medium'
        : 'Low';
    return {
      'event_id': id,
      'user_id': role == 'viewer' ? 'USR-A01' : user,
      'department': role == 'viewer' ? 'Masked Unit' : 'Finance',
      'score': score,
      'risk': risk,
      'action': {'High': 'Review', 'Medium': 'Check', 'Low': 'Monitor'}[risk],
      'case_status': id == 'EV-210' ? status : 'Monitoring',
      'primary_log_type': 'File',
      'anomaly_pattern_label': 'Bulk file copy',
      'assigned_to': 'Unassigned',
      'occurred_at': '2026-12-31 09:31 UTC',
      'context_summary': 'Outside Finance Wing geofence.',
      'run_id': 'RUN-2026-001',
      'model_version': 'demo-rule-v1.0',
      'signals': [
        {'key': 'file', 'value': 88},
        {'key': 'time', 'value': 76},
        {'key': 'device', 'value': 35},
      ],
    };
  }

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request r) async {
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    await Future<void>.microtask(() {});
    inFlight--;
    return _respond(r);
  }

  http.Response _respond(http.Request r) {
    if (offline) throw http.ClientException('offline');
    if (crashed) {
      return http.Response(
        '<html>500</html>',
        500,
        headers: {'content-type': 'text/html'},
      );
    }
    final path = r.url.path;
    final body = r.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(r.body) as Map<String, dynamic>;
    if (path == '/api/auth/login') {
      if (body['password'] != 'ok') {
        return _json({'error': 'Invalid username or password.'}, 401);
      }
      return _json({
        'token': 'jwt',
        'user': {
          'username': role,
          'display_name': 'Jordan Lee',
          'role': role,
          'role_label': 'Role $role',
          'department': 'SOC',
        },
      });
    }
    if (expired || r.headers['Authorization'] != 'Bearer jwt') {
      return _json({'error': 'Authentication required.'}, 401);
    }
    if (path == '/api/overview') {
      final limit = int.parse(
        r.url.queryParameters['threshold'] ?? '$threshold',
      );
      final events = [
        _event('EV-210', 'U-015', 86, limit),
        _event('EV-209', 'U-034', 64, limit),
      ];
      int n(String risk) => events.where((e) => e['risk'] == risk).length;
      return _json({
        'state': {
          'current_run_id': 'RUN-2026-001',
          'model_version': 'demo-rule-v1.0',
          'scenario_label': 'Scenario B1',
          'threshold': threshold,
          'window_days': window,
        },
        'kpi': {
          'alerts': n('High') + n('Medium'),
          'open_cases': 1,
          'high_count': n('High'),
          'medium_count': n('Medium'),
          'low_count': n('Low'),
        },
        'events': events,
        'permissions': permissions,
      });
    }
    if (path == '/api/mobile/overview') {
      return _json({
        'activity_timeline': [
          {'time': '08:10', 'label': 'Login'},
        ],
      });
    }
    if (path == '/api/cases') {
      return _json({
        'cases': [_event('EV-210', 'U-015', 86, threshold)],
      });
    }
    if (path == '/api/cases/EV-210') {
      // Like the real server, this includes history and summary for everyone.
      return _json({
        'case': _event('EV-210', 'U-015', 86, threshold),
        'permissions': permissions,
        'related_events': [
          {
            'display_time': '02:35 AM',
            'activity_subtype': 'Device Connect',
            'severity': 'High',
            'device_code': 'WS-015',
            'resource_target': 'USB',
            'summary': 'USB connected',
          },
        ],
        'history': [
          {
            'timestamp': 't',
            'reviewer': 'analyst',
            'action': 'Open Review',
            'reason_note': 'Earlier note',
            'platform': 'Web',
            'run_id': 'RUN-2026-001',
            'model_version': 'demo-rule-v1.0',
          },
        ],
      });
    }
    if (path == '/api/cases/EV-210/decision') {
      decisions.add(body);
      status = body['action'] == 'open_review' ? 'In Review' : 'Monitoring';
      return _json({'ok': true});
    }
    if (path == '/api/threshold') {
      policies.add(body);
      threshold = body['threshold'] as int;
      window = body['window_days'] as int;
      return _json({'ok': true});
    }
    return _json({'error': 'Not found'}, 404);
  }

  Future<AppState> state() async {
    SharedPreferences.setMockInitialValues({});
    return AppState(
      api: ApiClient(baseUrl: 'http://test', client: MockClient(handle)),
      prefs: await SharedPreferences.getInstance(),
    );
  }
}
