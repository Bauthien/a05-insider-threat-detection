from django.contrib.auth.models import User
from django.core.exceptions import PermissionDenied
from django.db import models
from django.utils import timezone


class UserProfile(models.Model):
    ROLE_ADMIN = 'admin'
    ROLE_ANALYST = 'analyst'
    ROLE_MANAGER = 'manager'
    ROLE_VIEWER = 'viewer'

    ROLE_CHOICES = [
        (ROLE_ADMIN, 'System Admin'),
        (ROLE_ANALYST, 'Security Analyst'),
        (ROLE_MANAGER, 'Security Manager'),
        (ROLE_VIEWER, 'Viewer / Observer'),
    ]

    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name='profile')
    role = models.CharField(max_length=20, choices=ROLE_CHOICES, default=ROLE_VIEWER, db_index=True)
    display_name = models.CharField(max_length=120, blank=True)
    department = models.CharField(max_length=100, default='Security Operations')
    is_locked = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f'{self.user.username} ({self.get_role_display()})'


class DatasetVersion(models.Model):
    """Tracks versioned synthetic / CERT datasets & Parquet/CSV sources (ETL & Governance)."""
    version_code = models.CharField(max_length=48, unique=True)
    name = models.CharField(max_length=120)
    source_format = models.CharField(max_length=32, default='Parquet / CSV')
    storage_uri = models.CharField(max_length=255, default='s3://datawatch-sandbox/parquet/cert_b1_v1.parquet')
    record_count = models.IntegerField(default=0)
    sha256_checksum = models.CharField(max_length=64)
    is_anonymized = models.BooleanField(default=True)
    is_active = models.BooleanField(default=True)
    ingested_at = models.DateTimeField(default=timezone.now)
    notes = models.TextField(blank=True)

    class Meta:
        ordering = ['-ingested_at', 'version_code']

    def __str__(self):
        return f'{self.version_code} ({self.source_format})'


class EtlQualityCheck(models.Model):
    """Data quality & schema/geospatial validation results during ETL ingestion."""
    STATUS_PASSED = 'PASSED'
    STATUS_WARNING = 'WARNING'
    STATUS_FAILED = 'FAILED'
    STATUS_CHOICES = [
        (STATUS_PASSED, 'PASSED'),
        (STATUS_WARNING, 'WARNING'),
        (STATUS_FAILED, 'FAILED'),
    ]

    dataset_version = models.ForeignKey(DatasetVersion, on_delete=models.CASCADE, related_name='quality_checks')
    check_name = models.CharField(max_length=80)
    rule_expression = models.CharField(max_length=255)
    records_checked = models.IntegerField(default=0)
    records_failed = models.IntegerField(default=0)
    pass_rate = models.FloatField(default=100.0)
    status = models.CharField(max_length=16, choices=STATUS_CHOICES, default=STATUS_PASSED)
    checked_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ['id']

    def __str__(self):
        return f'{self.dataset_version.version_code} | {self.check_name} ({self.status})'


class FacilityZone(models.Model):
    """
    Authorized corporate campus / building / VPN geofence zones.
    In PostgreSQL/PostGIS, paired with native `geom geometry(Polygon, 4326)` + GIST index.
    """
    zone_code = models.CharField(max_length=32, unique=True)
    zone_name = models.CharField(max_length=120)
    zone_type = models.CharField(max_length=48, default='Corporate Facility')
    security_tier = models.CharField(max_length=32, default='Restricted')
    center_lat = models.FloatField(default=10.8506)
    center_lon = models.FloatField(default=106.7972)
    wkt_polygon = models.TextField(help_text='WKT Polygon in EPSG:4326 synced to PostGIS geom column')
    is_authorized_zone = models.BooleanField(default=True)

    class Meta:
        ordering = ['zone_code']

    def __str__(self):
        return f'{self.zone_code} – {self.zone_name}'


class Workstation(models.Model):
    """
    Registered workstations, servers, and VPN gateways with spatial coordinates.
    In PostgreSQL/PostGIS, paired with native `geom geometry(Point, 4326)` + GIST index.
    """
    workstation_code = models.CharField(max_length=32, unique=True)
    hostname = models.CharField(max_length=80)
    device_type = models.CharField(max_length=32, default='Workstation')
    ip_address = models.CharField(max_length=45, default='10.24.18.15')
    facility_zone = models.ForeignKey(FacilityZone, null=True, blank=True, on_delete=models.SET_NULL, related_name='workstations')
    latitude = models.FloatField(default=10.8506)
    longitude = models.FloatField(default=106.7972)

    class Meta:
        ordering = ['workstation_code']

    def __str__(self):
        return f'{self.workstation_code} ({self.ip_address})'


