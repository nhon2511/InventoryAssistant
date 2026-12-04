# TASK-06J1 — Post-Merge Verification & Backend Deployment Preflight

04/12/2026 (Asia/Saigon). **NO-GO cho backend deployment tại checkpoint này.** Owner đã xác nhận SHA Live sau merge. Quyền của role Prisma thực tế, cấu hình rollback sau đổi mật khẩu và quyết định về advisory vẫn chờ xác nhận. Bản merge và các kiểm chứng trên repo đã sẵn sàng cho bước preflight vận hành. [TASK-06I3](TASK-06I3-RELEASE-GATE-RE-EVALUATION.md)

## Merge và CI trên main

| Kiểm tra | Kết quả |
| --- | --- |
| PR #25 | **MERGED** lúc `2026-12-04T16:38:34Z`. `origin/main` khớp merge commit `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. |
| Candidate | Merge commit có hai parent `f673d03b24e6393d51d0a4fca95714e81aa44be2` và `74750f1d6ffe420228248fac4820358b7095eaf0`. Cây Git candidate và merge đều là `048d4f7340278626c00504c10569e2c1bad6a7c3`. Diff toàn repo rỗng. |
| Backend CI | **PASS** trên push main, [run 47378267742](https://github.com/nhon2511/InventoryAssistant/actions/runs/47378267742). |
| Business Database Integration | **PASS** trên push main, dùng Supabase synthetic của runner, [run 47378267477](https://github.com/nhon2511/InventoryAssistant/actions/runs/47378267477). |
| Flutter CI | **PASS** trên push main, [run 47378267717](https://github.com/nhon2511/InventoryAssistant/actions/runs/47378267717). |
| Supabase Preview | **SKIPPED**, app Supabase báo nhánh Git chưa liên kết với Supabase Branch. |

[PR #25](https://github.com/nhon2511/InventoryAssistant/pull/25) · [Checks của merge commit](https://github.com/nhon2511/InventoryAssistant/commit/9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e/checks)

## Render Live và schema trước SQL004

- **Health/readiness PASS.** Owner báo `health 200/ok`, `readiness 200/ready`, DB connected lúc `2026-12-04T16:41:14Z`. GET công khai đối chứng lại trả cùng trạng thái vào khoảng `16:43:00–16:43:01Z`. Health version `1.0.0` là hằng trong source. Readiness dùng `SELECT 1`. Hai kết quả xác nhận service trả lời và kết nối DB. [Health controller](../backend/src/health/health.controller.ts) · [Prisma service](../backend/src/prisma/prisma.service.ts)
- **SHA Live PASS theo Owner.** Service `smart-wms-api` đang Live ở `f673d03`, deploy ID `dep-dc7chi2vcj2c73d47cn0`, trạng thái Deploy succeeded / Live. Deploy lúc 20:16:56 ngày 01/12/2026 (GMT+7), mất 1m22s, trigger lịch sử Auto-Deploy. Auto-Deploy hiện Off. Log xác nhận Prisma kết nối DB và NestJS khởi động thành công. Sau merge, health và readiness đều HTTP 200, DB connected. Owner xác nhận main là `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`.
- **Tương thích trước SQL004 theo source và catalog đã lưu.** Blob Prisma schema của `f673d03` và merge SHA giống hệt `50756eac386766625f785ed8ed40863e8d3c6eeb`. Diff không thay migration Supabase hoặc Prisma. Hai file SQL mới là file review ngoài thư mục migrations. Candidate dùng bảng/cột hiện có và không cần SQL004 để khởi động. Lệnh Render đã xác nhận ở 06I3 chỉ install/generate/build/start, Pre-Deploy trống. Bằng chứng catalog owner/FORCE RLS của 02/12 là lịch sử và chưa xác nhận quyền sau lần đổi mật khẩu. [Compatibility 04](FINAL-RELEASE-COMPATIBILITY-04.md) · [06I3](TASK-06I3-RELEASE-GATE-RE-EVALUATION.md)

## Quyền Prisma thực tế và kiểm tra chỉ đọc

**BLOCKED trên production.** Phiên review không có kết nối production đã xác minh với cấu hình sau khi đổi mật khẩu. Owner/operator chạy truy vấn dưới đây qua một phiên PostgreSQL dùng **cùng kết nối và effective role** với `DATABASE_URL` đang cấp cho Render. Dùng secret store của môi trường vận hành và giữ output chi tiết nội bộ. SQL Editor dùng role quản trị chỉ có thể đối chiếu catalog, không xác nhận danh tính và quyền hiệu lực của kết nối ứng dụng. Đối chiếu `DIRECT_URL` cùng project/DB bằng metadata của operator. Không cần gửi DSN, key, mật khẩu hoặc dữ liệu nghiệp vụ.

```sql
BEGIN READ ONLY;
SET LOCAL statement_timeout = '8s';

SELECT current_user, session_user, current_database(),
       current_setting('transaction_read_only') AS read_only,
       rolbypassrls,
       has_schema_privilege('public', 'USAGE') AS public_usage,
       pg_has_role('anon', 'USAGE') AS inherits_anon,
       pg_has_role('authenticated', 'USAGE') AS inherits_authenticated
FROM pg_catalog.pg_roles
WHERE rolname = current_user;

WITH expected(name) AS (
  VALUES ('profiles'), ('products'), ('locations'), ('inventory_items'),
         ('warehouse_orders'), ('warehouse_order_items'), ('order_inventory_reservations'),
         ('trusted_user_roles'), ('trusted_role_change_audit'),
         ('order_admin_override_audit'), ('stock_ledger'), ('idempotency_keys')
), tables AS (
  SELECT name, to_regclass(format('public.%I', name)) AS oid FROM expected
)
SELECT t.name, t.oid IS NOT NULL AS present,
       pg_has_role(c.relowner, 'USAGE') AS owner_role,
       c.relrowsecurity AS rls, c.relforcerowsecurity AS force_rls,
       row_security_active(t.oid) AS rls_applies_to_connection,
       has_table_privilege(t.oid, 'SELECT') AS can_select,
       has_table_privilege(t.oid, 'INSERT') AS can_insert,
       has_table_privilege(t.oid, 'UPDATE') AS can_update,
       has_table_privilege(t.oid, 'DELETE') AS can_delete
FROM tables t LEFT JOIN pg_catalog.pg_class c ON c.oid = t.oid
ORDER BY t.name;

ROLLBACK;
```

**PASS synthetic.** Truy vấn trên chạy trong stack `smartwms-business-e2e-01` hiện có, qua guard xác minh đúng container/project. Transaction báo read-only và thấy đủ 12 bảng Prisma. Kết quả production cần xác nhận project/database, role effective, schema USAGE, owner/bypass/FORCE RLS, quyền SELECT và DML cần thiết theo nghiệp vụ. Quyền DML khớp thao tác từng bảng; audit/ledger có ràng buộc append-only. Nếu có sequence/function cần cho đường chạy, xác nhận quyền hiệu lực tương ứng. Rà mapping cột chỉ từ catalog nếu có drift. Nếu RLS áp cho role Runtime hoặc quyền dựa vào membership của `anon`/`authenticated`, xác minh policy và tác động SQL004 riêng. Chỉ báo kết quả quyền và trạng thái thiếu nếu có. Readiness 200 và Local PASS không đủ để kết luận quyền thực tế ở production.

### Chạy trong Supabase SQL Editor

1. Mở đúng project production đang dùng bởi Render. Vào **SQL Editor → New query**, dán nguyên khối từ `BEGIN READ ONLY;` đến `ROLLBACK;` và bấm **Run**. Truy vấn chỉ đọc catalog và kiểm tra quyền; các cột `can_*` là kết quả kiểm tra quyền.
2. Đối chiếu `current_user` và `session_user` với role kết nối thực của Prisma trong Render. Supabase SQL Editor mặc định chạy như `postgres`. Nếu role chạy khác role Prisma, bảng kết quả chỉ xác nhận catalog dưới role Editor. Nếu trùng role, kết quả hỗ trợ đối chiếu quyền role; kiểm chứng chính kết nối Render vẫn dựa trên session dùng `DATABASE_URL` hiện hành. [Supabase Postgres Roles](https://supabase.com/docs/guides/database/postgres/roles)
3. Gửi kết quả đã lọc gồm project khớp hay không, role Editor trùng role Prisma hay không hoặc chưa rõ, các cờ `read_only`, `public_usage`, `rolbypassrls`, hai cờ `inherits_*`; với 12 bảng gửi tên bảng và các cờ từ `present` đến `can_delete`. Có thể che tên database và role sau khi đối chiếu tại chỗ. Nếu Editor chỉ hiển thị một bảng kết quả, chạy từng câu `SELECT` trong một khối riêng với cùng `BEGIN READ ONLY`, timeout và `ROLLBACK`.

## Dependency và điều kiện chấp thuận

Lockfile của merge là đúng blob đã audit trong I2. Kết quả lưu tại I2 gồm ba mục high từ **một advisory**. `@prisma/client` kéo `prisma 6.19.3` qua optional peer, dẫn tới `@prisma/config` và `deepmerge-ts 7.1.5`. Bản vá từ 8.0.0. Lỗi gây cạn stack khi merge object graph đệ quy, trong khi JSON HTTP thông thường không mang tham chiếu vòng. Review hiện có không thấy đường đưa input HTTP vào merger của Prisma tooling. Đánh giá rủi ro qua HTTP thấp theo source, package vẫn hiện diện trong graph và runtime artifact Render chưa được kiểm. Build dùng `--include=dev`, vì vậy kiểm graph thực của bản build bằng metadata `npm ls deepmerge-ts @prisma/config prisma` và graph tooling nếu có. Giữ Prisma CLI ở bước build với cấu hình được review. Owner quyết định xử lý hoặc chấp thuận rủi ro có phạm vi trước deploy. [CVE-2026-40345](https://github.com/advisories/GHSA-ggr8-5vv4-36mx) · [06G2](TASK-06G2-SECURITY-DEPENDENCIES-HARDENING.md) · [06I2](TASK-06I2-SECURITY-PRODUCTION-RELEASE-GATE.md)

## Manual Deploy và rollback để Owner duyệt

1. **Trước cửa sổ:** xác nhận Live `f673d03`, Auto-Deploy Off, metadata quyền Prisma/target, xử lý advisory và phương án quay lui dùng mật khẩu mới. Xác nhận cấu hình hiện hành trong Render đã dùng bản sau đổi mật khẩu cho cả hai URL DB theo đúng mục đích và Auth project khớp. Chốt operator và cửa sổ. Các bước bấm deploy chỉ áp dụng sau khi Owner phê duyệt.
2. **Triển khai đúng SHA:** trong **Render → smart-wms-api → Deploys → Manual Deploy → Deploy a specific commit**, chọn `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Đối chiếu service/repo và SHA trước khi bấm **Deploy Commit**. Giữ Auto-Deploy Off. Theo dõi build/start và deploy ID, rồi xác nhận đúng SHA xuất hiện ở dòng Live. [Render Manual Deploy](https://render.com/docs/deploys#deploying-a-specific-commit)
3. **Smoke sau deploy đã duyệt:** kiểm health/readiness 200, JWT/role, Auth project và scope đọc qua Nest bằng bộ xác thực được phép. So sánh với baseline vừa ghi. Dừng pilot nếu readiness, Auth, quyền hoặc các route đọc mất chức năng. Giữ SQL004 ở cửa sổ riêng.
4. **Rollback code:** nếu build fail và Live cũ vẫn healthy thì giữ nguyên Live cũ. Nếu candidate đã Live và smoke không đạt, Owner dùng **Deploy a specific commit** với `f673d03b24e6393d51d0a4fca95714e81aa44be2` bằng cấu hình Render hiện hành đã xác nhận dùng mật khẩu mới. Xác nhận trước khả năng build lại SHA này. Chỉ dùng **Rollback to this deploy** khi Owner đã xác nhận deploy ID đích còn artifact và snapshot env tương thích sau đổi mật khẩu. Render có thể tái dùng biến môi trường của deploy đích. Sau quay lui, xác nhận Live SHA, health/readiness, Auth/Prisma và scope đọc; nếu cần dừng client đang dùng tính năng chỉ có ở candidate. Bản cũ có thể mở lại route AI legacy theo source. [Render Rollbacks](https://render.com/docs/rollbacks)

## Điều kiện đổi sang GO

Owner đã xác nhận dòng Live và deploy ID sau merge. Để chuyển GO, Owner duyệt bằng chứng catalog từ role Prisma thực, xác nhận có thể deploy lại `f673d03` với cấu hình sau đổi mật khẩu và quyết định về advisory. Khi đủ các mục, Owner phê duyệt Manual Deploy đúng merge SHA. P0 Direct API vẫn mở và được theo dõi riêng đến khi SQL004 và đối chứng sau apply hoàn tất.

Dừng tại TASK-06J1. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
