import 'dart:convert';

import 'package:datawatch_mobile/api_client.dart';
import 'package:datawatch_mobile/app_state.dart';
import 'package:datawatch_mobile/social_auth_bridge.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal stand-in for the Django API, using the same JSON shape.
class FakeServer {
  FakeServer(this.role);
  final String role;

  int threshold = 70, window = 5;
  String status = 'Pending', scenario = 'scenario_b1';
  int run = 1;
  bool expired = false, offline = false, crashed = false;
  bool firebaseEnabled = false, zaloEnabled = false;
  final openedUrls = <String>[];
  int inFlight = 0, maxInFlight = 0;
  final decisions = <Map<String, dynamic>>[];
  final policies = <Map<String, dynamic>>[];
  final replays = <Map<String, dynamic>>[];
  final resets = <Map<String, dynamic>>[];
  final registered = <Map<String, dynamic>>[];
  final passwordResets = <Map<String, dynamic>>[];
  final passwordChanges = <Map<String, dynamic>>[];
  final renames = <Map<String, dynamic>>[];

  bool get _reviewer => role == 'analyst' || role == 'manager';

  Map<String, dynamic> get permissions => {
    'role': role,
    'can_decide_review_monitor': _reviewer,
    'can_close_case': role == 'manager',
    'can_drag_threshold': role != 'viewer',
    'can_run_replay': role != 'viewer',
    'can_reset_demo': role == 'admin',
    'can_view_log_metadata': role != 'viewer',
    'can_view_raw_detail': _reviewer,
    'can_view_audit': role != 'viewer',
    'can_rename_own_account': role == 'admin',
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
      'run_id': 'RUN-2026-00$run',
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
    if (path == '/api/auth/social/status') {
      return _json({
        'firebase_enabled': firebaseEnabled,
        'zalo_enabled': zaloEnabled,
      });
    }
    if (path == '/api/auth/login') {
      if (body['password'] != 'ok') {
        return _json({'error': 'Invalid username or password.'}, 401);
      }
      return _json({
        'token': 'jwt',
        'user': {
          'id': 1,
          'username': role,
          'display_name': 'Jordan Lee',
          'role': role,
          'role_label': 'Role $role',
          'department': 'SOC',
        },
      });
    }
    if (path == '/api/auth/register') {
      registered.add(body);
      final username = body['username'] as String? ?? 'newuser';
      final display = (body['display_name'] as String? ?? '').isEmpty
          ? username
          : body['display_name'] as String;
      return _json({
        'ok': true,
        'token': 'jwt',
        'user': {
          'id': 99,
          'username': username,
          'display_name': display,
          'email': body['email'] ?? '',
          'role': 'viewer',
          'role_label': 'Viewer / Observer',
          'department': 'Self-Registered',
        },
      }, 201);
    }
    if (path == '/api/auth/forgot-password/request') {
      return _json({
        'ok': true,
        'masked_email': 'an***@datawatch.local',
        'delivery_mode': 'sandbox',
        'sandbox_code': '123456',
        'message':
            'A 6-digit verification code has been sent to an***@datawatch.local.',
      });
    }
    if (path == '/api/auth/forgot-password/verify') {
      if (body['code'] != '123456') {
        return _json({'error': 'Incorrect verification code.'}, 400);
      }
      return _json({'ok': true, 'username': role});
    }
    if (path == '/api/auth/forgot-password/reset') {
      if (body['code'] != '123456') {
        return _json({'error': 'Incorrect verification code.'}, 400);
      }
      passwordResets.add(body);
      return _json({'ok': true, 'message': 'Password reset successfully.'});
    }
    if (expired || r.headers['Authorization'] != 'Bearer jwt') {
      return _json({'error': 'Authentication required.'}, 401);
    }
    if (path == '/api/auth/me') {
      return _json({
        'ok': true,
        'user': {
          'id': 1,
          'username': role,
          'display_name': 'Jordan Lee',
          'role': role,
          'role_label': 'Role $role',
          'department': 'SOC',
        },
        'permissions': permissions,
      });
    }
    if (path == '/api/auth/change-password') {
      if (body['current_password'] != 'ok') {
        return _json({'error': 'Current password is incorrect.'}, 400);
      }
      passwordChanges.add(body);
      return _json({'ok': true, 'message': 'Password updated successfully.'});
    }
    if (path.startsWith('/api/admin/users/')) {
      if (role != 'admin') {
        return _json({'error': 'Restricted by RBAC.'}, 403);
      }
      renames.add(body);
      return _json({
        'ok': true,
        'token': 'jwt',
        'user': {
          'id': 1,
          'username': body['username'] ?? role,
          'display_name': body['display_name'] ?? 'Jordan Lee',
          'role': role,
          'role_label': 'Role $role',
          'department': 'SOC',
        },
      });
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
          'current_run_id': 'RUN-2026-00$run',
          'model_version': 'demo-rule-v1.0',
          'active_scenario': scenario,
          'scenario_label': 'Scenario B1',
          'threshold': threshold,
          'window_days': window,
        },
        'kpi': {
          'users': 25,
          'anomalies_detected': 6,
          'high_risk_users': n('High'),
          'alerts': n('High') + n('Medium'),
          'open_cases': 1,
          'high_count': n('High'),
          'medium_count': n('Medium'),
          'low_count': n('Low'),
        },
        'trend': [
          {'label': 'Mon', 'deviations': 3},
          {'label': 'Tue', 'deviations': 8},
        ],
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
    if (path == '/api/monitored-users') {
      final masked = role == 'viewer';
      return _json({
        'users': [
          {
            'user_id': masked ? 'USR-A01' : 'U-015',
            'department': masked ? 'Masked Unit' : 'Finance',
            'job_role': masked ? 'Masked Role' : 'Senior Financial Analyst',
            'home_zone': 'ZONE-FIN',
            'monitoring_status': 'Under Watch',
            'anomaly_count': 4,
            'score': 86,
            'risk': 'High',
            'last_activity': '2026-12-31 09:31 UTC',
            'latest_event_id': 'EV-210',
          },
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
            'id': 101,
            'display_time': '02:35 AM',
            'log_type': 'Device',
            'activity_subtype': 'Device Connect',
            'severity': 'High',
            'device_code': 'WS-015',
            'source_ip': '10.10.2.15',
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
    if (path == '/api/logs/101/detail') {
      if (!_reviewer) {
        return _json({
          'error': 'Restricted by RBAC',
          'message':
              'Separation of duties policy blocks inspecting raw_detail payloads.',
        }, 403);
      }
      return _json({
        'id': 101,
        'event_id': 'EV-210',
        'device_code': 'WS-015',
        'source_ip': '10.10.2.15',
        'location_label': 'Remote Gate B',
        'is_outside_geofence': true,
        'action_summary': 'USB connected',
        'raw_detail': 'USB_VID=0951 PID=1666 volume=BACKUP_01 bytes=412MB',
        'notice': 'Synthetic evidence payload',
      });
    }
    if (path == '/api/cases/EV-210/decision') {
      decisions.add(body);
      status = switch (body['action']) {
        'open_review' => 'In Review',
        'escalate' => 'Escalated',
        'mark_false_positive' => 'Dismissed',
        'close_case' => 'Closed',
        _ => 'Monitoring',
      };
      return _json({'ok': true});
    }
    if (path == '/api/replay/start') {
      replays.add(body);
      scenario = body['scenario'] as String;
      run++;
      return _json({'ok': true});
    }
    if (path == '/api/replay/reset') {
      if (role != 'admin') {
        return _json({'error': 'Restricted by RBAC.'}, 403);
      }
      resets.add(body);
      threshold = 70;
      window = 5;
      run++;
      return _json({'ok': true});
    }
    if (path.startsWith('/api/timeline/')) {
      final masked = role == 'viewer';
      return _json({
        'user_id': path.split('/').last,
        'department': masked ? 'Masked Unit' : 'Finance',
        'job_role': masked ? 'Masked Role' : 'Analyst',
        'context_summary': 'Left the Finance Wing.',
        'timeline_restricted': masked,
        'comparison': [
          {
            'channel': 'File',
            'baseline': 26,
            'current': r.url.queryParameters['window'] == '7' ? 160 : 118,
            'delta_pct': 354,
          },
        ],
        'timeline_events': [
          if (!masked)
            for (final (type, summary) in [
              ('Logon', 'Off-hours logon'),
              ('File', 'Bulk copy'),
            ])
              {
                'id': 101,
                'display_time': '02:15 AM',
                'log_type': type,
                'activity_subtype': type,
                'severity': 'High',
                'device_code': 'WS-015',
                'resource_target': 'share',
                'action_summary': summary,
              },
        ],
      });
    }
    if (path == '/api/audit') {
      if (role == 'viewer') return _json({'error': 'Restricted'}, 403);
      return _json({
        'scoped_own_only': role == 'analyst',
        'summary': {'total_records': 2, 'web_count': 1, 'mobile_count': 1},
        'entries': [
          for (final platform in ['Web', 'Mobile'])
            {
              'timestamp': 't',
              'event_id': 'EV-210',
              'user_id': 'U-015',
              'reviewer': 'analyst',
              'action': 'Open Review',
              'reason_note': 'Note from $platform',
              'platform': platform,
              'run_id': 'RUN-2026-001',
              'model_version': 'demo-rule-v1.0',
            },
        ],
      });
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
      socialBridge: SocialAuthBridge(
        openBrowserFn: (url) async {
          openedUrls.add(url);
          return true;
        },
      ),
    );
  }
}
