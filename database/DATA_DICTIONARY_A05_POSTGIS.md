# TÀI LIỆU ĐẶC TẢ CƠ SỞ DỮ LIỆU POSTGRESQL 17 / POSTGIS 3.7
## Đề tài A05: DataWatch – Insider Risk Monitoring (Web & Flutter Mobile DSS)

---

## 1. Thông tin Kết nối & Hạ tầng CSDL Dùng Chung

Hệ quản trị CSDL dùng chung cho **Web Portal (Django / React UI)** và **Ứng dụng Di động (Flutter)** thông qua chung tầng REST API:

| Tham số | Giá trị cấu hình mặc định | Ghi chú |
|---|---|---|
| **DBMS Engine** | PostgreSQL `17.12` + PostGIS `3.7.0` | Hỗ trợ Spatial `GEOMETRY`, `JSONB`, `Trigger`, `RBAC` |
| **Database Name** | `a05_datawatch_db` | UTF-8 Encoding |
| **Host / Port** | `localhost` : `5432` | Cấu hình tại `datawatch_project/config/settings.py` |
| **User mặc định** | `postgres` | Hỗ trợ override qua biến môi trường `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`, `DB_PORT` |
| **Hệ quy chiếu không gian** | `EPSG:4326` (WGS 84) | Chuẩn tọa độ Kinh độ / Vĩ độ toàn cầu cho MapLibre / deck.gl / Flutter Map / QGIS |
| **Extensions kích hoạt** | `postgis`, `postgis_topology`, `uuid-ossp`, `pgcrypto` | Kích hoạt tự động tại `01_create_database_and_extensions.sql` |

---

## 2. Sơ đồ Quan hệ Thực thể (ERD) Toàn Hệ thống (12 Bảng Cốt lõi)

```mermaid
erDiagram
    AUTH_USER ||--|| DASHBOARD_USERPROFILE : "1-1 RBAC Profile"
    AUTH_USER ||--o{ DASHBOARD_RISKEVENT : "assigned_to"
    AUTH_USER ||--o{ DASHBOARD_AUDITLOG : "reviewer"

    DASHBOARD_DATASETVERSION ||--o{ DASHBOARD_ETLQUALITYCHECK : "validates"
    DASHBOARD_DATASETVERSION ||--o{ DASHBOARD_SIMULATIONRUN : "source_dataset"

    DASHBOARD_FACILITYZONE ||--o{ DASHBOARD_WORKSTATION : "contains (PostGIS Polygon)"
    DASHBOARD_FACILITYZONE ||--o{ DASHBOARD_MONITOREDUSER : "home_zone"

    DASHBOARD_MONITOREDUSER ||--o{ DASHBOARD_RISKEVENT : "generates"
    DASHBOARD_MONITOREDUSER ||--o{ DASHBOARD_ACTIVITYLOG : "performs"

    DASHBOARD_RISKEVENT ||--o{ DASHBOARD_ACTIVITYLOG : "correlates"
    DASHBOARD_WORKSTATION ||--o{ DASHBOARD_ACTIVITYLOG : "originates_at (PostGIS Point)"
```

---

## 3. Đặc tả Chi tiết 12 Bảng Dữ liệu (Data Dictionary)

### 3.1. Nhóm Quản trị Tài khoản & Phân quyền RBAC
#### Bảng 1: `dashboard_userprofile` (Mở rộng từ `auth_user`)
Lưu thông tin định danh người vận hành hệ thống và vai trò RBAC (`admin`, `analyst`, `manager`, `viewer`).

| Cột | Kiểu dữ liệu | Ràng buộc | Mô tả |
|---|---|---|---|
| `id` | `BIGSERIAL` | `PRIMARY KEY` | Khóa chính tự tăng |
| `user_id` | `INTEGER` | `UNIQUE, FK -> auth_user(id)` | Liên kết tài khoản xác thực mật khẩu băm PBKDF2/SHA256 |
| `role` | `VARCHAR(20)` | `NOT NULL, INDEX` | Vai trò RBAC: `admin` / `analyst` / `manager` / `viewer` |
| `display_name` | `VARCHAR(120)` | `NOT NULL` | Họ tên hiển thị trên Sidebar & Audit Trail |
| `department` | `VARCHAR(100)` | `NOT NULL` | Đơn vị chuyên môn (SOC Tier 2, Security Governance...) |
| `is_locked` | `BOOLEAN` | `DEFAULT FALSE` | Trạng thái khóa cổng đăng nhập (do System Admin quản lý) |
| `created_at` | `TIMESTAMPTZ` | `DEFAULT NOW()` | Thời điểm khởi tạo hồ sơ |

---

