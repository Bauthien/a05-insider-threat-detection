/// Plain data classes for the JSON returned by the shared Django API.
library;

typedef Json = Map<String, dynamic>;

int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
int? _maybeInt(dynamic v) =>
    v is num ? v.round() : int.tryParse('${v ?? ''}');
String _str(dynamic v) => v?.toString() ?? '';
List<Json> _list(dynamic v) => (v as List? ?? const []).cast<Json>();

class Permissions {
  const Permissions(this._raw);
  final Json _raw;

  bool _can(String key) => _raw[key] == true;

  bool get canDecide => _can('can_decide_review_monitor');
  bool get canCloseCase => _can('can_close_case');
  bool get canChangePolicy => _can('can_drag_threshold');
  bool get canRunReplay => _can('can_run_replay');
  bool get canResetDemo => _can('can_reset_demo');
  bool get canViewLogs => _can('can_view_log_metadata');
  bool get canViewRawDetail => _can('can_view_raw_detail');
  bool get canViewHistory => _can('can_view_audit');
  bool get canRenameOwnAccount => _can('can_rename_own_account');

  /// Missing flag means masked: never reveal more than the server granted.
  bool get isAnonymized => _raw['is_anonymized_overview'] != false;
}

class AppUser {
  AppUser.fromJson(Json j)
    : id = _maybeInt(j['id']),
      username = _str(j['username']),
      displayName = _str(j['display_name']),
      email = _str(j['email']),
      role = _str(j['role']),
      roleLabel = _str(j['role_label']),
      department = _str(j['department']);

  final int? id;
  final String username, displayName, email, role, roleLabel, department;

  Json toJson() => {
    if (id != null) 'id': id,
    'username': username,
    'display_name': displayName,
    if (email.isNotEmpty) 'email': email,
    'role': role,
    'role_label': roleLabel,
    'department': department,
  };
}

class SystemInfo {
  SystemInfo.fromJson(Json j)
    : runId = _str(j['current_run_id']),
      modelVersion = _str(j['model_version']),
      scenario = _str(j['active_scenario']),
      scenarioLabel = _str(j['scenario_label']),
      threshold = _int(j['threshold']),
      windowDays = _int(j['window_days']);

  final String runId, modelVersion, scenario, scenarioLabel;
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
      users = _int((j['kpi'] as Json)['users']),
      anomaliesDetected = _int((j['kpi'] as Json)['anomalies_detected']),
      highRiskUsers = _int((j['kpi'] as Json)['high_risk_users']),
      alerts = _int((j['kpi'] as Json)['alerts']),
      openCases = _int((j['kpi'] as Json)['open_cases']),
      high = _int((j['kpi'] as Json)['high_count']),
      medium = _int((j['kpi'] as Json)['medium_count']),
      low = _int((j['kpi'] as Json)['low_count']),
      trend = _list(j['trend']).map(TrendPoint.fromJson).toList(),
      events = _list(j['events']).map(RiskEvent.fromJson).toList();

  final SystemInfo state;
  final Permissions permissions;
  final int users, anomaliesDetected, highRiskUsers;
  final int alerts, openCases, high, medium, low;
  final List<TrendPoint> trend;
  final List<RiskEvent> events;
}

class TrendPoint {
  TrendPoint.fromJson(Json j)
    : label = _str(j['label']),
      deviations = _int(j['deviations']);
  final String label;
  final int deviations;
}

class TimelinePoint {
  TimelinePoint.fromJson(Json j)
    : time = _str(j['time']),
      label = _str(j['label']);
  final String time, label;
}

class RelatedLog {
  RelatedLog.fromJson(Json j)
    : id = _maybeInt(j['id']),
      time = _str(j['display_time']),
      logType = _str(j['log_type']),
      type = _str(j['activity_subtype']),
      severity = _str(j['severity']),
      device = _str(j['device_code']),
      sourceIp = _str(j['source_ip']),
      resource = _str(j['resource_target']),
      // The case and timeline endpoints name this field differently.
      summary = _str(j['summary'] ?? j['action_summary']),
      outsideGeofence = j['is_outside_geofence'] == true;
  final int? id;
  final String time, logType, type, severity, device, sourceIp, resource;
  final String summary;
  final bool outsideGeofence;
}

