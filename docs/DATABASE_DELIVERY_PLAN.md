# Bổ sung database cho backend hiện tại — 2026-12-01

Trạng thái: SQL đã soạn để Owner duyệt, chưa áp dụng Supabase. Không tiếp tục adoption.

## Nguồn và phương pháp

Đã đọc AGENTS.md, system-architecture, code-standards, toàn bộ schema.prisma và
các adapter/service Auth, Products, Locations, Inventory, Orders liên quan.
Đối chiếu catalog live bằng Prisma trong transaction READ ONLY: columns/defaults,
constraints, indexes, RLS/ownership. Không SELECT records hoặc Auth PII.
Server hiện tại 17.11. Metadata chỉ phản ánh thời điểm kiểm tra, không chứng minh
tính hợp lệ của dữ liệu hoặc kết quả API.

## Kết quả đối chiếu

| Thành phần | Đã có | Bổ sung cần thiết |
|---|---|---|
| profiles | UUID/FK auth.users, full_name, role, phone, timestamps; CHECK 3 role | Không thay đổi; profiles.role không làm authority cho Nest |
| products | Tất cả cột Prisma; PK, unique SKU/barcode | Không tạo index trùng unique hiện có |
| locations | Tất cả cột Prisma; PK, unique location_barcode | Không tạo index trùng unique hiện có |
| inventory_items | Tất cả cột Prisma, PK/FK, unique product/location/lot; 2 CHECK không âm | CHECK reserved <= on_hand NOT VALID; index location |
| warehouse_orders | Cột cơ bản, PK/order_code unique, FK created_by, CHECK type/status | approved_by/approved_at/completed_by/completed_at; FK 2 actor; cho CONFIRMED; default PENDING; index type/status |
| warehouse_order_items | Tất cả cột Prisma; PK, 3 FK; expected > 0, actual >= 0 | Index order_id/product_id phục vụ truy vấn và FK |
| your_table | Bảng ngoài nghiệp vụ, RLS bật | Giữ nguyên |
| stock_ledger | Chưa có | Adapter ghi mỗi biến động; FK tới item/product/location/order/line, index lịch sử, unique movement/line, append-only |
| idempotency_keys | Chưa có | Raw SQL claim/lock và replay dùng trực tiếp; PK scope/key, expiry index, CHECK trạng thái/hash |
| trusted_user_roles | Chưa có | Auth đọc mỗi request; thiếu bảng khiến request xác thực lỗi. Có STAFF/MANAGER/ADMIN, source/actor/timestamps |
| order_inventory_reservations | Chưa có | Orders review/cancel/confirm dùng để giữ/giải phóng/tiêu thụ tồn; PK line, FK inventory, index inventory/status |
| trusted_role_change_audit | Chưa có | RoleProvisioningService ghi pending/applied/failed; unique pending/target chống thay role đồng thời |
| order_admin_override_audit | Có model Prisma, chưa có bảng live | Đính chính sau kiểm tra demo: PrismaOrderConfirmationPort.appendAdminOverrideAudit gọi bảng này khi ADMIN hoàn tất thay người tạo; đề xuất SQL 002 riêng, chưa áp dụng |

Indexes Prisma products sku/barcode và locations barcode đã có equivalent unique
indexes; inventory product_id được phủ bởi prefix unique hiện có. Không thêm bản
sao chỉ để tên giống Prisma. Không cần tạo PostgreSQL enum vì model lưu role,
type/status bằng String/text. Không thay FK cascade cũ hoặc unique NULL-lot;
backend hiện serialize product/location và xử lý trường hợp nhiều lô.

## Quyền và phạm vi

SQL bật RLS cho 5 bảng mới và thu hồi default grants API trên chính các bảng đó.
Không có policy trực tiếp cho anon/authenticated, không sửa quyền hoặc RLS bảng cũ.
Kết nối Nest hiện là owner bảng products và có BYPASSRLS; không phải superuser.
SQL Editor thường tạo bảng với owner tương ứng. Sau khi chạy phải kiểm tra kết nối
Nest có quyền trên bảng mới; không cấp ALL cho client để sửa lỗi. Nếu đổi sang
database role khác, cần grant tối thiểu riêng. Không cấp role/credential trong file.

