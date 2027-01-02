import random
from datetime import timedelta

from django.contrib.auth.models import User
from django.utils import timezone

from .models import (
    ActivityLog,
    AuditLog,
    DatasetVersion,
    EtlQualityCheck,
    FacilityZone,
    ModelMetric,
    MonitoredUser,
    RiskEvent,
    SimulationRun,
    SystemState,
    UserProfile,
    Workstation,
)
from .scoring_engine import (
    classify_risk_band,
    compute_explainability_signals,
    score_event_for_model,
)

DEMO_ACCOUNTS = [
    ('admin', '123', UserProfile.ROLE_ADMIN, 'Alex Rivera', 'Platform Infrastructure'),
    ('analyst', 'Analyst@123', UserProfile.ROLE_ANALYST, 'Jordan Lee', 'SOC Tier 2'),
    ('manager', 'Manager@123', UserProfile.ROLE_MANAGER, 'Morgan Chen', 'Security Governance'),
    ('viewer', 'Viewer@123', UserProfile.ROLE_VIEWER, 'Taylor Kim', 'Executive Oversight'),
]

ANOMALY_PATTERN_LABELS = {
    'off_hours_logon': 'Off-hours logon',
    'unusual_file_access': 'Infrequent file access',
    'bulk_file_copy': 'Bulk file copy',
    'unrecognized_device': 'Unrecognized USB device',
    'suspicious_email': 'Suspicious external email',
    'activity_spike': 'Sudden activity volume spike',
}

DATASET_VERSIONS = [
    {
        'version_code': 'CERT-B1-PARQUET-v2.0',
        'name': 'CERT Insider Threat Test Subset (Scenario B1 – Anonymized)',
        'source_format': 'Parquet / PostGIS',
        'storage_uri': 's3://datawatch-minio/datasets/cert_r42_b1_v2.parquet',
        'record_count': 48520,
        'sha256_checksum': '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
        'is_anonymized': True,
        'is_active': True,
        'notes': 'Normalized behavioral dataset (Logon, File Access/Copy, Device, Email) with spatial EPSG:4326 terminal mapping.',
    },
    {
        'version_code': 'SYNTH-BASELINE-v1.0',
        'name': 'Synthetic Normal Baseline Corpus (Scenario A)',
        'source_format': 'Parquet / CSV',
        'storage_uri': 's3://datawatch-minio/datasets/synthetic_normal_v1.parquet',
        'record_count': 24100,
        'sha256_checksum': '4b227777d4dd1fc61c6f884f48641d02b4d121d3fd328cb08b5531fcacdabf8a',
        'is_anonymized': True,
        'is_active': True,
        'notes': 'Synthetic 30-day routine enterprise activity baseline with zero policy violations.',
    },
]

FACILITY_ZONES_DATA = [
    {
        'zone_code': 'ZONE-HQ-FIN',
        'zone_name': 'HCM Campus – Finance & Governance Wing',
        'zone_type': 'Restricted Wing',
        'security_tier': 'Tier-1 High',
        'center_lat': 10.8510,
        'center_lon': 106.7975,
        'wkt_polygon': 'POLYGON((106.7955 10.8495, 106.7995 10.8495, 106.7995 10.8525, 106.7955 10.8525, 106.7955 10.8495))',
        'is_authorized_zone': True,
    },
    {
        'zone_code': 'ZONE-RND-LAB',
        'zone_name': 'HCM Campus – R&D Secure Engineering Lab',
        'zone_type': 'Engineering Lab',
        'security_tier': 'Tier-1 High',
        'center_lat': 10.8542,
        'center_lon': 106.8012,
        'wkt_polygon': 'POLYGON((106.7996 10.8526, 106.8032 10.8526, 106.8032 10.8560, 106.7996 10.8560, 106.7996 10.8526))',
        'is_authorized_zone': True,
    },
    {
        'zone_code': 'ZONE-OPS-MAIN',
        'zone_name': 'HCM Campus – General Operations Building',
        'zone_type': 'Corporate Office',
        'security_tier': 'Tier-2 Standard',
        'center_lat': 10.8478,
        'center_lon': 106.7942,
        'wkt_polygon': 'POLYGON((106.7920 10.8460, 106.7965 10.8460, 106.7965 10.8494, 106.7920 10.8494, 106.7920 10.8460))',
        'is_authorized_zone': True,
    },
    {
        'zone_code': 'ZONE-DC-CORE',
        'zone_name': 'HCM Campus – Core Server & Backup Vault',
        'zone_type': 'Data Center',
        'security_tier': 'Tier-0 Critical',
        'center_lat': 10.8520,
        'center_lon': 106.7935,
        'wkt_polygon': 'POLYGON((106.7922 10.8508, 106.7950 10.8508, 106.7950 10.8535, 106.7922 10.8535, 106.7922 10.8508))',
        'is_authorized_zone': True,
    },
]

