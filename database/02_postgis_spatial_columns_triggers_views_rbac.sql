-- =============================================================================
-- ĐỀ TÀI A05: DATAWATCH – INSIDER RISK MONITORING DSS
-- Script 02: PostGIS Geometry Columns, Spatial Indexes (GIST), JSONB Index (GIN),
--            Spatial Geofence Triggers, Immutable Audit Trigger, Views & DB RBAC
-- Database : a05_datawatch_db (PostgreSQL 17 + PostGIS 3.7)
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS postgis_topology;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- -----------------------------------------------------------------------------
-- 1. NATIVE POSTGIS GEOMETRY COLUMNS (EPSG:4326 - WGS84)
-- -----------------------------------------------------------------------------
ALTER TABLE dashboard_facilityzone
    ADD COLUMN IF NOT EXISTS geom geometry(Polygon, 4326);

ALTER TABLE dashboard_workstation
    ADD COLUMN IF NOT EXISTS geom geometry(Point, 4326);

ALTER TABLE dashboard_activitylog
    ADD COLUMN IF NOT EXISTS geom_point geometry(Point, 4326);

-- Backfill geometry values for existing rows
UPDATE dashboard_facilityzone
SET geom = ST_GeomFromText(wkt_polygon, 4326)
WHERE wkt_polygon IS NOT NULL AND wkt_polygon <> '' AND geom IS NULL;

UPDATE dashboard_workstation
SET geom = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)
WHERE longitude IS NOT NULL AND latitude IS NOT NULL AND geom IS NULL;

UPDATE dashboard_activitylog
SET geom_point = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)
WHERE longitude IS NOT NULL AND latitude IS NOT NULL AND geom_point IS NULL;

-- -----------------------------------------------------------------------------
-- 2. SPATIAL (GIST), JSONB (GIN) & COMPOSITE INDEXES
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_facilityzone_geom_gist
    ON dashboard_facilityzone USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_workstation_geom_gist
    ON dashboard_workstation USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_activitylog_geom_gist
    ON dashboard_activitylog USING GIST (geom_point);

CREATE INDEX IF NOT EXISTS idx_activitylog_raw_detail_gin
    ON dashboard_activitylog USING GIN (raw_detail);

CREATE INDEX IF NOT EXISTS idx_riskevent_scenario_score
    ON dashboard_riskevent (scenario, base_score DESC);

CREATE INDEX IF NOT EXISTS idx_auditlog_platform_timestamp
    ON dashboard_auditlog (platform, timestamp DESC);

-- -----------------------------------------------------------------------------
-- 3. DATA INTEGRITY CHECK CONSTRAINTS
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_riskevent_score_range'
    ) THEN
        ALTER TABLE dashboard_riskevent
            ADD CONSTRAINT chk_riskevent_score_range
            CHECK (base_score >= 0 AND base_score <= 100);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_systemstate_threshold_range'
    ) THEN
        ALTER TABLE dashboard_systemstate
            ADD CONSTRAINT chk_systemstate_threshold_range
            CHECK (threshold >= 50 AND threshold <= 90);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_etl_pass_rate_range'
    ) THEN
        ALTER TABLE dashboard_etlqualitycheck
            ADD CONSTRAINT chk_etl_pass_rate_range
            CHECK (pass_rate >= 0.0 AND pass_rate <= 100.0);
    END IF;
END $$;

-- -----------------------------------------------------------------------------
-- 4. POSTGIS SPATIAL TRIGGERS (AUTO-SYNC WKT/LAT-LON -> GEOMETRY & GEOFENCE)
-- -----------------------------------------------------------------------------

-- 4.1 FacilityZone: Auto-build Polygon(4326) from wkt_polygon and update centroid
CREATE OR REPLACE FUNCTION fn_sync_facilityzone_geom()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.wkt_polygon IS NOT NULL AND NEW.wkt_polygon <> '' THEN
        NEW.geom := ST_GeomFromText(NEW.wkt_polygon, 4326);
        IF NOT ST_IsValid(NEW.geom) THEN
            NEW.geom := ST_MakeValid(NEW.geom);
        END IF;
        NEW.center_lon := ST_X(ST_Centroid(NEW.geom));
        NEW.center_lat := ST_Y(ST_Centroid(NEW.geom));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_sync_facilityzone_geom ON dashboard_facilityzone;
CREATE TRIGGER trg_sync_facilityzone_geom
BEFORE INSERT OR UPDATE ON dashboard_facilityzone
FOR EACH ROW EXECUTE FUNCTION fn_sync_facilityzone_geom();

-- 4.2 Workstation: Auto-build Point(4326) from (longitude, latitude)
CREATE OR REPLACE FUNCTION fn_sync_workstation_geom()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.longitude IS NOT NULL AND NEW.latitude IS NOT NULL THEN
        NEW.geom := ST_SetSRID(ST_MakePoint(NEW.longitude, NEW.latitude), 4326);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_sync_workstation_geom ON dashboard_workstation;
CREATE TRIGGER trg_sync_workstation_geom
BEFORE INSERT OR UPDATE ON dashboard_workstation
FOR EACH ROW EXECUTE FUNCTION fn_sync_workstation_geom();

