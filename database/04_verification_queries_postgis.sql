-- =============================================================================
-- ĐỀ TÀI A05: DATAWATCH – INSIDER RISK MONITORING DSS
-- Script 04: BỘ TRUY VẤN KIỂM THỬ & DEMO POSTGIS / JSONB / RBAC / AUDIT TRAIL
-- =============================================================================

-- 1. Kiểm tra phiên bản PostGIS & danh sách cột không gian (geometry_columns)
SELECT PostGIS_Version() AS postgis_version;
SELECT f_table_name, f_geometry_column, srid, type
FROM geometry_columns
ORDER BY f_table_name;

-- 2. Kiểm tra các vùng cơ sở hợp lệ (Polygon EPSG:4326) & diện tích xấp xỉ (m2)
SELECT
    zone_code,
    zone_name,
    security_tier,
    ST_SRID(geom) AS srid,
    ST_IsValid(geom) AS valid_polygon,
    ROUND(ST_Area(geom::geography)::numeric, 0) AS area_sq_meters
FROM dashboard_facilityzone
ORDER BY zone_code;

-- 3. Truy vấn không gian PostGIS: Phát hiện các sự kiện truy cập NGOÀI vùng Geofence
--    kèm khoảng cách thực tế (km) tới tâm vùng làm việc mặc định của nhân sự giả lập
SELECT
    event_id,
    user_code,
    display_time,
    log_type,
    severity,
    home_zone_code,
    location_label,
    distance_from_home_km,
    inside_home_polygon
FROM vw_postgis_geofence_anomalies
WHERE is_outside_geofence = TRUE
ORDER BY distance_from_home_km DESC;

-- 4. Truy vấn JSONB (sử dụng GIN Index) tìm bằng chứng USB & Bulk File Copy trong raw_detail
SELECT
    mu.user_code,
    al.display_time,
    al.log_type,
    al.raw_detail->>'device_id' AS usb_device_id,
    al.raw_detail->>'files_copied' AS files_copied,
    al.raw_detail->>'bytes_written_mb' AS mb_written
FROM dashboard_activitylog al
JOIN dashboard_monitoreduser mu ON mu.id = al.monitored_user_id
WHERE al.raw_detail ?| ARRAY['device_id', 'files_copied']
ORDER BY al.id;

-- 5. Truy vấn đối chiếu Baseline vs Kỳ hiện tại trên 4 kênh hành vi
SELECT
    user_code,
    home_zone_code,
    logon_delta_pct,
    file_delta_pct,
    device_delta_pct,
    email_delta_pct
FROM vw_user_baseline_vs_current
ORDER BY file_delta_pct DESC
LIMIT 5;

-- 6. Truy vấn Sổ cái kiểm toán đồng bộ Web & Mobile
SELECT
    event_id,
    monitored_user_code,
    reviewer_username,
    action,
    platform,
    run_id,
    model_version,
    handling_minutes
FROM vw_audit_trail_sanitized;

