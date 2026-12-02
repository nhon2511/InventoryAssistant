# FINAL-RELEASE-04 — Approval package và rollout

**Chỉ chuẩn bị. Không merge/deploy/apply/tag tự động.** PR25 là draft review,
không phải approval vận hành. Owner xác nhận Live hiện tại f673d03; phải kiểm
lại SHA trong Events trước từng bước, không dùng feature HEAD thay deployment.

## Bước1 — Backend (approval riêng)

Review PR, CI và residual security risks; chọn exact merge/deploy commit.
Backend mới tương thích schema hiện có, không cần004 để boot. Xác minh actual
Render build/start commands không có migrate/db push/reset; không tự đổi env.
Sau Owner deploy: liveness/readiness200, missing/invalid JWT401, role DB của ba
account, catalog/stock/orders/ledger/report/dashboard GET200. Lấy safe runtime
Gemini logs/model/modelVersion; không kết luận historical503 từ request200 mới.

## Bước2 — Frontend/client cutover (approval riêng)

Build thực với production Auth URL/public anon key và HTTPS Nest URL đã duyệt,
không deploy test bundle hoặc HTTPS placeholder artifact. Giữ login/refresh/
logout, token reader và server roles. Chốt Web hosting origin/CORS, cache/tab
cũ, APK/device/integration versions ngoài repo theo CLIENT-CUTOVER-04.md.
Không tự cài/đổi Render Environment để sửa CORS. Maintenance/rollback cần Owner
chấp thuận nếu chưa cập nhật hết clients dùng Direct DML/legacy RPC.

## Bước3 — SQL004 (approval riêng, chưa yêu cầu thực thi)

SQL cụ thể: backend/sql/test-environment/004_direct_api_hardening.review.sql.
SHA256 `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
Phạm vi sáu bảng profiles/products/locations/inventory_items/warehouse_orders/
warehouse_order_items: thu hồi client business DML, self-profile field updates,
scoped order SELECT, trusted manager helper, revoke legacy RPC EXECUTE.
Không thay tables/columns/data/Auth signup/ledger triggers hoặc backend owner.

Fresh rehearsal backup public/auth193334 bytes, SHA256
`3cd4f045fdf6ef9a5a9ca48d81992f6ba883a01efaa6235c4a222005f6d9c8e8`,
schema extract `30af1d906ec257405e114e0440a490dc261842d9e5cc279d8628b38b261fc0a6`.
Restore đã Owner duyệt,40 data sets count/multiset match,7 triggers,0 inventory
violations; sandbox stop/no network/no ports. Owner/ACL/full managed platform
mapping chưa được mô phỏng, xem RESTORE-REHEARSAL-04.md.

Ngay trước cửa sổ migration, operator tạo backup mới và trình hash/retention,
target/current_user/project ref/Live SHA; snapshot rehearsal không thay backup
ngay trước thay đổi. Recheck read-only policies đúng tên/definitions, helper
chưa có, profile fields/trusted registry/legacy signature, grants/owner/FORCE
RLS và triggers không drift. Có drift thì dừng, không sửa SQL để khớp approval.
Owner chấp thuận recovery permission-only/owner-ACL limitations; full data/PITR
incident cần managed recovery plan riêng. Không auto restore production data.

Operator chỉ sau approval chạy đúng file với ON_ERROR_STOP; file có BEGIN/COMMIT,
lock_timeout5s/statement_timeout30s. Lỗi trước COMMIT: rollback và catalog verify
bằng connection mới. Sau COMMIT: ưu tiên forward-fix permission được review;
không tự regrant ALL/mở policy true. Recovery DDL baseline có trong private schema
archive; nếu cần dùng phải trình diff/hash và approval mới, không restore đè data
cho một lỗi permission. Không --clean/reset/db push.

## Bước4/5 — Post-migration verification và smoke

- SQL004 grants/policies/function owner/search_path đúng; Auth/signup/ledger
  triggers không đổi. anon/authenticated không business DML/RPC EXECUTE;
  authenticated chỉ update full_name/phone_number của self profile.
- ADMIN/MANAGER/ST AFF (STAFF) resolve DB role đúng; Auth login/refresh/logout.
  STAFF Direct order GET ngoài owner200 với mảng rỗng; Nest order khác owner404.
  Kiểm catalog policy thực, không chỉ dựa vào một mảng rỗng.
- Production probe backend/scripts/release-smoke-readonly.mjs với explicit
  RELEASE_CONFIG_ROOT private và RELEASE_PRODUCTION_SMOKE=read-only. Fixed GET
  paths + Auth login, không business POST/PUT/PATCH/DELETE hoặc RPC/AI draft.
- Baseline đã chạy29 checks:28 pass, gate cross-owner fail200 có hàng. Sau004
  cần29/29 và đọc catalog để kết luận không còn bypass; không bỏ failure.
- Gemini read probe có sẵn tối đa một request mỗi endpoint cách5s/no retry;
  xác minh runtime model trong safe server logs sau approved backend deployment.
  Không đưa production key vào Local/test/Flutter.
- Production write canary/negative-write đều cần approval dữ liệu và cleanup
  riêng; Local135/31/29 và native scenario không cấp quyền ghi production.

## GO / NO-GO

GO cho Owner review candidate khi full regression/CI và preparation artifacts
đầy đủ. Chỉ GO từng rollout step khi có approval và prerequisites tương ứng.
NO-GO Production Ready khi bypass chưa đóng, chưa cutover/approved SQL004 hoặc
không có post-verification. Residual3 high production cần được Owner xử lý/chấp
thuận minh bạch; không đổi thành0 high bằng omit-optional hoặc đổi labels.
Tag/publish v1.0.0 chỉ sau acceptance cuối và chọn exact reviewed commit.
