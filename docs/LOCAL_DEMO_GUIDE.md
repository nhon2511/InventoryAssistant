# Chạy và bàn giao Smart WMS local

## Cấu hình

Giữ Flutter/Riverpod, NestJS/Prisma, Supabase hiện tại. Không chạy adoption/reset.
Frontend `.env`: SUPABASE_URL và SUPABASE_ANON_KEY (public/publishable key).
Backend `backend/.env`: DATABASE_URL, DIRECT_URL, SUPABASE_URL, CORS_ORIGINS.
DB dùng URI Session pooler có TLS; tự điền private, không gửi URI vào chat/Git.
GEMINI_API_KEY chỉ đặt trên server nếu muốn dùng AI; thiếu key thì API AI trả 503.
API cấp role hiện còn yêu cầu ROLE_PROVISIONER_ADMIN_IDS và service-role key
server-only. Các tài khoản demo đã bootstrap role, không tự copy profiles.role.

Mật khẩu demo local: `backend/.env.demo.json`; tài khoản probe signup:
`backend/.env.signup-demo.json`. Cả hai bị gitignore; không copy vào asset Flutter,
bundle Web hoặc Docker image. Chia sẻ credential qua kênh nội bộ riêng.

## Chạy

Trong backend: `npm ci`, `npm run prisma:generate`, `npm run build`,
`npm run start:prod`. Health: `http://localhost:3000/api/v1/health/readiness`.
Swagger: xem setupSwagger của backend. Không chạy migration/db push tự động.

Web cùng máy:

```powershell
flutter pub get
flutter run -d chrome --web-port=8080 --dart-define=NEST_API_BASE_URL=http://localhost:3000/api/v1
```

Android emulator dùng NEST_API_BASE_URL=http://10.0.2.2:3000/api/v1;
điện thoại thật cần địa chỉ LAN truy cập được. Release bắt buộc HTTPS trong client.
Backend CORS phải chứa đúng origin Web, không đưa credential vào frontend để sửa CORS.

Đăng nhập bằng 3 tài khoản demo. Reports → “Kiểm kê & lịch sử” để chọn dòng tồn
kho; MANAGER/ADMIN nhập số đếm và lý do. Không đếm thấp hơn reservation; nếu tồn đã
đổi, tải lại và kiểm tra trước khi gửi lại. STAFF chỉ xem lịch sử.
Đếm không chênh lệch không thêm ledger event; kết quả được giữ trong idempotency.
Lịch sử trả 50 biến động gần nhất (API tối đa 100); chưa có phân trang lịch sử dài.
Dashboard/reporting mới là snapshot hiện tại, không phải báo cáo tài chính/đầu-cuối kỳ.

## Kiểm thử có chủ đích

Trong backend: `node scripts/test-demo-api.mjs` (39 checks hiện có),
`node scripts/test-warehouse-operations.mjs` (kiểm kê/report/audit).
Chạy các bài live tuần tự để không điều chỉnh cùng dòng demo giữa hai bài.
Mỗi lần tạo bộ WMS-DEMO riêng; không chạy với credential thành viên khác.
Chỉ xóa record demo chưa tham chiếu trong bài CRUD; dữ liệu ledger/phiếu được giữ.

Root: `npm ci`, build/serve Flutter Web trên 8080, rồi
`node scripts/test-web-demo.mjs`. Playwright chạy Chrome riêng headless, không cần
extension; đặt PLAYWRIGHT_CHROME_PATH nếu Chrome nằm nơi khác. Không bật trace
hoặc log request headers/token. Bài UI tạo product demo và điều chỉnh đúng dòng
WMS-DEMO-COUNT do API test tạo. Đây không phải test mọi nút trên mọi màn hình.
`node scripts/test-web-orders.mjs` tạo dữ liệu riêng để kiểm tra luồng phiếu từ UI.
`node scripts/test-web-staff-completion.mjs` tạo phiếu demo riêng, MANAGER duyệt qua
API rồi STAFF hoàn tất từ UI. STAFF không có nút tự duyệt; chỉ hoàn tất phiếu của mình.

Chạy `flutter analyze --no-pub`, `flutter test --no-pub`, backend `npm test -- src`,
`npm run lint`, `npm run build`. APK: `flutter build apk --debug --no-pub` với URL
đúng nền tảng. Không chạy harness DB cũ trên Supabase.

## Phương án deploy tiết kiệm — chưa triển khai

Có thể dùng Render Free Web Service cho Nest và dịch vụ static HTTPS cho build/web,
giữ Supabase Free hiện tại. Build backend: npm ci → prisma generate → nest build;
start node dist/main.js; cấu hình environment trên host, health readiness.
Không thêm migration command vào startup. Bản Web release phải dùng API HTTPS và
CORS đúng origin. Chỉ triển khai public sau khi Owner đồng ý và source đã được
tích hợp đầy đủ; không đưa workspace uncommitted hoặc file private lên host.

Render Free có thể sleep sau 15 phút không có inbound traffic, gây cold start
([tài liệu Render](https://render.com/docs/free)). Supabase Free có thể pause sau
7 ngày ít hoạt động ([tài liệu Supabase](https://supabase.com/docs/guides/platform/free-project-pausing)).
Kiểm tra/resume trước buổi demo; không cam kết uptime doanh nghiệp, không tự mua gói trả phí.

Workspace hiện còn nhiều thay đổi của thành viên chưa commit. Các kiểm tra live
trong báo cáo dùng workspace này; chưa chứng minh fresh clone chỉ từ branch là
bản bàn giao đủ tính năng. Thành viên cần tích hợp phần source của mình trước
nghiệm thu reproducible build/deploy. Không tự stage nhóm file đó thay họ.