WORKSTATIONS_DATA = [
    ('WS-015', 'ws-fin-015.corp.syn', 'Workstation', '10.24.18.15', 'ZONE-HQ-FIN', 10.8511, 106.7974),
    ('WS-034', 'ws-rnd-034.corp.syn', 'Workstation', '10.24.22.34', 'ZONE-RND-LAB', 10.8543, 106.8011),
    ('WS-021', 'ws-ops-021.corp.syn', 'Workstation', '10.24.12.21', 'ZONE-OPS-MAIN', 10.8479, 106.7944),
    ('WS-042', 'ws-eng-042.corp.syn', 'Workstation', '10.24.23.42', 'ZONE-RND-LAB', 10.8548, 106.8018),
    ('WS-008', 'ws-hr-008.corp.syn', 'Workstation', '10.24.14.08', 'ZONE-OPS-MAIN', 10.8482, 106.7938),
    ('WS-057', 'ws-leg-057.corp.syn', 'Workstation', '10.24.19.57', 'ZONE-HQ-FIN', 10.8507, 106.7981),
    ('WS-063', 'ws-sal-063.corp.syn', 'Workstation', '10.24.15.63', 'ZONE-OPS-MAIN', 10.8474, 106.7950),
    ('WS-019', 'ws-sup-019.corp.syn', 'Workstation', '10.24.16.19', 'ZONE-OPS-MAIN', 10.8485, 106.7948),
    ('WS-077', 'ws-prc-077.corp.syn', 'Workstation', '10.24.18.77', 'ZONE-HQ-FIN', 10.8515, 106.7969),
    ('WS-091', 'ws-it-091.corp.syn', 'Workstation', '10.24.01.91', 'ZONE-DC-CORE', 10.8522, 106.7937),
    ('WS-001', 'ws-it-001.corp.syn', 'Workstation', '10.24.01.11', 'ZONE-DC-CORE', 10.8519, 106.7934),
    ('WS-002', 'ws-fin-002.corp.syn', 'Workstation', '10.24.18.02', 'ZONE-HQ-FIN', 10.8509, 106.7972),
    ('WS-003', 'ws-hr-003.corp.syn', 'Workstation', '10.24.14.03', 'ZONE-OPS-MAIN', 10.8480, 106.7941),
    ('WS-004', 'ws-rnd-004.corp.syn', 'Workstation', '10.24.22.04', 'ZONE-RND-LAB', 10.8541, 106.8014),
    ('WS-005', 'ws-ops-005.corp.syn', 'Workstation', '10.24.12.05', 'ZONE-OPS-MAIN', 10.8477, 106.7946),
    ('WS-006', 'ws-eng-006.corp.syn', 'Workstation', '10.24.23.06', 'ZONE-RND-LAB', 10.8545, 106.8016),
    ('WS-007', 'ws-fin-007.corp.syn', 'Workstation', '10.24.18.07', 'ZONE-HQ-FIN', 10.8512, 106.7978),
    ('WS-010', 'ws-it-010.corp.syn', 'Workstation', '10.24.01.20', 'ZONE-DC-CORE', 10.8523, 106.7938),
    ('WS-011', 'ws-hr-011.corp.syn', 'Workstation', '10.24.14.11', 'ZONE-OPS-MAIN', 10.8483, 106.7943),
    ('WS-012', 'ws-rnd-012.corp.syn', 'Workstation', '10.24.22.12', 'ZONE-RND-LAB', 10.8544, 106.8009),
    ('WS-014', 'ws-sal-014.corp.syn', 'Workstation', '10.24.15.14', 'ZONE-OPS-MAIN', 10.8475, 106.7951),
    ('WS-016', 'ws-leg-016.corp.syn', 'Workstation', '10.24.19.16', 'ZONE-HQ-FIN', 10.8508, 106.7979),
    ('WS-018', 'ws-sup-018.corp.syn', 'Workstation', '10.24.16.18', 'ZONE-OPS-MAIN', 10.8486, 106.7947),
    ('WS-022', 'ws-prc-022.corp.syn', 'Workstation', '10.24.18.22', 'ZONE-HQ-FIN', 10.8514, 106.7970),
    ('WS-025', 'ws-eng-025.corp.syn', 'Workstation', '10.24.23.25', 'ZONE-RND-LAB', 10.8547, 106.8015),
    ('SRV-SYN-01', 'srv-core-01.corp.syn', 'Server Vault', '10.24.01.10', 'ZONE-DC-CORE', 10.8521, 106.7936),
    ('VPN-EXT-GW', 'vpn-unverified-relay.ext', 'External Relay', '203.162.44.99', None, 10.7769, 106.7009),
]

MODEL_DEFINITIONS = [
    {
        'model_key': SystemState.MODEL_DEMO_RULE,
        'display_name': 'Demo Rule v1',
        'version': 'demo-rule-v1.0',
        'description': 'Interpretable rule-weighted scoring baseline combining off-hours logon, bulk file access, and removable device heuristics.',
        'pr_auc': 0.74,
        'event_recall': 0.82,
        'false_alerts_per_user_day': 0.41,
        'avg_latency_ms': 18.4,
        'score_offset': 0,
        'is_experimental': False,
    },
    {
        'model_key': SystemState.MODEL_STAT_BASELINE,
        'display_name': 'Statistical Baseline',
        'version': 'stat-baseline-v1.2',
        'description': 'Per-user rolling z-score deviation against 30-day behavioral baselines across Logon, File, Device, and Email channels.',
        'pr_auc': 0.81,
        'event_recall': 0.86,
        'false_alerts_per_user_day': 0.29,
        'avg_latency_ms': 24.7,
        'score_offset': -2,
        'is_experimental': False,
    },
    {
        'model_key': SystemState.MODEL_ISOLATION_FOREST,
        'display_name': 'Isolation Forest',
        'version': 'iso-forest-v2.1',
        'description': 'Unsupervised tree ensemble isolating rare multi-channel behavioral sequences on the CERT insider test corpus.',
        'pr_auc': 0.89,
        'event_recall': 0.92,
        'false_alerts_per_user_day': 0.17,
        'avg_latency_ms': 41.2,
        'score_offset': 3,
        'is_experimental': True,
    },
    {
        'model_key': SystemState.MODEL_AUTOENCODER,
        'display_name': 'Autoencoder',
        'version': 'autoencoder-v2.4',
        'description': 'Deep reconstruction-error neural anomaly scorer trained on synthetic normal user trajectories for temporal sequence spikes.',
        'pr_auc': 0.93,
        'event_recall': 0.95,
        'false_alerts_per_user_day': 0.12,
        'avg_latency_ms': 68.5,
        'score_offset': 4,
        'is_experimental': True,
    },
]

