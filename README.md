# 🛡️ ĐỀ TÀI A05: DATAWATCH / INSIGHT SECURITY
**Hệ Hỗ Trợ Ra Quyết Định Phát Hiện Hành Vi Bất Thường Và Nguy Cơ Rò Rỉ Dữ Liệu Nội Bộ**  
*(Đồ án môn học: Hệ Hỗ Trợ Ra Quyết Định – Khóa K12 | Nhóm 05 Thành Viên)*

---

## 1. Giới thiệu Dự án đang làm gì?

**DataWatch (INSIGHT SECURITY)** là một **Hệ hỗ trợ ra quyết định (Decision Support System – DSS)** trong lĩnh vực an toàn thông tin doanh nghiệp, vận hành đồng bộ giữa **Web Portal** và **Ứng dụng Mobile (Flutter)** trên cùng một **Backend API (Python Django + Django REST Framework)** và cùng một **Cơ sở dữ liệu PostgreSQL 17 / PostGIS 3.7**.

### Mục tiêu cốt lõi của hệ thống
- **Không tự động kết tội hay khóa tài khoản nhân viên:** Điểm bất thường (*Anomaly Score: `0–100`*) chỉ mang tính chất xếp hạng ưu tiên giúp chuyên viên bảo mật xác minh ngữ cảnh (*Human-in-the-loop*), luôn đi kèm dòng cảnh báo bắt buộc `Illustrative score; not a verdict`.
- **Giám sát đa kênh hành vi & không gian địa lý (PostGIS):** Chuẩn hóa nhật ký từ 4 nhóm hành vi (`Logon`, `File Access / File Copy`, `Device USB`, `Email`) kết hợp đối chiếu ranh giới vùng cơ sở (`PostGIS Geofence Polygon EPSG:4326`) và hồ sơ hành vi lịch sử (*Baseline*).
- **Mô phỏng kịch bản trực tiếp (Live Replay & What-if Threshold):** Tách biệt điểm mô hình ML khỏi chính sách ngưỡng cảnh báo (`50–90`), cho phép kéo thanh ngưỡng What-if và đổi cửa sổ thời gian (`24h / 5 ngày / 7 ngày`) để phân nhóm lại cảnh báo tức thời mà không cần huấn luyện lại mô hình.
- **Phân quyền chặt chẽ 4 vai trò (RBAC) & Bảo vệ dữ liệu nhạy cảm:** Xác thực bằng **JWT ngắn hạn**, ẩn danh hoàn toàn mã nhân sự (`U-015`, `U-034`...), chặn xem chi tiết log thô (`raw_detail` trả về `HTTP 403`) đối với vai trò không đủ thẩm quyền.
- **Đồng bộ 2 chiều Web – Mobile & Sổ cái Kiểm toán Bất biến (Immutable Audit Trail):** Mọi thao tác xác minh từ Web hoặc Mobile đều bắt buộc nhập lý do (`Decision note`) và ghi bất biến (chặn sửa/xóa bằng Trigger PostgreSQL) kèm nhãn nguồn `Platform = Web | Mobile`, `Run ID` và `Model Version`.

---

## 2. Quy định Phân nhánh Git & Quy trình Làm việc Nhóm (BẮT BUỘC ĐỌC KỸ)

Repository chính thức của nhóm: **`https://github.com/Bauthien/a05-insider-threat-detection.git`**

Để 5 thành viên code song song mà **không bị đè code hoặc xung đột (conflict)**, cả nhóm thống nhất quy tắc nhánh như sau:

### 2.1. Bảng phân nhánh cố định cho từng thành viên

| Nhánh (`Branch`) | Người phụ trách | Mục đích & Quy tắc sử dụng |
| :--- | :--- | :--- |
| **`main`** | **Nhóm trưởng** *(Quản lý & Duyệt gộp code)* | **NHÁNH CHUẨN ĐỂ TẢI CODE.** Chứa bản code ổn định, chạy tốt nhất của cả nhóm. **Ai muốn tải bộ code gốc về máy hoặc cập nhật bản chuẩn mới nhất thì lấy từ `main`.** Không tự ý push thẳng code đang sửa dở lên `main`. |
| **`develop`** | **Phát** | Nhánh code riêng của **Phát** (chỉ Phát commit & push lên nhánh `develop`). |
| **`develop2`** | **Sơn** | Nhánh code riêng của **Sơn** (chỉ Sơn commit & push lên nhánh `develop2`). |
| **`develop3`** | **Nhi** | Nhánh code riêng của **Nhi** (chỉ Nhi commit & push lên nhánh `develop3`). |
| **`develop4`** | **Tường** | Nhánh code riêng của **Tường** (chỉ Tường commit & push lên nhánh `develop4`). |

