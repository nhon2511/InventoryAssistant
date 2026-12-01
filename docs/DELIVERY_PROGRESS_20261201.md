# Tiến độ triển khai được kiểm chứng — 2026-12-01

## Database

Owner duyệt SQL 002/003. Preflight: chưa có bảng audit/function signup và không có
custom INSERT trigger trên auth.users. Không cần sửa dữ liệu lịch sử để thêm chúng.
Backup mới: `D:/secure-review/delivery-002-003-2026-12-01T05-30-52-955Z/`.
Public schema/data SHA-256 `030af662f60e463cdb44a4dfef1a81770461411a60c08071492992558ee46174`;
auth schema-only SHA-256 `fd72ca1ad5d0d4b7f4894c2eb75ecddd8112f69eb080a16aabd5af0705d80e49`.
Cả pg_dump và pg_restore --list exit 0. Không phải full-project backup/restore test;
không xuất Auth PII hoặc đưa archive vào Git.

SQL 002 COMMIT lúc 05:31:17Z, SQL 003 COMMIT lúc 05:31:19Z, tương ứng 12:31 giờ VN.
Không sửa nội dung đã duyệt, không xóa data, không tắt RLS hoặc đổi role cũ.
Owner sau đó cho phép một tài khoản signup probe bổ sung (tổng 4 tài khoản test).
Auth signup live 200; profile STAFF, registry STAFF/SYSTEM_SIGNUP và API role STAFF
dù metadata gửi ADMIN. Mật khẩu probe chỉ lưu local gitignored có ACL riêng.

## P0/backend đã kiểm chứng

- API kiểm kê `POST /api/v1/warehouse/counts`: MANAGER/ADMIN; lock dòng, snapshot
  expectedOnHand, không dưới reserved; transaction Serializable cùng ledger
  ADJUSTMENT và idempotency. Replay không điều chỉnh lần hai; stale snapshot 409;
  conflict transaction được map 409 để retry cùng key. Chưa stress test concurrency.
- GET warehouse/ledger: filter item/product/order, limit tối đa 100, thứ tự ổn định.
- GET warehouse/reports và warehouse/dashboard: aggregate snapshot DB thực tế,
  không mock, không có bảng mới; các role ứng dụng được đọc.
- Bài live riêng tạo product/location/stock demo: receive10 → count8 → inbound2
  được ADMIN hoàn tất thay STAFF. Audit đúng 1 record; ledger đúng 3 record gồm
  ADJUSTMENT -2; report product tổng 10. STAFF count403; replay200; stale409.
- Các bài REST trước đó 39/39 đạt cho CRUD, nhập/xuất, reservation, idempotency,
  refresh/logout. Không coi mọi nhánh API hoặc immediate JWT revocation đã đạt.

## P1/P2/frontend

- Có màn hình kiểm kê/lịch sử theo Riverpod + usecase + typed repository/datasource;
  vào từ Reports. Validation/reserved, loading/empty/error/retry được test.
- Playwright chạy Chrome headless riêng, không cần extension. Đăng nhập live cả
  ADMIN/MANAGER/STAFF đạt; role API và stock/catalog/order APIs 200.
- UI kiểm kê MANAGER gửi Nest200, thông báo lưu thành công. Script kiểm thử 3 role
  kiểm tra desktop1280x900 và mobile viewport390x844; đây không phải Android UI test.
- Bộ Flutter hiện 166 tests đạt, backend188 tests đạt; HTTP e2e17 tests với mocked
  Prisma đạt (không thay bằng chứng live). Module mới ESLint đạt.
- Flutter analyze không còn issue; backend lint đạt sau khi bỏ unused import cục
  bộ trong AI DTO untracked, không stage module của thành viên.
- Build Nest/Web debug/Android debug APK sau bổ sung mới đều đạt. Android UI chưa
  chạy vì adb không có thiết bị; responsive viewport Web không thay thế Android.
- Playwright cuối đã đạt cả3 role, MANAGER tạo product từ UI và lưu count; có một
  lần STAFF timeout trong bài UI, chạy lại STAFF riêng và cả suite đều đạt. Chưa
  khẳng định bài UI ổn định lâu dài; script không in raw error/token.
- Sửa thêm lỗi nhập lô đầu tiên: INBOUND tạo dòng tồn thiếu trong transaction,
  dùng khóa product/location cùng direct movement, vẫn chặn ambiguous identity.
  Unit regression replay không nhân đôi ledger đạt; live sản phẩm/lô hoàn toàn mới
  tạo phiếu→duyệt→hoàn tất thành công. Không cần SQL mới. Bảo vệ reserved live422 đạt.
