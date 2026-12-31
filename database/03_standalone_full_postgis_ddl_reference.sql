-- =============================================================================
-- ĐỀ TÀI A05: DATAWATCH – INSIDER RISK MONITORING DSS
-- Script 03: BẢN ĐẶC TẢ DDL ĐỘC LẬP ĐẦY ĐỦ (STANDALONE FULL POSTGIS SCHEMA)
-- Dùng để tham chiếu thiết kế CSDL, chấm đồ án hoặc dựng độc lập trên PostgreSQL/PostGIS
-- =============================================================================

/*
  Danh sách 12 bảng cốt lõi của hệ thống DataWatch (dùng chung cho Web & Mobile):
  1.  dashboard_userprofile       : Hồ sơ tài khoản hệ thống & phân quyền 4 vai trò RBAC
  2.  dashboard_datasetversion    : Quản lý phiên bản dữ liệu nguồn (Parquet/CSV/CERT) & SHA-256
  3.  dashboard_etlqualitycheck   : Kết quả kiểm tra chất lượng dữ liệu ETL & kiểm định SRID 4326
  4.  dashboard_facilityzone      : Vùng không gian cơ sở hợp lệ PostGIS GEOMETRY(Polygon, 4326)
  5.  dashboard_workstation       : Danh mục máy trạm / cổng VPN PostGIS GEOMETRY(Point, 4326)
  6.  dashboard_modelmetric       : Danh mục mô hình ML & chỉ số thực nghiệm (PR-AUC, Recall, Latency)
  7.  dashboard_systemstate       : Cấu hình phiên hoạt động đồng bộ tức thời Web – Mobile
  8.  dashboard_simulationrun     : Nhật ký các lần chạy Replay / What-if đa seed & độ trễ thực thi
  9.  dashboard_monitoreduser     : Hồ sơ baseline 4 kênh hành vi của tài khoản giả lập (U-015...)
  10. dashboard_riskevent         : Sự kiện cảnh báo, điểm 0-100, 3 tín hiệu giải thích & vòng đời Case
  11. dashboard_activitylog       : Nhật ký chi tiết 4 kênh + JSONB raw_detail + PostGIS Point(4326)
  12. dashboard_auditlog          : Sổ cái kiểm toán BẤT BIẾN (Web/Mobile) có Trigger chặn sửa/xóa
*/

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS postgis_topology;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Bảng tham chiếu cho triển khai độc lập không qua Django (nếu chưa có bảng auth_user):
CREATE TABLE IF NOT EXISTS auth_user (
    id SERIAL PRIMARY KEY,
    username VARCHAR(150) UNIQUE NOT NULL,
    password VARCHAR(128) NOT NULL,
    email VARCHAR(254) DEFAULT '',
    is_staff BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_superuser BOOLEAN NOT NULL DEFAULT FALSE,
    last_login TIMESTAMPTZ,
    date_joined TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dashboard_userprofile (
    id BIGSERIAL PRIMARY KEY,
    user_id INTEGER UNIQUE NOT NULL REFERENCES auth_user(id) ON DELETE CASCADE,
    role VARCHAR(20) NOT NULL DEFAULT 'viewer'
        CHECK (role IN ('admin', 'analyst', 'manager', 'viewer')),
    display_name VARCHAR(120) NOT NULL DEFAULT '',
    department VARCHAR(100) NOT NULL DEFAULT 'Security Operations',
    is_locked BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dashboard_datasetversion (
    id BIGSERIAL PRIMARY KEY,
    version_code VARCHAR(48) UNIQUE NOT NULL,
    name VARCHAR(120) NOT NULL,
    source_format VARCHAR(32) NOT NULL DEFAULT 'Parquet / CSV',
    storage_uri VARCHAR(255) NOT NULL,
    record_count INTEGER NOT NULL DEFAULT 0,
    sha256_checksum VARCHAR(64) NOT NULL,
    is_anonymized BOOLEAN NOT NULL DEFAULT TRUE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    ingested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    notes TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS dashboard_etlqualitycheck (
    id BIGSERIAL PRIMARY KEY,
    dataset_version_id BIGINT NOT NULL REFERENCES dashboard_datasetversion(id) ON DELETE CASCADE,
    check_name VARCHAR(80) NOT NULL,
    rule_expression VARCHAR(255) NOT NULL,
    records_checked INTEGER NOT NULL DEFAULT 0,
    records_failed INTEGER NOT NULL DEFAULT 0,
    pass_rate DOUBLE PRECISION NOT NULL DEFAULT 100.0 CHECK (pass_rate BETWEEN 0.0 AND 100.0),
    status VARCHAR(16) NOT NULL DEFAULT 'PASSED' CHECK (status IN ('PASSED', 'WARNING', 'FAILED')),
    checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dashboard_facilityzone (
    id BIGSERIAL PRIMARY KEY,
    zone_code VARCHAR(32) UNIQUE NOT NULL,
    zone_name VARCHAR(120) NOT NULL,
    zone_type VARCHAR(48) NOT NULL DEFAULT 'Corporate Facility',
    security_tier VARCHAR(32) NOT NULL DEFAULT 'Restricted',
    center_lat DOUBLE PRECISION NOT NULL DEFAULT 10.8506,
    center_lon DOUBLE PRECISION NOT NULL DEFAULT 106.7972,
    wkt_polygon TEXT NOT NULL,
    is_authorized_zone BOOLEAN NOT NULL DEFAULT TRUE,
    geom geometry(Polygon, 4326)
);

CREATE TABLE IF NOT EXISTS dashboard_workstation (
    id BIGSERIAL PRIMARY KEY,
    workstation_code VARCHAR(32) UNIQUE NOT NULL,
    hostname VARCHAR(80) NOT NULL,
    device_type VARCHAR(32) NOT NULL DEFAULT 'Workstation',
    ip_address VARCHAR(45) NOT NULL,
    facility_zone_id BIGINT REFERENCES dashboard_facilityzone(id) ON DELETE SET NULL,
    latitude DOUBLE PRECISION NOT NULL,
    longitude DOUBLE PRECISION NOT NULL,
    geom geometry(Point, 4326)
);

CREATE TABLE IF NOT EXISTS dashboard_modelmetric (
    id BIGSERIAL PRIMARY KEY,
    model_key VARCHAR(32) UNIQUE NOT NULL,
    display_name VARCHAR(80) NOT NULL,
    version VARCHAR(40) NOT NULL,
    description TEXT NOT NULL,
    pr_auc DOUBLE PRECISION NOT NULL,
    event_recall DOUBLE PRECISION NOT NULL,
    false_alerts_per_user_day DOUBLE PRECISION NOT NULL,
    avg_latency_ms DOUBLE PRECISION NOT NULL,
    score_offset INTEGER NOT NULL DEFAULT 0,
    is_experimental BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE IF NOT EXISTS dashboard_systemstate (
    id BIGSERIAL PRIMARY KEY,
    active_scenario VARCHAR(32) NOT NULL DEFAULT 'scenario_b1',
    active_model VARCHAR(32) NOT NULL DEFAULT 'demo_rule_v1',
    model_version VARCHAR(64) NOT NULL DEFAULT 'demo-rule-v1.0',
    threshold INTEGER NOT NULL DEFAULT 70 CHECK (threshold BETWEEN 50 AND 90),
    window_days INTEGER NOT NULL DEFAULT 5 CHECK (window_days IN (1, 5, 7)),
    seed INTEGER NOT NULL DEFAULT 42,
    current_run_id VARCHAR(40) NOT NULL DEFAULT 'RUN-2026-001',
    run_counter INTEGER NOT NULL DEFAULT 1,
    total_synthetic_users INTEGER NOT NULL DEFAULT 120,
    admin_raw_log_restricted BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dashboard_simulationrun (
    id BIGSERIAL PRIMARY KEY,
    run_id VARCHAR(40) UNIQUE NOT NULL,
    dataset_version_id BIGINT REFERENCES dashboard_datasetversion(id) ON DELETE SET NULL,
    scenario VARCHAR(32) NOT NULL,
    model_version VARCHAR(64) NOT NULL,
    seed INTEGER NOT NULL,
    threshold INTEGER NOT NULL,
    window_days INTEGER NOT NULL,
    high_risk_count INTEGER NOT NULL DEFAULT 0,
    medium_risk_count INTEGER NOT NULL DEFAULT 0,
    low_risk_count INTEGER NOT NULL DEFAULT 0,
    execution_ms DOUBLE PRECISION NOT NULL DEFAULT 18.4,
    triggered_by VARCHAR(80) NOT NULL DEFAULT 'system',
    platform VARCHAR(16) NOT NULL DEFAULT 'Web',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dashboard_monitoreduser (
    id BIGSERIAL PRIMARY KEY,
    user_code VARCHAR(20) UNIQUE NOT NULL,
    anonymized_code VARCHAR(20) NOT NULL,
    synthetic_department VARCHAR(64) NOT NULL,
    synthetic_role VARCHAR(64) NOT NULL,
    home_zone_id BIGINT REFERENCES dashboard_facilityzone(id) ON DELETE SET NULL,
    baseline_logon INTEGER NOT NULL DEFAULT 12,
    baseline_file INTEGER NOT NULL DEFAULT 28,
    baseline_device INTEGER NOT NULL DEFAULT 2,
    baseline_email INTEGER NOT NULL DEFAULT 18,
    current_logon INTEGER NOT NULL DEFAULT 14,
    current_file INTEGER NOT NULL DEFAULT 32,
    current_device INTEGER NOT NULL DEFAULT 2,
    current_email INTEGER NOT NULL DEFAULT 20
);

CREATE TABLE IF NOT EXISTS dashboard_riskevent (
    id BIGSERIAL PRIMARY KEY,
    event_id VARCHAR(24) UNIQUE NOT NULL,
    monitored_user_id BIGINT NOT NULL REFERENCES dashboard_monitoreduser(id) ON DELETE CASCADE,
    scenario VARCHAR(32) NOT NULL DEFAULT 'scenario_b1',
    base_score INTEGER NOT NULL DEFAULT 0 CHECK (base_score BETWEEN 0 AND 100),
    file_signal INTEGER NOT NULL DEFAULT 0,
    time_signal INTEGER NOT NULL DEFAULT 0,
    device_signal INTEGER NOT NULL DEFAULT 0,
    spatial_deviation_km DOUBLE PRECISION NOT NULL DEFAULT 0.0,
    primary_log_type VARCHAR(20) NOT NULL CHECK (primary_log_type IN ('Logon', 'File', 'Device', 'Email')),
    status_label VARCHAR(40) NOT NULL DEFAULT 'VERIFY CONTEXT',
    context_summary TEXT NOT NULL,
    run_id VARCHAR(40) NOT NULL,
    model_version VARCHAR(64) NOT NULL,
    case_status VARCHAR(24) NOT NULL DEFAULT 'Pending'
        CHECK (case_status IN ('Pending', 'In Review', 'Monitoring', 'Closed')),
    assigned_to_id INTEGER REFERENCES auth_user(id) ON DELETE SET NULL,
    day_bucket VARCHAR(12) NOT NULL DEFAULT 'Thu',
    days_ago INTEGER NOT NULL DEFAULT 0,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dashboard_activitylog (
    id BIGSERIAL PRIMARY KEY,
    monitored_user_id BIGINT NOT NULL REFERENCES dashboard_monitoreduser(id) ON DELETE CASCADE,
    risk_event_id BIGINT REFERENCES dashboard_riskevent(id) ON DELETE SET NULL,
    workstation_id BIGINT REFERENCES dashboard_workstation(id) ON DELETE SET NULL,
    scenario VARCHAR(32) NOT NULL DEFAULT 'scenario_b1',
    timestamp TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    display_time VARCHAR(24) NOT NULL,
    log_type VARCHAR(20) NOT NULL CHECK (log_type IN ('Logon', 'File', 'Device', 'Email')),
    action_summary VARCHAR(255) NOT NULL,
    severity VARCHAR(16) NOT NULL DEFAULT 'Low' CHECK (severity IN ('High', 'Medium', 'Low')),
    is_anomalous BOOLEAN NOT NULL DEFAULT FALSE,
    sensitive_flag BOOLEAN NOT NULL DEFAULT FALSE,
    latitude DOUBLE PRECISION NOT NULL,
    longitude DOUBLE PRECISION NOT NULL,
    location_label VARCHAR(100) NOT NULL,
    is_outside_geofence BOOLEAN NOT NULL DEFAULT FALSE,
    days_ago INTEGER NOT NULL DEFAULT 0,
    raw_detail JSONB NOT NULL DEFAULT '{}'::jsonb,
    geom_point geometry(Point, 4326)
);

CREATE TABLE IF NOT EXISTS dashboard_auditlog (
    id BIGSERIAL PRIMARY KEY,
    timestamp TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    event_id VARCHAR(32) NOT NULL DEFAULT 'SYSTEM',
    monitored_user_code VARCHAR(32) NOT NULL DEFAULT '-',
    reviewer_id INTEGER REFERENCES auth_user(id) ON DELETE SET NULL,
    reviewer_username VARCHAR(150) NOT NULL,
    reviewer_role VARCHAR(32) NOT NULL,
    action VARCHAR(64) NOT NULL,
    reason_note TEXT NOT NULL,
    platform VARCHAR(16) NOT NULL DEFAULT 'Web' CHECK (platform IN ('Web', 'Mobile')),
    run_id VARCHAR(40) NOT NULL,
    model_version VARCHAR(64) NOT NULL,
    handling_seconds INTEGER NOT NULL DEFAULT 420
);