---

### 2.2. Hướng dẫn lệnh Git chi tiết cho Phát, Sơn, Nhi, Tường

#### Bước 1: Muốn tải bộ code chuẩn của nhóm về máy lần đầu (Lấy từ nhánh `main`)
Mở Terminal / PowerShell tại thư mục muốn lưu đồ án và chạy:
```bash
git clone -b main https://github.com/Bauthien/a05-insider-threat-detection.git
cd a05-insider-threat-detection
```

#### Bước 2: Chuyển sang đúng nhánh được giao của mình trước khi code
Sau khi tải code từ `main` về xong, **ai tên gì thì chuyển đúng sang nhánh của người đó** (lấy toàn bộ code mới nhất từ `main` sang nhánh mình):

- **Phát (`develop`):**
  ```bash
  git fetch origin
  git checkout develop
  git merge origin/main
  ```
- **Sơn (`develop2`):**
  ```bash
  git fetch origin
  git checkout develop2
  git merge origin/main
  ```
- **Nhi (`develop3`):**
  ```bash
  git fetch origin
  git checkout develop3
  git merge origin/main
  ```
- **Tường (`develop4`):**
  ```bash
  git fetch origin
  git checkout develop4
  git merge origin/main
  ```
*(Lưu ý: Mỗi ngày trước khi bắt đầu code mới, hãy chạy `git pull origin main` để kéo bản cập nhật chuẩn mới nhất từ `main` về nhánh của mình).*

#### Bước 3: Khi code xong và muốn đẩy bài của mình lên GitHub
Kiểm tra chắc chắn mình đang đứng đúng nhánh (`git branch`), sau đó đẩy lên **đúng nhánh của mình**:

```bash
git status
git add .
git commit -m "Mo ta ngan gon phan viec vua lam"

# Đẩy lên đúng nhánh của từng người:
# Phát chạy:   git push origin develop
# Sơn chạy:    git push origin develop2
# Nhi chạy:    git push origin develop3
# Tường chạy:  git push origin develop4
```
Sau khi push xong, lên GitHub tạo **Pull Request (PR)** từ nhánh của bạn (`develop` / `develop2` / `develop3` / `develop4`) vào nhánh **`main`** và nhắn Nhóm trưởng kiểm tra để gộp (Merge) vào `main`.

---

## 3. Phân công Nhiệm vụ Chuyên môn (Giai đoạn 1 Demo & Giai đoạn 2 Cuối kỳ)

