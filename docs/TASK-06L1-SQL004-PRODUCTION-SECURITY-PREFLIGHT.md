# TASK-06L1 — SQL004 Production Security Preflight

05/12/2026 (Asia/Saigon). **NO-GO áp dụng SQL004.** Catalog Owner cung cấp và bản recovery quyền đã qua đối chiếu. Còn chờ backup mới, xác nhận phạm vi expose của project, phương án containment nếu cần rollback và phê duyệt riêng của Owner. Phạm vi client hiện có chỉ gồm hai artifact 06K đã nghiệm thu nội bộ. Pilot người dùng thật chưa mở. [06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## Target, checksum và phiếu đối chứng

| Kiểm tra | Kết quả |
| --- | --- |
| Git và Render | Worktree sạch tại `b74aae8` trước follow-up, cùng SHA với remote branch. `origin/main` ở `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. **PASS theo Owner:** Render `smart-wms-api`, branch main, đúng Live SHA `9caf4fe` từ PR #25, Auto-Deploy Off, Pre-Deploy trống, Start `npm run start:prod`. Tái sử dụng HTTP health/readiness/OpenAPI PASS của TASK-06L1 trước. |
| File SQL004 | **PASS** SHA-256 raw và LF đều bằng `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`, khớp bản đã review. File chính xác tại [SQL004](../backend/sql/test-environment/004_direct_api_hardening.review.sql). |
| Hai phiếu 06J2 | **PASS** hai GET riêng qua Nest bằng tài khoản STAFF và MANAGER, một GET cho mỗi phiếu của chính owner. Cả hai 200, owner khớp phiên Auth, trạng thái `PENDING`, đúng một dòng đã lưu trong hồ sơ private và actual quantity 0. Còn trong hạn đến **00:25:33 ngày 12/12/2026 (GMT+7)** nếu chưa gia hạn. [06J2](TASK-06J2-PRODUCTION-BACKEND-SMOKE.md) |

## Phạm vi thay đổi và drift

SQL004 tạo helper `public.wms_is_inventory_manager()` dạng SECURITY DEFINER với `search_path=''`, đọc registry role qua `auth.uid()`. Nó thay sáu policy hiện hữu bằng bảy policy, thu hồi table grants của anon/authenticated trên profiles, products, locations, inventory_items, warehouse_orders và warehouse_order_items, rồi cấp lại SELECT cho authenticated và UPDATE giới hạn hai cột self-profile. Phiếu STAFF lọc theo owner, dòng dựa trên phiếu cha. SQL thu hồi EXECUTE của legacy `public.confirm_outbound_order(uuid)` từ PUBLIC, anon, authenticated và service_role. File đã dùng transaction với lock timeout 5 giây và statement timeout 30 giây. Nó dựa vào RLS đang bật trên sáu bảng. [SQL004](../backend/sql/test-environment/004_direct_api_hardening.review.sql)

### Kết quả đối chiếu catalog Owner cung cấp

Đã đọc đủ 13 phần của JSON: identity, bảng, cột, quyền hiệu lực, quyền schema, policy, role, membership, default function ACL, routine, view, trigger và publication. PostgreSQL **17.11**, `current_user=session_user=postgres`, `read_only=on`. SHA-256 file Owner gửi `4d204464f9b6e4aec00e2d5de9b4efb72186890e53ea39b52f135db1b402c882`. [Bằng chứng đã lọc](validation/06l1-production-catalog-filtered.json) có SHA-256 `87c0003b30e0dbcde0e15698f8a10ac8b71e93b6ef398ae9c2253f294a2d7f37`, chỉ giữ metadata catalog, loại default expressions, trigger definitions và database name.

| Nhóm | Đối chiếu với SQL004 và baseline |
| --- | --- |
| 8 bảng, 58 cột, 32 dòng quyền | Sáu bảng được sửa đều do `postgres` sở hữu, RLS bật, FORCE RLS tắt. Các cột dùng bởi SQL004 có đúng tên và kiểu phù hợp. Cả 58 cột được truy vấn đều không có ACL cấp cột riêng. Sáu bảng có cùng ACL gốc cấp toàn quyền mức bảng trực tiếp từ `postgres` cho `anon`, `authenticated`, `service_role` và owner. SQL004 thu hồi hai client role. Bảng `trusted_user_roles` chỉ cấp cho `postgres`, cả ba role client/service không có SELECT hoặc DML. |
| 6 policy và trigger | Cả sáu policy có tên khớp chính xác lệnh DROP. Đều PERMISSIVE, `ALL` dành cho `authenticated`, USING/CHECK đều true. Không có policy khác trong tám bảng của snapshot. Bốn updated-at trigger thuộc phạm vi snapshot khớp baseline runtime và SQL004 giữ nguyên. Hai trigger ledger và trigger signup của restore rehearsal ở ngoài tập bảng của truy vấn này. |
| 14 role, 15 membership, 12 quyền schema | `postgres` và `service_role` có BYPASSRLS. `anon` và `authenticated` không có BYPASSRLS, không thấy membership đi lên từ hai role này tới role cấp thêm quyền. `authenticator` có SET membership vào client roles nhưng INHERIT false. Client có USAGE và không có CREATE trong public/auth/realtime. SQL004 dự kiến chạy với cùng role `postgres` đã đối chiếu với Prisma, giữ ACL owner. Service-role key tiếp tục là quyền phía server. |
| 11 routines, 2 default ACL | Helper `wms_is_inventory_manager()` chưa tồn tại. `auth.uid()` có quyền gọi cần thiết. Legacy `confirm_outbound_order(uuid)` do `postgres` sở hữu, INVOKER, EXECUTE cho PUBLIC, anon, authenticated và service_role. Hash definition MD5 khớp catalog production lịch sử. SQL004 thu hồi đúng các đường cấp EXECUTE đã quan sát. Default ACL public của `postgres` và `supabase_admin` vẫn cấp EXECUTE cho role client; SQL004 revoke tường minh trên helper vừa tạo. Rủi ro default ACL với function tạo sau này còn phải quản lý riêng. `update_updated_at_column()` giữ EXECUTE như baseline và trả kiểu trigger theo repo. Hai routine delivery giới hạn owner, sáu routine RI là nội bộ `pg_catalog`. |
| Views và Realtime | Không có view/materialized view phụ thuộc được liệt kê. Publication `supabase_realtime` chỉ chứa `inventory_items` trong phạm vi truy vấn, không chứa phiếu hoặc dòng phiếu. `realtime.messages` là bảng partitioned do role quản trị Realtime sở hữu, có RLS và không có policy trong snapshot. Table ACL ở đó không được sửa bởi SQL004. Theo tập public đã audit, chưa thấy bypass ngoài phạm vi của SQL004. **Còn cần Owner xác nhận** danh sách schema thực sự expose và các tích hợp Realtime/Broadcast/RPC ngoài public. Truy vấn không suy ra các đường gọi SQL động hoặc cấu hình platform. |

**PASS trong phạm vi catalog quan sát** với các tiền điều kiện DDL/role cho SQL004. Chưa thấy drift chặn apply trên các đối tượng đã đối chiếu. Trước cửa sổ cần recheck fingerprint và metadata mở rộng. Trong rehearsal synthetic PostgreSQL 17.5, dựng đúng grants/policies/membership cần thiết và giữ Realtime inventory publication; thử trạng thái sau SQL004 và sau rollback. Các fixture là synthetic, không lấy rows hoặc ACL của toàn bộ platform.

### Làm mới snapshot ngay trước cửa sổ

1. Trên **Render → smart-wms-api → Deploys / Settings**, ghi exact Live SHA, deploy ID, thời điểm và Auto-Deploy Off hiện tại. Trên Supabase, đối chiếu project/DB chính xác và danh sách schema expose ở Data API. [Render Deploys](https://render.com/docs/deploys)
2. Trong Supabase SQL Editor của project production, mở New query, dán nguyên [catalog report read-only](../backend/sql/release/006l1_production_catalog_readonly.sql), chạy nguyên transaction. Query trả một JSON gồm identity, presence/cột, ACL hiệu lực, memberships, policies, routine owner/config/EXECUTE, views phụ thuộc, triggers và publications. Nếu project expose schema khác, khai báo thêm trong CTE `exposed` ở bản thao tác riêng và ghi rõ. Dùng cùng truy vấn sau apply để so diff. SQL Editor `postgres` cho thấy catalog của DB; đối chiếu username Render thật tại chỗ để xác nhận role Nest. Nếu Editor giấu result do statement cuối, dùng psql với profile private để lưu cả output.
3. Lưu JSON đầy đủ ngoài Git vào thư mục private, tính SHA-256. Nếu cần rà function body của RPC liên quan hoặc SQL động, dùng schema extract private và kiểm tra theo chữ ký, bao gồm `SECURITY DEFINER` và dependency gián tiếp. Catalog tự động không suy ra đầy đủ dependency SQL động hoặc config hosted. Chỉ chia sẻ tổng hợp `match/drift/blocked` theo nhóm, owner/role đã lọc và ACL/policy exception cần review. Không gửi secrets hoặc toàn bộ catalog.

**PASS kiểm truy vấn trên PostgreSQL synthetic cô lập.** Đã kiểm read-only, quyền cột kế thừa, view hai cấp, EXECUTE RPC và publication. Snapshot production hiện tại do Owner chạy.

## Client trước SQL004

- Duyệt theo artifact 06K. Web đã có trace cho login/refresh/logout, self-profile và GET danh mục/tồn/phiếu qua Nest. Android xác nhận UI login/restore/logout và đọc test trên cùng code + targets, chưa có trace HTTP native hoặc ca refresh riêng. Router hai platform dùng chung Nest orders provider. [DI phiếu](../lib/core/di/order_workspace_providers.dart)
- Auth/self-profile vẫn dùng Supabase. Stock/catalog chính qua Nest; code có inventory Realtime và các adapter Direct API cũ. Đọc tồn theo UI hiện có thể tải lại qua Nest. Phạm vi compatibility gồm kiểm sau apply trên cả hai artifact. Endpoint cũ không tiếp tục được dùng làm phương án quay lui. [DI tồn kho](../lib/core/di/inventory_providers.dart) · [Auth datasource](../lib/features/auth/data/datasources/auth_remote_datasource.dart) · [06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## Backup và recovery

**BLOCKED tạo và xác minh backup mới.** Phiên này thiếu profile PostgreSQL production đã xác minh sau rotation, và Docker engine không khả dụng. Bản rehearsal cũ chỉ là bằng chứng lịch sử. Owner/operator chạy sau khi đã cấu hình profile bằng secret store riêng, sát cửa sổ thay đổi. Chỉ gửi metadata đã lọc, không gửi mật khẩu, DSN hoặc archive.

1. Trong Supabase **Database → Backups**, ghi managed backup/PITR có thể dùng, thời điểm, retention, quyền phục hồi và RPO/RTO. Kiểm phạm vi Auth, Storage, role ownership và project config. Nếu plan không hỗ trợ recovery dự kiến, chốt phương án khác trước apply. [Supabase Backups](https://supabase.com/docs/guides/platform/backups)
2. Dùng máy operator đã có PostgreSQL client tương thích và connection profile private, TLS, direct hoặc session pooler đúng project. Từ thư mục dữ liệu mới có ACL riêng ngoài cả hai repo, đặt `PGSERVICEFILE` trỏ tới libpq service file hiện hành do operator giữ. Ví dụ tên profile đã cấu hình là `sql004_production_readonly`.

   ```powershell
   $env:PGOPTIONS = '-c default_transaction_read_only=on'
   pg_dump --dbname 'service=sql004_production_readonly' --format custom --schema public --schema auth --lock-wait-timeout 5s --file public-auth.dump
   if ($LASTEXITCODE -ne 0) { throw 'Backup failed' }
   pg_restore --list public-auth.dump > archive-list.txt
   if ($LASTEXITCODE -ne 0) { throw 'Archive list failed' }
   pg_restore --schema-only --file schema-before.sql public-auth.dump
   if ($LASTEXITCODE -ne 0) { throw 'Schema extract failed' }
   Get-FileHash -Algorithm SHA256 public-auth.dump,schema-before.sql
   ```

3. Xác nhận TOC có `public`/`auth`, sáu bảng và dữ liệu, constraints/triggers, policies và ACL. Ghi thời điểm, kích thước, SHA-256, scope và retention của archive/schema/catalog. Các file giữ trong kho private. `pg_restore --list` và schema extract chỉ đọc archive. Dump theo schema không gồm global roles, toàn bộ managed platform hoặc Storage objects. Rehearsal cũ xác nhận dữ liệu round-trip trong isolation, chưa xác minh owner/ACL managed đầy đủ. Không lặp rehearsal hoặc khôi phục đè production trong preflight. [PostgreSQL pg_dump](https://www.postgresql.org/docs/17/app-pgdump.html) · [Restore Rehearsal 04](RESTORE-REHEARSAL-04.md)

### Trình tự rollback SQL

- **Trước COMMIT:** khi gặp lỗi lock, policy/ACL bất ngờ hoặc transaction không đạt, rollback giao dịch. Kiểm baseline bằng kết nối mới. Nếu mất kết nối ở sát COMMIT, đối chiếu helper, bảy policy mới, sáu policy cũ và RPC ACL để xác định kết quả trước khi cân nhắc retry. SQL004 không idempotent.
- **Sau COMMIT:** dừng pilot, giữ quyền hạn hẹp, ưu tiên forward-fix cụ thể có review. Baseline cũ cho STAFF đọc ngoài scope, nên phục hồi nguyên ACL/policies cũ có thể mở lại P0. Nếu Owner chọn revert, chốt containment tại lớp cung cấp dữ liệu trước khi khôi phục quyền rộng.
- **Rollback SQL khớp catalog đã chuẩn bị và rehearsal PASS.** [SQL rollback review](../backend/sql/release/006l1_sql004_catalog_rollback.review.sql), SHA-256 `99bc0ba65675202b6a31f122ea781445e60c1743b08e5ca36d11dd99601d099c`. Chỉ dùng sau khi SQL004 commit, có approval recovery riêng và xác minh containment độc lập. Guard kiểm role/phiên bản, table owner/RLS/ACL, ACL cấp cột, bảy policy hậu apply, helper và legacy RPC trước khi tháo. Sau guard, bỏ đúng bảy policy và helper bằng RESTRICT, khôi phục sáu policy/ACL bảng và EXECUTE legacy theo catalog, không chạm business rows hoặc owner ngoài scope.
- Rehearsal PostgreSQL 17.5 synthetic báo **PASS**: guard dừng nếu thiếu approval hoặc có ACL drift; SQL004 giữ scope STAFF cho phiếu/dòng và catalog xác nhận thiếu quyền UPDATE cột role profile, giữ đúng hai cột profile; rollback đối chiếu lại policy, column/table ACL, function/hash, default ACL và publication khớp baseline. STAFF thấy lại cả hai phiếu và dòng synthetic sau revert. Điều này xác nhận rollback **mở lại P0**. Ưu tiên forward-fix hạn hẹp, giữ containment trong mọi recovery. Không có lần rehearsal hoặc restore mới dùng dữ liệu production. [Production RLS rollout](PRODUCTION-RLS-004-ROLLOUT.md)

## Cửa sổ và điều kiện dừng

1. Owner chốt operator, giờ bắt đầu/kết thúc, tiêu chí stop, kết nối thực thi, exact SHA SQL004, catalog/backup hashes, rollback và bảo toàn cặp phiếu tới 06M. Nếu lịch vượt hạn, cần quyết định fixture trước cửa sổ.
2. Đóng pilot, thông báo tránh dùng client legacy. Xác minh lại Live SHA, health, Auto-Deploy, đúng project, role và catalog ngay trước apply. Có drift, backup thiếu, role/ACL không rõ hoặc chưa có hồi phục an toàn thì giữ NO-GO.
3. Chỉ sau phê duyệt riêng, operator chạy đúng file trong psql với `ON_ERROR_STOP=1`. File tự BEGIN/COMMIT. Không bọc giao dịch ngoài, không tự tăng timeout hoặc chạy lại khi trạng thái không rõ. Sau khi commit, lấy catalog đối chứng và thực hiện 06M. Nếu STAFF thấy phiếu/dòng khác chủ, Auth/self-profile lỗi, Nest mất quyền hoặc quyền ghi Direct API còn tồn tại, dừng mở lại pilot và kích hoạt phương án xử lý được duyệt. [Runbook rollout](PRODUCTION-ROLLOUT-04.md)

## Verification matrix dự kiến cho TASK-06M

| Ca | ADMIN | MANAGER | STAFF | Chứng cứ |
| --- | --- | --- | --- | --- |
| Direct API SELECT đối chứng phiếu/dòng | 200, thấy đối chứng đúng scope | 200, thấy đối chứng đúng scope | 200 có phiếu/dòng own. Với đúng đối chứng other đã được role có quyền thấy, 200 rỗng cho cả phiếu và dòng. | Hai phiếu 06J2 và line đã xác nhận; chỉ log cờ/count. |
| Direct API DML và RPC | Bị chặn ghi nghiệp vụ/legacy RPC | Cùng điều kiện | Cùng điều kiện | Production kiểm effective ACL table/column và EXECUTE bao gồm membership. Probe ghi chỉ có approval riêng. Tái sử dụng Local 31/31 và scope 8/8 theo 06G1. |
| Nest health, role, GET danh mục/tồn kho/phiếu | Role đúng, GET 200 theo contract | Role đúng, GET 200 theo contract | Role đúng, own 200, other 404 | Không thử ghi nghiệp vụ production. Đối chiếu SHA Live và status trong mẫu. |
| Web Local/APK 06K | Kiểm theo phạm vi role được chọn | Kiểm theo phạm vi role được chọn | Login, profile, catalog, stock, danh sách và chi tiết own qua Nest | Quan sát network Web và UI Android; ghi nếu native trace chưa có. Không cho client rơi sang Direct API phiếu/dòng. |
| Self-profile, catalog, stock | SELECT self profile và catalog/stock còn đúng | Tương tự | Self-profile của chính mình còn đọc được, quyền cột update giới hạn | Kiểm GET và catalog. Negative write hoặc thay profile thật cần duyệt riêng. |

Dừng tại TASK-06L1. **NO-GO cho TASK-06L2.** Owner cần xác nhận Data API/Realtime scope, cung cấp manifest backup mới đã kiểm TOC/schema/checksum và managed recovery hoặc phương án thay thế, đồng thời duyệt delta SQL004, recovery/containment, target, operator và cửa sổ. Chưa xác minh backup mới có thể đọc hoặc khôi phục. SQL004 production và TASK-06M chưa chạy. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