SYNTHETIC_USERS_DATA = [
    # Core 10 canonical demo accounts (preserved for Web/Mobile/Test parity)
    ('U-015', 'USR-A01', 'Finance', 'Financial Analyst', 'ZONE-HQ-FIN', 10, 26, 1, 16, 22, 118, 9, 34),
    ('U-034', 'USR-A02', 'R&D', 'Systems Engineer', 'ZONE-RND-LAB', 14, 40, 2, 18, 19, 78, 5, 29),
    ('U-021', 'USR-A03', 'Operations', 'Ops Coordinator', 'ZONE-OPS-MAIN', 11, 22, 1, 20, 12, 25, 1, 21),
    ('U-042', 'USR-A04', 'Engineering', 'Backend Developer', 'ZONE-RND-LAB', 15, 52, 3, 14, 24, 134, 7, 25),
    ('U-008', 'USR-A05', 'Human Resources', 'HR Specialist', 'ZONE-OPS-MAIN', 9, 18, 1, 24, 15, 54, 4, 48),
    ('U-057', 'USR-A06', 'Legal', 'Legal Counsel', 'ZONE-HQ-FIN', 8, 30, 1, 22, 13, 62, 2, 46),
    ('U-063', 'USR-A07', 'Sales', 'Account Lead', 'ZONE-OPS-MAIN', 12, 20, 2, 30, 17, 44, 6, 52),
    ('U-019', 'USR-A08', 'Customer Support', 'Support Specialist', 'ZONE-OPS-MAIN', 13, 25, 1, 19, 14, 31, 2, 20),
    ('U-077', 'USR-A09', 'Procurement', 'Senior Buyer', 'ZONE-HQ-FIN', 10, 19, 1, 17, 16, 48, 3, 35),
    ('U-091', 'USR-A10', 'IT Infrastructure', 'SysOps Operator', 'ZONE-DC-CORE', 16, 35, 3, 15, 21, 71, 6, 18),
    # Extended 15 synthetic accounts (total 25 monitored users per Phase 1 spec: 20-30 users)
    ('U-001', 'USR-A11', 'IT Infrastructure', 'Network Engineer', 'ZONE-DC-CORE', 14, 30, 2, 14, 15, 33, 2, 15),
    ('U-002', 'USR-A12', 'Finance', 'Payroll Accountant', 'ZONE-HQ-FIN', 10, 24, 1, 18, 11, 27, 1, 19),
    ('U-003', 'USR-A13', 'Human Resources', 'Recruiting Coordinator', 'ZONE-OPS-MAIN', 9, 16, 1, 26, 10, 18, 1, 28),
    ('U-004', 'USR-A14', 'R&D', 'Hardware Architect', 'ZONE-RND-LAB', 12, 36, 2, 15, 13, 39, 2, 16),
    ('U-005', 'USR-A15', 'Operations', 'Logistics Planner', 'ZONE-OPS-MAIN', 11, 21, 1, 22, 12, 24, 1, 23),
    ('U-006', 'USR-A16', 'Engineering', 'QA Automation Lead', 'ZONE-RND-LAB', 13, 44, 2, 16, 14, 48, 2, 17),
    ('U-007', 'USR-A17', 'Finance', 'Treasury Officer', 'ZONE-HQ-FIN', 9, 22, 1, 17, 10, 25, 1, 18),
    ('U-010', 'USR-A18', 'IT Infrastructure', 'Database Custodian', 'ZONE-DC-CORE', 15, 32, 2, 13, 16, 36, 2, 14),
    ('U-011', 'USR-A19', 'Human Resources', 'Benefits Analyst', 'ZONE-OPS-MAIN', 8, 19, 1, 23, 9, 21, 1, 24),
    ('U-012', 'USR-A20', 'R&D', 'Firmware Researcher', 'ZONE-RND-LAB', 13, 38, 2, 14, 14, 41, 2, 15),
    ('U-014', 'USR-A21', 'Sales', 'Enterprise Executive', 'ZONE-OPS-MAIN', 11, 18, 1, 32, 12, 20, 1, 34),
    ('U-016', 'USR-A22', 'Legal', 'Compliance Associate', 'ZONE-HQ-FIN', 8, 27, 1, 20, 9, 29, 1, 21),
    ('U-018', 'USR-A23', 'Customer Support', 'Tier-2 Specialist', 'ZONE-OPS-MAIN', 12, 23, 1, 25, 13, 25, 1, 26),
    ('U-022', 'USR-A24', 'Procurement', 'Vendor Coordinator', 'ZONE-HQ-FIN', 10, 20, 1, 19, 11, 22, 1, 20),
    ('U-025', 'USR-A25', 'Engineering', 'Cloud DevOps Engineer', 'ZONE-RND-LAB', 14, 46, 2, 15, 16, 51, 2, 16),
]


def _seed(model, lookup: dict, defaults: dict):
    """Like update_or_create, but writes only when a value differs: this runs on every request."""
    obj, created = model.objects.get_or_create(**lookup, defaults=defaults)
    if not created and any(getattr(obj, field) != value for field, value in defaults.items()):
        for field, value in defaults.items():
            setattr(obj, field, value)
        obj.save()
    return obj


def ensure_seed_data():
    for username, password, role, display_name, dept in DEMO_ACCOUNTS:
        if UserProfile.objects.filter(role=role).exists():
            continue
        user, created = User.objects.get_or_create(
            username=username,
            defaults={
                'is_staff': role == UserProfile.ROLE_ADMIN,
                'is_superuser': role == UserProfile.ROLE_ADMIN,
            },
        )
        if created:
            user.set_password(password)
            user.save()
        UserProfile.objects.get_or_create(
            user=user,
            defaults={
                'role': role,
                'display_name': display_name,
                'department': dept,
                'is_locked': False,
            },
        )

    for ds in DATASET_VERSIONS:
        dv = _seed(DatasetVersion, {'version_code': ds['version_code']}, ds)
        if not dv.quality_checks.exists():
            EtlQualityCheck.objects.bulk_create([
                EtlQualityCheck(
                    dataset_version=dv,
                    check_name='Schema & 5-Subtype Type Validation',
                    rule_expression="log_type IN ('Logon','File','Device','Email') AND timestamp IS NOT NULL",
                    records_checked=dv.record_count,
                    records_failed=0,
                    pass_rate=100.0,
                    status=EtlQualityCheck.STATUS_PASSED,
                ),
                EtlQualityCheck(
                    dataset_version=dv,
                    check_name='PII Anonymization & Synthetic ID Guard',
                    rule_expression="user_code ~ '^U-[0-9]{3}$' AND raw_detail_pii_count = 0",
                    records_checked=dv.record_count,
                    records_failed=0,
                    pass_rate=100.0,
                    status=EtlQualityCheck.STATUS_PASSED,
                ),
                EtlQualityCheck(
                    dataset_version=dv,
                    check_name='PostGIS EPSG:4326 Coordinate & Geofence Validity',
                    rule_expression='ST_IsValid(geom) AND ST_SRID(geom_point) = 4326',
                    records_checked=dv.record_count,
                    records_failed=0,
                    pass_rate=100.0,
                    status=EtlQualityCheck.STATUS_PASSED,
                ),
            ])

    zones_by_code = {}
    for z in FACILITY_ZONES_DATA:
        zones_by_code[z['zone_code']] = _seed(FacilityZone, {'zone_code': z['zone_code']}, z)

    for ws_code, host, dtype, ip, zcode, lat, lon in WORKSTATIONS_DATA:
        _seed(
            Workstation,
            {'workstation_code': ws_code},
            {
                'hostname': host,
                'device_type': dtype,
                'ip_address': ip,
                'facility_zone': zones_by_code.get(zcode),
                'latitude': lat,
                'longitude': lon,
            },
        )

    for m in MODEL_DEFINITIONS:
        _seed(ModelMetric, {'model_key': m['model_key']}, m)

    state = SystemState.get_solo()
    if not MonitoredUser.objects.exists() or not RiskEvent.objects.exists():
        populate_scenario_data(state.active_scenario, state.seed, state, seed_initial_audit=True)


def get_active_model_metric(state: SystemState) -> ModelMetric:
    metric = ModelMetric.objects.filter(model_key=state.active_model).first()
    if not metric:
        ensure_seed_data()
        metric = ModelMetric.objects.filter(model_key=state.active_model).first() or ModelMetric.objects.first()
    return metric


def compute_effective_score(event: RiskEvent, state: SystemState) -> int:
    metric = get_active_model_metric(state)
    return score_event_for_model(event, state, metric)


def classify_risk(score: int, threshold: int) -> tuple[str, str]:
    """3-band dynamic What-if classification (High / Medium / Low) for DSS policy simulation."""
    return classify_risk_band(score, threshold)


def classify_risk_4tier(score: int, threshold: int = 70) -> str:
    """
    4-tier INSIGHT SECURITY scale (0-29 Low, 30-49 Medium, 50-74 High, 75-100 Critical)
    with What-if threshold awareness on the Critical/High boundary.
    """
    crit_cutoff = max(75, threshold) if threshold > 75 else min(75, max(65, threshold + 5))
    if score >= crit_cutoff:
        return 'Critical'
    if score >= 50:
        return 'High'
    if score >= 30:
        return 'Medium'
    return 'Low'


