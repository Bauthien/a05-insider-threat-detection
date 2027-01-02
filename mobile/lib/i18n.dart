/// Bilingual English / Vietnamese localization matching the Web portal (i18n.js).
library;

import 'package:flutter/material.dart';

enum AppLang { en, vi }

/// Provides the current language to any descendant widget.
class LangScope extends InheritedWidget {
  const LangScope({super.key, required this.lang, required super.child});

  final AppLang lang;

  static AppLang of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LangScope>()?.lang ??
      AppLang.en;

  @override
  bool updateShouldNotify(LangScope old) => old.lang != lang;
}

/// Short helper: `tr(context, 'Sign in')` returns the English or Vietnamese string.
String tr(BuildContext context, String en) =>
    translate(LangScope.of(context), en);

String translate(AppLang lang, String en) =>
    lang == AppLang.vi ? (_vi[en] ?? en) : en;

String trWindow(BuildContext context, int days) {
  final vi = LangScope.of(context) == AppLang.vi;
  if (vi) return days == 1 ? '1 ngày' : '$days ngày';
  return days == 1 ? '1 day' : '$days days';
}

String trCasesCount(BuildContext context, int count) {
  if (LangScope.of(context) == AppLang.vi) return '$count hồ sơ';
  return count == 1 ? '1 case' : '$count cases';
}

String trOpenCases(BuildContext context, int count) {
  if (LangScope.of(context) == AppLang.vi) return '$count hồ sơ đang mở';
  return '$count open ${count == 1 ? 'case' : 'cases'}';
}

String trScoredAtLeast(BuildContext context, int threshold) =>
    LangScope.of(context) == AppLang.vi
    ? 'điểm từ $threshold trở lên'
    : 'scored $threshold or higher';

String trWaitingTooltip(BuildContext context, int count) =>
    LangScope.of(context) == AppLang.vi
    ? '$count hồ sơ đang chờ xử lý'
    : '$count waiting for a decision';

String trTrendReadout(BuildContext context, String label, int count) {
  if (LangScope.of(context) == AppLang.vi) {
    return '$label: $count tín hiệu bất thường';
  }
  return '$label: $count unusual ${count == 1 ? 'signal' : 'signals'}';
}

String trHighStartsAt(BuildContext context, int threshold, String disclaimer) =>
    LangScope.of(context) == AppLang.vi
    ? 'Mức Cao bắt đầu từ $threshold. $disclaimer.'
    : 'High starts at $threshold. $disclaimer.';

String trShowingLatest(BuildContext context, int count) =>
    LangScope.of(context) == AppLang.vi
    ? 'Đang hiển thị $count bản ghi mới nhất. Xem thêm trên Web.'
    : 'Showing the latest $count. See the Web for older ones.';

String trRiskStatus(BuildContext context, String level) =>
    translate(LangScope.of(context), level);