| Vai trò chuyên môn | Hạng mục Giai đoạn 1 (Demo dữ liệu giả lập) | Hạng mục Giai đoạn 2 (Hoàn thiện Đồ án Cuối kỳ) | Sản phẩm bàn giao |
| :--- | :--- | :--- | :--- |
| **1. Data & Mô phỏng (ML Engine)** | • Thiết kế dữ liệu giả lập 4 kênh (`Logon`, `File`, `Device`, `Email`).<br>• Xây dựng Kịch bản A (Bình thường) & Kịch bản B (Bất thường kiểu CERT: `U-015` lúc `02:15 AM`).<br>• Sinh 3 tín hiệu giải thích (`File activity`, `Time deviation`, `Device pattern`) & hàm What-if Threshold (`50–90`). | • Tiền xử lý bộ dữ liệu **CERT Insider Threat** thật (ẩn danh), chia train/test theo thời gian.<br>• Huấn luyện & so sánh **Statistical Baseline**, **Isolation Forest**, **Autoencoder**.<br>• Đánh giá `PR-AUC`, `Event Recall`, `False Alerts / User-Day`. | • Module sinh dữ liệu & chấm điểm (`services.py` / ML pipeline)<br>• Notebook & bảng kết quả thực nghiệm ML |
| **2. Web Frontend Developer** | • Xây dựng giao diện Web (song ngữ **Anh – Việt** chuyển đổi qua nút cờ tròn trên Header).<br>• Hoàn thiện 9 phân hệ: *Overview (5 KPI + 4 biểu đồ), Activity Monitoring, Anomaly Detection, Risk Analysis, Security Alerts, Incident Investigation & Timeline, User Management, Reports & Audit Trail, Settings*. | • Tối ưu phân quyền hiển thị theo 4 vai trò RBAC (`Admin`, `Analyst`, `Manager`, `Viewer`).<br>• Hoàn thiện xuất báo cáo `CSV / JSON / PDF` và đo thời gian phản hồi giao diện. | • Toàn bộ giao diện Web Portal hoàn chỉnh, chuẩn UX & RBAC |
| **3. Backend Core, DB PostGIS & Tích hợp (Nhóm trưởng)** | • Thiết kế & vận hành CSDL **PostgreSQL 17 + PostGIS 3.7** (`a05_datawatch_db` – 12 bảng, Trigger Geofence & Trigger bất biến AuditLog, 5 Views).<br>• Xây dựng REST API dùng chung Web & Mobile, JWT Auth, ma trận RBAC.<br>• Quản lý Git (`main`), mở server LAN / `ngrok` cho nhóm kết nối. | • Tích hợp file trọng số model ML thật (`joblib`/`pickle`) vào API chấm điểm.<br>• Tối ưu chỉ mục `GIST` / `GIN` / `B-Tree` giữ độ trễ API thấp.<br>• Review Pull Request từ `develop`, `develop2`, `develop3`, `develop4` gộp vào `main`. | • CSDL PostgreSQL/PostGIS & Dump SQL<br>• Backend Django REST API<br>• Repo Git tích hợp hoàn chỉnh |
| **4. Mobile App Developer (Flutter)** | • Xây dựng ứng dụng **Flutter** gọn nhẹ bám sát mẫu A05M: Đăng nhập JWT (chọn nhanh tài khoản Demo + cấu hình IP Server), màn hình **Overview / Explorer** và màn hình **Case Review**.<br>• Bắt buộc nhập `Decision note` trước khi gửi `platform="Mobile"` về API Django. | • Bổ sung màn hình **Replay & What-if Threshold** trên Mobile.<br>• Đồng bộ tức thời `Run ID`, `Model Version` với Web; ẩn chi tiết nhạy cảm khi đăng nhập role `Viewer`. | • Source code Flutter Mobile<br>• File cài đặt `APK` chạy ổn định |
| **5. QA, Kịch bản Demo, Tài liệu & Video** | • Soạn kịch bản Demo 7 bước khép kín (Replay Kịch bản A -> B -> Kéo ngưỡng -> Duyệt trên Mobile -> F5 trên Web thấy `Platform = Mobile` -> Test chặn quyền `Viewer` 403).<br>• Kiểm thử chéo toàn bộ checklist giao diện & phân quyền. | • Hoàn thiện **Tài liệu đặc tả dữ liệu (Data Dictionary)**, kịch bản kiểm thử & **Báo cáo Word tổng kết**.<br>• Quay & dựng **2 Video**: (1) Hướng dẫn cài đặt từ đầu, (2) Hướng dẫn sử dụng chi tiết Web & Mobile. | • Bộ Test Case & Kịch bản Demo<br>• Báo cáo Word & Data Dictionary<br>• 2 Video hướng dẫn Full HD |

---

## 4. Cấu trúc Thư mục Hiện có trong Repository