def record_simulation_run(state: SystemState, triggered_by: str = 'system', platform: str = 'Web'):
    ds_code = 'SYNTH-BASELINE-v1.0' if state.active_scenario == SystemState.SCENARIO_A else 'CERT-B1-PARQUET-v2.0'
    dv = DatasetVersion.objects.filter(version_code=ds_code).first()
    events = list(RiskEvent.objects.filter(scenario=state.active_scenario))
    high_c = med_c = low_c = 0
    for ev in events:
        r, _ = classify_risk(compute_effective_score(ev, state), state.threshold)
        if r == 'High':
            high_c += 1
        elif r == 'Medium':
            med_c += 1
        else:
            low_c += 1
    metric = ModelMetric.objects.filter(model_key=state.active_model).first()
    SimulationRun.objects.update_or_create(
        run_id=state.current_run_id,
        defaults={
            'dataset_version': dv,
            'scenario': state.active_scenario,
            'model_version': state.model_version,
            'seed': state.seed,
            'threshold': state.threshold,
            'window_days': state.window_days,
            'high_risk_count': high_c,
            'medium_risk_count': med_c,
            'low_risk_count': low_c,
            'execution_ms': metric.avg_latency_ms if metric else 18.4,
            'triggered_by': triggered_by,
            'platform': platform,
        },
    )


