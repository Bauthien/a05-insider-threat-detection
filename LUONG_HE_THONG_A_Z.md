# Giải thích Luồng Hoạt Động Hệ Thống DataWatch / INSIGHT SECURITY (Từ A–Z)

Tài liệu này giải thích ngắn gọn, dễ hình dung cho cả nhóm: **mỗi trang trên Web & Mobile dùng để làm gì**, **dữ liệu đi từ đâu**, **các trang liên kết với nhau như thế nào** và **luồng demo khép kín từ A–Z**.

---

## 1. Bức tranh tổng thể: Dữ liệu đi như thế nào?

```mermaid
flowchart LR
    A["1. Dữ liệu giả lập / CERT<br/>(seed_data.py + services.py + scoring_engine.py)"] --> B[("2. CSDL dùng chung<br/>PostgreSQL / PostGIS (12 bảng)<br/>hoặc SQLite khi test nhanh")]
    B --> C["3. Backend Django + DRF<br/>JWT Auth + RBAC 4 vai trò<br/>REST API (/api/*)"]
    C --> D["4. Web Portal (9 phân hệ)<br/>http://127.0.0.1:8000"]
    C --> E["5. Flutter Mobile App<br/>(Overview + Case Review)"]
    D <-->|"Đồng bộ qua API + AuditLog"| E
```

* **Một nguồn sự thật duy nhất:** Web và Mobile gọi chung một Backend Django (`/api/*`), dùng chung `Run ID`, `Model Version`, ngưỡng `Threshold (50–90)` và bảng `AuditLog`.
* **Nguyên tắc cốt lõi (DSS – Human-in-the-loop):** Hệ thống **không tự kết tội hay khóa tài khoản**. Mọi điểm `0–100` đều kèm ghi chú `Illustrative score; not a verdict`, chỉ giúp chuyên viên xếp thứ tự ưu tiên rồi tự kiểm tra và ghi lý do quyết định.

---

## 2. Từng trang dùng để làm gì & liên kết với nhau ra sao?

### Bước 0: Đăng nhập (`/login`)
* **Dùng để:** Xác thực bằng tài khoản hệ thống (`admin`, `analyst`, `manager`, `viewer`) và cấp JWT token + phân quyền RBAC.
* **Liên kết:** Đăng nhập xong tự chuyển vào `/overview`. Nếu chưa đăng nhập mà mở trang khác hoặc gọi API sẽ bị đẩy về `/login` (Web) hoặc trả `401` (API).

### Trang 1: Tổng quan (`/overview`) — *Trung tâm điều khiển chính*
* **Dùng để:** Xem toàn cảnh tình hình trong kỳ quan sát (`24h / 5d / 7d`): 5 thẻ KPI, 4 biểu đồ xu hướng/phân bố và bảng `Risk Events` (nổi bật nhất là `EV-210` của `U-015`).
* **Thao tác chính:**
  * Chọn kịch bản (`Scenario A – Normal Baseline` hoặc `Scenario B1 – CERT Insider Pattern`) → bấm **`Start / Analyze`** (`POST /api/replay/start`) để sinh `Run ID` mới.
  * Kéo thanh **`Threshold` (`50–90`)** (`GET /api/overview?threshold=...`) để thử tăng/giảm độ nhạy cảnh báo mà không cần train lại model.
  * Bấm vào một sự kiện (`EV-210`) để xem panel giải thích nhanh (`3 thanh tín hiệu`: *File activity*, *Time deviation*, *Device pattern*).
* **Liên kết đi tiếp:**
  * Bấm **`Open review`** hoặc chọn sự kiện → nhảy sang **Trang 6 (`/cases`)** để xử lý hồ sơ.
  * Bấm vào mã user (`U-015`) → nhảy sang **Trang Timeline (`/timeline/U-015`)**.

### Trang 2: Giám sát hoạt động (`/logs`)
* **Dùng để:** Tra cứu nhật ký thô trên **4 kênh** (`Logon`, `File`, `Device`, `Email`), lọc theo loại kênh, thời gian, user, trạng thái bất thường.
* **Điểm bảo mật (RBAC):** Khi bấm vào 1 dòng log để xem `raw_detail` (`/api/logs/<id>/detail` — đường dẫn file nhạy cảm, mã USB, địa chỉ email đích):
  * `analyst` xem được (`200`).
  * `viewer` và `admin` bị chặn (`403 Restricted by RBAC` — tách biệt nhiệm vụ).
* **Liên kết:** Dùng để kiểm chứng bằng chứng thô khi đang điều tra một sự kiện từ `/overview` hoặc `/cases`.

### Trang 3: Phát hiện bất thường (`/anomalies`)
* **Dùng để:** Gom nhóm và thống kê các **mẫu hành vi bất thường** (đăng nhập ngoài giờ, truy cập file lạ, copy file hàng loạt, cắm USB lạ, gửi email đáng ngờ, tăng đột biến tần suất), kèm thời điểm phát hiện đầu tiên/gần nhất và số lần lặp lại.
* **Liên kết:** Bấm vào dòng bất thường của user để mở điều tra ở `/cases` hoặc xem lịch sử ở `/timeline/<user_id>`.