class SystemState(models.Model):
    SCENARIO_A = 'scenario_a'
    SCENARIO_B1 = 'scenario_b1'
    SCENARIO_CHOICES = [
        (SCENARIO_B1, 'Scenario B1 – CERT Insider Pattern'),
        (SCENARIO_A, 'Scenario A – Normal Baseline'),
    ]

    MODEL_DEMO_RULE = 'demo_rule_v1'
    MODEL_STAT_BASELINE = 'statistical_baseline'
    MODEL_ISOLATION_FOREST = 'isolation_forest'
    MODEL_AUTOENCODER = 'autoencoder'
    MODEL_CHOICES = [
        (MODEL_DEMO_RULE, 'Demo Rule v1'),
        (MODEL_STAT_BASELINE, 'Statistical Baseline'),
        (MODEL_ISOLATION_FOREST, 'Isolation Forest'),
        (MODEL_AUTOENCODER, 'Autoencoder'),
    ]

    active_scenario = models.CharField(max_length=32, choices=SCENARIO_CHOICES, default=SCENARIO_B1)
    active_model = models.CharField(max_length=32, choices=MODEL_CHOICES, default=MODEL_DEMO_RULE)
    model_version = models.CharField(max_length=64, default='demo-rule-v1.0')
    threshold = models.IntegerField(default=70)
    window_days = models.IntegerField(default=5)
    seed = models.IntegerField(default=42)
    current_run_id = models.CharField(max_length=40, default='RUN-2026-001')
    run_counter = models.IntegerField(default=1)
    total_synthetic_users = models.IntegerField(default=120)
    admin_raw_log_restricted = models.BooleanField(default=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = 'System State'

    @classmethod
    def get_solo(cls):
        obj, _ = cls.objects.get_or_create(pk=1)
        return obj


class ModelMetric(models.Model):
    model_key = models.CharField(max_length=32, unique=True)
    display_name = models.CharField(max_length=80)
    version = models.CharField(max_length=40)
    description = models.TextField()
    pr_auc = models.FloatField()
    event_recall = models.FloatField()
    false_alerts_per_user_day = models.FloatField()
    avg_latency_ms = models.FloatField()
    score_offset = models.IntegerField(default=0)
    is_experimental = models.BooleanField(default=False)

    class Meta:
        ordering = ['id']

    def __str__(self):
        return f'{self.display_name} ({self.version})'


class SimulationRun(models.Model):
    """
    Reproducibility & Multi-Seed Evaluation Ledger (Replay & What-if runs across Web & Mobile).
    """
    run_id = models.CharField(max_length=40, unique=True)
    dataset_version = models.ForeignKey(DatasetVersion, null=True, blank=True, on_delete=models.SET_NULL, related_name='runs')
    scenario = models.CharField(max_length=32, default=SystemState.SCENARIO_B1)
    model_version = models.CharField(max_length=64, default='demo-rule-v1.0')
    seed = models.IntegerField(default=42)
    threshold = models.IntegerField(default=70)
    window_days = models.IntegerField(default=5)
    high_risk_count = models.IntegerField(default=0)
    medium_risk_count = models.IntegerField(default=0)
    low_risk_count = models.IntegerField(default=0)
    execution_ms = models.FloatField(default=18.4)
    triggered_by = models.CharField(max_length=80, default='system')
    platform = models.CharField(max_length=16, default='Web')
    created_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ['-created_at', '-id']

    def __str__(self):
        return f'{self.run_id} (seed={self.seed}, model={self.model_version})'


class MonitoredUser(models.Model):
    user_code = models.CharField(max_length=20, unique=True)
    anonymized_code = models.CharField(max_length=20, db_index=True)
    synthetic_department = models.CharField(max_length=64, default='Synthetic Unit')
    synthetic_role = models.CharField(max_length=64, default='Synthetic Staff')
    home_zone = models.ForeignKey(FacilityZone, null=True, blank=True, on_delete=models.SET_NULL, related_name='monitored_users')
    baseline_logon = models.IntegerField(default=12)
    baseline_file = models.IntegerField(default=28)
    baseline_device = models.IntegerField(default=2)
    baseline_email = models.IntegerField(default=18)
    current_logon = models.IntegerField(default=14)
    current_file = models.IntegerField(default=32)
    current_device = models.IntegerField(default=2)
    current_email = models.IntegerField(default=20)

    class Meta:
        ordering = ['user_code']

    def __str__(self):
        return self.user_code


class RiskEvent(models.Model):
    LOG_LOGON = 'Logon'
    LOG_FILE = 'File'
    LOG_DEVICE = 'Device'
    LOG_EMAIL = 'Email'
    LOG_TYPE_CHOICES = [
        (LOG_LOGON, 'Logon'),
        (LOG_FILE, 'File'),
        (LOG_DEVICE, 'Device'),
        (LOG_EMAIL, 'Email'),
    ]

    STATUS_PENDING = 'Pending'
    STATUS_IN_REVIEW = 'In Review'
    STATUS_MONITORING = 'Monitoring'
    STATUS_ESCALATED = 'Escalated'
    STATUS_CLOSED = 'Closed'
    STATUS_DISMISSED = 'Dismissed'
    CASE_STATUS_CHOICES = [
        (STATUS_PENDING, 'Pending'),
        (STATUS_IN_REVIEW, 'In Review'),
        (STATUS_MONITORING, 'Monitoring'),
        (STATUS_ESCALATED, 'Escalated'),
        (STATUS_CLOSED, 'Closed'),
        (STATUS_DISMISSED, 'Dismissed'),
    ]

    CLASS_ANOMALY = 'anomaly_alert'
    CLASS_SUSPECTED = 'suspected_risk'
    CLASS_CONFIRMED = 'confirmed_exposure'
    CLASS_FALSE_POSITIVE = 'false_positive'
    CLASSIFICATION_CHOICES = [
        (CLASS_ANOMALY, 'Anomaly Alert (Unverified)'),
        (CLASS_SUSPECTED, 'Suspected Insider Risk'),
        (CLASS_CONFIRMED, 'Confirmed Data Exposure Event'),
        (CLASS_FALSE_POSITIVE, 'False Positive / Dismissed'),
    ]

    event_id = models.CharField(max_length=24, unique=True)
    monitored_user = models.ForeignKey(MonitoredUser, on_delete=models.CASCADE, related_name='events')
    scenario = models.CharField(max_length=32, default=SystemState.SCENARIO_B1, db_index=True)
    base_score = models.IntegerField(default=0)
    file_signal = models.IntegerField(default=0)
    time_signal = models.IntegerField(default=0)
    device_signal = models.IntegerField(default=0)
    spatial_deviation_km = models.FloatField(default=0.0)
    primary_log_type = models.CharField(max_length=20, choices=LOG_TYPE_CHOICES, default=LOG_FILE)
    anomaly_pattern = models.CharField(max_length=64, default='bulk_file_copy')
    occurrence_count = models.IntegerField(default=3)
    first_detected_at = models.DateTimeField(default=timezone.now)
    classification = models.CharField(max_length=32, choices=CLASSIFICATION_CHOICES, default=CLASS_ANOMALY)
    status_label = models.CharField(max_length=40, default='VERIFY CONTEXT')
    context_summary = models.TextField()
    run_id = models.CharField(max_length=40, default='RUN-2026-001', db_index=True)
    model_version = models.CharField(max_length=64, default='demo-rule-v1.0')
    case_status = models.CharField(max_length=24, choices=CASE_STATUS_CHOICES, default=STATUS_PENDING, db_index=True)
    assigned_to = models.ForeignKey(User, null=True, blank=True, on_delete=models.SET_NULL, related_name='assigned_cases')
    day_bucket = models.CharField(max_length=12, default='Thu')
    days_ago = models.IntegerField(default=0)
    occurred_at = models.DateTimeField(default=timezone.now)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-base_score', 'event_id']

    def __str__(self):
        return f'{self.event_id} ({self.monitored_user.user_code})'


class ActivityLog(models.Model):
    """
    Normalized 4-channel behavioral logs with spatial coordinates.
    In PostgreSQL/PostGIS, paired with native `geom_point geometry(Point, 4326)` + GIST index + GIN JSONB index.
    """
    LOG_TYPE_CHOICES = RiskEvent.LOG_TYPE_CHOICES
    SEVERITY_CHOICES = [
        ('High', 'High'),
        ('Medium', 'Medium'),
        ('Low', 'Low'),
    ]

    monitored_user = models.ForeignKey(MonitoredUser, on_delete=models.CASCADE, related_name='activity_logs')
    risk_event = models.ForeignKey(RiskEvent, null=True, blank=True, on_delete=models.SET_NULL, related_name='activity_logs')
    workstation = models.ForeignKey(Workstation, null=True, blank=True, on_delete=models.SET_NULL, related_name='activity_logs')
    scenario = models.CharField(max_length=32, default=SystemState.SCENARIO_B1, db_index=True)
    timestamp = models.DateTimeField(default=timezone.now, db_index=True)
    display_time = models.CharField(max_length=24, default='02:15 AM')
    log_type = models.CharField(max_length=20, choices=LOG_TYPE_CHOICES, db_index=True)
    activity_subtype = models.CharField(max_length=32, default='File Access', db_index=True)
    resource_target = models.CharField(max_length=160, default='corp-shared-resource')
    source_ip = models.CharField(max_length=45, default='10.24.18.15')
    result_status = models.CharField(max_length=24, default='Success', db_index=True)
    event_risk_score = models.IntegerField(default=12)
    action_summary = models.CharField(max_length=255)
    severity = models.CharField(max_length=16, choices=SEVERITY_CHOICES, default='Low')
    is_anomalous = models.BooleanField(default=False, db_index=True)
    sensitive_flag = models.BooleanField(default=False)
    latitude = models.FloatField(default=10.8506)
    longitude = models.FloatField(default=106.7972)
    location_label = models.CharField(max_length=100, default='HCM Hi-Tech Campus – Zone A')
    is_outside_geofence = models.BooleanField(default=False, db_index=True)
    days_ago = models.IntegerField(default=0)
    raw_detail = models.JSONField(default=dict)

    class Meta:
        ordering = ['-timestamp', '-id']

    def __str__(self):
        return f'{self.monitored_user.user_code} | {self.log_type} | {self.action_summary[:40]}'


class AuditLog(models.Model):
    PLATFORM_WEB = 'Web'
    PLATFORM_MOBILE = 'Mobile'
    PLATFORM_CHOICES = [
        (PLATFORM_WEB, 'Web'),
        (PLATFORM_MOBILE, 'Mobile'),
    ]

    timestamp = models.DateTimeField(default=timezone.now, db_index=True)
    event_id = models.CharField(max_length=32, blank=True, default='SYSTEM', db_index=True)
    monitored_user_code = models.CharField(max_length=32, blank=True, default='-')
    reviewer = models.ForeignKey(User, null=True, blank=True, on_delete=models.SET_NULL, related_name='audit_logs')
    reviewer_username = models.CharField(max_length=150, db_index=True)
    reviewer_role = models.CharField(max_length=32)
    action = models.CharField(max_length=64, db_index=True)
    reason_note = models.TextField()
    platform = models.CharField(max_length=16, choices=PLATFORM_CHOICES, default=PLATFORM_WEB, db_index=True)
    run_id = models.CharField(max_length=40, default='RUN-2026-001')
    model_version = models.CharField(max_length=64, default='demo-rule-v1.0')
    handling_seconds = models.IntegerField(default=420)

    class Meta:
        ordering = ['-timestamp', '-id']

    def save(self, *args, **kwargs):
        if self.pk is not None:
            raise PermissionDenied('AuditLog entries are immutable and cannot be modified.')
        super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        raise PermissionDenied('AuditLog entries are immutable and cannot be deleted.')

    def __str__(self):
        return f'{self.timestamp:%Y-%m-%d %H:%M} | {self.reviewer_username} | {self.action}'


class PasswordResetCode(models.Model):
    """Stores short-lived hashed 6-digit email OTP codes for password recovery."""
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='password_reset_codes')
    email = models.EmailField(db_index=True)
    code_hash = models.CharField(max_length=255)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField(db_index=True)
    attempts = models.IntegerField(default=0)
    is_used = models.BooleanField(default=False, db_index=True)

    class Meta:
        ordering = ['-created_at', '-id']

    def __str__(self):
        return f'OTP({self.user.username}, used={self.is_used})'