def populate_scenario_data(scenario: str, seed: int, state: SystemState, seed_initial_audit: bool = False):
    rng = random.Random(seed)
    now = timezone.now()

    is_normal = scenario == SystemState.SCENARIO_A
    zones_by_code = {z.zone_code: z for z in FacilityZone.objects.all()}
    ws_by_code = {w.workstation_code: w for w in Workstation.objects.all()}
    users_by_code = {}

    for row in SYNTHETIC_USERS_DATA:
        (
            code, anon, dept, role, zcode,
            b_log, b_file, b_dev, b_mail,
            c_log, c_file, c_dev, c_mail,
        ) = row
        if is_normal:
            cur_log = max(4, b_log + rng.randint(-2, 3))
            cur_file = max(8, b_file + rng.randint(-4, 6))
            cur_dev = max(0, b_dev + rng.randint(0, 1))
            cur_mail = max(6, b_mail + rng.randint(-3, 4))
        else:
            cur_log, cur_file, cur_dev, cur_mail = c_log, c_file, c_dev, c_mail

        mu, _ = MonitoredUser.objects.update_or_create(
            user_code=code,
            defaults={
                'anonymized_code': anon,
                'synthetic_department': dept,
                'synthetic_role': role,
                'home_zone': zones_by_code.get(zcode),
                'baseline_logon': b_log,
                'baseline_file': b_file,
                'baseline_device': b_dev,
                'baseline_email': b_mail,
                'current_logon': cur_log,
                'current_file': cur_file,
                'current_device': cur_dev,
                'current_email': cur_mail,
            },
        )
        users_by_code[code] = mu

    RiskEvent.objects.all().delete()
    ActivityLog.objects.all().delete()

    analyst_user = User.objects.filter(username='analyst').first()
    manager_user = User.objects.filter(username='manager').first()

    if is_normal:
        event_specs = [
            ('EV-110', 'U-015', 28, 26, 22, 14, 0.0, 'Logon', 'off_hours_logon', 1, 'ROUTINE MONITOR', 'Pending', 'anomaly_alert', 'Thu', 0,
             'Activity remains aligned with historical baseline inside authorized HCM Finance Wing (08:00-17:30). Minor morning schedule variance observed; illustrative anomaly score only, not a verdict.'),
            ('EV-109', 'U-034', 32, 34, 24, 16, 0.0, 'File', 'unusual_file_access', 2, 'ROUTINE MONITOR', 'Monitoring', 'anomaly_alert', 'Wed', 1,
             'Routine file synchronization during regular business hours within expected engineering project cadence. Illustrative score; not a verdict.'),
            ('EV-108', 'U-021', 21, 18, 15, 10, 0.0, 'Email', 'suspicious_email', 1, 'ROUTINE MONITOR', 'Closed', 'false_positive', 'Tue', 2,
             'Standard internal correspondence volume matching 30-day baseline profile. Illustrative score; not a verdict.'),
            ('EV-107', 'U-042', 31, 33, 25, 18, 0.0, 'Device', 'unrecognized_device', 1, 'ROUTINE MONITOR', 'Pending', 'anomaly_alert', 'Mon', 3,
             'Single authorized docking station connection during daytime shift. Illustrative score; not a verdict.'),
            ('EV-106', 'U-008', 24, 22, 19, 12, 0.0, 'Logon', 'off_hours_logon', 1, 'ROUTINE MONITOR', 'Monitoring', 'anomaly_alert', 'Fri', 4,
             'Routine VPN authentication from registered synthetic subnet during business hours. Illustrative score; not a verdict.'),
            ('EV-105', 'U-057', 29, 30, 21, 13, 0.0, 'Email', 'suspicious_email', 2, 'ROUTINE MONITOR', 'Pending', 'anomaly_alert', 'Thu', 5,
             'Normal document exchange with internal synthetic recipients. Illustrative score; not a verdict.'),
            ('EV-104', 'U-063', 23, 20, 18, 14, 0.0, 'File', 'activity_spike', 1, 'ROUTINE MONITOR', 'Closed', 'false_positive', 'Wed', 6,
             'Expected spreadsheet updates during standard working hours. Illustrative score; not a verdict.'),
            ('EV-103', 'U-019', 16, 15, 13, 10, 0.0, 'Logon', 'off_hours_logon', 1, 'ROUTINE MONITOR', 'Dismissed', 'false_positive', 'Tue', 2,
             'Consistent logon pattern with zero off-hours deviation. Illustrative score; not a verdict.'),
        ]
        # Generate deterministic baseline routine events for extended synthetic users (Low / Monitor: 10-35/100)
        day_cycle = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']
        channel_cycle = [
            ('Logon', 'off_hours_logon'),
            ('File', 'unusual_file_access'),
            ('Email', 'suspicious_email'),
            ('Device', 'activity_spike'),
        ]
        for idx, row in enumerate(SYNTHETIC_USERS_DATA[10:], start=1):
            u_code = row[0]
            mu_obj = users_by_code[u_code]
            exp = compute_explainability_signals(
                baseline_file=mu_obj.baseline_file,
                current_file=mu_obj.current_file,
                baseline_logon=mu_obj.baseline_logon,
                current_logon=mu_obj.current_logon,
                baseline_device=mu_obj.baseline_device,
                current_device=mu_obj.current_device,
                is_normal_scenario=True,
            )
            l_type, pat = channel_cycle[idx % len(channel_cycle)]
            event_specs.append((
                f'EV-{110 + idx}',
                u_code,
                exp.composite_score,
                exp.file_signal,
                exp.time_signal,
                exp.device_signal,
                0.0,
                l_type,
                pat,
                1,
                'ROUTINE MONITOR',
                'Monitoring' if idx % 3 == 0 else 'Closed',
                'false_positive' if idx % 3 != 0 else 'anomaly_alert',
                day_cycle[idx % len(day_cycle)],
                idx % 5,
                exp.summary_en,
            ))
    else:
        event_specs = [
            ('EV-210', 'U-015', 86, 88, 76, 45, 13.4, 'File', 'bulk_file_copy', 6, 'VERIFY CONTEXT', 'Pending', 'anomaly_alert', 'Thu', 0,
             'Off-hours remote logon at 02:15 AM (13.4 km outside authorized Finance Wing geofence) followed by bulk synthetic archive copy (142 files, 4.5x personal baseline) and removable USB attachment at 02:35 AM. Highlighted for human context verification; illustrative anomaly score only, not a verdict of misconduct.'),
            ('EV-211', 'U-042', 81, 84, 71, 62, 11.8, 'Device', 'unrecognized_device', 5, 'VERIFY CONTEXT', 'In Review', 'suspected_risk', 'Thu', 0,
             'Elevated repository export activity paired with an unscheduled removable storage mount after 11:40 PM outside R&D Lab geofence. Exceeds personal 30-day device baseline; requires analyst context verification and is not a verdict.'),
            ('EV-215', 'U-091', 77, 72, 69, 58, 14.2, 'Logon', 'off_hours_logon', 4, 'VERIFY CONTEXT', 'Pending', 'anomaly_alert', 'Fri', 0,
             'Repeated off-hours remote logon attempts across 4 synthetic servers exceeding normal admin baseline. Requires context verification; not a verdict.'),
            ('EV-212', 'U-008', 74, 65, 68, 54, 8.9, 'Email', 'suspicious_email', 4, 'VERIFY CONTEXT', 'Pending', 'anomaly_alert', 'Wed', 1,
             'Higher-than-usual outbound synthetic email attachments sent outside normal shift window. Flagged for context verification; illustrative score only, not a verdict.'),
            ('EV-213', 'U-057', 71, 61, 66, 38, 6.5, 'Email', 'suspicious_email', 6, 'VERIFY CONTEXT', 'Pending', 'anomaly_alert', 'Tue', 2,
             'Unusual spike in synthetic legal draft downloads and 6 external test-domain relay emails. Pending analyst context check; not a verdict.'),
            ('EV-209', 'U-034', 64, 67, 58, 42, 0.2, 'File', 'unusual_file_access', 3, 'REVIEW SIGNAL', 'Monitoring', 'anomaly_alert', 'Wed', 1,
             'Noticeable burst of synthetic design folder reads late evening compared to 5-day average. Recommended for routine check; illustrative score only, not a verdict.'),
            ('EV-214', 'U-063', 59, 51, 55, 60, 0.3, 'Device', 'unrecognized_device', 3, 'REVIEW SIGNAL', 'In Review', 'suspected_risk', 'Tue', 2,
             'Three synthetic USB mount events during non-standard hours with moderate file copy count. Context check advised; illustrative score only, not a verdict.'),
            ('EV-216', 'U-077', 53, 49, 44, 32, 0.1, 'File', 'activity_spike', 3, 'REVIEW SIGNAL', 'Monitoring', 'anomaly_alert', 'Mon', 3,
             'Mild upward surge in procurement folder access before quarter close. Worth monitoring; illustrative score only, not a verdict.'),
            ('EV-217', 'U-019', 36, 31, 29, 18, 0.0, 'Email', 'activity_spike', 2, 'ROUTINE MONITOR', 'Dismissed', 'false_positive', 'Fri', 6,
             'Standard synthetic ticket-response surge during product release; verified benign. Illustrative score; not a verdict.'),
            ('EV-208', 'U-021', 28, 24, 21, 16, 0.0, 'Logon', 'off_hours_logon', 1, 'ROUTINE MONITOR', 'Closed', 'false_positive', 'Mon', 4,
             'Behavior closely matches normal personal baseline with negligible deviation. Low priority routine monitoring; illustrative score, not a verdict.'),
        ]
        # Add deterministic low-risk baseline background events for extended users (realistic population distribution)
        day_cycle = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']
        channel_cycle = [
            ('Logon', 'off_hours_logon'),
            ('File', 'unusual_file_access'),
            ('Email', 'suspicious_email'),
            ('Device', 'activity_spike'),
        ]
        for idx, row in enumerate(SYNTHETIC_USERS_DATA[10:16], start=1):
            u_code = row[0]
            mu_obj = users_by_code[u_code]
            exp = compute_explainability_signals(
                baseline_file=mu_obj.baseline_file,
                current_file=mu_obj.current_file,
                baseline_logon=mu_obj.baseline_logon,
                current_logon=mu_obj.current_logon,
                baseline_device=mu_obj.baseline_device,
                current_device=mu_obj.current_device,
                is_normal_scenario=True,
            )
            l_type, pat = channel_cycle[idx % len(channel_cycle)]
            event_specs.append((
                f'EV-{217 + idx}',
                u_code,
                exp.composite_score,
                exp.file_signal,
                exp.time_signal,
                exp.device_signal,
                0.0,
                l_type,
                pat,
                1,
                'ROUTINE MONITOR',
                'Closed' if idx % 2 == 0 else 'Monitoring',
                'false_positive' if idx % 2 == 0 else 'anomaly_alert',
                day_cycle[idx % len(day_cycle)],
                idx % 5,
                exp.summary_en,
            ))

    events_by_id = {}
    for (
        ev_id, u_code, score, f_sig, t_sig, d_sig, sp_km, log_type,
        pattern, occ_cnt, status_label, case_status, classif, day_bucket, days_ago, summary,
    ) in event_specs:
        assignee = None
        if case_status in (RiskEvent.STATUS_IN_REVIEW, RiskEvent.STATUS_MONITORING, RiskEvent.STATUS_ESCALATED):
            assignee = analyst_user
        elif case_status in (RiskEvent.STATUS_CLOSED, RiskEvent.STATUS_DISMISSED):
            assignee = manager_user

        occ_time = now - timedelta(days=days_ago, hours=rng.randint(1, 6))
        ev = RiskEvent.objects.create(
            event_id=ev_id,
            monitored_user=users_by_code[u_code],
            scenario=scenario,
            base_score=score,
            file_signal=f_sig,
            time_signal=t_sig,
            device_signal=d_sig,
            spatial_deviation_km=sp_km,
            primary_log_type=log_type,
            anomaly_pattern=pattern,
            occurrence_count=occ_cnt,
            first_detected_at=occ_time - timedelta(hours=occ_cnt * 3),
            classification=classif,
            status_label=status_label,
            context_summary=summary,
            run_id=state.current_run_id,
            model_version=state.model_version,
            case_status=case_status,
            assigned_to=assignee,
            day_bucket=day_bucket,
            days_ago=days_ago,
            occurred_at=occ_time,
        )
        events_by_id[ev_id] = ev

    logs_to_create = []

    if not is_normal:
        u015 = users_by_code['U-015']
        ev210 = events_by_id['EV-210']
        u015_milestones = [
            (0, '02:15 AM', 'Logon', 'Logon', 'WS-015 (Kerberos Remote)', '203.162.44.99', 'Flagged', 82,
             'Off-hours logon from unverified external relay outside Finance geofence', 'High', True, True,
             'VPN-EXT-GW', 10.7769, 106.7009, 'Off-Campus District 1 Relay (Outside Geofence)', True, {
                 'workstation': 'VPN-EXT-GW', 'target_host': 'WS-015', 'auth_method': 'Kerberos-Synthetic',
                 'source_ip': '203.162.44.99', 'geofence_zone': 'OUTSIDE_AUTHORIZED_POLYGON',
                 'distance_from_home_zone_km': 13.4, 'baseline_hour_window': '08:00-18:00',
                 'hour_deviation_sigma': 3.8, 'dataset': 'CERT-Synthetic-B1',
             }),
            (0, '02:24 AM', 'File', 'File Copy', '\\\\filesrv-syn\\finance_archive\\Q4_consolidated.zip', '10.24.18.15', 'Flagged', 88,
             'Bulk file copy: 142 synthetic finance archive files copied to local staging', 'High', True, True,
             'WS-015', 10.8511, 106.7974, 'HCM Campus – Finance Wing (Remote Session)', False, {
                 'path': '\\\\filesrv-syn\\finance_archive\\Q4_consolidated_synthetic\\', 'files_copied': 142,
                 'total_size_mb': 486.4, 'baseline_daily_avg_files': 26, 'file_types': ['.xlsx', '.pdf', '.csv'],
             }),
            (0, '02:35 AM', 'Device', 'Device Connect', 'USB-SYN-8841 (412 MB)', '10.24.18.15', 'Flagged', 85,
             'Removable USB storage connected (Synthetic ID: USB-SYN-8841)', 'High', True, True,
             'WS-015', 10.8511, 106.7974, 'HCM Campus – Finance Wing', False, {
                 'device_id': 'USB-SYN-8841', 'vendor': 'SyntheticFlash Corp', 'mount_point': 'E:\\',
                 'bytes_written_mb': 412.0, 'policy_tag': 'Unscheduled-Removable-Media',
             }),
            (0, '02:48 AM', 'Email', 'Email Activity', 'summary_bundle_syn.zip -> example.test', '203.162.44.99', 'Flagged', 76,
             'External email with compressed synthetic archive sent to external test address', 'Medium', True, True,
             'VPN-EXT-GW', 10.7769, 106.7009, 'Off-Campus District 1 Relay (Outside Geofence)', True, {
                 'recipient': 'external.partner@example.test', 'attachment': 'summary_bundle_syn.zip',
                 'attachment_size_mb': 14.8, 'dlp_signal': 'Outbound-Zip-OffHours',
             }),
            (0, '08:10 AM', 'Logon', 'Logon', 'WS-015 Workstation', '10.24.18.15', 'Success', 12,
             'Standard morning workstation sign-in on WS-015', 'Low', False, False,
             'WS-015', 10.8511, 106.7974, 'HCM Campus – Finance Wing', False, {
                 'workstation': 'WS-015', 'auth_method': 'Kerberos-Synthetic', 'source_ip': '10.24.18.15',
             }),
            (0, '09:12 AM', 'File', 'File Access', 'budget_draft_syn.xlsx', '10.24.18.15', 'Success', 15,
             'Routine access to quarterly planning spreadsheet', 'Low', False, False,
             'WS-015', 10.8511, 106.7974, 'HCM Campus – Finance Wing', False, {
                 'path': '\\\\filesrv-syn\\finance_working\\budget_draft_syn.xlsx', 'files_accessed': 3,
             }),
            (0, '10:40 AM', 'Email', 'Email Activity', 'corp-synthetic.local (4 recipients)', '10.24.18.15', 'Success', 10,
             'Internal team status update email sent to 4 synthetic colleagues', 'Low', False, False,
             'WS-015', 10.8511, 106.7974, 'HCM Campus – Finance Wing', False, {
                 'recipients_count': 4, 'domain': 'corp-synthetic.local', 'attachment': None,
             }),
        ]
        for (
            days_ago, d_time, l_type, subtype, res_tgt, src_ip, res_stat, ev_score,
            summary, sev, anom, sens, ws_code, lat, lon, loc_lbl, out_geo, raw,
        ) in u015_milestones:
            logs_to_create.append(ActivityLog(
                monitored_user=u015,
                risk_event=ev210,
                workstation=ws_by_code.get(ws_code),
                scenario=scenario,
                timestamp=now - timedelta(days=days_ago, hours=rng.randint(1, 10), minutes=rng.randint(1, 55)),
                display_time=d_time,
                log_type=l_type,
                activity_subtype=subtype,
                resource_target=res_tgt,
                source_ip=src_ip,
                result_status=res_stat,
                event_risk_score=ev_score,
                action_summary=summary,
                severity=sev,
                is_anomalous=anom,
                sensitive_flag=sens,
                latitude=lat,
                longitude=lon,
                location_label=loc_lbl,
                is_outside_geofence=out_geo,
                days_ago=days_ago,
                raw_detail=raw,
            ))

        extra_cert_logs = [
            ('U-042', 'EV-211', 0, '11:42 PM', 'Logon', 'Logon', 'VPN-EXT-GW -> WS-042', '203.162.88.19', 'Flagged', 79,
             'Late-night VPN logon to synthetic build server outside R&D geofence', 'High', True, True,
             'VPN-EXT-GW', 10.7912, 106.6885, 'Off-Campus District 3 Tunnel (Outside Geofence)', True,
             {'workstation': 'WS-042', 'vpn_gateway': 'VPN-EXT-GW', 'source_ip': '203.162.88.19', 'distance_from_home_zone_km': 11.8}),
            ('U-042', 'EV-211', 0, '11:51 PM', 'File', 'File Copy', 'core_engine/archive_export.tar.gz', '10.24.23.42', 'Flagged', 83,
             'Large source repository archive exported (89 synthetic modules)', 'High', True, True,
             'WS-042', 10.8548, 106.8018, 'HCM Campus – R&D Secure Lab', False,
             {'path': '\\\\repos-syn\\core_engine\\archive_export.tar.gz', 'files_copied': 89, 'total_size_mb': 620.1}),
            ('U-042', 'EV-211', 0, '11:58 PM', 'Device', 'Device Connect', 'USB-SYN-4092 (590 MB)', '10.24.23.42', 'Flagged', 81,
             'Removable NVMe enclosure attached to WS-042', 'High', True, True,
             'WS-042', 10.8548, 106.8018, 'HCM Campus – R&D Secure Lab', False,
             {'device_id': 'USB-SYN-4092', 'mount_point': 'F:\\', 'bytes_written_mb': 590.0}),
            ('U-008', 'EV-212', 1, '09:55 PM', 'File', 'File Copy', 'synthetic_roster_2026.csv', '10.24.14.08', 'Flagged', 70,
             'Batch export of synthetic personnel roster spreadsheets', 'Medium', True, True,
             'WS-008', 10.8482, 106.7938, 'HCM Campus – Operations Building', False,
             {'path': '\\\\hr-syn\\rosters\\synthetic_roster_2026.csv', 'records_exported': 540}),
            ('U-008', 'EV-212', 1, '10:08 PM', 'Email', 'Email Activity', 'roster_copy_syn.zip -> example.test', '203.162.55.14', 'Flagged', 75,
             'Outbound synthetic roster attachment sent from off-campus network', 'High', True, True,
             'VPN-EXT-GW', 10.8015, 106.7112, 'Off-Campus Binh Thanh Relay (Outside Geofence)', True,
             {'recipient': 'personal.drop@example.test', 'attachment': 'roster_copy_syn.zip', 'attachment_size_mb': 8.2}),
            ('U-034', 'EV-209', 1, '08:30 PM', 'File', 'File Access', 'blueprints/proto_v3/ (58 files)', '10.24.22.34', 'Flagged', 64,
             'Repeated reads across synthetic R&D schematic folder', 'Medium', True, True,
             'WS-034', 10.8543, 106.8011, 'HCM Campus – R&D Secure Lab', False,
             {'path': '\\\\rnd-syn\\blueprints\\proto_v3\\', 'files_accessed': 58, 'baseline_daily_avg_files': 40}),
            ('U-034', 'EV-209', 1, '08:45 PM', 'Device', 'Device Connect', 'USB-SYN-3310 (24.5 MB)', '10.24.22.34', 'Flagged', 56,
             'USB diagnostic drive connected on WS-034', 'Medium', True, False,
             'WS-034', 10.8543, 106.8011, 'HCM Campus – R&D Secure Lab', False,
             {'device_id': 'USB-SYN-3310', 'mount_point': 'D:\\', 'bytes_written_mb': 24.5}),
            ('U-057', 'EV-213', 2, '07:45 PM', 'File', 'File Copy', 'contracts/synthetic_templates (37 files)', '10.24.19.57', 'Flagged', 68,
             'Downloaded 37 synthetic contract templates in 12 minutes', 'Medium', True, True,
             'WS-057', 10.8507, 106.7981, 'HCM Campus – Finance & Governance Wing', False,
             {'path': '\\\\legal-syn\\contracts\\synthetic_templates\\', 'files_copied': 37}),
            ('U-057', 'EV-213', 2, '08:02 PM', 'Email', 'Email Activity', '6 PDF attachments -> counsel.ext', '203.162.71.30', 'Flagged', 73,
             'Sent 6 consecutive emails with PDF attachments to external test domain', 'High', True, True,
             'VPN-EXT-GW', 10.8120, 106.7340, 'Off-Campus Thao Dien Relay (Outside Geofence)', True,
             {'recipient': 'counsel.ext@example.test', 'emails_sent': 6, 'total_mb': 19.4}),
            ('U-063', 'EV-214', 2, '09:15 PM', 'Device', 'Device Connect', 'USB-SYN-6612 (95.3 MB)', '10.24.15.63', 'Flagged', 59,
             'Three short-duration USB storage mounts on WS-063', 'Medium', True, True,
             'WS-063', 10.8474, 106.7950, 'HCM Campus – Operations Building', False,
             {'device_id': 'USB-SYN-6612', 'mount_count': 3, 'bytes_written_mb': 95.3}),
            ('U-091', 'EV-215', 0, '01:18 AM', 'Logon', 'Logon', 'SRV-SYN-01..07 (4 sessions)', '203.162.90.12', 'Flagged', 78,
             'Multiple off-hours privileged logon sessions from external subnet', 'High', True, True,
             'VPN-EXT-GW', 10.7626, 106.6822, 'Off-Campus District 5 Subnet (Outside Geofence)', True,
             {'hosts': ['SRV-SYN-01', 'SRV-SYN-02', 'SRV-SYN-04', 'SRV-SYN-07'], 'session_count': 4}),
            ('U-091', 'EV-215', 0, '01:32 AM', 'File', 'File Access', 'backup-syn/configs/nightly/', '10.24.01.10', 'Flagged', 69,
             'Accessed synthetic configuration backups outside maintenance window', 'Medium', True, True,
             'SRV-SYN-01', 10.8521, 106.7936, 'HCM Campus – Core Server Vault', False,
             {'path': '\\\\backup-syn\\configs\\nightly\\', 'files_accessed': 28}),
            ('U-077', 'EV-216', 3, '06:20 PM', 'File', 'File Copy', 'vendors/pricing_2026_syn.xlsx', '10.24.18.77', 'Flagged', 53,
             'Exported synthetic supplier pricing tables', 'Medium', True, False,
             'WS-077', 10.8515, 106.7969, 'HCM Campus – Finance Wing', False,
             {'path': '\\\\proc-syn\\vendors\\pricing_2026_syn.xlsx', 'files_copied': 14}),
        ]
        for (
            u_code, ev_id, days_ago, d_time, l_type, subtype, res_tgt, src_ip, res_stat, ev_score,
            summary, sev, anom, sens, ws_code, lat, lon, loc_lbl, out_geo, raw,
        ) in extra_cert_logs:
            logs_to_create.append(ActivityLog(
                monitored_user=users_by_code[u_code],
                risk_event=events_by_id[ev_id],
                workstation=ws_by_code.get(ws_code),
                scenario=scenario,
                timestamp=now - timedelta(days=days_ago, hours=rng.randint(1, 12), minutes=rng.randint(1, 55)),
                display_time=d_time,
                log_type=l_type,
                activity_subtype=subtype,
                resource_target=res_tgt,
                source_ip=src_ip,
                result_status=res_stat,
                event_risk_score=ev_score,
                action_summary=summary,
                severity=sev,
                is_anomalous=anom,
                sensitive_flag=sens,
                latitude=lat,
                longitude=lon,
                location_label=loc_lbl,
                is_outside_geofence=out_geo,
                days_ago=days_ago,
                raw_detail=raw,
            ))

    routine_templates = [
        ('Logon', 'Logon', 'SSO Corporate Portal', 'Routine daytime workstation logon', {'auth_method': 'SSO-Synthetic', 'status': 'Success'}),
        ('File', 'File Access', 'team_docs/weekly_report_syn.docx', 'Standard read/update on department shared workspace', {'path': '\\\\filesrv-syn\\team_docs\\report_syn.docx', 'files_accessed': 4}),
        ('File', 'File Copy', 'project_notes/template_syn.xlsx', 'Routine template copy within shared folder', {'path': '\\\\filesrv-syn\\project_notes\\template_syn.xlsx', 'files_copied': 2}),
        ('Device', 'Device Connect', 'HID-Dock-Station', 'Authorized docking station / headset enumeration', {'device_class': 'HID-Dock-Synthetic', 'bytes_written_mb': 0}),
        ('Email', 'Email Activity', 'corp-synthetic.local', 'Routine internal workflow email exchange', {'domain': 'corp-synthetic.local', 'attachments': 0}),
    ]
    event_list = list(events_by_id.values())
    # Generate 150 deterministic routine business-hours logs (08:00-17:30) across all 25 users & 4 channels
    for idx in range(150):
        mu = users_by_code[SYNTHETIC_USERS_DATA[idx % len(SYNTHETIC_USERS_DATA)][0]]
        l_type, subtype, res_tgt, summary, raw_base = routine_templates[idx % len(routine_templates)]
        days_ago = idx % 7
        hour = 8 + (idx % 9)  # 08:00 - 16:xx (within 08:00-17:30 business hours)
        minute = (idx * 7) % 60
        ampm = 'AM' if hour < 12 else 'PM'
        h12 = hour if hour <= 12 else hour - 12
        d_time = f'{h12:02d}:{minute:02d} {ampm}'
        matched_event = next((e for e in event_list if e.monitored_user_id == mu.id), None)
        ws_key = f'WS-{mu.user_code.split("-")[1]}'
        ws_obj = ws_by_code.get(ws_key) or ws_by_code.get('WS-015')
        raw = dict(raw_base)
        raw['workstation'] = ws_obj.workstation_code if ws_obj else ws_key
        raw['synthetic_record_id'] = f'LOG-{1000 + idx}'
        raw['seed'] = seed
        logs_to_create.append(ActivityLog(
            monitored_user=mu,
            risk_event=matched_event,
            workstation=ws_obj,
            scenario=scenario,
            timestamp=now - timedelta(days=days_ago, hours=rng.randint(1, 16), minutes=minute),
            display_time=d_time,
            log_type=l_type,
            activity_subtype=subtype,
            resource_target=res_tgt,
            source_ip=ws_obj.ip_address if ws_obj else '10.24.18.15',
            result_status='Success',
            event_risk_score=10 + (idx % 16),
            action_summary=f'{summary} ({mu.synthetic_department})',
            severity='Low',
            is_anomalous=False,
            sensitive_flag=False,
            latitude=ws_obj.latitude if ws_obj else 10.8506,
            longitude=ws_obj.longitude if ws_obj else 106.7972,
            location_label=ws_obj.facility_zone.zone_name if (ws_obj and ws_obj.facility_zone) else 'HCM Campus',
            is_outside_geofence=False,
            days_ago=days_ago,
            raw_detail=raw,
        ))

    ActivityLog.objects.bulk_create(logs_to_create)
    record_simulation_run(state, triggered_by='seed_engine', platform='Web')

    if seed_initial_audit and not AuditLog.objects.exists():
        admin_user = User.objects.filter(username='admin').first()
        initial_audits = [
            (now - timedelta(hours=18), 'SYSTEM', '-', admin_user, 'admin', 'admin', 'Replay Run',
             'Initialized CERT Scenario B1 PostGIS sandbox with deterministic seed 42.', AuditLog.PLATFORM_WEB, 120),
            (now - timedelta(hours=9), 'EV-211', 'U-042', analyst_user, 'analyst', 'analyst', 'Open Review',
             'Off-hours repository archive export outside R&D geofence followed by removable storage mount; opened verification ticket.', AuditLog.PLATFORM_MOBILE, 510),
            (now - timedelta(hours=6), 'EV-209', 'U-034', analyst_user, 'analyst', 'analyst', 'Keep Monitoring',
             'Late-evening schematic access inside authorized R&D lab matches sprint deadline; keeping under 5-day observation.', AuditLog.PLATFORM_WEB, 380),
            (now - timedelta(hours=3), 'EV-208', 'U-021', manager_user, 'manager', 'manager', 'Close Case',
             'Confirmed baseline routine activity inside Operations zone with zero external transfer indicators; case closed.', AuditLog.PLATFORM_WEB, 290),
            (now - timedelta(hours=1), 'EV-214', 'U-063', analyst_user, 'analyst', 'analyst', 'Open Review',
             'Verified repeated late USB mount alerts via mobile triage; escalated for hardware inventory check.', AuditLog.PLATFORM_MOBILE, 440),
        ]
        for ts, ev_id, u_code, rev, rev_name, rev_role, action, note, plat, h_sec in initial_audits:
            AuditLog.objects.create(
                timestamp=ts,
                event_id=ev_id,
                monitored_user_code=u_code,
                reviewer=rev,
                reviewer_username=rev_name,
                reviewer_role=rev_role,
                action=action,
                reason_note=note,
                platform=plat,
                run_id=state.current_run_id,
                model_version=state.model_version,
                handling_seconds=h_sec,
            )