-- 4.3 ActivityLog: Auto-build Point(4326) & evaluate ST_Contains against authorized zones
CREATE OR REPLACE FUNCTION fn_sync_activitylog_postgis()
RETURNS TRIGGER AS $$
DECLARE
    inside_authorized BOOLEAN;
BEGIN
    IF NEW.longitude IS NOT NULL AND NEW.latitude IS NOT NULL THEN
        NEW.geom_point := ST_SetSRID(ST_MakePoint(NEW.longitude, NEW.latitude), 4326);
        IF EXISTS (SELECT 1 FROM dashboard_facilityzone WHERE is_authorized_zone = TRUE AND geom IS NOT NULL) THEN
            SELECT EXISTS (
                SELECT 1
                FROM dashboard_facilityzone z
                WHERE z.is_authorized_zone = TRUE
                  AND z.geom IS NOT NULL
                  AND ST_Contains(z.geom, NEW.geom_point)
            ) INTO inside_authorized;
            NEW.is_outside_geofence := NOT inside_authorized;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_sync_activitylog_postgis ON dashboard_activitylog;
CREATE TRIGGER trg_sync_activitylog_postgis
BEFORE INSERT OR UPDATE ON dashboard_activitylog
FOR EACH ROW EXECUTE FUNCTION fn_sync_activitylog_postgis();

-- -----------------------------------------------------------------------------
-- 5. IMMUTABLE AUDIT TRAIL TRIGGER (BLOCKS ANY SQL UPDATE OR DELETE)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_prevent_auditlog_mutation()
RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'Security Policy Violation: dashboard_auditlog is an immutable append-only ledger. % is prohibited.', TG_OP;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_prevent_auditlog_mutation ON dashboard_auditlog;
CREATE TRIGGER trg_prevent_auditlog_mutation
BEFORE UPDATE OR DELETE ON dashboard_auditlog
FOR EACH ROW EXECUTE FUNCTION fn_prevent_auditlog_mutation();

-- -----------------------------------------------------------------------------
-- 6. ANALYTICAL & POSTGIS SPATIAL VIEWS (SHARED WEB & MOBILE DSS)
-- -----------------------------------------------------------------------------

-- 6.1 PostGIS Geofence Breach & Spatial Distance View (GeoJSON Ready)
CREATE OR REPLACE VIEW vw_postgis_geofence_anomalies AS
SELECT
    al.id AS log_id,
    al.timestamp,
    al.display_time,
    al.scenario,
    mu.user_code,
    mu.anonymized_code,
    mu.synthetic_department,
    re.event_id,
    al.log_type,
    al.severity,
    al.is_anomalous,
    al.is_outside_geofence,
    al.location_label,
    hz.zone_code AS home_zone_code,
    hz.zone_name AS home_zone_name,
    CASE
        WHEN hz.geom IS NOT NULL AND al.geom_point IS NOT NULL
        THEN ROUND((ST_DistanceSphere(al.geom_point, ST_Centroid(hz.geom)) / 1000.0)::numeric, 2)
        ELSE 0.0
    END AS distance_from_home_km,
    CASE
        WHEN hz.geom IS NOT NULL AND al.geom_point IS NOT NULL
        THEN ST_Contains(hz.geom, al.geom_point)
        ELSE TRUE
    END AS inside_home_polygon,
    al.latitude,
    al.longitude,
    ST_AsGeoJSON(al.geom_point)::jsonb AS geojson_point,
    al.geom_point
FROM dashboard_activitylog al
JOIN dashboard_monitoreduser mu ON mu.id = al.monitored_user_id
LEFT JOIN dashboard_facilityzone hz ON hz.id = mu.home_zone_id
LEFT JOIN dashboard_riskevent re ON re.id = al.risk_event_id;

-- 6.2 PostGIS Consecutive Logon Spatial Jump / Impossible Travel View
CREATE OR REPLACE VIEW vw_postgis_spatial_jumps AS
WITH ordered_logs AS (
    SELECT
        al.id AS log_id,
        mu.user_code,
        al.log_type,
        al.timestamp,
        al.location_label,
        al.geom_point,
        LAG(al.geom_point) OVER (PARTITION BY al.monitored_user_id ORDER BY al.timestamp) AS prev_geom,
        LAG(al.timestamp) OVER (PARTITION BY al.monitored_user_id ORDER BY al.timestamp) AS prev_timestamp,
        LAG(al.location_label) OVER (PARTITION BY al.monitored_user_id ORDER BY al.timestamp) AS prev_location
    FROM dashboard_activitylog al
    JOIN dashboard_monitoreduser mu ON mu.id = al.monitored_user_id
    WHERE al.geom_point IS NOT NULL
)
SELECT
    log_id,
    user_code,
    log_type,
    timestamp,
    prev_location,
    location_label AS current_location,
    ROUND((ST_DistanceSphere(prev_geom, geom_point) / 1000.0)::numeric, 2) AS jump_distance_km,
    ROUND((EXTRACT(EPOCH FROM (timestamp - prev_timestamp)) / 60.0)::numeric, 1) AS elapsed_minutes
