# Roadmap hoàn thành đồ án Smart WMS

Cập nhật 2026-12-01 theo quyết định Owner. Tài liệu này là roadmap hiện hành;
audit cũ giữ nguyên giá trị lịch sử, không phải điều kiện chặn phát triển.

## Định hướng và giới hạn

- Flutter Mobile/Web Admin, Riverpod, GoRouter; NestJS REST; Prisma hiện có;
  Supabase PostgreSQL và Auth. Không rewrite.
- TASK-DB-04E Gate 1: DEFERRED. Gate 5 và quy trình adoption G3.6/G3.7/G3.16:
  DEFERRED khi không trực tiếp phục vụ chức năng. Không đổi kết quả audit thành PASS.
- Không tiếp tục yêu cầu A1/A2 hoặc đối chiếu ACL hàng loạt.
- Thay đổi database phải có backup phù hợp, SQL cụ thể, ảnh hưởng và cách khôi phục
  để Owner duyệt trước. Không reset/xóa dữ liệu, hạ bảo mật hoặc tạo marker tự động.
- Giữ Auth, RLS, phân quyền server; không đưa service-role key vào frontend.

## Trạng thái đã kiểm tra trong repository

Backend đã đăng ký Products, Locations, Inventory, Orders, Auth và AI.
Products/Locations có CRUD; Inventory có stock/receive/ship; Orders có
list/detail/draft/review/cancel/confirm. Prisma có mô hình ledger, idempotency,
trusted roles và reservations. Sự tồn tại của code chưa chứng minh database live
đủ bảng hoặc các nghiệp vụ đã chạy end-to-end.

Flutter đã có NestApiClient, catalog/stock/order datasource và repository wiring.
Base URL mặc định cho Android emulator; đã bổ sung `NEST_API_BASE_URL` qua
`--dart-define` cho Web/thiết bị thật, không chứa secret.
Báo cáo BACKEND_PROGRESS_REPORT cũ chỉ phản ánh thời điểm lịch sử.

## Micro-task theo thứ tự phụ thuộc

| ID | Đầu ra | Tiêu chí hoàn thành / kiểm tra | Trạng thái |
|---|---|---|---|
| P01 | Roadmap và hướng dẫn agent thống nhất | Không dùng adoption cũ chặn chức năng; giữ bảo mật | Hoàn tất tài liệu |
| P02 | Chẩn đoán cấu hình/kết nối chỉ đọc | Chỉ in present/absent và metadata; không log credential | Kết nối 17.11 đạt sau cập nhật cấu hình |
| P03 | Bảng chênh lệch schema theo Prisma và nghiệp vụ | Xác định bảng/cột/constraint thực sự thiếu; không suy diễn từ model | Đã đối chiếu catalog; xem DATABASE_DELIVERY_PLAN.md |
| P04 | SQL thay đổi tối thiểu nếu cần | Backup + review SQL/ảnh hưởng/khôi phục được Owner duyệt; kiểm tra local trước | Đã backup public và COMMIT theo phê duyệt Owner; xem báo cáo applied |
| P05 | Login/signup/logout/refresh và STAFF/MANAGER/ADMIN | Test token thiếu/hết hạn, quyền trái phép, role đáng tin cậy | Signup STAFF/login/refresh/logout/guard live đạt; revocation JWT cũ chưa xác minh |
| P06 | Products CRUD dùng DB thật | CRUD, unique SKU/barcode, quyền và bảo vệ xóa có tham chiếu | REST CRUD đạt; UI MANAGER tạo đạt |
| P07 | Locations CRUD dùng DB thật | CRUD, unique barcode, quyền và tham chiếu | REST CRUD đạt; chưa nghiệm thu toàn UI |
| P08 | Tồn kho theo sản phẩm/vị trí/lô | Đọc đúng tồn thực/có thể dùng; chống tồn âm | Live receive/ship/replay/ledger đạt |
| P09 | Nhập/xuất trọn luồng | Draft/review/confirm/cancel; atomic, replay không nhân đôi biến động | Live chuỗi chính, audit ADMIN và nhập lô mới đạt; chưa stress concurrency |
| P10 | Kiểm kê và lịch sử giao dịch | Chênh lệch kiểm kê có actor/lý do; truy vết ledger | REST count/replay/stale/reserved và UI count đạt; lịch sử giới hạn100 |
| P11 | Dashboard và báo cáo thật | Số tổng hợp khớp DB; lọc thời gian; empty/error states | API snapshot/dashboard đạt; chưa có số dư đầu/cuối kỳ |
| P12 | Cấu hình API cho Mobile/Web | Đổi base URL không sửa code; JWT gửi Nest; lỗi mạng hiển thị đúng | Đã thêm build variable; chưa xác minh end-to-end |
| P13 | Bỏ mock khỏi luồng thực | Preview chỉ dùng demo rõ ràng; màn hình thật dùng API | Cần kiểm tra từng màn hình |
| P14 | Kiểm thử tích hợp | Auth → CRUD → nhập → xuất → kiểm kê → lịch sử trên dữ liệu demo được duyệt | Chưa thực hiện |
| P15 | Deployment và bàn giao | HTTPS/CORS/env; smoke test, tài khoản demo, hướng dẫn chạy/khôi phục | Có hướng dẫn chạy và phương án deploy; chưa triển khai public |

