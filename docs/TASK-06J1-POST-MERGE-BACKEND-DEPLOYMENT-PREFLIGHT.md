# TASK-06J1 — Post-Merge Verification & Backend Deployment Preflight

05/12/2026 (Asia/Saigon). **GO kỹ thuật cho backend deployment trước SQL004**, chờ Owner quyết định triển khai. Main vẫn ở `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, ba workflow trên SHA này đều PASS. Owner xác nhận Live `f673d03` và Auto-Deploy Off. [TASK-06I3](TASK-06I3-RELEASE-GATE-RE-EVALUATION.md)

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

**PASS về role và quyền mức bảng theo Owner.** Supabase Production SQL Editor trả `current_user=postgres`, `session_user=postgres`, `current_database=postgres`, `read_only=on`, `rolbypassrls=true`, `public_usage=true`, `inherits_anon=true`, `inherits_authenticated=true`. Owner đối chiếu username pooler của `DATABASE_URL` trên Render tương ứng role `postgres`. Đây là đối chiếu role và quyền catalog của SQL Editor. Health/readiness của Render xác nhận kết nối Live đang hoạt động.

Truy vấn đầu trả 12 dòng. Trên các dòng nhìn thấy lúc đó, `present`, `owner_role`, `rls`, `can_select` và `can_insert` đều true; `force_rls` và `rls_applies_to_connection` đều false. Ảnh ban đầu chưa hiển thị đủ ba dòng cuối và các cột `can_update`, `can_delete`. Theo `ORDER BY t.name` nguyên gốc, ba dòng cuối là `trusted_user_roles`, `warehouse_order_items` và `warehouse_orders`. Role postgres có BYPASSRLS, và các dòng đã thấy xác nhận RLS không áp vào kết nối này. Hai cờ membership không tự chứng minh grants Prisma phụ thuộc vào role client.

Kết quả bổ sung do Owner cung cấp ngày 05/12/2026 là `checked_role=postgres`, `read_only=on`, `tables_present=12`, `missing_tables=[]`, `missing_grants=[]` và `rls_active_tables=[]`. Kết quả hoàn tất kiểm quyền hiệu lực ở cấp bảng theo ma trận SELECT/INSERT/UPDATE/DELETE cần cho candidate đối với role đã đối chiếu với username pooler. Bằng chứng gồm catalog role `postgres`, đối chiếu cấu hình Render và health/readiness Live. DML thực tế của candidate, quyền JWT client và hành vi sau SQL004 nằm ngoài phạm vi xác minh này.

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

**PASS synthetic.** Truy vấn trên chạy trong stack `smartwms-business-e2e-01` hiện có, qua guard xác minh đúng container/project. Transaction báo read-only và thấy đủ 12 bảng Prisma. Đây là kiểm tra catalog ban đầu. Kết quả production cuối cùng dùng truy vấn tổng hợp bên dưới. Quyền DML khớp thao tác từng bảng; audit/ledger có ràng buộc append-only. Nếu có sequence/function cần cho đường chạy, xác nhận quyền hiệu lực tương ứng. Rà mapping cột chỉ từ catalog nếu có drift. Nếu RLS áp cho role Runtime hoặc quyền dựa vào membership của `anon`/`authenticated`, xác minh policy và tác động SQL004 riêng. Chỉ báo kết quả quyền và trạng thái thiếu nếu có. Readiness 200 và Local PASS không đủ để kết luận quyền thực tế ở production.

### Chạy trong Supabase SQL Editor

1. Mở đúng project production đang dùng bởi Render. Vào **SQL Editor → New query**, dán nguyên khối từ `BEGIN READ ONLY;` đến `ROLLBACK;` và bấm **Run**. Truy vấn chỉ đọc catalog và kiểm tra quyền; các cột `can_*` là kết quả kiểm tra quyền.
2. Đối chiếu `current_user` và `session_user` với role kết nối thực của Prisma trong Render. Supabase SQL Editor mặc định chạy như `postgres`. Nếu role chạy khác role Prisma, bảng kết quả chỉ xác nhận catalog dưới role Editor. Nếu trùng role, kết quả hỗ trợ đối chiếu quyền role; kiểm chứng chính kết nối Render vẫn dựa trên session dùng `DATABASE_URL` hiện hành. [Supabase Postgres Roles](https://supabase.com/docs/guides/database/postgres/roles)
3. Gửi kết quả đã lọc gồm project khớp hay không, role Editor trùng role Prisma hay không hoặc chưa rõ, các cờ `read_only`, `public_usage`, `rolbypassrls`, hai cờ `inherits_*`; với 12 bảng gửi tên bảng và các cờ từ `present` đến `can_delete`. Có thể che tên database và role sau khi đối chiếu tại chỗ. Nếu Editor chỉ hiển thị một bảng kết quả, chạy từng câu `SELECT` trong một khối riêng với cùng `BEGIN READ ONLY`, timeout và `ROLLBACK`.

### Kiểm tra bổ sung gọn trong Production SQL Editor

Truy vấn dưới đây trả một dòng tổng hợp. `UPDATE` cần cho danh mục, tồn kho, phiếu và dòng phiếu, reservation, role registry, audit đổi role và idempotency theo code. `DELETE` chỉ cần kiểm cho `products` và `locations`. `stock_ledger` chỉ cần quyền ghi append; truy vấn không yêu cầu UPDATE/DELETE trên bảng đó. Kiểm lại sự hiện diện và SELECT cho 12 bảng cùng INSERT theo nghiệp vụ để bao phủ phần bảng bị khuất. [Orders](../backend/src/orders/orders.service.ts) · [Role provisioning](../backend/src/auth/role-provisioning.service.ts) · [Order confirmation](../backend/src/inventory-contract/prisma-order-confirmation.adapter.ts)

```sql
BEGIN READ ONLY;
SET LOCAL statement_timeout = '8s';