### Trang 4: Phân tích rủi ro (`/risk-analysis`)
* **Dùng để:** Xếp hạng rủi ro theo tài khoản (`0–100`, Top tài khoản rủi ro cao nhất), phân bố rủi ro theo phòng ban (`Finance`, `R&D`, `IT`, `HR`, `Operations`) và vị trí địa lý (`PostGIS Geofence` qua `/api/spatial/geofence`).
* **Liên kết:** Giúp xác định **tài khoản/phòng ban nào** đang lệch nhiều nhất so với baseline để ưu tiên xem ở `/timeline/<user_id>` hoặc `/cases`.

### Trang 5: Cảnh báo bảo mật (`/alerts`)
* **Dùng để:** Hàng đợi quản lý cảnh báo theo trạng thái xử lý (`Tất cả`, `Mới`, `Đang xác minh`, `Đã xử lý`, `Đã loại bỏ`), gán nhân viên phụ trách (`/api/cases/<event_id>/assign`) và cập nhật trạng thái nhanh.
* **Liên kết:** Là danh sách điều phối công việc trước khi chuyên viên mở chi tiết ở `/cases`.

### Trang 6: Điều tra sự kiện (`/cases`) & Dòng thời gian (`/timeline/<user_id>`)
* **Dùng để:** Đây là nơi **con người ra quyết định (Human-in-the-loop)** đối với từng hồ sơ (ví dụ `EV-210` của `U-015`).
  * **`/timeline/<user_id>`:** So sánh hành vi **Baseline (30 ngày bình thường)** vs **Kỳ hiện tại** theo từng kênh và xem dòng thời gian theo giờ (vd: `02:15 AM` đăng nhập ngoài vùng Geofence → `02:24 AM` copy hàng loạt file → `02:35 AM` cắm USB).
  * **`/cases`:** Xem 3 tín hiệu giải thích, nhập **`Decision note`** (bắt buộc không được để trống) rồi bấm hành động (`Open review`, `Keep monitoring`, `Escalate`, `Mark false positive`, hoặc `Close case` dành cho `manager`).
* **Liên kết:** Mọi quyết định lưu ở đây (`POST /api/cases/<event_id>/decision`) sẽ **tự động ghi ngay vào Audit Trail (`/audit`)** và **đồng bộ lên Mobile (`/api/mobile/overview`)**.

### Trang 7: Quản lý tài khoản giám sát (`/monitored-users`)
* **Dùng để:** Xem danh sách **25 tài khoản nội bộ giả lập** (`U-001`..`U-091`), phòng ban, chức vụ, điểm rủi ro và trạng thái tài khoản.
* **Điểm bảo mật:** Nếu đăng nhập bằng `viewer`, toàn bộ mã user bị ẩn danh thành `USR-A01..USR-A25`.
* **Liên kết:** Bấm vào một user để mở `/timeline/<user_id>` xem hồ sơ hành vi của người đó.

### Trang 8: Báo cáo thống kê (`/reports`) & Nhật ký kiểm toán (`/audit`)
* **Dùng để:**
  * `/reports`: Tổng hợp số liệu bất thường, so sánh phòng ban, thống kê sự cố để phục vụ báo cáo.
  * `/audit`: Sổ cái kiểm toán ghi nhận **mọi quyết định từ cả Web và Mobile** (ai duyệt, lúc nào, hành động gì, lý do `Decision note`, nền tảng `Platform = Web | Mobile`, `Run ID`). Bảng này bị khóa sửa/xóa ở mức DB bằng Trigger PostgreSQL và hỗ trợ xuất `CSV / JSON` (`/api/audit/export`).

### Trang 9: Cài đặt & Model Lab (`/admin-panel` / `/settings`) + Hồ sơ cá nhân (`/profile`)
* **Dùng để:** Dành cho `admin` quản lý user hệ thống, bật/tắt chế độ sandbox, chuyển đổi mô hình chấm điểm trong **Model Lab** (Demo Rule / Statistical Baseline / Isolation Forest / Autoencoder) và xem các chỉ số đánh giá (`PR-AUC`, `Event Recall`, `False Alerts/User-Day`, `Latency`).
* **Lưu ý phân quyền:** `admin` quản trị hệ thống nhưng **không được tự duyệt case và không được xem `raw_detail`**.

---

## 3. Luồng demo khép kín từ A–Z (Web ↔ Mobile)

1. **Sinh & nạp dữ liệu:** Chạy `seed_data` (hoặc bấm `Start / Analyze` trên `/overview`) → sinh log 4 kênh + chấm điểm rủi ro.
2. **Phát hiện & Lọc ngưỡng:** Trên `/overview`, thấy `EV-210` (`U-015`) đạt `86/100`; kéo `Threshold` (`60 ↔ 80`) để lọc danh sách ưu tiên.
3. **Kiểm chứng ngữ cảnh:** Mở `/timeline/U-015` xem độ lệch Baseline vs Current, qua `/logs` xem `raw_detail` (chỉ `analyst` xem được).
4. **Ra quyết định (Web hoặc Mobile):** Trên ứng dụng Flutter Mobile (hoặc `/cases`), nhập `Decision note` bắt buộc và bấm `Open review` (`platform = "Mobile"`).
5. **Đối soát & Đóng hồ sơ:** F5 lại Web → `/cases` và `/audit` hiển thị ngay quyết định từ `Mobile`; `manager` vào đóng hồ sơ (`Close case`) và xuất báo cáo CSV ở `/audit`.