100% chỉ được ghi nhận khi P01–P15 có bằng chứng đạt, các luồng Mobile/Web thực
chạy được, không dựa vào tỷ lệ hoàn thành của tài liệu cũ. Storage/Realtime chỉ
triển khai khi có nhu cầu nghiệp vụ; AI/scanning/OCR hiện có cần kiểm tra trong P14.

## TASK-DEMO-SYNC-01 · Đồng bộ trạng thái phiếu (2026-12-08)

| Hạng mục | Trạng thái và bằng chứng |
|---|---|
| SYNC-01B | **DONE** ở mã Flutter `7118c06` và `0920031`. Chi tiết tải lại khi mở, quay lại màn hình hoặc đưa app về foreground. Khi phiếu còn chờ duyệt, polling mỗi 5 giây lúc màn hình hiển thị, có backoff khi lỗi mạng. |
| Demo thủ công | **OWNER VERIFIED** trong phạm vi các tình huống Owner đã thử trực tiếp bằng SYNC-01B trên Web và Android Emulator. Owner báo hoạt động ổn định. Chưa có danh sách từng ca hoặc dữ liệu đối chiếu backend cho lượt demo này. |
| SYNC-01A | **BLOCKED**. Chưa có phiên production hợp lệ để đối chiếu API danh sách và chi tiết của cùng một phiếu nhập và một phiếu xuất. |
| SYNC-01C | **NOT_VERIFIED** cho chuỗi nghiệm thu đầy đủ. Chưa có bằng chứng lượt này về biến động tồn, reservation, stock ledger, idempotency và kiểm tra quyền trên hai phiên thật. |

**SYNC-01B.7 · Đã sửa thứ tự phản hồi list/detail.** Review PR #27 tái hiện
GET danh sách lần đầu trả snapshot `PENDING` sau khi chi tiết đã nhận
`CONFIRMED`. Chi tiết giờ invalidate lần tải danh sách đang chạy khi lần đầu
nhận dữ liệu hoặc khi trạng thái hay thông tin duyệt đổi. Riverpod bỏ kết quả
của lần tải đã bị thay thế. Polling khi dữ liệu duyệt không đổi không tạo thêm
request danh sách. Regression nhập và xuất đều thất bại trước bản vá và đạt
sau bản vá bằng HTTP giả lập. Xác nhận demo của Owner ở trên áp dụng cho bản
SYNC-01B đã thử trước khi có SYNC-01B.7.