FROM ordered_logs
WHERE prev_geom IS NOT NULL
  AND ST_DistanceSphere(prev_geom, geom_point) > 500;

-- 6.3 Executive Overview KPI Summary View (Safe for Anonymized Viewer)
CREATE OR REPLACE VIEW vw_risk_overview_dashboard AS
SELECT
    re.scenario,
    COUNT(re.id) AS tracked_risk_events,
    COUNT(*) FILTER (WHERE re.case_status = 'Pending') AS pending_cases,
    COUNT(*) FILTER (WHERE re.case_status = 'In Review') AS in_review_cases,
    COUNT(*) FILTER (WHERE re.case_status = 'Monitoring') AS monitoring_cases,
    COUNT(*) FILTER (WHERE re.case_status = 'Closed') AS closed_cases,
    ROUND(AVG(re.base_score)::numeric, 1) AS avg_base_score,
    MAX(re.base_score) AS max_base_score,
    COUNT(*) FILTER (WHERE re.spatial_deviation_km > 1.0) AS spatial_outlier_events
FROM dashboard_riskevent re
GROUP BY re.scenario;

-- 6.4 User 4-Channel Baseline vs Current Deviation View
CREATE OR REPLACE VIEW vw_user_baseline_vs_current AS
SELECT
    mu.user_code,
    mu.anonymized_code,
    mu.synthetic_department,
    fz.zone_code AS home_zone_code,
    mu.baseline_logon,
    mu.current_logon,
    ROUND(((mu.current_logon - mu.baseline_logon)::numeric / GREATEST(mu.baseline_logon, 1)) * 100, 1) AS logon_delta_pct,
    mu.baseline_file,
    mu.current_file,
    ROUND(((mu.current_file - mu.baseline_file)::numeric / GREATEST(mu.baseline_file, 1)) * 100, 1) AS file_delta_pct,
    mu.baseline_device,
    mu.current_device,
    ROUND(((mu.current_device - mu.baseline_device)::numeric / GREATEST(mu.baseline_device, 1)) * 100, 1) AS device_delta_pct,
    mu.baseline_email,
    mu.current_email,
    ROUND(((mu.current_email - mu.baseline_email)::numeric / GREATEST(mu.baseline_email, 1)) * 100, 1) AS email_delta_pct
FROM dashboard_monitoreduser mu
LEFT JOIN dashboard_facilityzone fz ON fz.id = mu.home_zone_id;

-- 6.5 Sanitized Audit Trail View (No Sensitive Raw Log Leakage)
CREATE OR REPLACE VIEW vw_audit_trail_sanitized AS
SELECT
    id,
    timestamp,
    event_id,
    monitored_user_code,
    reviewer_username,
    reviewer_role,
    action,
    reason_note,
    platform,
    run_id,
    model_version,
    ROUND((handling_seconds / 60.0)::numeric, 1) AS handling_minutes
FROM dashboard_auditlog
ORDER BY timestamp DESC;

-- -----------------------------------------------------------------------------
-- 7. DATABASE-LEVEL RBAC ROLES (DEFENSE-IN-DEPTH)
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dw_role_admin') THEN
        CREATE ROLE dw_role_admin NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dw_role_analyst') THEN
        CREATE ROLE dw_role_analyst NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dw_role_manager') THEN
        CREATE ROLE dw_role_manager NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dw_role_viewer') THEN
        CREATE ROLE dw_role_viewer NOLOGIN;
    END IF;
END $$;

-- Viewer: SELECT only on aggregated/anonymized views; zero access to raw ActivityLog or AuditLog
GRANT SELECT ON vw_risk_overview_dashboard TO dw_role_viewer;

-- Analyst: Read all operational tables + PostGIS views, update RiskEvent, append-only INSERT on AuditLog
GRANT SELECT ON dashboard_monitoreduser, dashboard_riskevent, dashboard_activitylog,
                dashboard_facilityzone, dashboard_workstation, dashboard_modelmetric,
                vw_postgis_geofence_anomalies, vw_postgis_spatial_jumps, vw_user_baseline_vs_current
    TO dw_role_analyst;
GRANT UPDATE (case_status, assigned_to_id, updated_at) ON dashboard_riskevent TO dw_role_analyst;
GRANT SELECT, INSERT ON dashboard_auditlog TO dw_role_analyst;

-- Manager: Analyst read privileges + full sanitized Audit Trail export + formal case closure
GRANT dw_role_analyst TO dw_role_manager;
GRANT SELECT ON vw_audit_trail_sanitized, dashboard_simulationrun TO dw_role_manager;

-- Admin: Manage Users, SystemState, ModelMetric, DatasetVersion, Sandbox, append-only INSERT on AuditLog
GRANT SELECT, INSERT, UPDATE ON dashboard_userprofile, dashboard_systemstate, dashboard_modelmetric,
                                dashboard_datasetversion, dashboard_etlqualitycheck,
                                dashboard_facilityzone, dashboard_workstation, dashboard_simulationrun
    TO dw_role_admin;
GRANT SELECT, INSERT ON dashboard_auditlog TO dw_role_admin;