const Map<String, String> _vi = {
  // Brand & common
  'Insider risk monitoring. Research demo with synthetic data.':
      'Giám sát rủi ro nội bộ. Bản demo nghiên cứu với dữ liệu giả lập.',
  'Illustrative score; not a verdict': 'Điểm tham khảo; không phải kết luận',
  'Cancel': 'Hủy',
  'Try again': 'Thử lại',
  'Show all': 'Hiện tất cả',
  'All': 'Tất cả',
  'Save': 'Lưu',
  'Close': 'Đóng',
  'Back': 'Quay lại',
  'Continue': 'Tiếp tục',
  'DEMO': 'DEMO',
  'DEMO CASE': 'HỒ SƠ DEMO',
  'Toggle light or dark theme': 'Chuyển giao diện Sáng / Tối',
  'Switch language': 'Đổi ngôn ngữ (VI / EN)',

  // Risk levels, actions, statuses
  'High': 'Cao',
  'Medium': 'Trung bình',
  'Low': 'Thấp',
  'Critical': 'Nghiêm trọng',
  'Elevated': 'Tăng cao',
  'Check': 'Kiểm tra',
  'Normal': 'Bình thường',
  'Review': 'Xác minh',
  'Monitor': 'Theo dõi',
  'Pending': 'Chờ xử lý',
  'Unverified': 'Chưa xác minh',
  'In Review': 'Đang xác minh',
  'Monitoring': 'Đang theo dõi',
  'Escalated': 'Đã leo thang',
  'Closed': 'Đã đóng',
  'Dismissed': 'Đã loại bỏ',
  'Under Review': 'Đang xác minh',
  'Under Watch': 'Đang theo dõi',

  // Login
  'RBAC ACCESS PORTAL': 'CỔNG TRUY CẬP PHÂN QUYỀN RBAC',
  'Insider Risk DSS': 'Giám sát an ninh',
  'Sign in to DataWatch': 'Đăng nhập DataWatch',
  'Authenticate with your portal credentials to access your role-scoped workspace.':
      'Xác thực tài khoản để truy cập không gian làm việc theo đúng phân quyền RBAC.',
  'Username': 'Tên đăng nhập',
  'Password': 'Mật khẩu',
  'Show password': 'Hiện mật khẩu',
  'Hide password': 'Ẩn mật khẩu',
  'Server address': 'Địa chỉ máy chủ',
  'Example: 192.168.1.5:8000': 'Ví dụ: 192.168.1.5:8000',
  'Sign in': 'Đăng nhập',
  'Signing in…': 'Đang đăng nhập…',
  'Forgot password?': 'Quên mật khẩu?',
  'Or continue with': 'Hoặc đăng nhập nhanh bằng',
  'Powered by Firebase Authentication & Zalo OAuth v4':
      'Liên kết bảo mật qua Firebase Authentication & Zalo OAuth v4',
  "Don't have an account?": 'Chưa có tài khoản?',
  'Create an account': 'Đăng ký ngay',
  'Create account': 'Đăng ký tài khoản',
  'QUICK DEMO ACCOUNT': 'TÀI KHOẢN DEMO NHANH',
  'Tap to auto-sign in': 'Bấm để chuyển nhanh vai trò demo',
  'Or sign in with a demo account': 'Hoặc đăng nhập nhanh bằng tài khoản demo',
  'Enter your username and password.': 'Vui lòng nhập tên đăng nhập và mật khẩu.',
  'Reviews cases': 'Xem & xác minh hồ sơ',
  'Reviews and closes cases': 'Xác minh và đóng hồ sơ',
  'Runs the demo, no case decisions': 'Chạy demo & quản trị, không duyệt hồ sơ',
  'Sees anonymized data only': 'Chỉ xem dữ liệu ẩn danh',
  'Welcome': 'Xin chào',
  'Password reset complete. Sign in with your new password.':
      'Đặt lại mật khẩu thành công. Hãy đăng nhập bằng mật khẩu mới.',

  // Register
  'NEW ACCOUNT REGISTRATION': 'ĐĂNG KÝ TÀI KHOẢN MỚI',
  'Least-Privilege RBAC · Viewer Default': 'RBAC Quyền tối thiểu · Mặc định Viewer',
  'Create your DataWatch account': 'Tạo tài khoản DataWatch',
  'Create a DataWatch account': 'Tạo tài khoản DataWatch',
  'Set up your credentials to access the security monitoring workspace.':
      'Thiết lập thông tin đăng nhập để truy cập không gian giám sát an ninh.',
  'New self-registered accounts start with Viewer (read-only) access.':
      'Tài khoản tự đăng ký mặc định có quyền Viewer (chỉ xem).',
  'Full Name': 'Họ và tên',
  'Display name': 'Tên hiển thị',
  'Email (optional)': 'Email (tùy chọn)',
  'Email (optional, for password reset)': 'Email (tùy chọn, để khôi phục mật khẩu)',
  'Confirm password': 'Xác nhận mật khẩu',
  'Re-enter password': 'Nhập lại mật khẩu',
  'Min. 6 characters': 'Tối thiểu 6 ký tự',
  'Minimum 6 characters': 'Tối thiểu 6 ký tự',
  'Or continue quickly with': 'Hoặc tiếp tục nhanh bằng',
  'Already have an account?': 'Đã có tài khoản?',
  '3–32 chars: letters, numbers, . _ -': '3–32 ký tự: chữ, số và . _ -',
  'Creating account…': 'Đang tạo tài khoản…',
  'Already have an account? Sign in': 'Đã có tài khoản? Đăng nhập',
  'Username must be 3–32 characters using letters, numbers, ".", "_", or "-".':
      'Tên đăng nhập dài 3–32 ký tự, chỉ gồm chữ, số, ".", "_" hoặc "-".',
  'Please enter a valid email address.': 'Vui lòng nhập địa chỉ email hợp lệ.',
  'Password must be at least 6 characters.': 'Mật khẩu phải có ít nhất 6 ký tự.',
  'Password and confirmation do not match.': 'Mật khẩu xác nhận không khớp.',

  // Forgot password
  'Reset password': 'Đặt lại mật khẩu',
  'Step 1 of 3 · Request code': 'Bước 1/3 · Yêu cầu mã OTP',
  'Step 2 of 3 · Verify 6-digit code': 'Bước 2/3 · Xác minh mã 6 số',
  'Step 3 of 3 · Set new password': 'Bước 3/3 · Đặt mật khẩu mới',
  'Enter your registered email or username to receive a 6-digit OTP code.':
      'Nhập email đã đăng ký hoặc tên đăng nhập để nhận mã OTP 6 số.',
  'Email or username': 'Email hoặc tên đăng nhập',
  'Send verification code': 'Gửi mã xác nhận',
  'Sending code…': 'Đang gửi mã…',
  '6-digit verification code': 'Mã xác nhận 6 số',
  'Verify code': 'Xác minh mã',
  'Verifying…': 'Đang xác minh…',
  'Resend code': 'Gửi lại mã',
  'New password': 'Mật khẩu mới',
  'Confirm new password': 'Xác nhận mật khẩu mới',
  'Update password': 'Cập nhật mật khẩu',
  'Updating…': 'Đang cập nhật…',
  'Sandbox OTP (SMTP not configured):': 'Mã OTP Sandbox (chưa cấu hình SMTP):',
  'Enter your registered email or username.':
      'Vui lòng nhập email đã đăng ký hoặc tên đăng nhập.',
  'Enter the exact 6-digit verification code.':
      'Vui lòng nhập đúng mã xác nhận gồm 6 chữ số.',

  // Navigation & HomeShell
  'Home': 'Tổng quan',
  'Cases': 'Hồ sơ',
  'Replay': 'Mô phỏng',
  'Profile': 'Tài khoản',
  'Waiting for a decision': 'Đang chờ quyết định',
  'Nothing is waiting. New cases appear here.':
      'Không có hồ sơ chờ. Hồ sơ mới sẽ xuất hiện tại đây.',
  'Sign out and change server': 'Đăng xuất & đổi máy chủ',

  // Overview
  'Signals to review': 'Tín hiệu cần xác minh',
  'Review list': 'Danh sách xác minh',
  'No events match this filter.': 'Không có sự kiện nào khớp bộ lọc.',
  'Activity deviation over time': 'Biến động hành vi bất thường theo thời gian',
  'No trend data for this window.': 'Chưa có dữ liệu xu hướng cho kỳ này.',
  'Activity timeline': 'Dòng thời gian hoạt động',
  'Monitored users': 'Tài khoản giám sát',
  'Anomalies': 'Bất thường',
  'High-risk users': 'User rủi ro cao',
  'View directory': 'Xem danh sách',

  // Monitored Users Directory
  'Search user, department or role': 'Tìm mã user, phòng ban hoặc chức vụ',
  'No monitored users match.': 'Không tìm thấy tài khoản giám sát phù hợp.',
  'Home zone': 'Vùng cơ sở',
  'Anomalies detected': 'Bất thường phát hiện',

  // Cases
  'Search user, event or pattern': 'Tìm user, mã sự kiện hoặc mẫu hành vi',
  'Clear search': 'Xóa tìm kiếm',
  'No cases match. Try another search or status.':
      'Không có hồ sơ khớp. Thử từ khóa hoặc trạng thái khác.',

  // Case Review
  'Case review': 'Chi tiết hồ sơ',
  'Anomaly score': 'Điểm bất thường',
  'Evidence / model signals': 'Bằng chứng / Tín hiệu mô hình',
  'Activity deviation': 'Độ lệch hoạt động',
  'Timeline gap': 'Độ lệch thời gian',
  'Device pattern': 'Mẫu thiết bị / USB',
  'Decision status': 'Trạng thái xử lý',
  'Compare with normal behavior': 'So sánh với hành vi bình thường',
  'Case details': 'Thông tin hồ sơ',
  'Event': 'Mã sự kiện',
  'Department': 'Phòng ban',
  'Pattern': 'Mẫu bất thường',
  'Occurred': 'Thời điểm',
  'Assigned to': 'Người phụ trách',
  'Run ID': 'Mã lần chạy',
  'Model version': 'Phiên bản mô hình',
  'Decision note': 'Lý do quyết định',
  'What did you verify, and why this decision?':
      'Bạn đã xác minh những gì và vì sao chọn quyết định này?',
  'Required. Saved permanently in the audit trail.':
      'Bắt buộc. Được lưu bất biến vào nhật ký kiểm toán.',
  'Enter a reason before saving.': 'Vui lòng nhập lý do trước khi lưu.',
  'Saving…': 'Đang lưu…',
  'Open review': 'Mở xác minh',
  'Keep monitoring': 'Tiếp tục theo dõi',
  'Escalate case': 'Leo thang sự cố',
  'Mark false positive': 'Báo động giả',
  'Close case': 'Đóng hồ sơ',
  'Review opened.': 'Đã mở xác minh hồ sơ.',
  'Case kept under monitoring.': 'Đã chuyển sang theo dõi.',
  'Case escalated.': 'Đã leo thang hồ sơ.',
  'Marked as false positive.': 'Đã đánh dấu báo động giả.',
  'Case closed.': 'Đã đóng hồ sơ.',
  'Close this case?': 'Đóng hồ sơ này?',
  'It leaves the open queue on Web and Mobile.':
      'Hồ sơ sẽ rời hàng đợi mở trên cả Web và Mobile.',
  'Escalate this case?': 'Leo thang hồ sơ này?',
  'It will be flagged as Escalated for Security Manager review.':
      'Hồ sơ sẽ được gắn cờ Leo thang để Quản lý bảo mật xử lý.',
  'Mark as false positive?': 'Đánh dấu báo động giả?',
  'This dismisses the alert and records your rationale in the audit trail.':
      'Cảnh báo sẽ được loại bỏ và lý do được ghi vào nhật ký kiểm toán.',
  'Related activity': 'Hoạt động liên quan',
  'No related activity in this scenario.':
      'Không có hoạt động liên quan trong kịch bản này.',
  'Decision history': 'Lịch sử quyết định',
  'No decisions recorded yet.': 'Chưa có quyết định nào được ghi nhận.',
  'Read-only access. Case details and activity logs are hidden for your role.':
      'Quyền chỉ xem. Chi tiết hồ sơ và nhật ký hoạt động bị ẩn theo vai trò.',
  'Read-only access. Your role cannot record case decisions.':
      'Quyền chỉ xem. Vai trò của bạn không được ghi quyết định xử lý hồ sơ.',
  'Outside authorized area': 'Ngoài vùng địa lý được phép (Geofence)',
  'Tap a log entry to inspect raw evidence':
      'Chạm vào một dòng nhật ký để xem chi tiết bằng chứng thô',
  'Raw log evidence': 'Chi tiết nhật ký thô (Raw Detail)',
  'Restricted by RBAC': 'Bị chặn bởi phân quyền RBAC',
  'Source IP': 'IP nguồn',
  'Location': 'Vị trí',
  'Device': 'Thiết bị',
  'Raw payload': 'Dữ liệu thô',

  // Behavior
  'Baseline vs current': 'Hành vi chuẩn (Baseline) vs Hiện tại',
  'Normal baseline': 'Mức chuẩn 30 ngày',
  'Current period': 'Kỳ hiện tại',
  'Context summary': 'Tóm tắt ngữ cảnh',
  'Your role sees totals only. Individual events are hidden.':
      'Vai trò của bạn chỉ xem số liệu tổng. Chi tiết từng sự kiện bị ẩn.',
  'No activity of this type.': 'Không có hoạt động thuộc kênh này.',

  // Replay
  'Current run': 'Phiên chạy hiện tại',
  'Scenario': 'Kịch bản',
  'Live replay': 'Mô phỏng kịch bản trực tiếp',
  'Scenario A': 'Kịch bản A',
  'Scenario B1': 'Kịch bản B1',
  'CERT insider pattern': 'Kịch bản rò rỉ nội bộ CERT',
  'Run replay': 'Chạy mô phỏng',
  'Running…': 'Đang chạy…',
  'Reset sandbox': 'Đặt lại Sandbox',
  'Reset demo sandbox?': 'Đặt lại dữ liệu Sandbox?',
  'Resets threshold to 70, window to 5 days, and regenerates synthetic events.':
      'Đặt lại ngưỡng về 70, cửa sổ 5 ngày và tái tạo toàn bộ dữ liệu giả lập.',
  'Sandbox reset cleanly.': 'Đã đặt lại Sandbox thành công.',
  'Switch scenario?': 'Chuyển kịch bản?',
  'Everyone on Web and Mobile will see the new scenario, and its cases are loaded again from the start.':
      'Tất cả người dùng Web và Mobile sẽ thấy kịch bản mới và danh sách hồ sơ được tải lại từ đầu.',
  'Switch and run': 'Chuyển và chạy',
  'Read-only access. Your role cannot run a replay or change the alert policy.':
      'Quyền chỉ xem. Vai trò của bạn không thể chạy mô phỏng hoặc đổi ngưỡng cảnh báo.',
  'Alert threshold': 'Ngưỡng cảnh báo (What-if)',
  'Scores at or above the threshold are High / Review. The model is not retrained.':
      'Điểm từ ngưỡng trở lên là Cao / Xác minh. Mô hình không cần huấn luyện lại.',
  'Time window': 'Cửa sổ thời gian',
  'Preview': 'Xem trước',
  'Alerts now': 'Cảnh báo hiện tại',
  'Apply to Web and Mobile': 'Áp dụng cho cả Web & Mobile',
  'Applying…': 'Đang áp dụng…',
  'Discard changes': 'Hủy thay đổi',

  // Profile & Audit
  'Role': 'Vai trò',
  'Appearance & language': 'Giao diện & Ngôn ngữ',
  'Theme': 'Chủ đề',
  'Light': 'Sáng',
  'Dark': 'Tối',
  'Language': 'Ngôn ngữ',
  'Your access': 'Phân quyền RBAC của bạn',
  'Case decisions': 'Duyệt hồ sơ',
  'Close cases': 'Đóng hồ sơ',
  'Activity logs': 'Nhật ký hoạt động',
  'Raw log detail': 'Chi tiết log thô',
  'Alert policy': 'Ngưỡng cảnh báo',
  'Rename account': 'Đổi tên tài khoản',
  'Allowed': 'Được phép',
  'Read-only': 'Chỉ xem',
  'Not allowed': 'Không được phép',
  'Visible': 'Hiển thị',
  'Hidden': 'Bị ẩn',
  'Can change': 'Có thể đổi',
  'Restricted': 'Bị chặn',
  'Sync with Web': 'Đồng bộ với Web',
  'Server': 'Máy chủ',
  'Last sync': 'Đồng bộ gần nhất',
  'Copy JWT token': 'Sao chép JWT token',
  'JWT Bearer token copied.': 'Đã sao chép JWT Bearer token.',
  'Change password': 'Đổi mật khẩu',
  'Current password': 'Mật khẩu hiện tại',
  'Password updated successfully.': 'Đổi mật khẩu thành công.',
  'Save account name': 'Lưu tên tài khoản',
  'Account name updated.': 'Đã cập nhật tên tài khoản.',
  'Only System Admin can rename login accounts.':
      'Chỉ Quản trị hệ thống (Admin) mới có quyền đổi tên tài khoản.',
  'Open audit trail': 'Mở nhật ký kiểm toán',
  'Sign out': 'Đăng xuất',
  'Audit trail': 'Nhật ký kiểm toán',
  'Your actions': 'Thao tác của bạn',
  'All actions': 'Tất cả thao tác',
  'No actions recorded yet.': 'Chưa có thao tác nào được ghi nhận.',
};
