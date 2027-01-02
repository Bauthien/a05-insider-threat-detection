# Kịch bản Kiểm thử Chức năng Hệ thống (DataWatch / INSIGHT SECURITY – A05)

## 1. Cách chạy kiểm thử tự động
Đảm bảo server đang chạy tại `http://127.0.0.1:8000`:
```powershell
cd d:\HTHTRQĐ\a05-insider-threat-detection\datawatch_project
.\venv\Scripts\python.exe test_functional.py
```

## 2. Danh sách Test Case Chức năng (TC-01 → TC-10)

| Mã TC | Nhóm chức năng | Bước thực hiện / API kiểm tra | Kết quả kỳ vọng |
| :--- | :--- | :--- | :--- |
| **TC-01** | Xác thực JWT & Bảo vệ phiên | Gọi `/api/overview` không token; đăng nhập 4 tài khoản (`admin`, `analyst`, `manager`, `viewer`) qua `POST /api/auth/login` | Chưa đăng nhập trả `401`; 4 vai trò nhận JWT token hợp lệ (`200`) |
| **TC-02** | 9 Phân hệ Web Portal | Truy cập các route `/login`, `/overview`, `/logs`, `/anomalies`, `/risk-analysis`, `/alerts`, `/cases`, `/timeline/U-015`, `/monitored-users`, `/reports`, `/admin-panel` | Tất cả route phản hồi `200`/`302`, không lỗi server `500` |
| **TC-03** | Overview & Giải thích điểm | `analyst` gọi `GET /api/overview?threshold=70` | Có sự kiện `EV-210` (`U-015`) điểm `>= 75/100`, kèm 3 tín hiệu giải thích và ghi chú `Illustrative score; not a verdict` |
| **TC-04** | What-if Threshold & 25 User giả | Đổi `threshold=60, 70, 80` và gọi `GET /api/monitored-users` | Số lượng High giảm dần khi tăng ngưỡng (`60 >= 70 >= 80`); đủ `25` user giả lập |
| **TC-05** | Nhật ký 4 kênh & RBAC `raw_detail` | Lọc `/api/logs` theo `Logon`, `File`, `Device`, `Email`; gọi `/api/logs/<id>/detail` bằng `analyst`, `viewer`, `admin` | Đủ dữ liệu 4 kênh; `analyst` trả `200`, `viewer` và `admin` bị chặn `403` |
| **TC-06** | Ẩn danh Viewer & Khóa Replay | `viewer` gọi `/api/overview` và `POST /api/replay/start` | Tên user ẩn danh dạng `USR-Axx`; `POST /api/replay/start` trả `403` |
| **TC-07** | Human-in-the-loop & Đồng bộ Mobile–Web | Gửi `POST /api/cases/EV-210/decision` với `reason_note` rỗng, sau đó gửi hợp lệ kèm `platform="Mobile"`, kiểm tra `/api/audit` và `/api/mobile/overview` | Rỗng lý do bị chặn `400`; gửi hợp lệ lưu thành công (`200`) và hiện ngay ở `Audit Trail` với `platform=Mobile` |
| **TC-08** | Duyệt đóng hồ sơ & Xuất CSV | `manager` gửi `action="close_case"` và tải `/api/audit/export?format=csv` | Đóng hồ sơ thành công (`200`) và xuất file CSV có dữ liệu |
| **TC-09** | Không gian PostGIS Geofence | Gọi `GET /api/spatial/geofence` | Trả về chuẩn GeoJSON `FeatureCollection` |
| **TC-10** | Phát lại Kịch bản A & Khôi phục B1 | `POST /api/replay/start` với `scenario_a` (`seed=42`), kiểm tra số cảnh báo High, sau đó khôi phục `scenario_b1` | Kịch bản A có `High = 0`; khôi phục B1 thành công |