def build_trend_series(events_with_scores: list[dict], window_days: int, scenario: str) -> list[dict]:
    if window_days == 1:
        labels = ['00:00', '04:00', '08:00', '12:00', '16:00', '20:00']
        high_cnt = sum(1 for e in events_with_scores if e['risk'] == 'High')
        med_cnt = sum(1 for e in events_with_scores if e['risk'] == 'Medium')
        base = [max(1, high_cnt + 2), max(1, high_cnt), 1, 2, max(1, med_cnt), max(1, high_cnt + med_cnt)] if scenario == SystemState.SCENARIO_B1 else [0, 1, 1, 2, 1, 0]
        return [{'label': lbl, 'deviations': val, 'high_alerts': max(0, val - 1), 'normal_ops': 18 + idx * 4} for idx, (lbl, val) in enumerate(zip(labels, base))]

    if window_days == 7:
        day_labels = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri']
        weights = [1, 1, 2, 3, 4, 6, 4] if scenario == SystemState.SCENARIO_B1 else [0, 1, 1, 2, 1, 2, 1]
    else:
        day_labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']
        weights = [2, 4, 5, 8, 6] if scenario == SystemState.SCENARIO_B1 else [1, 2, 1, 2, 1]

    alert_total = sum(1 for e in events_with_scores if e['risk'] in ('High', 'Medium'))
    high_total = sum(1 for e in events_with_scores if e['risk'] == 'High')
    scale = max(0.5, (alert_total + high_total) / 8.0)

    series = []
    for idx, (lbl, w) in enumerate(zip(day_labels, weights)):
        count = max(0, round(w * scale))
        day_high = sum(1 for e in events_with_scores if e['day_bucket'] == lbl and e['risk'] == 'High')
        series.append({
            'label': lbl,
            'deviations': max(count, day_high),
            'high_alerts': day_high,
            'normal_ops': 42 + (idx % 4) * 9,
        })
    return series
