# TASK-06L1 — SQL004 Production Security Preflight

05/12/2026 (Asia/Saigon). **NO-GO áp dụng SQL004.** Cần catalog production mới, backup trước thay đổi, bản recovery quyền khớp baseline và quyết định riêng của Owner. Phạm vi client hiện có chỉ gồm hai artifact 06K đã nghiệm thu nội bộ. Pilot người dùng thật chưa mở. [06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## Target, checksum và phiếu đối chứng

| Kiểm tra | Kết quả |
| --- | --- |
| Git và Render | Worktree sạch tại `abe5ad6`, cùng SHA với remote branch. `origin/main` ở `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`. Owner ghi nhận SHA đó Live tại 06J2 và Auto-Deploy Off từ 06J1. Lượt này HTTP health **200/ok**, readiness **200/ready, connected**, OpenAPI **200** có route barcode mới và không có route AI legacy. Public HTTP không xác nhận exact Live SHA hoặc Auto-Deploy hiện tại. **BLOCKED** đối chiếu Dashboard mới. |
| File SQL004 | **PASS** SHA-256 raw và LF đều bằng `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`, khớp bản đã review. File chính xác tại [SQL004](../backend/sql/test-environment/004_direct_api_hardening.review.sql). |
| Hai phiếu 06J2 | **PASS** hai GET riêng qua Nest bằng tài khoản STAFF và MANAGER, một GET cho mỗi phiếu của chính owner. Cả hai 200, owner khớp phiên Auth, trạng thái `PENDING`, đúng một dòng đã lưu trong hồ sơ private và actual quantity 0. Còn trong hạn đến **00:25:33 ngày 12/12/2026 (GMT+7)** nếu chưa gia hạn. [06J2](TASK-06J2-PRODUCTION-BACKEND-SMOKE.md) |

## Phạm vi thay đổi và drift

SQL004 tạo helper `public.wms_is_inventory_manager()` dạng SECURITY DEFINER với `search_path=''`, đọc registry role qua `auth.uid()`. Nó thay sáu policy hiện hữu bằng bảy policy, thu hồi table grants của anon/authenticated trên profiles, products, locations, inventory_items, warehouse_orders và warehouse_order_items, rồi cấp lại SELECT cho authenticated và UPDATE giới hạn hai cột self-profile. Phiếu STAFF lọc theo owner, dòng dựa trên phiếu cha. SQL thu hồi EXECUTE của legacy `public.confirm_outbound_order(uuid)` từ PUBLIC, anon, authenticated và service_role. File đã dùng transaction với lock timeout 5 giây và statement timeout 30 giây. Nó dựa vào RLS đang bật trên sáu bảng. [SQL004](../backend/sql/test-environment/004_direct_api_hardening.review.sql)

**BLOCKED production catalog mới.** Bằng chứng lịch sử 06G1/06J1 cho thấy policy rộng và role Prisma `postgres` có quyền bảng cần thiết và bypass RLS. Kết quả đó là baseline để đối chiếu. Phiên này không có kết nối catalog/backup đã xác nhận sau rotation, quyền Dashboard hay PostgreSQL CLI được cấu hình. Docker Linux engine cũng chưa chạy. Hồ sơ cấu hình DB cục bộ có trước lần đổi mật khẩu. [06G1](TASK-06G1-DIRECT-API-SECURITY-READINESS.md) · [06J1](TASK-06J1-POST-MERGE-BACKEND-DEPLOYMENT-PREFLIGHT.md)

| Đối chiếu trước apply | Điều kiện đạt hoặc dừng |
| --- | --- |
| Table/column/policy | Sáu bảng tồn tại, đúng cột và RLS enabled. So policy name, roles, permissive/restrictive, command, USING và WITH CHECK với baseline. Rà mọi policy cùng bảng, cả owner và FORCE RLS. Helper cùng chữ ký phải vắng mặt, legacy RPC và registry phải đúng contract. Drift chưa giải thích thì dừng. |
| ACL hiệu lực | Kiểm table và column ACL, grantor/grant option, PUBLIC, membership kế thừa/SET, quyền schema và role bypass. Table REVOKE riêng không thu hồi column grant hoặc đường cấp qua role khác; bất kỳ INSERT/UPDATE/DELETE hiệu lực còn mở trên đối tượng nghiệp vụ phải được xử lý theo delta Owner duyệt. UPDATE self-profile chỉ hai cột chỉ định và row policy đúng user. [PostgreSQL privilege functions](https://www.postgresql.org/docs/17/functions-info.html) |
| Function/RPC | Xác nhận owner và định nghĩa của legacy RPC, EXECUTE hiệu lực trước/sau theo role, quyền inherited và default ACL của role operator. Chốt owner dự kiến của helper với quyền đọc `trusted_user_roles`, gọi `auth.uid()`, search_path rỗng và không để helper chạy dưới owner không tin cậy. Rà overload/RPC có thể chạm các bảng scope và RPC từ view/function chain hoặc SQL động. |
| Views và Realtime | Rà view/matview phụ thuộc trực tiếp và gián tiếp, owner, security_invoker và quyền table/column, RPC trên mọi schema được expose trong Data API. Kiểm publication table/schema/all-tables, replication identity và filter, trigger/Broadcast và policy channel nếu sử dụng. Owner đối chiếu thêm Supabase Data API/Realtime Settings và integration ngoài catalog. Nếu còn đường đọc ngoài scope, dừng để đánh giá rõ trước apply. [Supabase Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes) |
| Prisma/Nest | Đối chiếu lại role runtime của URL DB đã rotate, owner/effective privilege, BYPASSRLS và Auth project từ metadata. 06J1 ghi `postgres`, 12 bảng đạt và không có RLS áp lên role này. Điều đó hỗ trợ tương thích theo thiết kế. Quyền hậu SQL004 và Nest runtime trên production **NOT TESTED**. Rà source Nest dùng transaction Prisma và không gọi legacy RPC. |

### Owner lấy snapshot chỉ đọc

1. Trên **Render → smart-wms-api → Deploys / Settings**, ghi exact Live SHA, deploy ID, thời điểm và Auto-Deploy Off hiện tại. Trên Supabase, đối chiếu project/DB chính xác và danh sách schema expose ở Data API. [Render Deploys](https://render.com/docs/deploys)
2. Trong Supabase SQL Editor của project production, mở New query, dán nguyên [catalog report read-only](../backend/sql/release/006l1_production_catalog_readonly.sql), chạy nguyên transaction. Query trả một JSON gồm identity, presence/cột, ACL hiệu lực, memberships, policies, routine owner/config/EXECUTE, views phụ thuộc, triggers và publications. Nếu project expose schema khác, khai báo thêm trong CTE `exposed` ở bản thao tác riêng và ghi rõ. Dùng cùng truy vấn sau apply để so diff. SQL Editor `postgres` cho thấy catalog của DB; đối chiếu username Render thật tại chỗ để xác nhận role Nest. Nếu Editor giấu result do statement cuối, dùng psql với profile private để lưu cả output.
3. Lưu JSON đầy đủ ngoài Git vào thư mục private, tính SHA-256. Nếu cần rà function body của RPC liên quan hoặc SQL động, dùng schema extract private và kiểm tra theo chữ ký, bao gồm `SECURITY DEFINER` và dependency gián tiếp. Catalog tự động không suy ra đầy đủ dependency SQL động hoặc config hosted. Chỉ chia sẻ tổng hợp `match/drift/blocked` theo nhóm, owner/role đã lọc và ACL/policy exception cần review. Không gửi secrets hoặc toàn bộ catalog.

**PASS kiểm truy vấn trên PostgreSQL synthetic cô lập.** Đã kiểm read-only, quyền cột kế thừa, view hai cấp, EXECUTE RPC và publication. Lượt này không chạy truy vấn đó trên production.

## Client trước SQL004

- Duyệt theo artifact 06K. Web đã có trace cho login/refresh/logout, self-profile và GET danh mục/tồn/phiếu qua Nest. Android xác nhận UI login/restore/logout và đọc test trên cùng code + targets, chưa có trace HTTP native hoặc ca refresh riêng. Router hai platform dùng chung Nest orders provider. [DI phiếu](../lib/core/di/order_workspace_providers.dart)
- Auth/self-profile vẫn dùng Supabase. Stock/catalog chính qua Nest; code có inventory Realtime và các adapter Direct API cũ. Đọc tồn theo UI hiện có thể tải lại qua Nest. Phạm vi compatibility gồm kiểm sau apply trên cả hai artifact. Endpoint cũ không tiếp tục được dùng làm phương án quay lui. [DI tồn kho](../lib/core/di/inventory_providers.dart) · [Auth datasource](../lib/features/auth/data/datasources/auth_remote_datasource.dart) · [06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## Backup và recovery

**BLOCKED tạo backup mới** vì thiếu kết nối production đã xác minh sau rotation. Owner/operator chuẩn bị sát cửa sổ thay đổi:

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
- **Bản SQL revert chính xác BLOCKED**, vì cần catalog/schema extract mới. Operator lấy diff riêng theo baseline, dự trù thứ tự tháo đúng bảy policy SQL004, kiểm hết phụ thuộc rồi mới tháo helper với RESTRICT, dựng lại policy cần giữ với đúng scope, phục hồi đúng table/column ACL và legacy RPC ACL theo grantor/grant option của baseline đã duyệt. Không blanket GRANT hoặc CASCADE. Chốt danh sách từng object, SHA, guard precondition, kiểm Local synthetic, và approval recovery riêng. Lỗi permission xử lý bằng quyền/policy có phạm vi. Managed restore/PITR dành cho sự cố dữ liệu theo kế hoạch riêng. [Production RLS rollout](PRODUCTION-RLS-004-ROLLOUT.md)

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

Dừng tại TASK-06L1. **Owner cần xác nhận** Render metadata hiện hành, snapshot drift, backup mới, recovery SQL/phương án đã review và cửa sổ/operator. SQL004 và 06M chưa chạy. [Checkpoint](PROJECT-COMPLETION-CHECKPOINT.md)