```text
A05_Insider_Threat_Detection/
├── database/                                            # Toàn bộ mã nguồn SQL & Tài liệu CSDL PostGIS
│   ├── 01_create_database_and_extensions.sql            # Tạo DB a05_datawatch_db & bật PostGIS 3.7
│   ├── 02_postgis_spatial_columns_triggers_views_rbac.sql # Cột Polygon/Point, GIST/GIN index, Trigger, 5 Views
│   ├── 03_standalone_full_postgis_ddl_reference.sql     # Bản thiết kế CREATE TABLE thuần SQL (12 bảng)
│   ├── 04_verification_queries_postgis.sql              # Các truy vấn SQL mẫu để demo trên pgAdmin 4
│   ├── a05_datawatch_postgis_full_dump.sql              # File Full Backup (cấu trúc + dữ liệu mẫu sẵn sàng import)
│   └── DATA_DICTIONARY_A05_POSTGIS.md                   # Tài liệu đặc tả dữ liệu chi tiết + Sơ đồ ERD
│
├── datawatch_project/                                   # Mã nguồn Backend Django + DRF + Web Portal
│   ├── config/                                          # Cấu hình kết nối PostgreSQL 17 & định tuyến URL tổng
│   ├── dashboard/
│   │   ├── models.py                                    # 12 Models (RBAC, Dataset, PostGIS Zone, RiskEvent, AuditLog...)
│   │   ├── auth_rbac.py                                 # Cấp/kiểm tra JWT HS256 & Ma trận phân quyền 4 vai trò
│   │   ├── services.py                                  # Bộ sinh dữ liệu giả lập Kịch bản A/B1, chấm điểm & Replay
│   │   ├── api_views.py                                 # Toàn bộ REST API dùng chung cho Web & Flutter Mobile
│   │   ├── views.py                                     # Controller điều hướng 9 phân hệ Web
│   │   ├── tests.py                                     # Bộ 9 bài kiểm thử tự động (RBAC, JWT, PostGIS, Mobile Sync)
│   │   ├── static/dashboard/                            # CSS chuẩn Navy #172B4D, JS core & Từ điển song ngữ VI/EN
│   │   └── templates/dashboard/                         # Giao diện HTML của toàn bộ 9 phân hệ + Login + Profile
│   └── manage.py
└── README.md                                            # Tài liệu hướng dẫn tổng thể dự án
```

---

## 5. Hướng dẫn Cài đặt & Chạy Dự án trên Máy Thành viên

### Bước 1: Tạo môi trường ảo Python & cài thư viện
```powershell
cd datawatch_project
python -m venv venv
.\venv\Scripts\activate
pip install django djangorestframework psycopg2-binary
```

### Bước 2: Khôi phục CSDL PostgreSQL 17 + PostGIS (Khuyên dùng)
Yêu cầu máy đã cài **PostgreSQL 16/17 kèm PostGIS** (mặc định `localhost:5432`, user `postgres`):
```powershell
# Tạo DB và nạp nguyên bản dump đã có sẵn toàn bộ bảng PostGIS + dữ liệu mẫu:
psql -h localhost -p 5432 -U postgres -c "CREATE DATABASE a05_datawatch_db ENCODING 'UTF8';"
psql -h localhost -p 5432 -U postgres -d a05_datawatch_db -f "..\database\a05_datawatch_postgis_full_dump.sql"

# Hoặc chạy tự động qua Django Migration (tự cài luôn cột PostGIS & Trigger):
python manage.py migrate
```
*(Mẹo chạy nhanh khi chưa cài kịp PostgreSQL: Đặt biến môi trường `$env:USE_SQLITE="1"` trước khi chạy `python manage.py migrate` và `runserver` để test nhanh trên SQLite).*

### Bước 3: Khởi động Server cho cả Web và Flutter Mobile
```powershell
# Chạy lắng nghe trên toàn mạng LAN để điện thoại/máy ảo Flutter gọi được API:
python manage.py runserver 0.0.0.0:8000
```
Mở trình duyệt truy cập: **`http://127.0.0.1:8000/login`**

### Tài khoản Demo Phân quyền RBAC có sẵn