WITH expected(name, writes) AS (
  VALUES
    ('profiles', ARRAY[]::text[]),
    ('products', ARRAY['INSERT','UPDATE','DELETE']),
    ('locations', ARRAY['INSERT','UPDATE','DELETE']),
    ('inventory_items', ARRAY['INSERT','UPDATE']),
    ('warehouse_orders', ARRAY['INSERT','UPDATE']),
    ('warehouse_order_items', ARRAY['INSERT','UPDATE']),
    ('order_inventory_reservations', ARRAY['INSERT','UPDATE']),
    ('trusted_user_roles', ARRAY['INSERT','UPDATE']),
    ('trusted_role_change_audit', ARRAY['INSERT','UPDATE']),
    ('order_admin_override_audit', ARRAY['INSERT']),
    ('stock_ledger', ARRAY['INSERT']),
    ('idempotency_keys', ARRAY['INSERT','UPDATE'])
), relations AS (
  SELECT name, writes, to_regclass(format('public.%I', name)) AS oid
  FROM expected
)
SELECT current_user AS checked_role,
       current_setting('transaction_read_only') AS read_only,
       (SELECT count(oid) FROM relations) AS tables_present,
       ARRAY(SELECT name FROM relations WHERE oid IS NULL ORDER BY name) AS missing_tables,
       ARRAY(
         SELECT r.name || ':' || p.privilege
         FROM relations r
         CROSS JOIN LATERAL unnest(ARRAY['SELECT'] || r.writes) AS p(privilege)
         WHERE r.oid IS NOT NULL AND NOT has_table_privilege(r.oid, p.privilege)
         ORDER BY r.name, p.privilege
       ) AS missing_grants,
       ARRAY(
         SELECT name FROM relations
         WHERE oid IS NOT NULL AND row_security_active(oid)
         ORDER BY name
       ) AS rls_active_tables;