Không tự tạo ADMIN, không copy profiles.role sang bảng trusted. Người chưa có
assignment được backend coi là STAFF. Provisioning ADMIN/MANAGER cần quyết định
Owner, bootstrap tài khoản tin cậy và cấu hình server-only riêng. Signup/profile
provisioning, policy cũ và legacy RPC vẫn cần kiểm thử/bảo vệ ở task Auth tiếp theo;
SQL này chưa tuyên bố toàn bộ phân quyền đã an toàn.

## File cần duyệt và cách chạy

`backend/sql/delivery/001_complete_backend_schema.sql` là file duy nhất dành cho
Supabase. `verify_local.sql` chỉ dành cho fixture local, tuyệt đối không chạy live.

1. Trước thay đổi, tạm ngừng thao tác ghi của ứng dụng. Giữ backup database cả
   schema và dữ liệu trong kho nội bộ: dùng backup có khả năng khôi phục của project,
   hoặc Owner/operator xuất bằng công cụ PostgreSQL nếu gói Dashboard không hỗ trợ.
   Không lưu dump/credentials vào Git/chat. Chưa có backup được xác nhận trong task này.
2. Owner đọc và duyệt SQL: thêm 5 bảng, 4 cột nullable, FK/index/check; thay CHECK
   status bằng tập cũ + CONFIRMED; default trạng thái mới PENDING thay DRAFT.
   Không sửa các giá trị trạng thái hoặc số lượng đã có.
3. Chọn đúng project → SQL Editor → New query. Dán nguyên file SQL; chạy một lần.
   Không chạy các file adoption cũ. SQL có BEGIN/COMMIT, timeout, không IF NOT EXISTS:
   gặp cột/bảng trùng hoặc lỗi phải dừng và đối chiếu, không chạy từng đoạn để bỏ lỗi.
4. Nếu lỗi, transaction rollback; nếu session còn aborted, chạy ROLLBACK trước
   việc khác. Giữ thông báo lỗi đã khử nhạy cảm để sửa, không xóa object để thử lại.
5. Sau thành công, chạy `node backend/scripts/check-database.mjs`, kiểm tra đầy đủ
   schema bổ sung và API trên dữ liệu demo được Owner cho phép trong task tiếp theo.

CHECK reserved-limit NOT VALID không quét/sửa dữ liệu lịch sử; nó vẫn chặn INSERT/
UPDATE vi phạm từ sau khi áp dụng (kể cả update dòng cũ). Cần kiểm tra dữ liệu hợp lệ
trước VALIDATE ở task riêng. Không coi NOT VALID là đã xác minh tính nhất quán.
CREATE INDEX thông thường có thể khóa ghi trong thời gian ngắn; chạy khi ít hoạt động.

## Khôi phục

Lỗi trước COMMIT: transaction tự rollback; không có thay đổi từng phần.
Sau COMMIT: ưu tiên dừng backend mới và forward fix; bảng/cột bổ sung có thể giữ
nguyên an toàn để điều tra. Không tự DROP bảng/cột hoặc khôi phục ghi đè vì có thể
mất ledger/role/phiếu mới. Nếu thật sự cần restore backup, Owner quyết định khi đã
ngừng ghi và giữ riêng các thay đổi sau snapshot. Backup và SQL chưa được phê duyệt
không phải lý do để chạy trên live.

## Kiểm tra local

SQL chạy thành công trên PostgreSQL 17.12, container riêng
`codex-wms-delivery-sql-20261201`, network none, không publish port. Fixture chỉ chứa
cấu trúc tối thiểu 6 bảng và auth.users, không copy dữ liệu Supabase. Kiểm tra cú pháp,
FK mới, RLS/grants, CONFIRMED, append-only, giới hạn reserved, role và quantity.
Đây không phải full restore/live integration; không chứng minh dữ liệu cũ hợp lệ.

Lệnh: `docker run ... --network none ... postgres:17.12`; `docker cp` SQL vào container;
`docker exec ... psql -X -v ON_ERROR_STOP=1 -f /tmp/delivery.sql`; tương tự verify_local.sql.
Các DDL/DML thử nghiệm chỉ chạy container local. Không chạy migration/db push/repair.
