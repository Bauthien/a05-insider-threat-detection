/// Plain data classes for the JSON returned by the shared Django API.
library;

typedef Json = Map<String, dynamic>;

int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
String _str(dynamic v) => v?.toString() ?? '';
List<Json> _list(dynamic v) => (v as List? ?? const []).cast<Json>();

class Permissions {
  const Permissions(this._raw);
  final Json _raw;

  bool _can(String key) => _raw[key] == true;

  bool get canDecide => _can('can_decide_review_monitor');
  bool get canCloseCase => _can('can_close_case');
  bool get canChangePolicy => _can('can_drag_threshold');
  bool get canViewLogs => _can('can_view_log_metadata');
  bool get canViewHistory => _can('can_view_audit');

  /// Missing flag means masked: never reveal more than the server granted.
  bool get isAnonymized => _raw['is_anonymized_overview'] != false;
}

class AppUser {
  AppUser.fromJson(Json j)
    : username = _str(j['username']),
      displayName = _str(j['display_name']),
      role = _str(j['role']),
      roleLabel = _str(j['role_label']),
      department = _str(j['department']);

  final String username, displayName, role, roleLabel, department;

  Json toJson() => {
    'username': username,
    'display_name': displayName,
    'role': role,
    'role_label': roleLabel,
    'department': department,
  };
}

class SystemInfo {
  SystemInfo.fromJson(Json j)
    : runId = _str(j['current_run_id']),
      modelVersion = _str(j['model_version']),
      scenarioLabel = _str(j['scenario_label']),
      threshold = _int(j['threshold']),
      windowDays = _int(j['window_days']);

  final String runId, modelVersion, scenarioLabel;
  final int threshold, windowDays;
}

class RiskEvent {
  RiskEvent.fromJson(Json j)
    : id = _str(j['event_id']),
      userId = _str(j['user_id']),
      department = _str(j['department']),
      score = _int(j['score']),
      risk = _str(j['risk']),
      action = _str(j['action']),
      caseStatus = _str(j['case_status']),
      logType = _str(j['primary_log_type']),
      pattern = _str(j['anomaly_pattern_label']),
      assignedTo = _str(j['assigned_to']),
      occurredAt = _str(j['occurred_at']),
      summary = _str(j['context_summary']),
      runId = _str(j['run_id']),
      modelVersion = _str(j['model_version']),
      signals = {
        for (final s in _list(j['signals'])) _str(s['key']): _int(s['value']),
      };

  final String id, userId, department, risk, action, caseStatus, logType;
  final String pattern, assignedTo, occurredAt, summary, runId, modelVersion;
  final int score;
  final Map<String, int> signals;
}

class Overview {
  Overview.fromJson(Json j)
    : state = SystemInfo.fromJson(j['state'] as Json),
      permissions = Permissions(j['permissions'] as Json),
      alerts = _int(j['kpi']['alerts']),
      openCases = _int(j['kpi']['open_cases']),
      high = _int(j['kpi']['high_count']),
      medium = _int(j['kpi']['medium_count']),
      low = _int(j['kpi']['low_count']),
      events = _list(j['events']).map(RiskEvent.fromJson).toList();

  final SystemInfo state;
  final Permissions permissions;
  final int alerts, openCases, high, medium, low;
  final List<RiskEvent> events;
}

class TimelinePoint {
  TimelinePoint.fromJson(Json j)
    : time = _str(j['time']),
      label = _str(j['label']);
  final String time, label;
}

class RelatedLog {
  RelatedLog.fromJson(Json j)
    : time = _str(j['display_time']),
      type = _str(j['activity_subtype']),
      severity = _str(j['severity']),
      device = _str(j['device_code']),
      resource = _str(j['resource_target']),
      summary = _str(j['summary']),
      outsideGeofence = j['is_outside_geofence'] == true;
  final String time, type, severity, device, resource, summary;
  final bool outsideGeofence;
}

class HistoryEntry {
  HistoryEntry.fromJson(Json j)
    : timestamp = _str(j['timestamp']),
      reviewer = _str(j['reviewer']),
      action = _str(j['action']),
      note = _str(j['reason_note']),
      platform = _str(j['platform']),
      runId = _str(j['run_id']),
      modelVersion = _str(j['model_version']);
  final String timestamp, reviewer, action, note, platform, runId, modelVersion;
}

class CaseDetail {
  CaseDetail.fromJson(Json j)
    : event = RiskEvent.fromJson(j['case'] as Json),
      permissions = Permissions(j['permissions'] as Json),
      logs = _list(j['related_events']).map(RelatedLog.fromJson).toList(),
      history = _list(j['history']).map(HistoryEntry.fromJson).toList();

  final RiskEvent event;
  final Permissions permissions;
  final List<RelatedLog> logs;
  final List<HistoryEntry> history;
}