| Vai trò | Username | Password | Quyền hạn chính khi kiểm thử / Demo |
| :--- | :--- | :--- | :--- |
| **System Admin** | `admin` | `123` | Quản lý User/Role, đổi phiên bản Model ML, nạp kịch bản & `Reset demo` (tách quyền: không tự duyệt case & không đọc `raw_detail`). |
| **Security Analyst** | `analyst` | `Analyst@123` | **Tài khoản chính khi Demo Web & Mobile:** Xem đủ biểu đồ, đọc `raw_detail` nhạy cảm, kéo ngưỡng What-if, bấm `Open review` / `Monitor` / `Escalate` / `False positive`. |
| **Security Manager** | `manager` | `Manager@123` | Quyền duyệt đóng chính thức hồ sơ (`Close case`), xem toàn bộ Audit Trail cả nhóm, xuất báo cáo `CSV` / `JSON`. |
| **Viewer / Observer** | `viewer` | `Viewer@123` | Chỉ xem KPI ẩn danh (`USR-A01`...); bị chặn `403 Restricted by RBAC` khi mở `raw_detail`, không thấy Audit Trail, không bấm duyệt được. |

---

## 6. Hợp đồng REST API Dùng chung cho Web & Flutter Mobile

Mọi API (trừ `/api/auth/login`) đều nhận header **`Authorization: Bearer <JWT_TOKEN>`** trả về lúc đăng nhập:

| Phương thức & Endpoint | Dành cho | Mô tả chức năng |
| :--- | :--- | :--- |
| `POST /api/auth/login` | Web & Mobile | Body `{"username", "password"}` -> Trả về JWT `token`, `user`, `role` và `permissions`. |
| `GET /api/mobile/overview` | Flutter Mobile | Dữ liệu gọn nhẹ cho màn hình Mobile Home & Review List (`run_id`, `model_version`, `threshold`, `review_list`). |
| `GET /api/overview` *(hoặc `/api/dashboard/summary`)* | Web & Mobile | Hỗ trợ `?threshold=70&window=5&log_type=&risk=` -> Trả về 5 KPI, 4 dữ liệu biểu đồ và danh sách sự kiện rủi ro. |
| `GET /api/cases` *(hoặc `/api/events`)* | Web & Mobile | Danh sách hàng đợi cảnh báo / hồ sơ điều tra có lọc theo `status`, `risk`, `assignee`, `q`. |
| `GET /api/cases/<event_id>` | Web & Mobile | Chi tiết hồ sơ `EV-210`, 3 thanh tín hiệu giải thích, sự kiện liên quan và lịch sử duyệt Web/Mobile. |
| `POST /api/cases/<event_id>/decision` *(hoặc `/api/events/<id>/decision`)* | Web & Mobile | Body `{"action": "open_review" \| "keep_monitoring" \| "escalate" \| "mark_false_positive" \| "close_case", "reason_note": "...", "platform": "Mobile"}` -> Cập nhật DB & ghi bất biến vào Audit Trail. |
| `GET /api/timeline/<user_id>` *(hoặc `/api/events/<id>/timeline`)* | Web & Mobile | Đối chiếu 4 kênh Baseline vs Kỳ hiện tại + dòng thời gian chi tiết (tự ẩn chi tiết nếu là `viewer`). |
| `GET /api/logs` & `GET /api/logs/<id>/detail` | Web | Tra cứu nhật ký phân trang, sắp xếp & lấy `raw_detail` (trả `403` cho `viewer` & `admin`). |
| `POST /api/replay/start` *(hoặc `/api/demo/replay`)* | Web & Mobile | Phát lại kịch bản (`scenario_a` / `scenario_b1`), sinh mã `Run ID` mới đồng bộ toàn hệ thống. |
| `GET /api/spatial/geofence` | Web & Mobile | Xuất chuẩn PostGIS `GeoJSON FeatureCollection` các vùng Geofence cơ sở và điểm truy cập vượt ranh giới. |
| `GET /api/audit` & `GET /api/audit/export?format=csv` | Web | Truy vấn sổ cái kiểm toán Web/Mobile và tải báo cáo `CSV` / `JSON`. |

---

## 7. Kiểm thử Tự động trước khi Tạo Pull Request về `main`

Trước khi đẩy code từ `develop`, `develop2`, `develop3`, `develop4` và tạo Pull Request về `main`, các thành viên chạy lệnh sau để đảm bảo không làm hỏng phân quyền RBAC hay API chung:

```powershell
cd datawatch_project
.\venv\Scripts\python.exe manage.py test dashboard -v 2
```
*(Tất cả **9/9 test cases** hiện đang đạt `OK` 100%).*