## Cách kiểm tra kết nối

Điền cấu hình ở `backend/.env` bằng kênh nội bộ; không gửi giá trị vào chat.
Chạy từ repository: `node backend/scripts/check-database.mjs`.
Công cụ dùng Prisma hiện có, transaction READ ONLY, SELECT catalog và không đọc
records. Nó không thực hiện migration hoặc thay đổi schema. Kết quả kết nối
chưa chứng minh chức năng hay phân quyền đã đúng.

Mỗi thay đổi độc lập được kiểm tra phù hợp rồi commit Conventional Commits và
push feature branch. Chỉ stage các file thuộc thay đổi đó; giữ nguyên công việc
chưa commit có sẵn. Không merge hoặc force push.

## Kết quả thực thi ban đầu 2026-12-01 (lịch sử)

- `node backend/scripts/check-database.mjs`: PostgreSQL trả `P1000`
  (xác thực thất bại); chưa đọc được catalog. Owner cập nhật cấu hình DB trong
  `backend/.env` bằng kênh nội bộ, không gửi giá trị vào chat.
- DATABASE_URL, DIRECT_URL, SUPABASE_URL: present; SUPABASE_ANON_KEY,
  SUPABASE_SERVICE_ROLE_KEY, ROLE_PROVISIONER_ADMIN_IDS: absent trong cấu hình
  backend. Các biến cuối không phải đều bắt buộc để kết nối DB; service-role chỉ
  dùng server khi chức năng provisioning cần. Frontend có cấu hình riêng.
- `npm --prefix backend run build`: đạt.
- Vitest cấu hình + Products service + Locations service: 3 files, 43 tests đạt.
- Chưa chạy nghiệp vụ live hoặc thay đổi database; P03/P04 chờ kết nối hợp lệ.

## Cập nhật sau khi Owner sửa cấu hình

Kết nối Supabase 17.11 thành công; P1000/P1001 trước đó đã được khắc phục.
Catalog hiện có 6 bảng nghiệp vụ và your_table. Đã soạn
`backend/sql/delivery/001_complete_backend_schema.sql`: 5 bảng cần cho runtime,
4 cột phiếu, constraint/index liên quan. Chi tiết ở `DATABASE_DELIVERY_PLAN.md`.
SQL và synthetic checks đạt trên PostgreSQL 17.12 cô lập; Nest build đạt.
Chưa áp dụng live; cần Owner duyệt SQL và xác nhận backup trước chạy SQL Editor.

Cập nhật tiếp: Owner đã phê duyệt; SQL đã áp dụng thành công sau preflight/backup.
Chi tiết và giới hạn hiện hành: `DATABASE_DELIVERY_APPLIED_20261201.md`.
API health/guard hoạt động; kiểm thử CRUD có token chờ tài khoản demo được chỉ định.

## Kiểm thử tài khoản demo được Owner cho phép

Đã tạo đúng 3 tài khoản ADMIN/MANAGER/STAFF; mật khẩu chỉ lưu local gitignored.
39/39 checks live cho role, CRUD, receive/ship, phiếu nhập/xuất, cancel/reservation,
idempotency, balance/ledger, refresh/logout đạt. Backend 183 tests và Flutter 157
tests đạt; Web debug và Android debug APK build đạt. P05–P09 có bằng chứng live
cho các nhánh đã liệt kê, chưa phải nghiệm thu mọi nhánh. Chi tiết:
`DEMO_API_VERIFICATION_20261201.md`.

Còn thiếu signup provisioning và bảng audit ADMIN override: hai file SQL review
002/003 chưa được áp dụng, chờ Owner duyệt. Playwright bị chặn do thiếu Chrome
extension; UI Web/Mobile chưa được nghiệm thu. P10/P11 (kiểm kê, lịch sử/report API)
chưa hoàn tất. Không đánh dấu P14 hoặc toàn bộ đồ án hoàn thành.
