# Thiết kế app Mobile DataWatch (Thành viên 4)

**Mục đích:** theo dõi và duyệt cảnh báo trên điện thoại; quyết định trên Mobile hiện ngay trên Web và Audit Trail.

**Phạm vi:** Flutter Android trong `mobile/`, giao diện tiếng Anh, dùng API Django có sẵn, không sửa backend.

| Màn hình | Nội dung | API |
|---|---|---|
| Login | Tài khoản, chọn nhanh tài khoản demo, địa chỉ server | `POST /api/auth/login` |
| Home | Signals to review, activity timeline, Review list có lọc | `GET /api/overview`, `GET /api/mobile/overview` |
| Cases / Case Review | Điểm, tín hiệu, Decision note, nút duyệt | `GET /api/cases`, `GET /api/cases/{id}`, `POST /api/cases/{id}/decision` |
| Replay | Xem trước rồi áp dụng ngưỡng 50–90 và cửa sổ 1/5/7 ngày | `GET /api/overview?threshold=&window=`, `POST /api/threshold` |
| Profile | Vai trò, run ID, model version, đăng xuất | – |

**Quy tắc**
- Quyền lấy từ `permissions` do server trả về, không suy ra từ tên vai trò. Server vẫn là nơi chặn cuối cùng.
- Viewer không thấy tóm tắt hồ sơ, log liên quan, lịch sử duyệt và nút duyệt.
- Mức rủi ro luôn có chữ kèm màu. Điểm luôn kèm "Illustrative score; not a verdict".
- Decision note bắt buộc; mọi thao tác ghi gửi `platform: "Mobile"`.
- Tải lại mỗi 5 giây khi app đang mở và ngay sau mỗi thao tác ghi. Token hết hạn thì về Login.
- Mức tín hiệu: từ 80 là Elevated, từ 40 là Check, còn lại Normal.

**Các cách đã cân nhắc:** Flutter thuần + polling (đã chọn); WebSocket (nhanh hơn nhưng phải sửa backend); WebView (nhanh hơn nhưng không đúng yêu cầu Flutter).

**Không làm:** iOS, thông báo đẩy, chạy offline, phát lại kịch bản từ Mobile.
