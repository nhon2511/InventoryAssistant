# RELEASE-HARDENING-03 — TASK-03: Production SQL004 rollout preparation

Ngày 02/12/2026. **CHƯA ĐƯỢC PHÊ DUYỆT / CHƯA ÁP DỤNG PRODUCTION.**
Phê duyệt Local trước đây chỉ dành smartwms-business-e2e-01.

## SQL và phạm vi tác động

File: backend/sql/test-environment/004_direct_api_hardening.review.sql.
SHA256: `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
Đã tính lại hash, trùng bản Owner duyệt Local. Không sửa nội dung SQL để tái sử
dụng approval production. SQL có transaction, lock_timeout5s, statement_timeout30s.

| Đối tượng | Thay đổi |
|---|---|
| profiles/products/locations/inventory_items/warehouse_orders/warehouse_order_items | Xóa sáu policy authenticated ALL=true; thu hồi ALL của anon/authenticated, cấp SELECT cho authenticated. |
| profiles | Chỉ đọc/cập nhật hồ sơ chính mình; UPDATE chỉ full_name/phone_number, không cho role/id. |
| products/locations/stock | Authenticated giữ quyền đọc; business writes phải qua Nest. |
| orders/order items | STAFF chỉ phiếu mình; ADMIN/MANAGER qua trusted_user_roles. |
| wms_is_inventory_manager() | Function mới SECURITY DEFINER, search_path rỗng, EXECUTE chỉ authenticated. |
| confirm_outbound_order(uuid) | Thu hồi EXECUTE của PUBLIC/anon/authenticated/service_role. |
| Auth users / signup trigger / ledger triggers / schema data | SQL không thay đổi. |

## Bằng chứng production chỉ đọc

Catalog ngày 02/12/2026 và schema trong backup xác nhận:

- Cả sáu policy có đúng tên SQL yêu cầu, authenticated ALL, USING=true,
  WITH CHECK=true. Có table DML grants; RLS hiện không ngăn authenticated bypass
  business authorization. Không thực hiện write probe production.
- Login STAFF qua Auth thành công; Nest `/auth/me/role` 200, role STAFF.
- Direct API GET warehouse_orders với created_by khác STAFF, limit1: **200, có
  ít nhất một hàng**. Đây là bằng chứng cross-owner read thực tế; không lưu ID,
  token hoặc nội dung phiếu trong báo cáo.
- anon/authenticated có EXECUTE legacy confirm_outbound_order; chưa gọi RPC.
- wms_is_inventory_manager chưa tồn tại; profiles có full_name/phone_number;
  trusted_user_roles hiện có; connection owner, FORCE RLS=false.
- Backup schema có delivery_provision_signup trên auth.users, ledger append-only
  và no-truncate triggers, updated_at triggers. SQL004 không drop/alter chúng.

Metadata đầy đủ chỉ nằm trong file .env.* ignored ở máy này. Script kiểm tra:
backend/scripts/review-production-rls-readonly.mjs, explicit RELEASE_CONFIG_ROOT,
Prisma transaction READ ONLY, timeout8s; chỉ catalog SELECT và Auth/HTTP GET.
Auth đăng nhập là thao tác xác thực, không tạo/sửa dữ liệu nghiệp vụ.

## Backup thực tế và giới hạn restore

Backup chạy 02/12/2026 08:53 Asia/Saigon, PostgreSQL17.12 pg_dump, public+auth,
custom archive, --no-owner, session default_transaction_read_only=on.

- Archive 193040 bytes; SHA256
  `aeb5aa83ba30c416dcbef6c44be6ea2e5490d3122dd2c7e093f8b1887931395e`.
- Private directory: D:/secure-review/release-hardening-03-20261202-attempt-03.
  ACL chỉ user hiện tại và SYSTEM; không commit/upload archive hoặc auth data.
- pg_restore --list thành công; schema-only extract thành công. Đây là kiểm
  khả năng đọc archive, **không phải restore rehearsal vào database**.
- Không copy dữ liệu thật vào stack test. Chưa xác minh full restore trên target
  recovery được duyệt; đây là blocker trước approval production migration.
- Backup chỉ public/auth, không thay thế full Supabase managed backup/PITR,
  storage objects, secrets/config, roles/ownership hoặc project infrastructure.
  --no-owner cần operator kiểm mapping owner/ACL trước mọi recovery.
- Hai lần backup đầu lỗi kết nối helper, không dump được; artifacts riêng được
  giữ, không dùng làm backup hợp lệ. Lần thứ ba dùng libpq service file private,
  credentials qua STDIN/tmpfs, không lộ trong argv/docker environment.

Script backup không có restore; tạo helper container mới --rm, read-only rootfs,
không mount/exec/stop container hoặc volume cũ. Không dùng remote db push.

## Preflight bắt buộc ngay trước cửa sổ triển khai

1. Owner phê duyệt chính xác SHA SQL, target production, thời gian và operator.
   Ghi lại deployment SHA đang Live; Owner vừa xác nhận Live hiện tại là
   f673d03b24e6393d51d0a4fca95714e81aa44be2. SHA852a33f là lịch sử; phải kiểm
   lại deployment ngay trước cửa sổ migration, không dùng branch HEAD thay thế.
2. Xác minh project ref/host/database/current_user qua credential store; không
   truyền URL/password trong command line hoặc chat. Đối chiếu Auth URL cùng
   project. Kiểm managed backup/PITR và retention, tạo backup mới trước cửa sổ.
3. Kiểm drift read-only: sáu policy đúng tên/nội dung; helper chưa có; không có
   restrictive/permissive policies khác làm sai scope; trusted roles hợp lệ;
   owner truy cập đầy đủ, FORCE RLS=false. Drift thì dừng và trình delta mới.
4. Kiểm checksum và grants/triggers baseline, xác minh restore rehearsal trên
   recovery target riêng đã được Owner duyệt. Không restore production data vào
   smartwms-business-e2e-01. Chốt RTO/RPO cùng operator.
5. Hoàn tất client cutover ở RELEASE-COMPATIBILITY-03.md; thông báo các client
   Direct DML/legacy RPC sẽ bị chặn. SQL mới không cấp đường write thay thế.

## Thực hiện sau approval riêng — không tự động hóa trong phase này

Operator dùng kết nối production đã xác minh, ON_ERROR_STOP, chạy đúng file một
lần; script tự BEGIN/COMMIT. Không bọc transaction ngoài gây nhầm commit. Không
chạy migration/bootstrap001–003, db push, reset hoặc force. Lock timeout/drift
thì dừng, xác minh transaction rollback; không tự nới timeout hoặc grants.
Kiểm PostgREST schema cache sau DDL; chỉ reload nếu cần và được phép trong cửa
sổ vận hành. Không restart/deploy Render như một phần chạy SQL.

## Smoke và post-migration verification

- Health/readiness200; missing JWT401; invalid/expired JWT401; role DB đúng ba
  account. Forbidden role403; upstream/unavailable503 không được thành401/403.
- Auth sign-in/refresh, self profile SELECT và cập nhật trường được phép;
  profile khác/role update bị chặn. Các smoke ghi dù là negative/rollback phải
  được Owner cho phép riêng hoặc chỉ chạy trên Local.
- GET products/locations/stock authenticated200; anon không truy cập business.
- STAFF GET phiếu người khác: Direct API200 với mảng rỗng; Nest404 theo contract.
  ADMIN/MANAGER thấy phiếu theo scope; order items không mở lại cross-owner path.
- Direct DML và legacy RPC: local regression31/31 là baseline. Production chỉ
  catalog privilege verification và read-only probes cho tới approval write
  smoke riêng; không gọi RPC hoặc POST/PATCH/DELETE để thử trên production.
- So sánh grants/policies/function search_path/owner, Auth/ledger triggers và
  row counts theo snapshot. Kiểm Nest reports/dashboard, query-stock và logs
  permission denied; không log raw records hoặc credentials.
- Kiểm workflow ghi/ledger/reservation trên Local126/126; chỉ production canary
  ghi nếu có approval dữ liệu test/cách cleanup cụ thể.

## Recovery plan (không tự khôi phục quyền rộng)

Trước COMMIT: lỗi bất kỳ dẫn tới ROLLBACK của transaction, kiểm lại catalog
baseline bằng kết nối mới. Nếu connection mất, kiểm trạng thái thực tế trước
khi chạy lại; CREATE FUNCTION và DROP POLICY không idempotent.

Sau COMMIT: ưu tiên tạm dừng write traffic/bản client cũ và forward-fix phạm vi
nhỏ được Owner duyệt; giữ Nest owner path. Không tự regrant ALL/khôi phục policy
USING=true vì sẽ mở lại bypass đã chứng minh. Nếu Owner quyết định rollback
security DDL, trích đúng grants/policies/function ACL từ private schema archive,
review diff/checksum riêng, thử trên recovery target được duyệt rồi apply trong
transaction; SQL004 không sửa business data nên không cần restore toàn dữ liệu
cho lỗi permission đơn thuần. Restore/PITR toàn DB chỉ là sự cố dữ liệu riêng,
cần kế hoạch và approval mới; không được restore đè production theo runbook này.

## Quyết định còn cần Owner

Approval SQL production chưa yêu cầu thực thi trong phase preparation này.
Cần duyệt recovery target/restore rehearsal (có dữ liệu thật), xác nhận client
cutover, managed backup/PITR và RTO/RPO trước khi trình approval migration.
Không xác nhận Production Ready khi bypass production vẫn tồn tại.