ROLLBACK;
```

**PASS trên Supabase Local synthetic và production theo Owner.** Kết quả production có đủ 12 bảng, ba mảng cảnh báo rỗng. Truy vấn kiểm quyền mức bảng và trạng thái RLS.

## Dependency và điều kiện chấp thuận

Lockfile của merge là đúng blob đã audit trong I2. Kết quả lưu tại I2 gồm ba mục high từ **một advisory**. `@prisma/client` kéo `prisma 6.19.3` qua optional peer, dẫn tới `@prisma/config` và `deepmerge-ts 7.1.5`. Bản vá từ 8.0.0. Lỗi gây cạn stack khi merge object graph đệ quy, trong khi JSON HTTP thông thường không mang tham chiếu vòng. Review hiện có không thấy đường đưa input HTTP vào merger của Prisma tooling. Đánh giá rủi ro qua HTTP thấp theo source, package vẫn hiện diện trong graph và runtime artifact Render chưa được kiểm. Build dùng `--include=dev`, vì vậy kiểm graph thực của bản build bằng metadata `npm ls deepmerge-ts @prisma/config prisma` và graph tooling nếu có. Giữ Prisma CLI ở bước build với cấu hình được review. Ngày 05/12/2026, Owner chấp nhận tạm thời residual risk của advisory `deepmerge-ts` cho backend rollout này với các mitigation trên. Rà soát chậm nhất ngày 04/01/2027 (Asia/Saigon) hoặc ngay khi có bản vá tương thích, tùy mốc nào đến trước. Kiểm graph của artifact từ metadata build/runtime và dùng Prisma CLI với cấu hình tin cậy, tách khỏi đường xử lý request. [CVE-2026-40345](https://github.com/advisories/GHSA-ggr8-5vv4-36mx) · [06G2](TASK-06G2-SECURITY-DEPENDENCIES-HARDENING.md) · [06I2](TASK-06I2-SECURITY-PRODUCTION-RELEASE-GATE.md)

## Manual Deploy để Owner quyết định thực hiện

1. Vào **Render → smart-wms-api → Deploys**. Đối chiếu Live `f673d03`, Auto-Deploy Off, repo `nhon2511/InventoryAssistant`, nhánh `main` và Root Directory `backend/`. Owner đã xác nhận cả `DATABASE_URL` và `DIRECT_URL` dùng mật khẩu mới.
2. Chọn **Manual Deploy → Deploy a specific commit**. Chọn hoặc dán đầy đủ SHA `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, đối chiếu lại service và SHA rồi bấm **Deploy Commit** khi Owner quyết định. [Render Manual Deploy](https://render.com/docs/deploys#deploying-a-specific-commit)
3. Theo dõi build/start và ghi deploy ID, thời điểm, SHA thực ở dòng Live. Nếu build thất bại và Live cũ vẫn khỏe, giữ bản Live cũ.

### Checklist smoke sau deploy

- [ ] Render hiển thị đúng SHA Live và Auto-Deploy Off. Log build/start không có lỗi Prisma, kết nối DB, Auth hoặc restart lặp lại.
- [ ] `GET /api/v1/health` trả 200 `ok`. `GET /api/v1/health/readiness` trả 200 `ready`, DB `connected`.
- [ ] `GET /api/v1/products` với JWT thiếu hoặc sai trả 401. Với ba tài khoản xác minh được phép, `GET /api/v1/auth/me/role` trả đúng ADMIN/MANAGER/STAFF từ DB.
- [ ] Smoke GET Nest cho danh mục, tồn kho và phiếu trả kết quả đúng hợp đồng. Dùng đối chứng đã duyệt để STAFF đọc được phiếu của mình và nhận 404 ở chi tiết phiếu ngoài quyền qua Nest. Ghi status/role, chỉ giữ bằng chứng đã lọc. Bộ smoke này giới hạn ở API nghiệp vụ chỉ đọc, không gọi route AI draft cũ. [Read-only smoke](../backend/scripts/release-smoke-readonly.mjs)
- [ ] Nếu pilot sử dụng Web Local, kiểm preflight cho đúng origin và header Authorization. Nếu health, role hoặc scope không đạt, dừng pilot và áp dụng quyết định rollback trong cửa sổ được duyệt.

### Rollback đã chuẩn bị

Owner xác nhận Render có **Deploy a specific commit** và cả hai URL DB trong Environment hiện hành dùng mật khẩu mới. `f673d03b24e6393d51d0a4fca95714e81aa44be2` vẫn Live và healthy. Đối chiếu source cho thấy build/start scripts và Prisma schema tương thích với phương án build lại bằng Environment đã xác nhận. Nếu cần quay lui, chọn **Deploy a specific commit** với SHA này, rồi kiểm Live SHA, readiness, Auth, quyền đọc và client tương thích. Chỉ dùng **Rollback to this deploy** nếu đã đối chiếu artifact và snapshot của deploy đích, vì Render có thể tái dùng biến môi trường cũ. **Rollback đã chuẩn bị, chưa thực thi hoặc kiểm chứng bằng một lần deploy lại.** [Render Rollbacks](https://render.com/docs/rollbacks)

GO chỉ áp dụng cho backend rollout trước SQL004. P0 Direct API vẫn mở. Client pilot phụ thuộc smoke và SQL004 giữ approval riêng. Dừng tại TASK-06J1 để Owner quyết định triển khai. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