- Sửa form OUTBOUND giữ đúng LOT/HSD từ dòng tồn; nhiều lô phải chọn rõ, không tự
  đoán FEFO. Playwright đã tạo product/location mới bằng UI rồi chạy trọn hai luồng
  INBOUND và OUTBOUND: draft201 → review201 → confirm200. Script cuộn dropdown dài
  và xử lý dialog xác nhận; các lần timeout trước không được tính là PASS.
- Owner quyết định STAFF được hoàn tất phiếu của mình sau khi duyệt. Flutter đã
  đồng bộ nút/validation với backend; không mở quyền tự duyệt. Unit kiểm tra owner,
  other-owner và PENDING; Playwright STAFF hoàn tất phiếu đã duyệt qua UI200 đạt.

## P3/AI và phần chưa hoàn tất

Frontend đã có NestAiRemoteDataSource với JWT, kiểm tra envelope và map lỗi; preview
phiếu không tự ghi DB. Test thiếu cấu hình503, parse envelope và preview-no-write đạt.
Backend AI thiếu GEMINI_API_KEY; live parse-intent với tokenSTAFF trả503 đúng, chưa
kiểm chứng Gemini live. Source service AI
untracked có sẵn đã được sửa cục bộ phần lazy client và tên bảng snake_case; không
tự stage code của thành viên khác. Role-admin API còn thiếu service key/allowlist.

Chưa xác minh mọi nhánh UI, update/delete qua UI cho từng role, camera/OCR/voice thật,
Realtime, Android device/emulator, AI live và deployment public. adb không thấy
thiết bị kết nối. Báo cáo snapshot chưa phải báo cáo đầu/cuối kỳ hoặc phân trang
ledger dài. Không đánh dấu đồ án100%.

Các thay đổi có sẵn vẫn nằm ngoài index. Live/build dựa trên workspace có phần
source chưa commit của thành viên; chưa nghiệm thu fresh-clone reproducibility.
Hướng dẫn chạy/cấu hình/đề xuất deploy: LOCAL_DEMO_GUIDE.md.

## Checklist bàn giao hiện hành

Cập nhật kiểm tra key Gemini sau đó ngày 2026-12-01: key đã được Owner điền local.
Model gemini-2.5-flash trả404 khi generateContent dù list vẫn liệt kê. Đã kiểm tra
gemini-3.5-flash-lite gọi được; backend đọc GEMINI_MODEL từ cấu hình và đã restart.
REST parse-intent200 trả query_stock/confidence0.98; query-stock200 trả một dòng
demo cùng answer. Không in key/token hoặc gửi dữ liệu thành viên để kiểm thử.
Provider failures nay được map503 thay vì trả unknown/0 giả như thành công.
Thay đổi AI service vẫn là chỉnh sửa cục bộ trong nhóm source untracked của thành
viên, chưa stage/commit toàn bộ module. Chưa kiểm tra toàn bộ luồng AI qua UI.

| Hạng mục | Bằng chứng đạt | Còn thiếu |
|---|---|---|
| SQL002/003 | Backup, COMMIT, signup STAFF và audit ADMIN live | Full project restore chưa thử |
| Auth | 3 role login Web, signup probe, refresh/logout REST, quyền creator | Role-admin mirror cần service key/allowlist; revocation JWT cũ chưa thử |
| Products/Locations | REST CRUD; UI tạo cả2 | Mọi nhánh sửa/xóa UI chưa thử |
| Nhập/xuất | REST idempotency/reservations; UI create/review/confirm; lô mới | Stress/concurrency load, mọi nhánh lỗi UI |
| Kiểm kê/ledger | REST count/replay/stale/reserved; UI count; actor/reason/ledger | Phân trang dài, stress concurrency |
| Reports/dashboard | Snapshot aggregate API live; màn hình từ API | Chưa có số dư đầu/cuối kỳ |
| AI | Nest JWT wiring; parse-intent và query-stock Gemini live200; missing-key503 | Toàn bộ luồng AI qua UI, tích hợp module source untracked |
| Quality/build | 166 Flutter,188 backend,17 mock HTTP; analyze/lint; Web/APK/Nest | Android UI/hardware, fresh-clone reproducibility |
| Deploy | Hướng dẫn và phương án free | Chưa public deploy |
