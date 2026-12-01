# Kiểm thử demo thực tế — 2026-12-01

## Tài khoản và dữ liệu

Owner cho phép đúng 3 tài khoản admin/manager/staff tại smartwms.example.com.
Trước tạo: truy vấn đúng 3 email cho kết quả chưa tồn tại. Đã tạo qua Auth signup,
đăng nhập thành công và bootstrap role ứng dụng tương ứng trong trusted_user_roles.
Không tạo PostgreSQL role, không dùng profiles.role làm authority. Profile demo
được tạo riêng khi chưa có; không backfill hoặc sửa tài khoản thành viên khác.

Mật khẩu ngẫu nhiên mạnh ở `backend/.env.demo.json` (gitignored, Windows ACL chỉ
cấp tài khoản local hiện tại). Không lưu access/refresh token vào file. Không in
credential trong log/chat/Git. Tài khoản có sẵn không bị đổi mật khẩu khi chạy lại.

`setup-demo-accounts.mjs` chỉ giới hạn 3 email được duyệt và không tự nâng role tài
khoản có sẵn. Bootstrap role demo trong lần này do Owner cho phép; lần chạy setup
tiếp theo không thay password/role. API test dùng credential local đã có.

## Bằng chứng live

Chạy từ backend: `node scripts/setup-demo-accounts.mjs`,
`node scripts/test-demo-api.mjs`. File kết quả khử nhạy cảm:
`backend/.env.demo-run.json` (gitignored). Lần chạy cuối: **39/39 checks đạt**.

- Login 3 tài khoản; backend trả đúng ADMIN/MANAGER/STAFF.
- STAFF tạo product hoặc duyệt phiếu: 403; MANAGER xóa product: 403.
- CRUD product/location: tạo/đọc/sửa thành công; ADMIN xóa đúng record demo chưa
  tham chiếu: 204; xóa product demo có tham chiếu: 409; payload không hợp lệ: 400.
- Receive 20; replay không ghi thêm; cùng key đổi payload trả 409.
- STAFF tạo phiếu INBOUND 5 → MANAGER duyệt → STAFF hoàn tất và replay.
- STAFF tạo phiếu OUTBOUND 3 → MANAGER duyệt → STAFF hoàn tất và replay.
- OUTBOUND 2 được duyệt rồi hủy, reservation giải phóng; ship trực tiếp 2.
- SELECT chỉ record demo do lần chạy tạo: tồn cuối 20, reserved 0, ledger 4 events,
  không còn reservation ACTIVE. Không đọc/sửa/xóa records thành viên khác để test.
- Refresh token thành công, token mới gọi role endpoint 200; logout Auth thành công.
  Chưa kiểm tra thu hồi ngay JWT cũ sau logout (JWT có thể còn hiệu lực tới expiry).

Dữ liệu demo còn lại có tiền tố `WMS-DEMO-<timestamp>` và note cùng tiền tố.
Không dọn bằng wildcard; mỗi lần chạy tạo bộ riêng. Các record dùng cho DELETE
chỉ là record vừa được test tạo và chưa có tham chiếu.

## Kiểm tra tự động và build

- Backend: 32 files, 183 unit tests đạt; `npm run build` đạt.
- Flutter: 157 tests đạt với NEST_API_BASE_URL cấu hình; sửa test mới để không
  phụ thuộc biến build khi chạy toàn suite không truyền dart-define.
- Flutter Web debug build tạo main.dart.js thành công; có cảnh báo Wasm dry-run
  từ dependency image, không phải build Wasm đã được xác minh.
- Android debug build đạt (assembleDebug 54.1s), APK tại
  `build/app/outputs/flutter-apk/app-debug.apk`; chưa test trên emulator/thiết bị.
- Không chạy harness local-postgres cũ: nó phụ thuộc chain/schema riêng khác
  database hiện hành; không dùng quy trình adoption cũ để thay thế API test live.

## Vấn đề phát hiện, chưa tự thay database

1. **ADMIN override:** adapter appendAdminOverrideAudit thực sự dùng
   order_admin_override_audit. Báo cáo schema ban đầu bỏ sót callsite này.
   SQL `002_order_override_audit_review.sql` tạo bảng/index/RLS, không đổi records;
   chạy thành công local, **chưa áp dụng live**, cần Owner duyệt phạm vi bổ sung.
2. **Signup Flutter:** không có custom INSERT trigger trên auth.users. Flutter
   hiện giả định Auth đã provision profile; Auth signup thành công chưa đủ chứng
   minh app signup hoàn tất. SQL `003_signup_profile_review.sql` thêm trigger để
   tạo profile và trusted role STAFF, bỏ qua role trong metadata. Local kiểm tra
   metadata ADMIN vẫn tạo STAFF đạt; **chưa áp dụng live**, cần Owner duyệt trigger
   trên auth.users. Không backfill user hiện có.
3. **Role administration API:** vẫn cần server-only service-role key và allowlist
   operator để mirror Auth metadata. Không cấu hình secret giả hoặc bỏ bảo vệ.
4. **UI:** Playwright MCP bị chặn bởi thiếu Chrome Playwright Extension. Chưa
   đăng nhập/click luồng Web bằng automation; widget/unit tests không thay thế UI
   live. Không tự cài extension. Web local được phục vụ ở cổng 8080.
5. **Nghiệp vụ chưa đủ:** chưa có API kiểm kê/adjustment, báo cáo và ledger history
   REST hoàn chỉnh. Reports Flutter đang đọc dữ liệu thật qua Supabase datasource;
   chưa chuyển sang Nest hay nghiệm thu UI. AI queryStock còn tên bảng cũ, thiếu
   GEMINI_API_KEY và chưa nghiệm thu. Mobile UI chưa xác minh.

Không tuyên bố đồ án hoàn tất hoặc mọi API đạt. Giữ nguyên các thay đổi chưa
commit của thành viên; không đưa toàn bộ module untracked vào commit kiểm thử này.