### 3.2. Nhóm Quản trị Dữ liệu Nguồn, Phiên bản Dataset & Kiểm định Chất lượng ETL
*(Đáp ứng yêu cầu kiến trúc: ETL/API, kiểm tra chất lượng, dữ liệu theo phiên bản, Parquet/PostGIS)*

#### Bảng 2: `dashboard_datasetversion`
| Cột | Kiểu dữ liệu | Ràng buộc | Mô tả |
|---|---|---|---|
| `id` | `BIGSERIAL` | `PRIMARY KEY` | Khóa chính |
| `version_code` | `VARCHAR(48)` | `UNIQUE, NOT NULL` | Mã phiên bản bộ dữ liệu (`CERT-B1-PARQUET-v2.0`, `SYNTH-BASELINE-v1.0`) |
| `name` | `VARCHAR(120)` | `NOT NULL` | Tên mô tả bộ dữ liệu |
| `source_format` | `VARCHAR(32)` | `NOT NULL` | Định dạng lưu trữ gốc (`Parquet / PostGIS`, `Parquet / CSV`) |
| `storage_uri` | `VARCHAR(255)` | `NOT NULL` | Đường dẫn lưu trữ đối tượng (MinIO / Local Sandbox URI) |
| `record_count` | `INTEGER` | `DEFAULT 0` | Tổng số bản ghi log gốc đã nạp |
| `sha256_checksum` | `VARCHAR(64)` | `NOT NULL` | Mã băm toàn vẹn dữ liệu phục vụ tái lập nghiên cứu |
| `is_anonymized` | `BOOLEAN` | `DEFAULT TRUE` | Cờ xác nhận đã ẩn danh 100% PII |
| `is_active` | `BOOLEAN` | `DEFAULT TRUE` | Trạng thái sẵn sàng cho mô phỏng |
| `ingested_at` | `TIMESTAMPTZ` | `DEFAULT NOW()` | Thời điểm ETL nạp vào hệ thống |

#### Bảng 3: `dashboard_etlqualitycheck`
| Cột | Kiểu dữ liệu | Ràng buộc | Mô tả |
|---|---|---|---|
| `id` | `BIGSERIAL` | `PRIMARY KEY` | Khóa chính |
| `dataset_version_id` | `BIGINT` | `FK -> dashboard_datasetversion` | Phiên bản dataset được kiểm định |
| `check_name` | `VARCHAR(80)` | `NOT NULL` | Tên quy tắc kiểm tra (Schema 4 kênh, Ẩn danh PII, Hợp lệ SRID 4326) |
| `rule_expression` | `VARCHAR(255)` | `NOT NULL` | Biểu thức điều kiện kiểm định (`ST_IsValid(geom)`, v.v.) |
| `records_checked` | `INTEGER` | `DEFAULT 0` | Số dòng đã quét |
| `records_failed` | `INTEGER` | `DEFAULT 0` | Số dòng lỗi / loại bỏ |
| `pass_rate` | `DOUBLE PRECISION` | `CHECK (0..100)` | Tỷ lệ đạt chuẩn (`%`) |
| `status` | `VARCHAR(16)` | `PASSED/WARNING/FAILED` | Kết quả kiểm định chất lượng |

---

### 3.3. Nhóm Dữ liệu Không gian Địa lý PostGIS (Spatial Geofencing)

#### Bảng 4: `dashboard_facilityzone`
Lưu ranh giới đa giác (`Polygon`) của các phân khu tòa nhà, phòng Lab bảo mật R&D, trung tâm dữ liệu để đối chiếu truy cập hợp lệ hay vượt ranh giới Geofence.

| Cột | Kiểu dữ liệu | Ràng buộc / Index | Mô tả |
|---|---|---|---|
| `id` | `BIGSERIAL` | `PRIMARY KEY` | Khóa chính |
| `zone_code` | `VARCHAR(32)` | `UNIQUE, NOT NULL` | Mã vùng (`ZONE-HQ-FIN`, `ZONE-RND-LAB`, `ZONE-OPS-MAIN`, `ZONE-DC-CORE`) |
| `zone_name` | `VARCHAR(120)` | `NOT NULL` | Tên phân khu cơ sở |
| `zone_type` | `VARCHAR(48)` | `NOT NULL` | Loại vùng (`Restricted Wing`, `Engineering Lab`, `Data Center`...) |
| `security_tier` | `VARCHAR(32)` | `NOT NULL` | Cấp bảo mật vật lý (`Tier-0 Critical`, `Tier-1 High`, `Tier-2 Standard`) |
| `center_lat`, `center_lon` | `DOUBLE PRECISION` | `NOT NULL` | Tâm vùng tự động tính từ `ST_Centroid(geom)` |
| `wkt_polygon` | `TEXT` | `NOT NULL` | Chuỗi WKT Polygon chuẩn |
| `is_authorized_zone` | `BOOLEAN` | `DEFAULT TRUE` | Có phải vùng mạng/vật lý nội bộ được cấp phép hay không |
| **`geom`** | **`geometry(Polygon, 4326)`** | **`GIST INDEX`** | **Cột không gian PostGIS Polygon (WGS84)** |