class RawLogDetail {
  RawLogDetail.fromJson(Json j)
    : id = _int(j['id']),
      eventId = _str(j['event_id']),
      deviceCode = _str(j['device_code']),
      sourceIp = _str(j['source_ip']),
      locationLabel = _str(j['location_label']),
      outsideGeofence = j['is_outside_geofence'] == true,
      summary = _str(j['action_summary']),
      rawDetail = _str(j['raw_detail']),
      notice = _str(j['notice']);

  final int id;
  final String eventId, deviceCode, sourceIp, locationLabel;
  final String summary, rawDetail, notice;
  final bool outsideGeofence;
}

class MonitoredUserItem {
  MonitoredUserItem.fromJson(Json j)
    : userId = _str(j['user_id']),
      department = _str(j['department']),
      jobRole = _str(j['job_role']),
      homeZone = _str(j['home_zone']),
      monitoringStatus = _str(j['monitoring_status']),
      anomalyCount = _int(j['anomaly_count']),
      score = _int(j['score']),
      risk = _str(j['risk']),
      lastActivity = _str(j['last_activity']),
      latestEventId = _str(j['latest_event_id']);

  final String userId, department, jobRole, homeZone, monitoringStatus;
  final String risk, lastActivity, latestEventId;
  final int anomalyCount, score;
}

class PasswordResetRequestResult {
  PasswordResetRequestResult.fromJson(Json j)
    : maskedEmail = _str(j['masked_email']),
      deliveryMode = _str(j['delivery_mode']),
      message = _str(j['message']),
      sandboxCode = j['sandbox_code']?.toString();

  final String maskedEmail, deliveryMode, message;
  final String? sandboxCode;
}

class SocialAuthStatus {
  const SocialAuthStatus({
    required this.firebaseEnabled,
    required this.zaloEnabled,
  });

  SocialAuthStatus.fromJson(Json j)
    : firebaseEnabled = j['firebase_enabled'] == true,
      zaloEnabled = j['zalo_enabled'] == true;

  final bool firebaseEnabled;
  final bool zaloEnabled;
}

class HistoryEntry {
  HistoryEntry.fromJson(Json j)
    : timestamp = _str(j['timestamp']),
      eventId = _str(j['event_id']),
      userId = _str(j['user_id']),
      reviewer = _str(j['reviewer']),
      action = _str(j['action']),
      note = _str(j['reason_note']),
      platform = _str(j['platform']),
      runId = _str(j['run_id']),
      modelVersion = _str(j['model_version']);
  final String timestamp, eventId, userId, reviewer, action, note, platform;
  final String runId, modelVersion;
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

/// Activity in one channel: this user's normal level against now.
class ChannelComparison {
  ChannelComparison.fromJson(Json j)
    : channel = _str(j['channel']),
      baseline = _int(j['baseline']),
      current = _int(j['current']),
      deltaPct = _int(j['delta_pct']);
  final String channel;
  final int baseline, current, deltaPct;
}

class UserBehavior {
  UserBehavior.fromJson(Json j)
    : userId = _str(j['user_id']),
      department = _str(j['department']),
      jobRole = _str(j['job_role']),
      summary = _str(j['context_summary']),
      restricted = j['timeline_restricted'] != false,
      channels = _list(j['comparison'])
          .map(ChannelComparison.fromJson)
          .toList(),
      logs = _list(j['timeline_events']).map(RelatedLog.fromJson).toList();

  final String userId, department, jobRole, summary;
  final bool restricted;
  final List<ChannelComparison> channels;
  final List<RelatedLog> logs;
}

class AuditTrail {
  AuditTrail.fromJson(Json j)
    : ownOnly = j['scoped_own_only'] == true,
      total = _int(j['summary']['total_records']),
      web = _int(j['summary']['web_count']),
      mobile = _int(j['summary']['mobile_count']),
      entries = _list(j['entries']).map(HistoryEntry.fromJson).toList();

  final bool ownOnly;
  final int total, web, mobile;
  final List<HistoryEntry> entries;
}
