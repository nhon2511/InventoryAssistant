# Cập nhật database và backend — 2026-12-01

## Phê duyệt và kiểm tra trước ghi

Owner đã phê duyệt có điều kiện file `001_complete_backend_schema.sql`.
Đã đọc lại file và kiểm tra đúng nội dung commit `9ddb402` trước khi chạy.
Không xóa bảng/records, không tắt RLS, không sửa schema hệ thống.
SELECT tổng hợp trong transaction READ ONLY: reserved > on_hand = 0;
status ngoài tập mới = 0; không có bảng/cột/index mới trùng tên tại preflight.
Không xuất records hoặc Auth PII vào báo cáo.

## Backup và áp dụng

Backup nội bộ: `D:/secure-review/delivery-backup-2026-12-01T05-00-57-127Z/`.
`public-before-delivery.dump`: 31,107 bytes; pg_dump exit 0; pg_restore --list exit 0;
có 7 TABLE DATA entries. SHA-256:
`e49d0697f33ea53d1fda395db6ba6cc30f7322a7739a1d53bbb073b8bba6d7a4`.
Backup gồm schema/data public, không phải backup toàn bộ project; phục hồi phụ
thuộc auth/platform schemas hiện có. Chưa thực hiện full restore thử nghiệm.
Không đưa dump hoặc giá trị cấu hình vào Git.

psql 17.12 chạy nguyên file được duyệt với ON_ERROR_STOP, qua cấu hình truyền
stdin không in/log credential. Exit 0, COMMIT, lúc `2026-12-01T05:01:38.606Z`
(12:01:38 giờ Việt Nam). Không chạy verify_local.sql trên Supabase.
SHA-256 file SQL thực thi (working-copy bytes):
`3fece3e0535563a5ffcb6f05f730ef43a4c63606836d205dbbba1015129a1a4c`.

## Sau cập nhật

- Kết nối PostgreSQL 17.11 thành công; metadata có bảng/cột bổ sung.
- 5 bảng mới có RLS bật và backend có SELECT/INSERT/UPDATE.
- Liveness/readiness local 200, readiness database connected.
- Products, Locations, inventory/stock, Orders, auth/me/role trả 401 khi thiếu token.
- Build Nest đạt; 31 files / 180 unit tests đạt trước thay đổi CORS.
- CORS mới: 3 test đạt. Flutter API URL/catalog/order: 16 test đạt bằng MockClient;
  chưa phải kiểm thử live trên Mobile/Web.
- Constraint reserved-limit vẫn NOT VALID theo SQL được duyệt; preflight không
  thấy vi phạm nhưng chưa chạy VALIDATE. Không tự sửa thêm SQL.

## Lỗi khởi động và thay đổi độc lập

Startup ban đầu thoát vì AI constructor bắt buộc GEMINI_API_KEY. Đã sửa cục bộ
AI client khởi tạo khi sử dụng; parse/query AI trả 503 nếu thiếu cấu hình. API kho
khởi động được. AI service thuộc nhóm file untracked có sẵn; giữ unstaged để không
đưa code của thành viên khác vào commit tài liệu này. Chưa xác minh nghiệp vụ AI;
queryStock hiện còn truy vấn tên bảng PascalCase cũ, cần sửa trước nghiệm thu AI.

NestApiClient nhận NEST_API_BASE_URL và vẫn hỗ trợ NESTJS_BASE_URL cũ.
Web: `flutter run -d chrome --web-port=8080 --dart-define=NEST_API_BASE_URL=http://localhost:3000/api/v1`.
Android emulator: `--dart-define=NEST_API_BASE_URL=http://10.0.2.2:3000/api/v1`.
Release cần HTTPS. CORS đọc từng origin từ danh sách phân cách dấu phẩy.

## Phần cần tiếp tục

Chưa có phiên đăng nhập demo đáng tin cậy để test API có token hoặc CRUD/nhập/xuất.
trusted_user_roles mới đang không được tự động backfill từ profiles.role. Cần Owner
chỉ định tài khoản demo và role cho phép trước bootstrap quyền, hoặc dùng tài khoản
demo đã được cấu hình qua kênh đăng nhập nội bộ; không gửi password/token vào chat.
SUPABASE_SERVICE_ROLE_KEY và ROLE_PROVISIONER_ADMIN_IDS chưa cấu hình cho API cấp role.
Không cần service-role key trong Flutter. Không giả mạo JWT hoặc bỏ guard để test.

Chưa xác minh end-to-end, kiểm kê, báo cáo, AI, signup provisioning hay tính nhất
quán toàn bộ nghiệp vụ. Không tuyên bố đồ án hoàn tất. Backend local đang chạy
ở cổng 3000; instance cuối phải được restart sau thay đổi CORS để dùng build mới.