#### Bảng 5: `dashboard_workstation`
| Cột | Kiểu dữ liệu | Ràng buộc / Index | Mô tả |
|---|---|---|---|
| `id` | `BIGSERIAL` | `PRIMARY KEY` | Khóa chính |
| `workstation_code` | `VARCHAR(32)` | `UNIQUE, NOT NULL` | Mã thiết bị/cổng (`WS-015`, `WS-042`, `SRV-SYN-01`, `VPN-EXT-GW`) |
| `hostname` | `VARCHAR(80)` | `NOT NULL` | Tên miền nội bộ giả lập |
| `ip_address` | `VARCHAR(45)` | `NOT NULL` | Địa chỉ IPv4 giả lập |
| `facility_zone_id` | `BIGINT` | `FK -> dashboard_facilityzone` | Phân khu lắp đặt (`NULL` nếu là relay bên ngoài) |
| `latitude`, `longitude` | `DOUBLE PRECISION` | `NOT NULL` | Tọa độ WGS84 |
| **`geom`** | **`geometry(Point, 4326)`** | **`GIST INDEX`** | **Cột không gian PostGIS Point (WGS84)** |

---

### 3.4. Nhóm Mô hình ML, Cấu hình Phiên Đồng bộ & Nhật ký Mô phỏng Đa Seed

#### Bảng 6: `dashboard_modelmetric`
Lưu thông số thực nghiệm trên bộ dữ liệu kiểm thử CERT của 4 mô hình (`Demo Rule v1`, `Statistical Baseline`, `Isolation Forest`, `Autoencoder`): `pr_auc`, `event_recall`, `false_alerts_per_user_day`, `avg_latency_ms`.

#### Bảng 7: `dashboard_systemstate`
Bảng trạng thái Singleton đồng bộ tức thời giữa Web và Mobile: `active_scenario` (`scenario_b1` / `scenario_a`), `active_model`, `model_version`, `threshold` (`CHECK 50..90`), `window_days` (`1 / 5 / 7`), `seed`, `current_run_id`, `admin_raw_log_restricted`.

#### Bảng 8: `dashboard_simulationrun`
Lưu kết quả của từng phiên chạy Live Replay / What-if theo nhiều `seed` để chứng minh tính tái lập 100% (`run_id`, `dataset_version_id`, `scenario`, `model_version`, `seed`, `threshold`, `window_days`, `high_risk_count`, `medium_risk_count`, `low_risk_count`, `execution_ms`, `triggered_by`, `platform`).

---

### 3.5. Nhóm Hồ sơ Hành vi, Sự kiện Rủi ro, Nhật ký Chi tiết & Sổ cái Kiểm toán Bất biến

#### Bảng 9: `dashboard_monitoreduser`
Lưu 10+ hồ sơ tài khoản giả lập trọng điểm (`U-015` -> `USR-A01`, ...), liên kết `home_zone_id` và cặp vector hành vi 4 kênh:
- Baseline lịch sử: `baseline_logon`, `baseline_file`, `baseline_device`, `baseline_email`
- Kỳ quan sát hiện tại: `current_logon`, `current_file`, `current_device`, `current_email`

#### Bảng 10: `dashboard_riskevent`
Lưu danh sách sự kiện cảnh báo & vòng đời hồ sơ điều tra (`EV-210`, `EV-209`, `EV-208`...):
- `base_score` (`CHECK 0..100`), 3 tín hiệu giải thích (`file_signal`, `time_signal`, `device_signal`), khoảng cách lệch vùng không gian `spatial_deviation_km`.
- `case_status` (`Pending` -> `In Review` -> `Monitoring` -> `Closed`), `assigned_to_id`, `run_id`, `model_version`, `context_summary`.

#### Bảng 11: `dashboard_activitylog`
Lưu nhật ký chuẩn hóa của 4 nhóm hành vi (`Logon`, `File`, `Device`, `Email`):
- Metadata hiển thị chung: `timestamp`, `display_time`, `log_type`, `action_summary`, `severity`, `is_anomalous`, `sensitive_flag`, `location_label`, `is_outside_geofence`.
- **`raw_detail` (`JSONB` + `GIN Index`)**: Chi tiết nhạy cảm giả lập (đường dẫn tệp, số lượng file copy, mã serial USB, email đích) — chỉ mở qua API cho `Analyst` và `Manager`, trả `403` cho `Viewer` và `Admin` tách quyền.
- **`geom_point` (`geometry(Point, 4326)` + `GIST Index`)**: Tọa độ không gian của sự kiện, được Trigger PostGIS tự động kiểm tra `ST_Contains` với các `FacilityZone` hợp lệ.

