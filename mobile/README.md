# DataWatch Mobile (Flutter, Android)

App theo dõi và duyệt cảnh báo, dùng chung API Django với Web. Hỗ trợ song ngữ **Anh – Việt (EN/VI)** và giao diện **Sáng / Tối (Light / Dark Graphite)** đồng bộ với Web Portal.

## Chạy

1. Mở backend cho cả mạng LAN:
   ```
   cd datawatch_project
   python manage.py runserver 0.0.0.0:8000
   ```
2. Chạy app:
   ```
   cd mobile
   flutter pub get
   flutter run
   ```
3. Ở màn hình đăng nhập, nhập **Server address**:
   - Máy ảo Android: `http://10.0.2.2:8000` (mặc định)
   - Điện thoại thật cùng Wi-Fi: `<IP máy tính>:8000`, xem IP bằng lệnh `ipconfig`
   - ngrok / Cloudflare Tunnel: dán nguyên địa chỉ `https://...`

Nếu điện thoại không kết nối được, kiểm tra Windows Firewall có cho Python nhận kết nối ở mạng đang dùng không.

## Build APK và test

```
flutter build apk --release
flutter test
```

APK nằm ở `build/app/outputs/flutter-apk/app-release.apk`. Bản này ký bằng khóa debug: đủ để cài khi demo, chưa dùng được để đăng Google Play.

## Cấu trúc

- `lib/api_client.dart`: gọi API, xử lý lỗi (bao gồm Đăng ký, Quên mật khẩu OTP, Đổi mật khẩu, Đổi tên tài khoản Admin, Raw Log Detail, Monitored Users, Reset Sandbox)
- `lib/app_state.dart`: phiên đăng nhập, giao diện Sáng/Tối, ngôn ngữ VI/EN, đồng bộ mỗi 5 giây
- `lib/i18n.dart`: từ điển song ngữ Anh – Việt đồng bộ với Web
- `lib/models.dart`: dữ liệu và quyền RBAC do server trả về
- `lib/screens/`: Login, Register, Forgot Password (OTP 3 bước), Home, Monitored Users, Cases, Case Review, Behavior, Replay, Audit trail, Profile
- `lib/charts.dart`: đồng hồ điểm và biểu đồ (hỗ trợ cả Light & Dark Graphite)

App cho phép HTTP không mã hóa vì backend demo chạy trong mạng LAN.