#### Bảng 12: `dashboard_auditlog` (Immutable Append-Only Ledger)
Lưu bất biến mọi quyết định từ **Web** và **Mobile**:
- Trường dữ liệu: `timestamp`, `event_id`, `monitored_user_code`, `reviewer_id`, `reviewer_username`, `reviewer_role`, `action`, `reason_note` (bắt buộc), `platform` (`Web` / `Mobile`), `run_id`, `model_version`, `handling_seconds`.
- **Bảo vệ bất biến kép**: Chặn cả trong Django Model (`PermissionDenied`) lẫn bằng PostgreSQL Trigger `trg_prevent_auditlog_mutation` (`BEFORE UPDATE OR DELETE`).

---

## 4. Trigger, Chỉ mục Không gian – JSONB, Views & DB Roles Đã Cài Đặt

1. **Chỉ mục tối ưu hiệu năng**:
   - `idx_facilityzone_geom_gist`, `idx_workstation_geom_gist`, `idx_activitylog_geom_gist` (`USING GIST` cho truy vấn không gian PostGIS).
   - `idx_activitylog_raw_detail_gin` (`USING GIN` cho tìm kiếm bằng chứng nhanh trong `JSONB`).
   - Các chỉ mục B-Tree trên `scenario`, `base_score`, `case_status`, `platform`, `timestamp`, `role`.
2. **4 Trigger tự động trong PostgreSQL**:
   - `trg_sync_facilityzone_geom`: Tự động chuyển `wkt_polygon` sang `geometry(Polygon, 4326)`, sửa lỗi hình học bằng `ST_MakeValid` và cập nhật tâm `ST_Centroid`.
   - `trg_sync_workstation_geom`: Tự động sinh `geometry(Point, 4326)` từ `(longitude, latitude)`.
   - `trg_sync_activitylog_postgis`: Tự động sinh `geom_point` và đánh giá `ST_Contains(zone.geom, NEW.geom_point)` để bật cờ `is_outside_geofence` tự động ngay khi log được nạp vào DB!
   - `trg_prevent_auditlog_mutation`: Chặn tuyệt đối mọi lệnh SQL `UPDATE` hoặc `DELETE` trên `dashboard_auditlog`.
3. **5 Analytical & Spatial Views**:
   - `vw_postgis_geofence_anomalies`: Tính khoảng cách cầu `ST_DistanceSphere` (km) từ điểm phát sinh log tới vùng làm việc mặc định và xuất `ST_AsGeoJSON`.
   - `vw_postgis_spatial_jumps`: Dùng hàm cửa sổ `LAG(geom_point)` + `ST_DistanceSphere` phát hiện dịch chuyển vị trí bất thường giữa hai lần thao tác liên tiếp.
   - `vw_risk_overview_dashboard`: Tổng hợp KPI nhanh theo kịch bản (an toàn cho vai trò `Viewer`).
   - `vw_user_baseline_vs_current`: Tính sẵn `%` độ lệch của cả 4 kênh hành vi so với baseline cá nhân.
   - `vw_audit_trail_sanitized`: Xuất nhật ký kiểm toán sạch (loại bỏ hoàn toàn dữ liệu nhạy cảm thô).
4. **4 Database Roles phòng thủ chiều sâu**: `dw_role_admin`, `dw_role_analyst`, `dw_role_manager`, `dw_role_viewer`.

---

## 5. Hướng dẫn Chạy Script SQL & Sao lưu / Khôi phục

Toàn bộ script SQL được đặt tại thư mục `database/`:
- `01_create_database_and_extensions.sql`: Tạo DB `a05_datawatch_db` và bật PostGIS 3.7.
- `02_postgis_spatial_columns_triggers_views_rbac.sql`: Cài đặt cột `GEOMETRY`, `GIST`/`GIN` index, Triggers, 5 Views và 4 DB Roles.
- `03_standalone_full_postgis_ddl_reference.sql`: Bản DDL độc lập đầy đủ 12 bảng để đối chiếu báo cáo hoặc dựng mới không qua ORM.
- `04_verification_queries_postgis.sql`: Bộ câu lệnh SQL kiểm thử nhanh trên `psql` / pgAdmin 4 / DBeaver.

**Xuất file backup chuẩn để nộp đồ án (`.backup` hoặc `.sql`):**
```powershell
& "C:\Program Files\PostgreSQL\17\bin\pg_dump.exe" -h localhost -p 5432 -U postgres -d a05_datawatch_db -F p -f "database\a05_datawatch_postgis_dump.sql"
```

