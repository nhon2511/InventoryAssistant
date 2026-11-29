# TASK-DB-04E — Giai đoạn 3.1: kế hoạch khắc phục Supabase

Ngày 28/11/2026. Đầu vào: audit catalog Production read-only mới nhất, CP5, năm SQL candidate chưa track và code hiện tại. Tài liệu/draft này chỉ để review. Không chạy DDL/DML, migration, seed, smoke test ghi, `migration repair`, `db push`, revoke grant, drop policy/function/table, hoặc thay đổi Production. Không stage/commit/push.

## 1. Bằng chứng và phạm vi

Production đã được kết nối bằng Session pooler với TLS `verify-full` và CA ngoài repo. Ref chỉ được xác minh trong bộ nhớ, không ghi tại đây. Audit lấy catalog/schema metadata trong `READ ONLY`; không đọc records nghiệp vụ hoặc Auth PII.

Live findings: không có `supabase_migrations.schema_migrations`; bảy bảng public gồm sáu bảng nghiệp vụ và `your_table`; chưa có `stock_ledger`, `idempotency_keys`, `warehouse_orders.approved_by`; chưa có CHECK `quantity_reserved <= quantity_on_hand`; hai CHECK không âm đã có. `warehouse_orders_status_check` cho `DRAFT`, `PENDING`, `COMPLETED`, `CANCELLED`, nhưng **không** cho `CONFIRMED` mà Nest CP5 yêu cầu. Sáu bảng nghiệp vụ bật RLS nhưng policy authenticated `FOR ALL USING(true) WITH CHECK(true)`. ACL bảng cấp quyền rộng cho anon/authenticated. `confirm_outbound_order(uuid)` có EXECUTE cho PUBLIC/anon/authenticated/service_role. `pg_stat_ssl` báo TLS pooler→PostgreSQL false; điều này không phủ định TLS client→pooler đã được libpq xác minh.

Không dùng trạng thái thiếu migration history để suy ra năm file chưa từng chạy. Catalog live hiện chứng minh ba object ledger/idempotency/approved_by vắng mặt và constraint thứ ba vắng mặt; phải kiểm definition/name của mọi object liên quan lại ngay trước release, vì DDL thủ công/partial ngoài Supabase CLI không xuất hiện trong history.

## 2. Luồng CP5 và các đường ghi hiện tại

### Đường CP5 dự kiến

Flutter nhập số thực tế dương cho từng dòng của phiếu đã `CONFIRMED`, không vượt `expected_quantity`, rồi gửi order ID, type, idempotency key và line quantities. Nest xác minh JWT qua `VerifiedPrincipalProvider`; role tin cậy chỉ được nhận từ `app_metadata.wms_role` khi cấu hình rõ, không lấy từ `profiles.role` hoặc body. Chỉ ADMIN/MANAGER và đúng `created_by` được xác nhận theo contract hiện tại. Một Prisma `SERIALIZABLE` transaction claim `(scope_id,key)`, khóa order và lines, kiểm type/status/ownership và tập line chính xác, khóa duy nhất inventory row theo product/location/lot, kiểm expiry/available stock, cập nhật actual quantity và on-hand, append ledger, chuyển order sang COMPLETED, hoàn tất claim. Lỗi phải rollback tất cả; cùng key/payload replay, key khác payload conflict. Adapter và guard hiện chưa được bật trong AppModule; tests hiện là mocks.

### Đường Flutter cũ phải cutover

- Outbound `OutboundRemoteDataSource.confirmOutbound` gọi RPC `confirm_outbound_order(p_order_id)`.
- Inbound `InboundRemoteDataSource.confirmInbound` chỉ cập nhật status trực tiếp thành COMPLETED, không cộng tồn/ledger.
- Inbound/outbound tạo order và thêm order item trực tiếp qua PostgREST; signup tự INSERT `profiles` với role STAFF.
- Inventory remote hiện SELECT/realtime; source audit trước ghi nhận không có direct inventory INSERT/UPDATE/DELETE. Một số maintenance adapters còn Pending.
- Không chạy RPC và Nest confirm cho cùng một order. Không cho inbound direct status update tiếp tục khi CP5 transaction endpoint được bật.

### Phân tích live `confirm_outbound_order(uuid)`

Catalog definition đã đọc lại trong transaction read-only. `prosecdef=false` (SECURITY INVOKER), owner `postgres`, không có `proconfig` nên function không đặt `search_path`; không tham chiếu `auth.uid()`/session identity, không có `FOR UPDATE`, không kiểm tra trạng thái nguồn trước khi đặt COMPLETED. Chỉ lọc order theo ID và type OUTBOUND, rồi lặp order items và cập nhật `quantity_on_hand = GREATEST(0, quantity_on_hand - actual_quantity)`. Khi line location NULL, predicate `location_id = item.location_id OR item.location_id IS NULL` có thể cập nhật nhiều inventory rows. Không kiểm tra reserved stock, không ghi ledger/idempotency, không phát lỗi khi thiếu hàng, và gọi lặp có thể tiếp tục trừ tồn. RPC call nằm trong transaction PostgREST riêng nhưng tính nguyên tử không ngăn lặp/thiếu concurrency guard. EXECUTE ACL gồm PUBLIC, anon, authenticated, service_role. Giữ nguyên function lúc này; chỉ lập kế hoạch chặn đường gọi sau cutover đã kiểm chứng.

## 3. Ma trận quyền đích

Role nghiệp vụ phải nằm trong JWT `app_metadata.wms_role` do server/operator tin cậy provision; `user_metadata`, `profiles.role` và client body không phải authority. PostgreSQL chỉ thấy một DB role `authenticated`; phân biệt ADMIN/MANAGER/STAFF bằng RLS predicate trên claim. Grants cấp loại hành động chung; RLS thu hẹp rows/commands theo claim.

| Bảng/đường gọi | anon | STAFF | MANAGER | ADMIN | `service_role` | Dedicated `wms_backend` sau provision |
|---|---|---|---|---|---|---|
| `profiles` | Không quyền | SELECT own; UPDATE own `full_name,phone_number`; role không UPDATE | Cũng chỉ row của mình | Cũng chỉ row của mình | Không dùng cho app; Edge Function dependency cần audit trước ACL thay đổi | Không cần cho CP5; không grant |
| `products`, `locations` | Không quyền | SELECT | SELECT; create/update qua Nest | SELECT; create/update/delete qua Nest | Không dùng Nest runtime; ACL cũ còn rộng, rà dependency trước revoke | SELECT + API-scoped CRUD (Nest guard: ADMIN/MANAGER write, ADMIN delete) |
| `inventory_items` | Không quyền | SELECT | SELECT | SELECT | Không dùng Nest runtime; ACL cũ còn rộng, rà dependency trước revoke | SELECT + UPDATE `quantity_on_hand,updated_at` cho CP5. Direct receive/ship phải refactor/disable để không bỏ ledger/idempotency |
| `warehouse_orders` | Không quyền | SELECT own; draft insert chỉ nếu policy được giữ | SELECT all; draft insert nếu giữ client flow | SELECT all; draft insert nếu giữ client flow | Không dùng Nest runtime; ACL cũ còn rộng, rà dependency trước revoke | SELECT/INSERT DRAFT; UPDATE status/approved_by/updated_at qua Nest commands |
| `warehouse_order_items` | Không quyền | SELECT own; insert line khi own order còn DRAFT nếu giữ client flow | SELECT all; insert DRAFT nếu giữ client flow | SELECT all; insert DRAFT nếu giữ client flow | Không dùng Nest runtime; ACL cũ còn rộng, rà dependency trước revoke | SELECT/lock, INSERT DRAFT line, UPDATE `actual_quantity` trong CP5 |
| `stock_ledger` | Không quyền | Không quyền | Không quyền mặc định; đọc qua API có scope | Không quyền mặc định; đọc qua API có scope | Không quyền trực tiếp | SELECT/INSERT cho Prisma CP5 write/RETURNING và reconciliation; không UPDATE/DELETE/TRUNCATE |
| `idempotency_keys` | Không quyền | Không quyền | Không quyền | Không quyền | Không dùng | SELECT/INSERT/UPDATE cột completion trong cùng transaction; không DELETE |
| `confirm_outbound_order(uuid)` | Không EXECUTE | Không EXECUTE | Không EXECUTE | Không EXECUTE sau cutover | Không EXECUTE runtime | Không EXECUTE; CP5 chạy Nest command |

`service_role` là bypass/admin credential, không phải role runtime của Nest hoặc client. Không nhúng vào Flutter. Target là không dùng nó cho application runtime; live ACL hiện vẫn rộng ở bảng cũ. Trước khi revoke ACL hiện hữu phải inventory Edge Functions/automation dùng service_role. Draft 001 chỉ thu hồi service_role trên hai bảng nội bộ mới. Role DB riêng phải `NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS`; provision credential ngoài SQL qua secret manager. `wms_backend` vẫn là principal tin cậy có quyền cross-row; mọi authorization/ownership phải nằm ở Nest.

## 4. Tác động tương thích ứng dụng

Hardening sẽ chặn một số callsite đang chạy: signup tự insert profile; inbound/outbound tạo order/line qua PostgREST; inbound confirm cập nhật status trực tiếp; outbound confirm RPC; query order list/detail có thể hiện đang thấy mọi owner. STAFF sẽ chỉ còn thấy order của mình. `profiles.role` hiện dùng cho UI nhưng không còn được tin cậy để server authorization. Cần chuyển profile provisioning sang Auth trigger/endpoint có kiểm tra, chuyển mutations và confirm sang Nest, đổi Flutter line insert để bỏ `actual_quantity` (DB default 0), và xác minh UI không phụ thuộc xem order của người khác. Bật policy mới trước khi client/API đã sẵn sàng có thể gây lỗi signup/nhập/xuất; triển khai đổi app và policy phải có cutover window, telemetry và phương án dừng ghi.

## 5. Thứ tự migration và baseline/history

1. **Recheck/preflight:** ngay trước bất kỳ thay đổi nào, xác minh project/ref, TLS, backup/restore assurance, PostgreSQL version, full schema-only/catalog fingerprint, constraints/policies/ACL/default privileges/functions/dependencies và migration-history state. Không đọc records. Dừng nếu drift so với audit 28/11.
2. **Lập baseline có nguồn:** xuất/giữ ngoài repo schema-only đầy đủ đã review; khôi phục/so khớp trên PostgreSQL 17 cô lập. Không dựng sáu bảng từ Prisma hoặc report cũ. Giữ nguyên `your_table`, Auth objects và function hiện hữu trong baseline.
3. **Thiết kế lịch sử Supabase:** lịch sử hiện không tồn tại. Không ghi năm version candidate là applied. Tạo một baseline adoption marker có version mới và assertion/fingerprint, chỉ sau khi rehearsal chứng minh cách Supabase CLI tạo/khởi tạo history khi bảng vắng mặt và marker không thực thi lại DDL baseline trên schema đang tồn tại. Có thể dùng `migration repair`/baseline procedure chỉ trong task production riêng đã được duyệt; bước đó ghi metadata nên cấm trong task này. Nếu công cụ không hỗ trợ an toàn, dừng và lập kế hoạch bootstrap riêng. Supabase migrations là nguồn history duy nhất; không tạo Prisma Migrate history song song.
4. **Additive schema draft 001:** sau baseline và object-level recheck, tạo `stock_ledger`, `idempotency_keys`, nullable `approved_by`, FK/index/check/append-only protection. Fail closed nếu một object đã có nhưng definition không khớp; không `IF NOT EXISTS`, không tạo lại sáu bảng, không sửa dữ liệu. Các bảng nội bộ bật RLS và deny client/service_role grants cho tới khi role riêng được duyệt.
5. **Status compatibility draft 002:** thay chính xác CHECK hiện hữu để thêm `CONFIRMED`, giữ `PENDING` và mọi giá trị cũ. Draft chỉ chạy nếu tên/định nghĩa constraint khớp baseline; CHECK mới `NOT VALID` áp dụng cho writes mới; validate riêng. Không đổi các rows/status hiện có.
6. **Provision backend identity + grants:** task tách riêng để tạo/provision `wms_backend` an toàn, xác minh login từ Session pooler, role attributes và default privileges. Sau đó grants từng cột và policies command-specific. Không dùng `service_role` cho CP5 runtime.
7. **App/auth cutover:** triển khai JWT role provenance, endpoints và client adapters; rehearsal signup/profile, order draft/items, ownership, CP5 confirm, retries, rollback, permissions và concurrency trên PG17 test. Không bật hai đường confirm đồng thời.
8. **RLS/ACL hardening + RPC retirement:** chỉ sau khi endpoint/client đã sẵn sàng, đổi sáu policy `FOR ALL`, grants rộng và EXECUTE ACL của RPC. Giữ function definition để audit/dependency; revoke EXECUTE theo lịch cutover, không DROP. Audit Edge Function/service_role trước khi thay quyền của chúng.
9. **CHECK reserve:** draft 004 dùng `NOT VALID` sau khi audit mọi đường ghi và chứng minh không có violation bằng aggregate không lộ row. CHECK vẫn áp dụng cho INSERT/UPDATE mới; validate riêng sau khi reconciliation và runtime test.
10. **Postcheck:** so sánh catalog fingerprints, FK/check/index/policy/ACL/triggers, xác minh role matrix qua JWT/DB role thật và test transaction trên môi trường cô lập. Production smoke/write tests chỉ trong task riêng được cấp phép.

### Đánh giá năm SQL candidate chưa track

| Candidate | Live đối chiếu / quyết định |
|---|---|
| `20261113000001_create_stock_ledger.sql` | Bảng live vắng. Candidate thiếu FK `order_id`, CHECK delta/balance/type và append-only trigger; `created_by SET NULL` không giữ snapshot. Không dùng file nguyên trạng. |
| `20261113000002_create_idempotency_keys.sql` | Bảng live vắng. PK toàn cục `key`, user nullable, TTL nullable và status `failed` không khớp CP5/Prisma composite `(scope_id,key)` + expiry/status contract. Không dùng nguyên trạng. |
| `20261113000003_add_approved_by_to_warehouse_orders.sql` | Cột live vắng. Nullable cột phù hợp hướng chung nhưng FK/profile/index và `IF NOT EXISTS` cần canonical definition. Không mark applied. |
| `20261113000004_add_inventory_constraints.sql` | Hai CHECK không âm đã tồn tại theo live audit; không thêm trùng. `reserved <= on_hand` còn thiếu; tách NOT VALID/validate gate. |
| `20261113000005_rls_stock_ledger_idempotency.sql` | Hai bảng/policy đích vắng. Cho authenticated đọc ledger/keys trái deny-by-default; không xử lý broad grants/RLS cũ. Không dùng nguyên trạng. |

Production status CHECK cũng chưa khớp Nest CP5; xem `backend/sql/task_db_04e/002_confirmed_status_compatibility_review.sql`. Đây là thay đổi compatibility rõ ràng cần Owner review, không thể giả định status CP5 đã được hỗ trợ chỉ vì Prisma enum có `CONFIRMED`.

## 6. `your_table` dependency/source

Live metadata cho biết bảng có `id bigint` và `created_at timestamptz`, PK `id`, RLS enabled, không có policy trong audit gần nhất. Repo `testSupabase.js` là callsite duy nhất tìm thấy ngoài docs; nó SELECT `*` và log toàn bộ rows. Không có model/service/schema migration hoặc callsite trong `lib/`/`backend/`. Dấu hiệu phù hợp bảng demo starter, nhưng nguồn tạo và owner chưa được chứng minh bằng metadata đó. Không chạy `testSupabase.js`, không đọc rows, không drop/alter bảng. Đề xuất: tìm lịch sử tạo trong Dashboard/audit logs hoặc project owner; bỏ script khỏi lịch chạy sau khi xác nhận không được dùng, nhưng giữ bảng tới khi owner xác nhận dependency/retention và duyệt task riêng.

## 7. Schema/transaction decisions cần review

- Ledger: UUID, `inventory_item_id` FK RESTRICT để bảo toàn lineage, nullable `order_item_id` FK RESTRICT + partial unique `(order_item_id,transaction_type)` để một line không bị ghi ledger hai lần, product/location/order FKs RESTRICT, signed non-zero delta, nonnegative resulting balance, transaction type whitelist, actor UUID snapshot không FK để xóa Auth user không sửa audit, history indexes và trigger chặn UPDATE/DELETE/TRUNCATE. Prisma model/adapter phải truyền `order_item_id` trước cutover; nếu chưa đổi code, DB unique guard không được tận dụng. Quyền owner/superuser luôn có thể vượt trigger/RLS; vận hành phải kiểm soát.
- Idempotency: PK `(scope_id,key)`, scope từ verified principal, key 1–200 chars, method/path/hash constrained, expiry NOT NULL, state chỉ processing/completed, response nhỏ đã allowlist, cùng transaction với stock/order/ledger. Không lưu token/body/PII; không cho reuse expired key tự động. TTL cleanup là job riêng chỉ sau retention/replay policy.
- Audit uniqueness: hiện Prisma/service không mang `order_item_id` vào ledger, nên DB chưa thể bảo đảm duy nhất một ledger event mỗi order line. Trước cutover CP5, thêm `order_item_id` nullable FK + partial unique constraint cho inbound/outbound và cập nhật Prisma/adapter; nếu để ngoài scope thì phải ghi nhận ledger per-line completeness chỉ được đảm bảo ở service/idempotency, không bằng DB invariant.
- `approved_by`: nullable UUID FK tới `auth.users(id) ON DELETE SET NULL`, partial index. Không suy ra quyền approver từ `profiles.role`; server claim authority phải được xác nhận.
- Reserved check: tên `inventory_reserved_within_on_hand`, `CHECK (quantity_reserved <= quantity_on_hand) NOT VALID`; validate riêng. Không đổi unique NULL-lot semantics. CP5 vẫn khóa inventory row và kiểm available stock.
- Rollback: trước COMMIT, transaction fail → rollback tự động. Sau COMMIT ưu tiên forward-fix. Không drop ledger (audit), idempotency history, approved_by có dữ liệu, policy/function/table hoặc `your_table`. Nếu optional CHECK phá legacy writes, trước hết dừng đường ghi bị lỗi, reconcile, rồi migration ngược riêng có approval. Restore chỉ từ backup đã rehearsal trong môi trường cô lập; restore Production có thể ghi đè dữ liệu mới và cần downtime.

## 8. Giai đoạn 3.2 — role provenance và rehearsal

### Nguồn role/profile

- Flutter `AuthRemoteDataSourceImpl.signUpWithEmail` gọi Auth signup rồi client tự INSERT `profiles` với `role='STAFF'`; đây là nguồn profile role tìm thấy. Không tìm thấy Auth trigger, admin provisioning service, migration/function provision metadata, hoặc callsite cập nhật `app_metadata.wms_role` trong repo.
- Nest `AuthModule` cấu hình `trustAppMetadataRole: true`; `SupabasePrincipalProvider` chỉ đọc claim này từ JWT sau verify signature/issuer/audience. `user_metadata` và `profiles.role` không được dùng làm trusted role. `AuthModule` được import bởi `OrdersModule`; tuy nhiên role claim provisioning không có trong code/repo, nên khả năng dùng claim là **có về mặt verifier, chưa khả dụng về mặt provisioning**. Các user chưa có claim trusted sẽ fail closed ở role guards. Chưa thể xác nhận Dashboard Auth hooks/operator process bên ngoài repo.
- `SUPABASE_SERVICE_ROLE_KEY` chỉ được khai báo optional trong env validation/example; không tìm thấy runtime use trong Nest source hoặc Edge Function source. `supabase/functions/` không có trong repo. Flutter có `functions.invoke` cho AI endpoints, nhưng implementation/deployment không nằm đây nên backend principal/role/write behavior chưa xác minh. Không thể kết luận không có external consumer.

### Rà consumers và compatibility

| Consumer | Callsite/action hiện có | Hành động cutover / khả năng lỗi |
|---|---|---|
| Auth/profile | Signup tạo `profiles` STAFF; login đọc profile hiện tại | Nếu cấm client INSERT, signup cần trigger/endpoint trước đó; không cấp UPDATE role. |
| Products/locations | Flutter inventory/report SELECT; Nest CRUD endpoints đang wired, guard ADMIN/MANAGER create/update, ADMIN delete | Cần giữ CRUD qua grants hạn chế `wms_backend`; RLS trên DB role chung không phân biệt business role nên Nest guards là bắt buộc. Claim thiếu làm API 401/403. |
| Inventory | Flutter SELECT/realtime; Nest `/inventory/receive|ship` đang wired cho ba role. Receive có thể INSERT/UPDATE; ship giảm tồn trong transaction riêng, không ledger/idempotency; DTO có key optional nhưng service bỏ qua | **Blocker cutover:** runtime role CP5 có quyền UPDATE tồn, nên các route này có thể bypass ledger. Refactor cùng transaction/idempotency hoặc disable trước cutover. Client chỉ SELECT; test Realtime dưới RLS/claim. |
| Orders/items | Flutter inbound/outbound direct INSERT/SELECT; inbound confirm direct UPDATE status; Nest draft/review/confirm wired | Dời draft/review/confirm sang Nest. STAFF own rows; manager/admin đọc all. Direct inbound confirm phải tắt để tránh completed không có stock/ledger. |
| Outbound RPC | `OutboundRemoteDataSource.confirmOutbound` gọi `confirm_outbound_order` | Sau Nest cutover, revoke EXECUTE cho client roles; giữ function definition. Cũ client sẽ lỗi nếu chưa upgrade. |
| service_role | Không thấy Nest/Flutter runtime use; optional env field và SQL comments/candidates | Không dùng cho Nest runtime; chưa revoke ACL trên business tables cho tới khi external Functions/automation được inventory. Hai bảng mới deny grants. |

Business-role matrix và grants ở mục 3 là target đề xuất. DB role `authenticated` là chung; row scopes từ JWT `app_metadata.wms_role`. STAFF own-order, MANAGER/ADMIN all-order; inventory/catalog SELECT cho cả ba; no client inventory/order-state write; order draft insert tạm thời chỉ khi profile provisioning và app contract tương thích. `wms_backend` grants column-scoped transaction access; `service_role` không dùng app runtime. `auth.uid()` policies cần JWT subject; local role rehearsal chỉ xác minh RLS predicate, không chứng minh real Supabase Auth minting.

### CP5 contract change

Prisma `StockLedger`/`WarehouseOrderItem` và `appendLedger` adapter nay có `orderItemId` optional, và OrderConfirmationService truyền line ID vào ledger. Draft 001 có FK `order_item_id` và partial unique index duy nhất cho event INBOUND/OUTBOUND theo order line. SQL index partial là DB-owned (không biểu diễn trong Prisma schema); Prisma relation là nullable, còn unique invariant do SQL enforce. Điều này chặn ghi ledger trùng line trong retry/lỗi logic, miễn app truyền line ID. Idempotency tiếp tục composite `(scope_id,key)`, claim/row lock, fingerprint method/path/body, response allowlist `{orderId,movements}`; không lưu token/PII. Xóa Auth user không sửa actor snapshot.

### Rehearsal status — kết quả 3.2

- Dùng Docker `postgres:17.12` cục bộ, container tạm, không kết nối Production. Fixture dựng thủ công từ catalog findings đã có: sáu bảng nghiệp vụ với cột tối thiểu phục vụ draft, broad policies/grants, role/auth mocks và một bảng `your_table`; không có records/Auth PII thật. Đây **không** phải schema-only snapshot đầy đủ của Production, không mô phỏng toàn bộ Supabase Auth/Realtime/default privileges/extensions/functions/triggers/dependencies, và không xác minh được baseline history bootstrap.
- Draft 001 chạy trên database trống bị từ chối vì thiếu baseline dependencies (pass fail-closed). Trên fixture, 001 additive, 002 status compatibility, 003 authz cutover và 004 reserved CHECK chạy tuần tự thành công. Đây là bốn review draft; năm migration candidate gốc vẫn chỉ được đọc/đối chiếu, không chạy.
- Chèn lỗi SQL runtime sau các DDL của 001 trên database fixture riêng: transaction rollback toàn bộ, hai bảng mới không tồn tại sau lỗi (pass). Chạy lại cả bốn draft sau khi đã apply đều bị từ chối (fail-closed như guard thiết kế); drafts **không** idempotent theo kiểu replay. Phải áp dụng một lần qua migration history được bootstrap/review chính thức; không suy ra trạng thái từ việc thiếu ledger.
- CHECK `quantity_reserved <= quantity_on_hand` từ chối fixture vi phạm; unique partial ledger chặn event INBOUND/OUTBOUND thứ hai cho cùng order line; PK idempotency chặn trùng `(scope_id,key)`. `NOT VALID` constraint chưa được VALIDATE; validation vẫn là gate riêng.
- RLS/grants được kiểm bằng principal/JWT tổng hợp: STAFF thấy order của mình; `authenticated` không có quyền đọc ledger; `service_role` không có quyền ledger mới; `wms_backend` có quyền insert ledger theo draft; `authenticated`/anon không EXECUTE RPC sau draft; RLS/FORCE RLS bật trên hai bảng nội bộ. Đây không thay thế test bằng JWT/Auth thật. Profile provisioning và role claim provenance vẫn chưa được xác minh.
- Kiểm tra code: `npm run prisma:validate`, `npm run build`, `npm run lint` đều đạt; hai Vitest mục tiêu đạt 12/12. Các test service là fake transaction; adapter tests là SQL-shaped mocks. Test concurrency hiện mô phỏng serialization bằng in-memory queue và tự ghi rõ không khẳng định PostgreSQL behavior. Chưa có database integration test gọi adapter CP5 trên PG17, nên rollback/concurrency/idempotent replay của luồng thật **chưa được chứng minh**; chỉ schema-level keys/uniqueness và transaction rollback DDL đã được rehearsal.
- `git diff --check` đạt. Không chạy Supabase CLI bootstrap/adoption marker; không dùng full dump. Migration history Production trống nên baseline adoption vẫn là blocker riêng.

### Kết quả nguồn role, app impact và các blocker được xác nhận

Nguồn role/provisioning và bảng consumer cập nhật theo kết quả rà code ở trên. Bổ sung blocker: `InventoryController` hiện expose `/inventory/receive` và `/inventory/ship` cho STAFF/MANAGER/ADMIN; `InventoryService` trực tiếp đổi tồn mà không append ledger/idempotency. `Receive` DTO nhận idempotency key tùy chọn nhưng service bỏ qua. Vì `wms_backend` có UPDATE tồn cho CP5, nếu cả các đường ghi dùng cùng principal thì chúng bypass stock-ledger invariant. Trước cutover phải đưa receive/ship qua command transaction chia sẻ ledger/idempotency hoặc disable và đổi client; chưa sửa vì chưa có luồng/test tích hợp đầy đủ.

Draft 003 bổ sung quyền scoped INSERT/UPDATE/DELETE cho các API products/locations đang wired và quyền create draft orders/items cho Nest. Điều này cần re-review theo API tests/role guards trước cutover; DB role chung không thể phân biệt STAFF/MANAGER/ADMIN và `wms_backend` là principal tin cậy. `approved_by` hiện được grant UPDATE cho backend nhưng CP5 adapter chưa ghi approver; decision về manager approval/audit actor còn mở.

### CP5 adapter change và giới hạn

Prisma `StockLedger`/`WarehouseOrderItem` relation, `order_item_id` nullable, contract, adapter và OrderConfirmationService nay truyền line ID để SQL partial unique index enforce một movement mỗi line. Unit expectation được cập nhật. Validate/build/lint/tests mục tiêu đạt. Partial unique index vẫn DB-owned, không biểu diễn đầy đủ trong Prisma schema. Runtime command vẫn chưa wired vào AppModule và chưa có PG17 integration suite; không đưa code này lên production trước khi InventoryService receive/ship, role provisioning, route wiring, Auth/RLS và integration/concurrency tests được giải quyết.

### Readiness sau 3.2

**CHƯA SẴN SÀNG để lập kế hoạch cutover Production.** Đủ bằng chứng cho việc tiếp tục một vòng thiết kế/rehearsal cục bộ có kiểm soát, nhưng chưa đủ để lập runbook cutover: chưa có schema-only baseline chính xác và adoption rehearsal; chưa có migration history bootstrap được chứng minh; chưa có PG17 integration tests cho CP5 transaction/concurrency/replay/rollback; role provisioning chưa có authority; receive/ship bypass chưa xử lý; external Edge Functions/service_role consumers chưa inventory; status `CONFIRMED` cần owner phê duyệt; rollback/restore thực tế chưa được kiểm chứng.
### Rollback / cutover gates cập nhật

Rollback trước COMMIT là transactional. Sau additive schema commit ưu tiên forward-fix; chưa có rollback DDL tự động cho ledger/claim data. Authz cutover có thể khôi phục app compatibility bằng forward policy/grant migration mới có review; không xóa function. Nếu RPC bị revoke trước app release, outbound confirmation lỗi; nếu mở lại RPC để rollback thì lỗ hổng trừ lặp quay lại, nên rollback phải dừng writes và chọn endpoint/maintenance mode an toàn. Không validate reserved CHECK cho tới khi mọi write path và synthetic concurrency tests đạt.

## 9. Open questions / blockers

1. Ai là authority provision/revoke `app_metadata.wms_role`; làm mới/revoke JWT như thế nào?
2. Chuyển profile signup sang Auth trigger hay endpoint nào; có cần directory profile cho Manager/Admin không?
3. Cho STAFF tạo draft inbound/outbound trực tiếp tạm thời hay chuyển cả draft writes sang Nest trước hardening?
4. Hợp đồng `actual_quantity`: hiện Flutter inbound ghi bằng expected khi tạo line; cần đổi để con số CP5 chỉ được chốt lúc xác nhận.
5. Chính sách Manager/Admin xem order của người khác, override ownership và ghi `approved_by`?
6. Lot NULL có thể tạo nhiều inventory row; CP5 hiện fail closed nếu không đúng một row. Có chấp nhận không tạo SKU/lot mới trong nhận hàng không?
7. Thời hạn idempotency, status code/replay body allowlist, cleanup, tenant scope tương lai?
8. Có report/API cần đọc stock ledger trực tiếp hay chỉ qua Nest; service_role nào đang dùng các bảng/RPC hiện hữu?
9. Backup chưa có bằng chứng restore; baseline/catalog export được Owner duyệt ở đâu và ai chịu trách nhiệm?
10. `your_table` owner/source và việc giữ lâu dài?

**Kết luận:** chưa được phép triển khai Production. Tài liệu và SQL drafts không phải deployment approval.

## 10. Giai đoạn 3.3 — đóng đường ghi ứng dụng và kiểm chứng PG17

Ngày 28/11/2026. Không kết nối Production. Giữ nguyên mọi migration candidate trong `supabase/`.

### Receive/ship, CP5 adapter và ảnh hưởng app

- `InventoryService.receive/ship` không còn gọi Prisma `create/update` trực tiếp. `InventoryModule` đăng ký `InventoryCommandService` cùng `PrismaInventoryTransactionAdapter`; JWT principal được re-verify trong command, actor/scope lấy từ subject và trusted role phải là ADMIN/MANAGER/STAFF.
- Contract giờ claim idempotency, kiểm product/location, advisory-lock product/location (để serialize cả khi row chưa tồn tại), lock identity, cập nhật tồn, append ledger và hoàn tất key trong một Prisma `SERIALIZABLE` transaction. Receive tạo inventory row ở 0 trong cùng transaction rồi ghi delta dương; ship với lot bỏ trống chỉ chấp nhận nếu match đúng một row. Lot trùng/identity mơ hồ fail closed. `idempotencyKey` thành bắt buộc 1–200 chars; key cùng payload replay, khác request conflict. Response chuyển từ InventoryItem đầy đủ sang `{kind,inventoryItemId,balance}`/replay metadata.
- Draft 003 thêm INSERT `inventory_items` có column grants giới hạn và policy chỉ cho row mới `quantity_on_hand=0, quantity_reserved=0`; quantity chỉ đổi qua command và không vượt reserved. Đây là **breaking API contract** với caller cũ gửi key thiếu hoặc trông đợi nguyên InventoryItem object. Chưa tìm thấy Flutter caller cho hai Nest routes; consumer ngoài repo vẫn phải xác minh trước cutover.
- Flutter datasource cũ cho outbound RPC và inbound status-only confirm nay fail closed, không gửi ghi xác nhận. Chưa có CP5 Flutter client (route/body actual quantity/idempotency key) trong repo; các remote datasource create order/item vẫn ghi PostgREST trực tiếp. Các đường này sẽ lỗi sau authz cutover cho tới khi chuyển sang API. Không còn callsite active trong presentation được tìm thấy cho confirm use cases, nhưng app versions đã cài và caller ngoài repo chưa được inventory.
- `StockLedger` Prisma relation tới `WarehouseOrderItem`, contract/adapter truyền `orderItemId`; unique partial index draft chặn hơn một INBOUND/OUTBOUND ledger row cho một order line. CP5 order confirmation vẫn update tồn/order/key/ledger cùng transaction. Ledger append-only khiến suite integration dùng database/container disposable, không xóa rows trong teardown.

### Role authority và refresh/revoke

- `AuthModule` giờ mặc định **không tin** `app_metadata.wms_role`; chỉ bật khi `TRUST_SUPABASE_APP_METADATA_ROLE=true`. Env validation chỉ nhận `true|false`; `.env.example` để `false`. JWT provider vốn không tin `user_metadata`/top-level role; mọi role guard fail closed khi metadata role thiếu. Không còn cấu hình service-role key trong backend env contract/example vì Nest không dùng nó.
- Không tìm thấy Auth trigger, trusted role-provisioning endpoint, operator job hoặc nơi ghi `app_metadata.wms_role` trong repo. `profiles.role='STAFF'` được signup Flutter gửi không phải authority. Owner cần chỉ định danh tính/quy trình được quyền cấp role, approval/audit trail và cách khôi phục tài khoản.
- Thiết kế đề xuất: Owner-controlled admin workflow dùng Supabase Auth Admin API `updateUserById` để ghi `app_metadata`, chỉ chạy server-side trong môi trường quản trị riêng; không đưa service-role key vào Flutter/Nest business runtime, không cho endpoint role self-service hoặc chỉ dựa vào ADMIN role để cấp ADMIN. Admin API yêu cầu credential quyền cao, nên consumer/secret phải tách biệt, vault-backed, rotate, audit và thaoát theo Owner policy. Chưa implement workflow do chưa có Owner authority model.
- Khi claim đổi, app phải nhận access token mới qua refresh/sign-in. JWT hiện tại là stateless và tiếp tục hợp lệ tới `exp`; thu hồi refresh session ngăn refresh mới nhưng không lập tức vô hiệu access JWT đã phát. Owner cần duyệt TTL tối đa/staleness window và chọn forced re-auth/session revocation; nếu cần revoke tức thời thì verifier hiện tại phải bổ sung online/session-revocation check, không được giả định JWKS verify tự nhận biết revoke. Xem [Supabase Admin updateUserById](https://supabase.com/docs/reference/javascript/auth-admin-updateuserbyid), [User management](https://supabase.com/docs/guides/auth/managing-user-data), [sessions](https://supabase.com/docs/guides/auth/sessions).

### Inventory service_role consumers

| Consumer | Bằng chứng trong repo | Quyền/configuration và kết luận |
|---|---|---|
| Nest runtime/jobs | Không tìm thấy runtime read/use `SUPABASE_SERVICE_ROLE_KEY`, service-role Supabase client, cron/queue/job module. Env field/placeholder đã được gỡ khỏi backend contract/example. | Không có backend service_role consumer thấy trong source; deployment env bên ngoài repo vẫn chưa inventory. `wms_backend` là DB login riêng cho Prisma với grants scoped, không phải service_role. |
| Edge Functions | `supabase/functions/` không tồn tại; có ba Flutter invoke: `parse-intent`, `query-stock`, `create-draft-order`. | Source/deployment/secret binding/DB actions không có trong repo; không thể xác định có dùng service_role hay quyền thực tế. Phải inventory deployed functions trước revoke/hardening Production. |
| Root Supabase helper/demo | `supabaseClient.js` lấy `SUPABASE_KEY` từ env; `testSupabase.js` gọi helper và SELECT `your_table`/log rows (không chạy). `.env.example` chỉ khai báo project URL, không xác định giá trị biến key. | Không đọc env key; không thể phân biệt key là publishable/anon hay service_role. Phải xác định owner/config source ngoài repo; nếu đây là service_role thì ngừng chạy demo và chuyển quyền sang identity riêng. |
| SQL candidate | Một số comment trong năm migration cũ mô tả backend bằng service_role. | Candidate không được áp dụng và không phải consumer đang chạy; comments đó không khớp mục tiêu `wms_backend` least privilege. Giữ nguyên file user-owned, chỉ coi là legacy design note. |

### Local PostgreSQL 17.12 rehearsal

Chạy `backend/test/local-postgres/rehearse.ps1`. Script chỉ chấp nhận Docker image `postgres:17.12`, loopback port 55432 và container tên riêng; harness yêu cầu ba URL tới loopback, explicit local flag và role `postgres`, `wms_backend`, `authenticated`. Không đọc `.env`/Production URL. Fixture `phase33_synthetic_baseline.sql` dựng schema tối thiểu tổng hợp, không có dữ liệu Production/Auth PII; schema không phải snapshot đầy đủ của Supabase.

| Rehearsal | Kết quả | Bằng chứng/giới hạn |
|---|---|---|
| Database trống | PASS fail-closed | 001 từ chối, không để lại core tables. Không có baseline migration trong repo để tạo business schema mới. |
| Baseline schema hiện trạng tổng hợp | PASS | 001, 002 CONFIRMED compatibility, 003 authz, 004 reserved CHECK chạy theo thứ tự. Không chứng minh tương thích với toàn bộ Production catalog. |
| Lỗi giữa migration | PASS rollback | Lỗi runtime được chèn sau DDL 001; transaction rollback, stock_ledger/idempotency_keys không còn. |
| Replay migration có chủ đích | PASS fail-closed | Cả bốn draft rerun đều bị guard từ chối. Đây là migrations một lần, không idempotent replay; runner cần migration ledger và dừng drift. |
| Schema-only snapshot/restore | PASS | `pg_dump --schema-only` từ fixture rồi `pg_restore` vào DB local khác; xác minh ledger/keys/policy tồn tại. Chưa thử full backup/data restore hoặc Production restore. |
| CP5 success/replay | PASS | Real `PrismaOrderConfirmationAdapter` + Prisma interactive transaction + role `wms_backend`; order line hoàn tất, tồn đổi, một ledger event/orderItemId, same-key replay, payload conflict và new-key sau completed bị từ chối. |
| CP5 rollback | PASS | Hai line, line sau không có inventory identity; thay đổi line trước, ledger, key và status rollback. |
| Cạnh tranh tồn kho | PASS | Hai orders khác nhau, cùng inventory row; đúng một confirm commit, một thất bại vì reserved stock/serializable ordering; tồn cuối không âm, không thấp hơn reserved, một ledger event. |
| Cạnh tranh cùng key/line uniqueness | PASS | Hai request đồng thời với cùng key trả applied/replay; đúng một key row và ledger event. SQL partial unique index cũng chạy trong DB thật. |
| Standalone receive/ship | PASS | Thật Prisma adapter tạo row mới, inbound ledger, same-key replay, outbound ledger; over-reserve rollback. |
| RLS/grants/RPC | PASS | Kết nối riêng bằng login `authenticated` với JWT claim STAFF tổng hợp chỉ thấy order của owner. Test catalog xác nhận client không có ledger/inventory UPDATE, `wms_backend` có insert ledger, service_role không grant ledger, anon/auth không execute RPC, FORCE RLS hai bảng mới. Không dùng Supabase Auth-minted JWT. |
| Reserved CHECK | PASS | Vi phạm `quantity_reserved > quantity_on_hand` bị DB từ chối trên fixture. Constraint vẫn `NOT VALID`; validation scan riêng chưa chạy. |

`supabase` CLI không có trong PATH và repo không có `supabase/config.toml`; schema history fixture vẫn trống sau drafts. Vì vậy **không** rehearsal migration-history bootstrap/adoption marker được. Không tạo marker giả: cần Owner duyệt baseline source/fingerprint và procedure/version CLI, rồi chạy thêm local rehearsal để chứng minh bootstrap không execute lại baseline DDL.

### CONFIRMED — lựa chọn Owner

Production check hiện cho phép `DRAFT,PENDING,COMPLETED,CANCELLED`; CP5 service cần `DRAFT -> CONFIRMED -> COMPLETED`. Draft 002 thêm CONFIRMED và giữ PENDING, đổi constraint `NOT VALID`; fixture chứng minh SQL chạy nhưng không quyết định nghiệp vụ. Owner cần chọn: (A) chấp nhận hai trạng thái pending/confirmed cùng tồn tại với định nghĩa/transition rõ; (B) map CP5 sang `PENDING` và đổi backend/client contract/tests; hoặc (C) lập riêng quá trình deprecate `PENDING` sau phân tích legacy rows/consumer, tuyệt đối không xóa trạng thái/rows tự động. Chưa được validate constraint hay cutover trước quyết định.

### Verification và remaining gates

- G3.3 suite `test:local-db`: **8/8 pass** trên PostgreSQL 17.12 Docker cô lập. Sau lần rehearsal cuối, backend build, ESLint, `prisma validate` và unit suite đều pass (**31 files / 175 tests**). `PrismaService` success/failure logs trong unit tests đến từ `$connect` mock; không có kết nối DB từ suite này. `git diff --check` pass. Không chạy `test:db` vì target guard đó chỉ chấp nhận Supabase host; chỉ dùng harness local loopback mới.
- Không có migration history bootstrap; không có full Production schema-only snapshot để baseline exact; không có restore test từ backup Production. Migration 001–004 là review drafts, replay có chủ đích fail-closed.
- Backend receive/ship và CP5 now use real adapter contract locally, nhưng global cutover vẫn block bởi role provisioning authority/TTL/revoke, deployed Edge Function/service_role inventory, ambiguous `SUPABASE_KEY`, Flutter create draft/items direct PostgREST, CP5 Flutter actual-quantity client chưa có, old installed client/RPC grants chưa retired, Owner status choice, validate-CHECK gate, Supabase Auth JWT/role integration, external API consumer audit.
- Flutter legacy confirm methods fail closed in current source; Production function/ACL untouched. Existing app installations/other RPC callers could still hit Production before separate cutover.

**Kết luận Giai đoạn 3.3: CHƯA SẴN SÀNG lập kế hoạch cutover Production.** Đã đóng Nest `/inventory/receive`/`ship` direct-write bypass trong source và chứng minh Prisma transaction cục bộ với PostgreSQL thật; đã dựng đường disabled cho Flutter confirm cũ. Còn migration-history/baseline, Owner role/status decisions, client integration, external consumers và actual Auth provisioning/revocation là blockers. Không được triển khai Production từ các kết quả này.

## 11. Giai đoạn 3.4 — triển khai thiết kế Owner và local rehearsal

Ngày 28/11/2026. Không kết nối Production; mọi database rehearsal dùng container Docker `postgres:17.12` loopback, dữ liệu tổng hợp và schema-only snapshot. Các migration gốc trong `supabase/migrations/` được giữ nguyên; 005 là draft review-only.

### Role authority và quản trị

- Authority nghiệp vụ live là `trusted_user_roles` trong PostgreSQL. Không có row nghĩa là STAFF. Không dùng `profiles.role`, `user_metadata`, JWT role hoặc `app_metadata.wms_role` để cấp quyền. Nest xác minh JWT rồi đọc role authority trên mỗi request; DB lookup lỗi thì fail closed.
- `PUT /admin/users/:userId/role` chỉ cho các identity UUID nằm trong `ROLE_PROVISIONER_ADMIN_IDS` cấu hình phía server, từ chối tự đổi role, ghi audit actor/old/new/requested/applied/status, gọi Supabase Auth Admin API bằng key chỉ ở backend và ghi authority table trong transaction. `app_metadata.wms_role` cùng timestamp chỉ là mirror. Thay đổi/thu hồi có hiệu lực với request kế tiếp dù JWT cũ còn hạn do Nest resolve live authority; PostgREST policy dùng `current_wms_role()` đọc registry live. Không ép revoke/refresh JWT cho bảo mật; token mới chỉ cần khi UI cần hiển thị role mới sau khi vừa được cấp.
- Flutter lấy role UI qua Nest `GET /auth/me/role`, không hiển thị quyền từ `profiles.role`. Backend guards vẫn là enforcement. Profile provisioning vẫn có thể ghi `profiles.role='STAFF'` như metadata tương thích; cột đó không phải authority.
- Cấu hình để chạy role provisioning: `SUPABASE_URL`, service-role key và danh sách admin UUID ở secret/config backend. Không có key thật trong repo.

### State machine, giữ chỗ và đường app

- Trạng thái: DRAFT (tương thích hàng cũ) → PENDING → CONFIRMED → COMPLETED; PENDING có thể CANCELLED; CONFIRMED có thể CANCELLED. Khi approve outbound, Nest transaction giữ `quantity_reserved`, tạo reservation theo line và ghi `approved_by`. Khi hủy CONFIRMED, cùng transaction giải phóng reservation. Chỉ COMPLETED trừ `quantity_on_hand`, chuyển reservation CONSUMED, ghi một ledger event/order line và hoàn tất idempotency cùng transaction. CHECK được giữ đúng ở từng statement: giảm reserved trước khi giảm on-hand.
- Flutter dùng bearer Supabase access token với Nest cho draft/review/cancel/complete; các form confirmation giữ idempotency key qua retry và có loading/error từ workflow hiện có. Các phương thức legacy Flutter tạo order/item và xác nhận trực tiếp PostgREST fail closed; truy vấn/read-only hiện có vẫn giữ. Inventory/ledger write không đi từ Flutter.
- `confirm_outbound_order(uuid)` không bị drop; draft 005 thu hồi EXECUTE của PUBLIC/anon/authenticated/service_role và assert quyền sau revoke. Definition cũ còn để review dependency; application contract mới không gọi RPC này. Không chứng minh quyền caller của deployment khác ngoài synthetic catalog.
- Đã thấy source consumer Edge Function trong repo là **không có**; các function/deployed consumer được nhắc ở audit trước không có source/dashboard quyền để xác minh. Danh sách slug, secrets và deployed service-role usage cần Owner/platform team cung cấp. Không suy đoán function nào an toàn.

### Kết quả rehearsal

- `backend/test/local-postgres/rehearse.ps1`: PASS — blank DB từ chối fail-closed; synthetic schema baseline; lỗi runtime chèn sau draft 001 rollback; năm draft 001–005 chạy theo thứ tự; rerun có chủ đích fail-closed; schema-only dump/restore; container disposable được dọn.
- Prisma adapter thật trên PostgreSQL 17: **9/9 PASS**. Bao gồm CP5 commit/ledger đúng một lần, same-key replay và payload conflict, lỗi giữa chừng rollback, hai approval cạnh tranh cùng tồn chỉ một giữ chỗ thành công, approve/cancel cùng replay giải phóng đủ reserved, cùng key/line concurrent chỉ một ledger, standalone receive/ship idempotent và không vượt reserved, role/RLS/grants/RPC, stale elevated claim mất quyền ngay sau revoke, CHECK reserved ≤ on-hand.
- Rehearsal lần đầu phát hiện hai lỗi thật, đã sửa và chạy lại PASS: CP5 cập nhật on-hand trước reserved làm CHECK fail; trigger confirm outbound đảo điều kiện kiểm tra reservation. Cả hai thay đổi chỉ áp vào source/draft và fixture local.
- Flutter `analyze`: PASS (0 issue); Flutter tests: PASS (154). Backend `build`, ESLint và unit suite trước lần cuối source correction: PASS (180 tests); cần chốt lại backend suite sau phần thay đổi cuối như bước cuối kiểm chứng. `git diff --check`: PASS trước cập nhật plan.
- Bootstrap/adoption migration history **CHƯA REHEARSE**: Supabase CLI không có trong PATH và repository không có `supabase/config.toml`; fixture chủ ý xác nhận `schema_migrations` chưa được tạo. Không ghi migration marker giả. Cần xác minh quy trình CLI/version và fingerprint baseline được Owner duyệt, sau đó rehearsal local riêng cho DB mới và baseline trước khi chốt cutover runbook.

### Rủi ro, rollback và runbook dự kiến

- Đây là breaking change: lệnh ghi order/inventory trực tiếp và RPC cũ không còn hoạt động; client cũ có thể nhận 403. Triển khai app/API/policy không thể coi là atomic nếu client cũ còn đang chạy. Cần inventory app version, Edge Functions, job, key/service-role consumers và xác nhận rollout/maintenance window trước cutover.
- Cross-system role audit/Auth Admin API/PostgreSQL không chung transaction. Thiết kế ghi PENDING trước khi gọi Auth, giữ DB registry làm authority; API failure không đổi DB authority, registry sync failure để audit failed/pending outcome và trả lỗi. Cần runbook reconciliation/alert vận hành trước dùng thật.
- Rollback database dự kiến: dừng route ghi mới, restore snapshot/PITR đã kiểm chứng theo runbook; chỉ phục hồi ứng dụng sau khi role/RLS/RPC được kiểm tra. Không rollback bằng cách mở lại `FOR ALL true`, cấp lại grants rộng hoặc chạy reverse SQL destructive. Quy trình restore Production chưa được thử và rollback schema không được coi là đã đạt.
- Trình tự chuẩn bị đề xuất sau khi blocker đóng: (1) Owner phê duyệt fingerprint/baseline và Supabase CLI/bootstrap procedure; (2) platform inventory & secret allowlist; (3) rehearsal lại CLI/bootstrap trên blank + schema-only baseline; (4) xác nhận role allowlist, Admin API reconciliation, backup/restore; (5) ký review app/API compatibility và policy matrix; (6) lập cutover plan có stop/go, verify-only checkpoints và restore owner. Đây mới là runbook draft, không phải quyền triển khai.

### Blockers và kết luận G3.4

- Blocker ngoài repo: không có source/quyền Dashboard để kiểm Edge Functions/deployed consumers; không có Supabase CLI/config để rehearsal migration history/adoption; chưa có bằng chứng restore backup; cần cấu hình vận hành secret/admin allowlist và alert/reconcile role audit; cần chứng minh toàn bộ client/deployed consumer đã chuyển khỏi direct writes/legacy RPC.
- Vì các blocker trên, G3.4 **CHƯA ĐỦ ĐIỀU KIỆN lập kế hoạch cutover Production**. Draft 001–005 chưa được phép chạy Production. Không có lệnh kết nối Production trong giai đoạn này.

### Đính chính phạm vi rehearsal migration

Kiểm tra hậu kỳ toàn bộ năm candidate hiện hữu trong `supabase/migrations/` cho thấy rehearsal PG17 001–005 ở trên áp dụng bộ **backend review drafts** `backend/sql/task_db_04e`, không phải năm candidate canonical. Năm file canonical còn chưa được rehearsal và chưa đồng bộ với contract mới: candidate stock ledger chưa có `inventory_item_id`/`order_item_id`; idempotency dùng `key` global PK và `user_id` thay cho scoped key backend; tên/cách khai báo các CHECK khác review drafts; policy cũ vẫn cho authenticated đọc toàn bộ ledger. Chúng là untracked/pre-existing inputs nên đã được giữ nguyên. Cần thiết kế một bộ migration canonical có xử lý an toàn với object/rows có thể đã tồn tại, review các dependency và rehearse trên baseline trống + baseline hiện trạng trước mọi kế hoạch cutover.

Do đính chính này, “năm draft chạy thành công” chỉ áp dụng 5 draft G3.4 backend-review trong harness. Không được diễn giải là 5 migration Supabase candidate đã qua rehearsal. G3.4 vẫn **CHƯA ĐỦ ĐIỀU KIỆN lập kế hoạch cutover Production**.

## 12. Giai đoạn 3.5 — migration canonical / history rehearsal (28/11/2026)

### Tình trạng giữ nguyên đầu vào

Bắt đầu bằng `git status --short`; các file modified/untracked liệt kê trước G3.5 được giữ nguyên. Không sửa hoặc xóa năm file `supabase/migrations/` và năm `backend/sql/task_db_04e/00*.sql`. `supabase/config.toml`, `supabase/config.jsonc.bak` và `.gitignore` được tạo trong task bởi CLI init/conversion; package manifest không đổi. Không link project và không dùng command remote.

### So sánh năm canonical candidates với G3.4 review drafts / CP5

| Canonical candidate | Lệch contract đích | Trạng thái |
|---|---|---|
| `20261113000001_create_stock_ledger.sql` | Thiếu `inventory_item_id` và `order_item_id`; `created_by` FK vào profiles thay vì actor snapshot; thiếu CHECK transaction type/delta/balance và unique một movement/order line; không có append-only trigger. Review draft 001 có fields/check/index/guard cần Prisma adapter. | Superseded **as deployment proposal**; retain immutable; replacement timestamp blocked on baseline. |
| `20261113000002_create_idempotency_keys.sql` | `key` là PK global, `user_id` nullable và trạng thái chữ thường; Prisma contract cần unique `(scope_id,key)`, `scope_id` theo verified subject, request hash/method/path và state lifecycle đồng nhất. | Superseded as deployment proposal; retain immutable; replacement timestamp blocked on baseline. |
| `20261113000003_add_approved_by_to_warehouse_orders.sql` | FK vào `profiles(id)` và index rộng hơn intended partial index; không tạo status workflow, reservation hay audit hoàn tất/override. | Superseded as deployment proposal; retain immutable; replacement timestamp blocked on baseline. |
| `20261113000004_add_inventory_constraints.sql` | Tạo ngay ba CHECK bằng tên khác; không dùng `NOT VALID`/separate validation gate như review draft 004; có thể fail nếu existing data vi phạm. | Superseded as deployment proposal; retain immutable; replacement timestamp blocked on baseline. |
| `20261113000005_rls_stock_ledger_idempotency.sql` | Cho authenticated đọc toàn ledger; idempotency policy dựa `user_id`; không harden các bảng nghiệp vụ/grants; giả định service_role backend; không xử lý legacy RPC, live role registry hoặc order reservations. | Superseded as deployment proposal; retain immutable; replacement timestamp blocked on baseline. |

Review drafts 001–005 phù hợp contract CP5 hơn ở ledger scope, role registry live, reservation, RLS/grants và RPC revoke; tuy nhiên đây vẫn là review SQL riêng, có guard đòi baseline/role và không tạo thành canonical chain thay thế năm timestamp migration trên. Draft 005 cũng **chưa** có admin-completion-override audit/reason. Backend `OrderConfirmationService` hiện còn manager/admin + creator-only; chưa thực hiện quyết định mới cho STAFF creator và Admin override. Vì vậy năm canonical file trên được đánh dấu **superseded as deployment proposals only**, không phải xác nhận `applied`/`superseded` trong Supabase migration history. Chưa tạo replacement IDs vì baseline/history evidence chưa đủ. Không sửa migration cũ để tránh viết lại lịch sử mơ hồ.

### Supabase CLI pin và config local

- Đã dùng `npx --yes supabase@3.4.0 --version`; kết quả `3.4.0`, package manifest không bị sửa. Đây là stable release được phát hành 24/11/2026 ([official release](https://github.com/supabase/cli/releases/tag/v3.4.0)).
- `supabase init` tạo local config; chuyển sang TOML bằng `supabase config convert --to toml --reason ai-agent`; `supabase config validate` trả `valid=true`, `remotes=[]`, `unknown_values=0`. `config.toml` dùng project id tổng hợp, PostgreSQL major 17, seed/API/Auth/Studio/Analytics/Edge Runtime tắt. Không có Production project ref/link trong config. Backup `config.jsonc.bak` do CLI converter tạo được giữ lại.
- Lệnh local stack (dùng config JSONC mặc định ngay sau init, trước chuyển đổi sang TOML): `npx --yes supabase@3.4.0 start --exclude realtime,storage-api,imgproxy,kong,mailpit,postgrest,postgres-meta,studio,edge-runtime,logflare,vector,supavisor`. CLI khởi tạo DB cô lập rồi dừng và dọn container khi canonical migration đầu tiên lỗi: `public.products` không tồn tại (SQLSTATE 42P01). Không có migration canonical nào được áp dụng thành công; không tạo history marker. Không thử fallback/adoption marker.

### Baseline/history: dừng đúng gate

Không tìm thấy schema-only dump/snapshot đầy đủ đã được duyệt trong repo. `backend/test/local-postgres/phase33_synthetic_baseline.sql` là fixture tổng hợp, không phải Production baseline; remediation plan lưu catalog finding tóm tắt, không chứa định nghĩa đầy đủ của từng table/column/default/constraint/index/policy/grant/trigger/function/extension/sequence/default privilege. Prisma schema và các candidate SQL không thể khôi phục chính xác mọi object hiện có. Không kết nối Production trong G3.5 nên không thể tạo baseline mới. Vì vậy không chạy adoption/bootstrap, drift acceptance, migration repair hay history import; thiếu nguồn baseline schema-only đã scrub và được Owner chấp thuận, fingerprint/schema diff được review, cùng quy trình restore đã chứng minh. Đây là gate bắt buộc; không thay bằng synthetic fixture.

Supabase CLI migration list đối chiếu local/remote theo migration timestamp; nó không chứng minh nội dung file có cùng SHA256. SHA256 dưới đây là fingerprint kiểm toán tĩnh của đúng bytes hiện tại, không phải migration history marker/checksum do Supabase quản lý. Rehearsal exact canonical SHA/checksum/history consistency **BLOCKED** bởi bước apply đầu tiên thất bại và baseline/history không có.

| File | SHA-256 |
|---|---|
| `20261113000001_create_stock_ledger.sql` | `37571733D11F5E67A69061C5CD86329FB5861575F4BB30A4CCBFDEA7174772B9` |
| `20261113000002_create_idempotency_keys.sql` | `603955A050D1A703BC4E1EDAEA185111FE16E145AE12C7911148B8F84D2A96BF` |
| `20261113000003_add_approved_by_to_warehouse_orders.sql` | `F639EBF293C4BC365E1243DC4FE678EA02E88D63003960A436CDC1F8A8BC2CAA` |
| `20261113000004_add_inventory_constraints.sql` | `D7983B36C345C61052D98F4E35FA546B791CC2340F4C8379E0163CD310BD8DC3` |
| `20261113000005_rls_stock_ledger_idempotency.sql` | `CF5AE73B5E82F9E969D5BCBB770928CAD66FB0DB6610C5F326180AD91399DBFC` |

### Independent PG17 CP5 rehearsal and Edge inventory

- Re-ran `backend/test/local-postgres/rehearse.ps1` on isolated `postgres:17.12`: **9/9 Prisma CP5 integration tests PASS**, including commit/replay/payload conflict, rollback, concurrent reservation, cancel/replay, same-key concurrency/one ledger event, receive/ship, RLS/grants/RPC and CHECK. Blank DB fail-closed, synthetic baseline, injected failure rollback, the five **backend review drafts** 001–005, rerun fail-closed and schema-only fixture restore also PASS. The script explicitly reports `MIGRATION_HISTORY_BOOTSTRAP_NOT_PROVIDED`; this is not proof of canonical history bootstrap.
- Repo has no `supabase/functions/` source. Constants name `parse-intent`, `query-stock`, `create-draft-order`; current provider injects `UnavailableAiRemoteDataSource`, while an unused concrete source can call these slugs. `SUPABASE_SERVICE_ROLE_KEY` appears in backend role-provisioning config/service and tests only; no key value was read. Repo inspection cannot establish what is deployed, which function secrets/versions exist, or whether Dashboard jobs use service_role. Those are external blockers requiring Owner/platform evidence.

### Bằng chứng, runbook và quyết định

- Commands recorded: `git status --short`; `npx --yes supabase@3.4.0 --version`; `npx --yes supabase@3.4.0 init`; `npx --yes supabase@3.4.0 config convert --to toml --reason ai-agent`; `npx --yes supabase@3.4.0 config validate`; local-only `supabase start --exclude ...`; `backend/test/local-postgres/rehearse.ps1`; SHA256 via PowerShell `Get-FileHash -Algorithm SHA256`. No hosted project link, `--remote`, DB URL, secrets, records, Auth PII, seed or Production command.
- Next safe operational sequence: obtain Owner-approved scrubbed schema-only baseline through an authorized read-only process outside this phase; verify provenance/fingerprint and restore that schema-only artifact into a disposable PG17 DB; resolve partial-object/data migration behavior without reading records; produce a new forward-only canonical chain with explicit supersession mapping; compare schema fingerprints/drift before history adoption; rehearse CLI bootstrap only after exact diff matches; preserve old migration files and checksums as audit artifacts; run local CP5 suite; independently review backup restore, Edge inventory, role completion override audit and app compatibility. No `migration repair`/history marking until schema equivalence has been proven.
- Backup/restore limit: only a synthetic schema-only fixture restore passed in G3.4; no Production snapshot/backup restore evidence. G3.5 made no claim about recoverability.

**Kết luận G3.5: CHƯA ĐỦ ĐIỀU KIỆN lập kế hoạch cutover.** Canonical chain không chạy từ DB trống; chưa có exact schema-only baseline để tạo adoption path; chưa có canonical history/checksum rehearsal; code/review draft chưa phản ánh Admin override audit; Edge/deployed service_role state chưa xác minh. Migration cũ vẫn giữ nguyên và không migration nào được đánh dấu applied.

## 13. Giai đoạn 3.6 — live baseline collection, lượt thử đầu (28/11/2026)

> Lưu vết: các kết quả lỗi dưới đây thuộc lượt thử ban đầu. Chúng được thay thế về trạng thái bởi mục **13.2 — lần thu baseline thành công** bên dưới; lỗi TLS trước đó vẫn được giữ làm audit trail.

### Preflight target/transport

- Bắt đầu bằng `git status --short`; toàn bộ modified/untracked file có trước được giữ nguyên.
- Docker Desktop hoạt động; client image và `psql`/`pg_dump` là PostgreSQL 17.12. Env-file ngoài repo tồn tại và chỉ có khóa `DATABASE_URL`; CA file được mount read-only. Không in giá trị env, URL, password hay CA.
- Ref lấy trong bộ nhớ từ pooler username khớp với Supabase URL trong cả root `.env` và `backend/.env`; ref chỉ được báo masked: `tm****************lf`. DNS phân giải thành công ở Windows và trong container. Connection string khai báo `sslmode=verify-full`, không override `sslrootcert`; probe buộc `PGSSLMODE=verify-full`, `PGSSLROOTCERT` đến CA mount.
- PSQL connection probe trả `TLS_CONNECTION=FAIL`. Lỗi thô bị giữ trong container tạm và không xuất ra; nguyên nhân chi tiết không thể phân biệt an toàn giữa certificate/endpoint/auth/connection failure. Theo yêu cầu, **dừng ngay và không thử lại hoặc hạ TLS**. Không có SQL statement nào chạy thành công, không chạy `pg_dump`, không đọc catalog/records.

### Artifact và local closeout

- Tạo thư mục review mới dưới `D:\secure-review\backups\smartwms_recovery_phase2_20261128`, ACL kế thừa bị tắt và giới hạn Full Control cho account hiện hành, Administrators và SYSTEM. Connection probe thất bại trước khi có output; file probe 0 byte do task tạo đã được xóa. Thư mục hiện rỗng; không dump/schema artifact, hash, kích thước hay server version mới để báo cáo. Dump cũ không bị đọc/ghi/ghi đè.
- `supabase/config.toml`, `config.jsonc.bak` và `.gitignore` mới được rà soát trong bộ nhớ: config local dùng project id tổng hợp, PG17, seed/API/Auth/Studio/Analytics/Edge Runtime tắt; CLI 3.4.0 `config validate` báo valid và `remotes=[]`; không phát hiện connection URI, secret assignment, private-key header hoặc JWT pattern. Giữ nguyên cả ba file; không xóa.
- Hash SHA-256 năm candidate canonical tính lại trùng G3.5; không migration file nào bị sửa. `git diff --check` đạt.

### Phạm vi chưa hoàn thành và blockers

- Không có baseline schema-only mới do TLS/connection probe thất bại. Vì vậy chưa có catalog snapshot, restore local, comparison baseline, bootstrap/history/checksum rehearsal hay CP5 test chạy trên baseline Production. Không được dùng fixture tổng hợp làm thay thế.
- Repo không có `supabase/functions/`. Các slug `parse-intent`, `query-stock`, `create-draft-order` có implementation caller nhưng provider hiện dùng `UnavailableAiRemoteDataSource`; không có source/deployed version hoặc quyền Dashboard để xác minh consumer/deployed service_role. Quy trình Role Admin phía vận hành/allowlist cũng chưa được chứng minh.
- TLS/connect blocker phải được Owner/platform xử lý ngoài task (kiểm tra connection string/session-pooler endpoint, CA chain/hostname, egress và quyền read-only) rồi mở một lần audit mới có phê duyệt. Chỉ khi probe verify-full thành công mới tạo schema-only dump vào thư mục review mới; bảo toàn old dump và không truy vấn business/Auth rows.

**Kết luận lượt thử đầu G3.6: BLOCKED tại thời điểm đó.** Không có Production write hoặc history marker. Trạng thái được cập nhật ở mục 13.2 sau lần thu thành công.

### 13.2. G3.6 — lần thu baseline thành công

- Kết nối Production `READ ONLY` sau khi target/ref được xác minh trong bộ nhớ; ref đã mask trong báo cáo. TLS dùng `verify-full` với CA đã mount chỉ đọc; không đổi hostname, IP, credential hoặc TLS mode. Không có SQL ghi hay thao tác history/repair trên Production.
- PostgreSQL client `17.12`; server `17.11`. Catalog chỉ được đọc trong transaction `READ ONLY`; không SELECT table rows/Auth PII/Storage metadata. `pg_dump --schema-only` không chứa `TABLE DATA`/`BLOBS`.
- Artifact ngoài repo: `D:\secure-review\backups\smartwms_recovery_phase2_20261128\production_schema_baseline_20261128_165658_6a802aa3\production-schema-only.dump`; SHA-256 `4f6a5ec6768b73eb6465ce026ecf849b08523755771ab66dad1d6b5c65fcea90`; 147,649 bytes; manifest ghi `2026-11-28T10:02:14Z`. Catalog kèm theo là `catalog_metadata.json`, manifest là `manifest.txt`. TOC có 352 entries, 0 `TABLE DATA`/`BLOBS` entries.
- Phạm vi manifest: `public`, `auth`, `extensions`, `graphql_public`, `supabase_migrations`; 4 schema; **không gồm `storage`**. History `supabase_migrations.schema_migrations` không tồn tại tại thời điểm chụp. Không dùng artifact để khẳng định Storage schema/config đã được xác minh.
- Restore schema-only thành công trên container Supabase PostgreSQL cô lập; không chạm container/volume có trước. Khớp app-owned `public` objects, loại trừ `public.your_table` có nguồn gốc chưa rõ: tables/columns 48/48, constraints 25/25, indexes 11/11, sequences 1/1, app views 0/0, routines 2/2, policies 6/6, table grants 300/300, function grants 10/10, user triggers 4/4. Nội bộ trigger names có OID-generated differences. `auth` columns khớp 275/275.
- Restore tổng thể **không** đồng nhất platform extensions: 51 cột extension catalog không có trong restore, hai extension views và extension routines phụ thuộc thiếu; dump TOC không tái tạo các extension members. Restore image có extension versions khác (ví dụ `supabase_vault` 0.3.2 so với metadata Production 0.3.1). Default privileges cũng khác (96 ACL entries); baseline chain không quản lý default ACL của Supabase roles. Đây là platform scope/version drift, không được sửa bằng cách recreate extension hoặc quản lý schema Supabase.
- `public.your_table` và sequence phụ thuộc hiện diện trong artifact nhưng không có provenance kết luận được. Catalog dependency ghi nhận liên kết table/sequence; trong repo chỉ thấy demo/helper `testSupabase.js` tham chiếu bảng, chưa có bằng chứng active app/deployed consumer. Chain mới không quản lý/drop cả hai; không suy đoán chức năng.

**Kết luận G3.6 đã cập nhật:** baseline schema-only được thu thành công và xác minh hash/TOC; phạm vi Storage, extension parity và restore assurance vẫn hữu hạn như mô tả.

## 14. Giai đoạn 3.7 — rehearsal cô lập và canonical chain mới

### Integrity, restore và so sánh catalog

- Trước khi dùng artifact, SHA-256 được tính lại đúng `4f6a5ec6768b73eb6465ce026ecf849b08523755771ab66dad1d6b5c65fcea90`, kích thước 147,649 bytes, khớp `manifest.txt`. TOC PostgreSQL 17.12 kiểm tra được; 352 TOC entries, không có `TABLE DATA`/`BLOBS`. Artifact vẫn ngoài repo, không ghi đè. Chỉ restore schema-only; không đọc table records.
- Restore comparison đối chiếu với `catalog_metadata.json`: app-owned `public` tables/columns 48/48, constraints 25/25, indexes 11/11, app sequences 0/0, views 0/0, routines 2/2, policies 6/6, grants bảng 300/300, grants routine 10/10, user triggers 4/4; `auth` columns 275/275. Metadata có một dependency `public` liên quan table/sequence chưa rõ nguồn gốc; loại cả hai khỏi app baseline và giữ nguyên trên DB adoption. Các internal constraint trigger OID names khác nhau. `your_table` không tính vào baseline sở hữu app.
- Toàn dump không khớp extension members: 51 extension columns, hai extension views và extension routines không được tái tạo bởi dump/restore; extension versions ở local platform image không giống metadata. Storage vắng khỏi manifest và catalog scope; không có kết luận về Storage. Default privileges (96 ACL entries) khác nhau và bị loại khỏi canonical app baseline. Không “sửa” khác biệt managed platform objects trong migration chain.

### Canonical chain mới, bảo toàn lịch sử cũ

Draft mới ở `backend/sql/task_db_04e/canonical_chain_g37/`, ngoài active `supabase/migrations/`; năm canonical file cũ và review drafts 001–005 được giữ nguyên. Năm canonical cũ được ghi **superseded as deployment proposals only**, không thay đổi lịch sử/checksum, không xác nhận applied trên Production. SHA-256 draft cuối được tính dưới đây:

| Version / file | SHA-256 |
|---|---|
| `20261128100000_baseline_public_app.sql` | `B3466BF00C8F2930241F97943F1FA478F6FA889E0AD09500BA15562FCE2A425A` |
| `20261128101000_cp5_additive_contract.sql` | `B8E03C674927260EDD3E510BC81E4410F74C3465D59A19BDC9C6A11764ECE2D6` |
| `20261128102000_cp5_state_constraints.sql` | `7AE7EB5E24B4EA8D32F19617B35683270AE10EDC5286B4F588F1BC0EFA64ECEF` |
| `20261128103000_cp5_authz_cutover.sql` | `1C64C02FD8B50190616C1DA61AC585B8E6DE86E85A4482568A84AD9C7CA80194` |
| `20261128104000_cp5_validate_constraints.sql` | `BF0FBA6B3458A484EE4A78E49FE2C22FFB2048588625237DBBFD168D398AD5CA` |

Migration order: app-owned `public` baseline; additive CP5 ledger/idempotency/reservations/role and override audits; state-transition/NOT VALID constraints; least-privilege RLS/grants + legacy RPC revoke; explicit validation gate. Baseline excludes `your_table`, its dependent sequence, managed schemas/extensions and Supabase-role default ACLs. Adoption workflow is object-by-object baseline diff first, then local-only history repair of the verified baseline version and apply deltas; never rerun baseline DDL after adoption. A clean deployment starts from the pinned Supabase platform baseline with required auth/roles and out-of-band `wms_backend`; apply all five versions. Keep app/API access disabled until the full chain finishes because the baseline intentionally mirrors legacy broad policies/RPC ACLs that the authz delta removes. No Production adoption/marker occurred.

### CLI/history and failure rehearsals

- Supabase CLI pinned ad hoc via `npx --yes supabase@3.4.0`; no package manifest change and no Production project link. Temporary `supabase/config.toml` used a synthetic project id and PostgreSQL 17.
- Clean Supabase platform DB: final five-file chain applied; five version rows and `wms_backend` schema `USAGE` verified. Restored-baseline DB: artifact restored, catalog comparison performed first, then local-only `migration repair --status applied` recorded the baseline version with documented reason; four delta migrations applied. The initial rehearsal exposed that the restored database's `pg_database_owner` schema owner differed from the CLI runner; database ownership/needed local grants were aligned only on that disposable DB. The authz migration now fails closed unless the backend has schema `USAGE`. This environment issue was not resolved by changing any Production grant.
- Injected intentional transaction failure after CP5 cutover: probe table absent and failing version absent from history; successful earlier versions remained. After removing the temporary failure migration, CLI applied validation gate and a second `migration up` was a no-op. No fake/empty version marker; repair used only after exact local comparison.
- The rehearsed `supabase_migrations.schema_migrations` catalog has `version`, `statements`, `name`; it has neither timestamp nor file SHA-256. File fingerprints are recorded separately here; do not claim CLI verified checksums. No full data backup/restore or Production restore was tested.
- Commands: `docker run` with `public.ecr.aws/supabase/postgres:17.12.0.002` and task-only loopback ports; `docker exec pg_restore -l`; local `pg_restore --clean --if-exists --single-transaction --exit-on-error`; `npx --yes supabase@3.4.0 migration up --remote=<isolated-local-db-url> --workdir <temporary-config> --yes`; `npx --yes supabase@3.4.0 migration repair <baseline-version> --status applied --remote=<isolated-local-db-url> --workdir <temporary-config> --yes`; local catalog count queries; `npm run test:local-db -- --reporter=dot`; `npm test -- --reporter=dot`; `npm run build`; `npm run prisma:validate`; `git diff --check`. No URL was recorded in plan or logs.

### CP5, application and Owner decisions

- Real Prisma adapter integration on isolated Supabase PostgreSQL 17: 11/11 tests pass, then repeated 11/11 pass. Covers success/rollback, same/different idempotency keys, concurrent stock contention and same-key replay, one ledger row, nonnegative/reserved limits, cancellation release, state transitions, Admin override reason/audit atomicity, live database-role RLS revocation, grants and legacy RPC denial. Fixtures are synthetic; no Production records/Auth PII. This DB test is distinct from unit/mocked tests.
- Backend unit suite: 33 files / 184 tests pass; backend build and Prisma schema validation pass. CP5 test fixture now upserts the synthetic trusted-role row so the integration test can rerun in its disposable DB.
- Contract decisions: MANAGER/ADMIN approve `PENDING -> CONFIRMED`; creator completes when no assignment model exists; ADMIN override requires a reason and same-transaction audit; approver may differ from completer. `approved_by/approved_at`, `completed_by/completed_at`, reservation/release, inventory decrement, stock ledger and scoped idempotency are handled by the transaction path. Assignment-based completion remains out of scope until separately designed.
- Client path remains Flutter → Nest with verified Supabase access token; RLS denies direct inventory/order mutations, ledger/idempotency/reservation writes and legacy RPC execution. These changes can break previously direct PostgREST consumers; deployed Flutter versions and external callers are not verified by local rehearsal.

### Blockers / gate

- Deployed Edge Functions and deployed `service_role` consumers cannot be inventoried from repo source; Dashboard/deployment access and function source are absent.
- Role-admin operator allowlist, identity/credential custody, role-change operational audit monitoring, token refresh/revocation SLA, and out-of-band creation/rotation of `wms_backend` are not verified.
- Storage schema/config was excluded from the artifact; extension parity/version, Supabase-managed default ACLs, and restore assurance are incomplete. `public.your_table` provenance/dependency is unresolved.
- Production still has no migration history and no baseline adoption. No production connection or write occurred in G3.7. The chain and CLI evidence are review-only.

**Kết luận G3.7: CHƯA ĐỦ BẰNG CHỨNG để lập kế hoạch cutover Production.** Đã rehearsal chain trên DB trống và DB baseline, nhưng các blocker ngoài repo và phạm vi baseline nêu trên phải được giải quyết trước một giai đoạn lập kế hoạch riêng.

## 15. Giai đoạn 3.8 — packaging, external consumers và readiness closeout

### CLI packaging — kết quả và phương án review

- `npx --yes supabase@3.4.0 --version` trả `3.4.0`; `supabase db push --help` xác nhận CLI mặc định nhắm local, chỉ dùng remote khi chỉ định linked project/ref/URL, có `--dry-run` (không apply) và `--skip-vault`. `supabase config validate --workdir <repo>` PASS.
- Config đang hoạt động là `supabase/config.toml`: `project_id` tổng hợp, PostgreSQL 17, không khai migration path khác; cache `supabase/.temp/project-ref` không tồn tại. `supabase/config.jsonc.bak` là backup cũ, không phải config được CLI chọn và chưa bị ignore. Không có `config/.gitignore` hoặc `config/backup/.gitignore`; root và `supabase/.gitignore` không loại trừ SQL candidates/migration folder. Giữ file backup; tránh stage wildcard cả `supabase/`.
- Supabase CLI migration path là `<workdir>/supabase/migrations/*.sql`. Trong repo hiện có đúng năm candidate `20261113000001`–`20261113000005` tại đường dẫn này; chain G3.7 ở `backend/sql/task_db_04e/canonical_chain_g37/` nằm ngoài path nên CLI hiện tại **không** apply chain đó. Nếu chạy `db push` nhắm một DB có các version này chưa ghi trong history, năm candidate cũ sẽ được xét trước; timestamp của chúng sớm hơn chain G3.7. Không chạy lệnh đó.
- Rehearsal G3.7 đã cho thấy CLI dùng `supabase/migrations` trong `--workdir` tạm khi chain G3.7 được copy vào cấu trúc đó; chain được apply trên database local mới và baseline restore. Đây không phải rehearsal của packaging hiện tại trong repo. G3.8 `db push --dry-run --skip-vault` thử nghiệm local bị chặn trước khi tạo/đạt Docker client: Docker Desktop daemon pipe không tồn tại. Không có target DB/Production connection hay thay đổi database.
- **Không tổ chức lại file trong G3.8.** Phương án cần review riêng: giữ nguyên bytes/hash của năm candidates cũ trong archive ngoài `supabase/migrations/`, chỉ đưa chain canonical đã được phê duyệt vào active path, và chạy lại `db push --dry-run` trên stack local sạch. Không copy chain G3.7 vào active directory khi năm candidates cũ vẫn ở đó; sẽ tạo chain nhập nhằng/sai thứ tự.

### Flutter/Nest Edge, Storage, RPC và service-role inventory

| Surface / consumer | Bằng chứng repo | Kết quả và phần chưa biết |
|---|---|---|
| Edge `parse-intent` | `lib/core/constants/app_constants.dart`; `AiRemoteDataSourceImpl.parseIntent` gửi body `text` | Callsite tồn tại trong implementation; Riverpod hiện bind `UnavailableAiRemoteDataSource`, nên implementation thật không phải provider active trong checkout. Deployed status/source/JWT contract chưa biết. |
| Edge `query-stock` | Cùng datasource; gửi entity map | Cùng trạng thái; không có Edge source trong `supabase/functions/`. |
| Edge `create-draft-order` | Cùng datasource; gửi entity map | Cùng trạng thái; không có Edge source trong `supabase/functions/`. |
| Nest role admin | `RoleProvisioningService` dùng `SUPABASE_SERVICE_ROLE_KEY` server-side gọi Auth Admin update user `app_metadata`; kiểm tra `ROLE_PROVISIONER_ADMIN_IDS`, cấm self-change và ghi `trusted_role_change_audit` PENDING/APPLIED/FAILED | Source có trong repo; runtime secret presence/version/custodian, allowlist thật và audit monitoring chưa kiểm chứng. Secret value không được yêu cầu/cung cấp. |
| Standalone Supabase helper | `supabaseClient.js` đọc generic `SUPABASE_KEY`; `testSupabase.js` chọn `*` từ `your_table` và có thể log rows nếu chạy | Không chạy. Không đọc `.env`; key type/service-role status chưa biết. Đây là dormant local helper, không xác minh deployed consumer. |
| Flutter Storage | Chỉ thấy khai báo `productImagesBucket`; không thấy callsite `storage.from`/upload/download trong Flutter/backend source | Chưa thấy app Storage consumer trong repo; constant không chứng minh bucket tồn tại hoặc không có external consumer. Baseline không có schema `storage`. |
| Legacy RPC | Chỉ còn comment/contract reference `confirm_outbound_order` trong outbound domain; không có callsite `.rpc()` hiện hành. Datasource hiện throw fail-closed cho direct confirmation. | Deployed RPC vẫn cần xác minh grants/callers và client version trước cutover; G3.8 không thay đổi function/grants. |

Checklist cần Owner/platform operator cung cấp **không kèm secret values**:

- [ ] Danh sách từng Edge slug: deployed/disabled, region/project masked, deploy timestamp, source repository/ref hoặc source bundle hash, `verify_jwt`/JWT validation behavior, caller/owner.
- [ ] Source inventory cho từng function: import/client tạo database client, table/RPC/storage calls, role identity và quyền cần; báo tên secrets được tham chiếu cùng trạng thái **present/absent** và last-rotated/version metadata nếu có; không gửi value.
- [ ] Consumer inventory từ Dashboard/log metadata: app/client versions, jobs/webhooks/schedulers, external integrations, legacy RPC callers; chỉ thống kê sanitized, không gửi payload/PII.
- [ ] Secret binding inventory cho Edge/backend: tên secret, nơi lưu (vault/CI/runtime), quyền đọc, custodian, rotation owner và thời điểm rotate; xác nhận `service_role` có/không được bind, không gửi key.
- [ ] Kết quả kiểm tra RPC/function grants hiện hành và app compatibility sau cutover; không tự thu hồi quyền trong G3.8.

### Role-admin provisioning và revoke runbook draft

- Config contract hiện có placeholder `ROLE_PROVISIONER_ADMIN_IDS` (UUID allowlist) và server-only `SUPABASE_SERVICE_ROLE_KEY` trong `.env.example`; không đọc runtime `.env`. Đây là role-admin addition ở G3.4 và supersedes ghi chú lịch sử G3.3 rằng Nest chưa dùng service-role key. API `PUT /admin/users/:userId/role` chỉ cho actor có UUID trong allowlist; tự đổi role bị cấm. Không có UUID thật trong tài liệu này.
- Nest AuthModule tắt trust `app_metadata.wms_role` làm authority; `DatabaseBackedPrincipalProvider` xác minh access token rồi đọc `trusted_user_roles` mỗi request. Thay/xóa role row làm quyền nghiệp vụ mất ở request kế tiếp; JWT vẫn có thể dùng cho identity đến `exp`, không có global session-revoke implementation ở repo. `app_metadata` chỉ là mirror, JWT cũ có thể giữ claim tới refresh/expiry. Flutter chưa có callsite tới `/auth/me/role` được tìm thấy.
- Role API ghi actor/target/old/new/status/requestedAt/appliedAt; Auth Admin mirror chạy trước thay đổi role registry. Nếu cập nhật registry lỗi sau khi mirror thành công, service trả lỗi và đánh dấu audit FAILED; DB role registry vẫn là authority, cần operator reconcile FAILED/PENDING trước retry. Audit status mutable; chưa có evidence về retention, alerting, key rotation, break-glass operator hoặc two-person approval.
- Runbook tối thiểu để Owner duyệt trước vận hành: (1) chỉ định primary/backup operator bằng placeholder `<ADMIN_UUID_n>` và Owner verify danh tính/MFA qua kênh nội bộ; (2) secrets manager xác nhận key presence/custodian/version/rotation date, không đọc hoặc gửi value; (3) gửi role change qua endpoint backend bằng Supabase access token của operator được allowlist, không dùng direct SQL/Dashboard/client; (4) đối chiếu audit APPLIED và DB trusted-role state bằng metadata-only control, rà external Auth mirror mà không chia sẻ JWT; (5) nếu PENDING/FAILED hoặc hai authority lệch, dừng retry/quyền cấp mới và giao operator reconcile theo quy trình được duyệt; (6) revoke bằng role STAFF, xác nhận privilege mất ở request kế tiếp; refresh/sign-out client để cập nhật UI và thu refresh sessions nếu policy yêu cầu; lưu ý stateless JWT khác vẫn hợp lệ đến hết hạn; (7) rotate key qua secret manager/quy trình Supabase được Owner duyệt, cập nhật backend, xác minh API health, gỡ key cũ và rà audit. Không thực hiện thao tác nào trong G3.8.
- Bằng chứng cần Owner/operator: allowlist approval + break-glass process; secret presence only và custodian; rotation/revoke procedure; JWT maximum TTL/staleness policy; audit retention/alerting; runbook xử lý Auth mirror/DB registry partial failure; xác nhận Nest là sole role authority consumer.

### Storage/extensions/default privileges/your_table

- Không thấy code dùng Supabase Storage trực tiếp; baseline G3.7 không chứa schema Storage hay Storage objects. Không kết luận Storage chưa được dùng bên ngoài repo. Cần operator inventory buckets/config, policies, lifecycle/size metadata tối thiểu và external consumers; không cần gửi object keys/user metadata/bytes.
- Production extension metadata ghi: `pg_stat_statements` 1.11 (`extensions`), `pgcrypto` 1.3 (`extensions`), `uuid-ossp` 1.1 (`extensions`), `plpgsql` 1.0 (`pg_catalog`, built-in) và `supabase_vault` 0.3.1 (`vault`). Đây là platform/core-managed, không phải app-owned migration objects. Dump/restore không tái tạo 51 extension columns, 2 views và extension routines; local image version khác đã được ghi nhận cho `supabase_vault` (0.3.2). `vault` schema cũng nằm ngoài baseline scope. Chênh lệch có thể làm local function/dependency behavior khác Production; không đưa extension-owned DDL vào app baseline. Version parity các extension còn lại chưa được lưu thành ma trận và cần operator xác nhận metadata-only.
- Production có 180 default-ACL entries: `auth/supabase_auth_admin` 24; `extensions/supabase_admin` 12; `graphql_public/supabase_admin` 48; `public/postgres` 48; `public/supabase_admin` 48. Các ACL của `supabase_auth_admin`/`supabase_admin` là platform-owned; `public/postgres` gắn với migration/app principal và là phần app cần review riêng. Local-vs-Production comparison trước đây ghi nhận 96 entry khác nhau nhưng không lưu per-entry diff, nên chưa thể quy toàn bộ 96 vào một nhóm owner. Default ACL ảnh hưởng quyền cấp tự động cho object mới; chain chỉ xử lý default privileges `postgres` trong `public`, không chuẩn hóa ACL Supabase roles. Blocker: operator cung cấp ma trận catalog-only `pg_default_acl` local-vs-Production đã scrub theo role/schema/object-type/grantee/privilege/grant-option; không cần user rows.
- Giữ nguyên `public.your_table` và sequence. Metadata ghi dependency sequence→table; repo chỉ có helper `testSupabase.js`. Để phân loại cần role/schema owner, `OWNED BY`, grants/RLS/index/constraints/triggers/defaults, routine/view/dependency metadata và source/callsite inventory bên ngoài repo. Không đọc rows, không drop/rename.

### Backup/restore assurance và G2.1 reference

- G2.1 được Owner nêu là đã restore thành công full PostgreSQL dump tại local. Artifact tham chiếu ngoài repo: `D:\secure-review\backups\smartwms_recovery_phase2_20261128\smartwms_prod_full_20261128.dump`; không mở, hash, restore, hoặc đọc trong G3.8 vì có thể chứa records/Auth PII. Không tìm thấy report/log G2.1 dạng text trong repo hoặc secure-review text inventory để kiểm chứng độc lập; cần Owner trỏ tới report/exit code/server version đã scrub nếu cần evidence review. G3.7 schema-only restore là bằng chứng riêng và không thay thế full-dump restore.
- Full database dump/restore không chứng minh service configuration, cluster-global role/password definitions, dashboard/JWT settings, Edge source/deployment/secrets, external consumer state hoặc Storage object bytes đã được backup/restore. Không tạo thêm dump Production và không kiểm tra contents của full dump.

### Checks, blockers và request owner

- Static evidence: CLI 3.4.0; `db push --help`/`migration up --help`; `supabase config validate` PASS; active migration filenames, config, ignore rules và code callsites đã được rà. `db push --dry-run` local không chạy do Docker daemon unavailable. G3.7 full chain local rehearsal vẫn PASS theo mục 14 nhưng dùng temporary config/path, không chứng minh packaging hiện tại.
- Không có Production connection, migration, seed, DDL/DML, history/repair operation, Dashboard change, dump access, records/Auth PII hoặc secret inspection trong G3.8. Không sửa config/migrations, không commit/push.

| Blocker | Bằng chứng hiện có | Cần từ Owner/platform operator |
|---|---|---|
| Migration packaging | Năm legacy candidate ở active CLI path; canonical G3.7 ở draft path; local dry-run chưa chạy do Docker daemon thiếu | Phê duyệt riêng packaging diff giữ nguyên byte/hash candidates; cung cấp Docker/local Supabase để `db push --dry-run`, reset/rehearsal và xác nhận chỉ chain intended được chọn |
| Edge/service_role | Ba slug và dormant Flutter implementation biết được; Edge source/deployment/secret bindings không có | Checklist Edge/deployed consumers phía trên, source/hash/status, quyền DB/RPC và secret presence only |
| Role-admin | Config placeholders, allowlist/service key contract và DB-backed authority có trong source | Owner chỉ định admin identities ngoài repo, key custodian/rotation, audit/reconcile/session runbook và acceptance |
| Storage/platform | Không thấy app callsite; baseline exclude Storage; extension/default ACL mismatch đã biết | Dashboard inventory Storage/config, extensions/versions/dependencies, role-scoped default ACL metadata |
| `your_table` | Artifact có table+sequence dependency; helper repo tham chiếu | Object owner/dependency/grant metadata và consumer/source inventory; giữ nguyên tới khi kết luận |
| Restore assurance | Owner nêu G2.1 full dump local restore; dump file tồn tại nhưng không mở; report/log chưa tìm thấy | G2.1 sanitized report: artifact fingerprint, restore exit status, PG versions, restored scope; xác nhận role/config/Storage/Edge recovery riêng |

**Kết luận G3.8: CHƯA SẴN SÀNG / CHƯA ĐỦ BẰNG CHỨNG cho bước cutover.** Packaging hiện tại có thể chạy năm candidate cũ trước; G3.7 chain chưa active. Docker dry-run, Edge/secret inventory, role-admin operational assurance, Storage/platform metadata và G2.1 restore report cần được cung cấp trước bước chuẩn bị tiếp theo. Dừng tại G3.8.

## 16. Giai đoạn 3.9 — packaging local gate và platform evidence

### Local rehearsal gate

- Docker daemon preflight `docker info` thất bại: Windows không có `dockerDesktopLinuxEngine` pipe. Theo yêu cầu, dừng rehearsal ngay; **không** tạo temporary workdir/container, không gọi `db reset`, `db push`, migration, repair/history, seed hay SQL; không thử target remote.
- CLI đúng phiên bản `3.4.0` đã đọc `db push --help` và `db reset --help`: cả hai mặc định local, có thể nhắm remote bằng `--remote`; `db push` hỗ trợ `--dry-run` và `--skip-vault`. Không gọi lệnh thực thi. Vì daemon không chạy, G3.9 không xác minh `remotes=[]` trong workdir tạm, catalog/version rows hoặc repeat creation. G3.7 rehearsal bằng chứng trước đó vẫn PASS nhưng không thay thế lần rehearsal packaging mới.
- Hash/kích thước năm candidate cũ đối chiếu với mục G3.5/G3.7: không thay đổi. Hash chain G3.7 cũng giữ nguyên. Không file migration nào được move/copy/ghi đè trong G3.9.

### Packaging proposal và operator checklist

- Tạo proposal review riêng: `docs/audits/TASK-DB-04E_G3_9_CLI_PACKAGING_PROPOSAL.md`. Đề xuất copy năm candidate cũ nguyên byte sang archive **ngoài** `supabase/migrations/`, verify hash, sau đó trong một diff được review riêng mới thay active folder bằng năm migration G3.7. Không tổ chức file trong G3.9. Proposal yêu cầu fresh workdir không link/ref, config `remotes=[]`, `db reset --no-seed`, catalog/version verification và dry-run trước bất kỳ packaging approval nào.
- Tạo checklist điền bởi Owner/operator: `docs/audits/TASK-DB-04E_G3_9_PLATFORM_EVIDENCE_CHECKLIST.md`. Có ba bảng riêng theo slug `parse-intent`, `query-stock`, `create-draft-order`, các trường deployed/source hash/JWT/callers/quyền DB-RPC-Storage/secret names present-absent/rotation owner; không yêu cầu secret value. Checklist kèm inventory service-role/role-admin/Storage/`your_table`/G2.1.

### Extension và default-privilege metadata

- `catalog_metadata.json` Production có năm extension: `pg_stat_statements` 1.11 (`extensions`), `pgcrypto` 1.3 (`extensions`), `uuid-ossp` 1.1 (`extensions`), `plpgsql` 1.0 (`pg_catalog`, core) và `supabase_vault` 0.3.1 (`vault`). Tất cả extension-owned/core; không phải app migration object. G3.7 local ghi nhận vault 0.3.2, trong khi vault schema không có trong baseline. Các extension còn lại chưa có local version-by-version comparator được lưu; checklist yêu cầu operator hoàn thiện metadata-only parity.
- Production có 180 raw default-ACL rows, được checklist phân nhóm thành 45 khóa `(owner/schema/object type/grantee)`, kèm privileges, grantable và số ACL entries. Các owner `supabase_auth_admin`/`supabase_admin` được phân loại platform-managed; `public/postgres` là app migration principal cần review. G3.7 đã ghi nhận 96 local-vs-Production entries khác nhau nhưng không lưu local per-entry comparator; vì vậy checklist ghi rõ Production expected-side matrix, không giả là đã xác định từng delta. Cần local metadata comparator trước khi đóng blocker.

### G2.1 evidence, scope và blockers

- Owner xác nhận trong yêu cầu G3.9 rằng full PostgreSQL dump G2.1 đã restore thành công trên local; ghi nhận đây là **evidence được cung cấp trong hội thoại**, không phải lần restore lại hay verification độc lập của G3.9. Không mở/hash/restore dump data. G3.7 schema-only baseline restore là bằng chứng khác.
- Full PostgreSQL dump không chứng minh khả năng khôi phục service/Dashboard config, cluster-global roles/passwords, Edge source/secrets/deployments, external consumers hoặc Storage object bytes. Không tạo thêm Production dump.
- Static checks: Supabase CLI 3.4.0/version/help PASS; Docker preflight BLOCKED; không có DB rehearsal. Các báo cáo/proposal/checklist được rà soát bằng `git diff --check` và whitespace scan. Không chạy code tests vì lượt này chỉ thêm hồ sơ review.
- Blockers chưa đóng: local packaging rehearsal (Docker); deployed Edge/service-role inventory; role-admin operational runbook, key rotation and session policy; Storage scope; `your_table` owner/dependency/callers; extension versions; per-entry local default-ACL comparison; không có migration promotion/adoption.
- Không Production connection/write, dashboard change, secret/URL/record/Auth PII/dump-data access, migration/history/repair operation, commit hoặc push.

**Kết luận G3.9: CHƯA ĐỦ BẰNG CHỨNG CHO BƯỚC CUTOVER.** Rehearsal mới bị dừng đúng gate do Docker daemon không chạy. Bước kế tiếp là khởi động Docker Desktop, sau đó tạo workdir Supabase mới, xác minh no-link/ref trước mọi local reset, và rehearsal duy nhất trên DB/container do task tạo; song song Owner/operator điền checklist platform. Dừng sau G3.9.

### 16.1. G3.9 tiếp tục — local CLI packaging rehearsal

- Docker preflight lần tiếp tục: `docker info` PASS, Engine `29.9.3`. Supabase CLI pin ad hoc `3.4.0`; đọc help đúng phiên bản cho `start`, `db start`, `db reset`, `migration up`, `migration list`, `stop`. `migration up` ghi rõ local by default và chỉ nhắm remote khi có `--remote`; lượt này không dùng `--remote`, `db push`, link hoặc project ref.
- Tạo các workdir ngoài repo với project ID tổng hợp. Workdir trước mỗi lần áp dụng có đúng năm file G3.7 theo thứ tự `20261128100000`…`20261128104000`; `config validate` PASS, seed tắt, không tồn tại `supabase/.temp/project-ref`. Manifest SHA-256 được ghi trước khi chạy. Năm hash khớp source G3.7 sau chạy; năm candidate cũ tại `supabase/migrations/` vẫn đủ năm file và hash không đổi (đối chiếu mục 12).
- `supabase start`/`db start` ban đầu chạy migrations quá sớm và dừng tại preflight yêu cầu role backend tổng hợp. Một `db reset --no-seed` cục bộ sau đó cũng dừng ở prerequisite này vì reset tái tạo DB và role provision ngoài luồng không còn. Không có Production target. Cách rehearsal đạt được: tạo DB Supabase local mới với `[db.migrations].enabled = false`; kiểm tra project/container/volume qua Docker labels; tạo `wms_backend` local với LOGIN và không có elevated role flags; bật migrations rồi chạy `supabase migration up` mặc định local. Đây là bootstrap prerequisite có chủ đích, không sửa migration candidate.
- Hai workdir/database mới độc lập chạy `migration up` thành công. `migration list` và `supabase_migrations.schema_migrations` đều chỉ ra đúng năm version theo thứ tự lexical; catalog hai lần bằng nhau: public tables 12, columns 100, constraints 62, indexes 28, sequences 0, routines 4, user triggers 9, forced-RLS tables 12, policies 40, table-privilege rows 110 và routine-privilege rows 4. PostgreSQL server `17.12`. Kết quả version set khớp clean-platform chain G3.7 đã ghi ở mục 14; các catalog counts lặp lại giống nhau giữa hai lần tạo mới.
- Kết luận packaging giới hạn: rehearsal chứng minh Supabase CLI 3.4.0 chọn/applies đúng năm file khi chúng là toàn bộ nội dung `supabase/migrations/` của workdir local cô lập. Nó **không** chứng minh repo hiện tại sẽ chọn chain này: năm candidate cũ vẫn ở active `supabase/migrations/`, còn G3.7 đang ở `backend/sql/task_db_04e/canonical_chain_g37/`. Không có packaging diff hoặc thay đổi file migration/config trong lượt này.
- Supabase migration history lưu version/statements/name nhưng không checksum SHA-256; do đó hash assurance là manifest file độc lập, không phải checksum do CLI lưu. `db reset` không hoàn thành thành công vì bootstrap role bị loại khi reset; luồng `migration up` trên hai DB mới đã đạt. Không thực hiện seed, CP5 integration tests, `db push`, hay history repair trong lượt này.
- Trước cleanup, từng container và volume được đối chiếu chính xác với synthetic project label của lượt rehearsal. `supabase stop --project-id … --no-backup --workdir …` chỉ chạy cho ba project do lượt này tạo; xác minh hậu cleanup cho thấy cả container và volume của cả ba project không còn. Container `dev-postgres` và các volume có trước không bị động tới.
- Phạm vi không đổi: không kết nối/ghi Production, không Dashboard change, không dùng records/Auth PII/secrets, không sửa candidate cũ, không commit/push.

**Blockers external tiếp tục mở:** Edge Functions/deployed `service_role` consumers và secret-presence inventory; role-admin allowlist/custodian/rotation/session invalidation/runbook; Storage scope/config/bytes; owner/dependencies/callers của `public.your_table`; extension version parity và per-entry default-ACL diff; G2.1 restore report đã scrub; packaging proposal cần review và phê duyệt riêng trước khi sắp xếp active migrations. Bằng chứng local không đóng các blocker platform này.

**Kết luận G3.9 sau rehearsal: CHƯA ĐỦ BẰNG CHỨNG CHO BƯỚC CUTOVER.** CLI local packaging trên chain cô lập đạt về version ordering và repeatability; packaging của repo hiện tại chưa đổi, các blocker external vẫn còn. Không có thay đổi Production; dừng sau G3.9.

## 17. Giai đoạn 3.10 — packaging trong repo và local CLI rehearsal

### Packaging và integrity

- Trước thay đổi, `git status --short` ghi nhận nhiều file modified/untracked từ các giai đoạn trước; tất cả được giữ nguyên. Đọc `AGENTS.md`, `docs/system-architecture.md`, `docs/code-standards.md`, kế hoạch này, năm candidate active cũ, năm file G3.7, Supabase config/ignore và CP5 local test harness. Reference scan chỉ thấy candidate names trong chính migration/comment và các audit/contract docs; không thấy runtime import/callsite phụ thuộc đường dẫn file SQL.
- Năm candidate `20261113` được **move**, không sửa nội dung, sang `supabase/candidate_archive/task_db_04e/`; SHA-256 trước/sau bằng nhau: `37571733…4772B9`, `603955A0…A96BF`, `F639EBF2…C2CAA`, `D7983B36…BD8DC3`, `CF5AE73B…99DBFC`. Manifest đầy đủ SHA-256 đặt trong `SHA256SUMS.txt`; `README.md` ánh xạ từng candidate sang version G3.7 và ghi lý do supersede. Archive nêu rõ đây là candidates chưa chứng minh applied, không phải migration history.
- Năm file G3.7 được copy vào `supabase/migrations/` theo đúng version `20261128100000`–`20261128104000`; SHA-256 mỗi file khớp source/manifest G3.7: `B3466BF0…A425A`, `B8E03C67…CE2D6`, `7AE7EB5E…A64ECEF`, `1C64C02F…A80194`, `BF0FBA6B…D398AD5CA`. Active path chứa đúng năm file canonical; không còn hai chain cùng hoạt động. Nguồn G3.7 trong `backend/sql/task_db_04e/canonical_chain_g37/` được giữ nguyên. `supabase/config.toml` và `.gitignore` không sửa.
- Candidate mapping: old ledger → app baseline + additive CP5; old global idempotency → scoped idempotency contract; standalone `approved_by` → additive/state contract; immediate inventory checks → NOT VALID + validation gate; client-readable ledger policies → least-privilege authz cutover. Nội dung chi tiết ở archive README.

### Local CLI và CP5 evidence

- Supabase CLI `3.4.0`; Docker Engine `29.9.3`; local workdir ngoài repo có project ID tổng hợp, `config validate` PASS, migrations tắt lúc bootstrap, không có `.temp/project-ref`/linked ref, chỉ năm file canonical với SHA-256 lưu trước apply. CLI help xác nhận `migration up` và `db push` local by default, remote cần `--remote`; rehearsal không dùng `--remote`.
- `supabase db start` chạy thành công trên database local mới; server PostgreSQL `17.12`. Bootstrap role `wms_backend` bằng role local `LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS`, không password/secret. Không chạy `db reset`: trải nghiệm G3.9 cho thấy reset loại bỏ bootstrap role trước preflight; database này là fresh project mới và chain được áp dụng bằng `supabase migration up` local sau bootstrap.
- CLI migration apply PASS. `migration list` và `supabase_migrations.schema_migrations` cho đúng năm version theo thứ tự; history columns là `version, statements, name`, không có SHA-256 checksum. Catalog chỉ đọc metadata sau apply: 12 public tables, 100 columns, 62 constraints, 28 indexes, 0 sequences, 4 routines, 9 user triggers, 12 forced-RLS tables, 40 policies, 110 table-privilege rows và 4 routine-grant rows. Khớp catalog counts của hai lần G3.9 local rehearsal.
- CP5 Prisma adapter suite thật trên DB này: **11/11 PASS**, bao gồm order confirm/ledger/idempotency/rollback/concurrency/reservation, RLS/grants/RPC, stale role claim và CHECK. Chỉ dùng synthetic test fixtures; sau suite không đọc/hiển thị rows. Test target yêu cầu login cho role `authenticated`; để test client giả lập trên Supabase local, chỉ container tạm được bật `LOGIN` và thêm HBA trust rule cho gateway Docker project. Bootstrap/test config không ghi vào repo và container không phải Production. Một lần test đầu gặp local-auth mismatch, lần tiếp theo fail role preflight; sau khi cấu hình fixture role phù hợp, suite cuối đạt 11/11.
- Sau test, lệnh xác minh Docker không tìm thấy container dự kiến. Do guard script PowerShell tiếp tục sau lỗi thay vì dừng, `supabase db push --dry-run --workdir <temporary-workdir>` vẫn được gọi với config local/no-link và **không** có `--remote`; CLI trả exit 1. Lệnh chỉ là `--dry-run`, không apply migration. Tuân thủ dừng tại lỗi đầu tiên từ đây: không retry/start/reset/cleanup hay gọi thêm lệnh Docker/CLI; volume cleanup không xác minh được. Không nhắm tới `dev-postgres`, không gọi `db push` remote.
- Vì CLI dry-run fail/chưa tạo được kết quả, bằng chứng chọn thứ tự dựa trên `migration up` thực tế và history/catalog. Local workflow chứng minh đúng active path trong workdir post-packaging, không phải deployment approval. Hash candidate archive và chain được kiểm lại; không history repair.

### Blockers và kết luận

- External blockers không đổi: deployed Edge Functions/`service_role` consumers; role-admin allowlist, custodian, rotation, revoke/session invalidation và operational runbook; Storage schema/config/bytes; owner/dependency/callers `public.your_table`; extension version parity và per-entry default privilege diff; restore scope/service configuration/global roles/Storage/Edge evidence; Owner/platform review packaging. Full dump G2.1 restore evidence vẫn là thông tin Owner cung cấp, chưa xác minh độc lập trong lượt này.
- Không Production connection/write, migration/seed/DDL/DML/history operation, project link, remote push, commit hoặc push. G3.9 audit trail giữ nguyên; mục này chỉ bổ sung kết quả G3.10.

**Kết luận G3.10: CHƯA SẴN SÀNG CHO CUTOVER.** Packaging trong repo đã tổ chức active path và rehearsal `migration up` + CP5 đạt; `db push --dry-run` và container cleanup chưa xác minh do Docker/CLI container-missing error, còn các blocker external ở trên. Dừng sau G3.10.

## 18. Giai đoạn 3.11 — cleanup rehearsal và hồ sơ platform

### Cleanup inventory

- Bắt đầu bằng `git status --short`; giữ nguyên toàn bộ modified/untracked files trước đó. Đọc kế hoạch hiện tại, archive README và checklist platform G3.9.
- Workdir tạm G3.10 còn file config và có synthetic `project_id` `smartwms-g310-0522da81`. Docker chỉ dùng để liệt kê: filter độc lập theo `com.docker.compose.project`, `com.supabase.cli.project` và tên chính xác `supabase_db_smartwms-g310-0522da81` cho container/volume.
- Kết quả mỗi filter: 0 container và 0 volume. Không có labels để inspect vì không có resource. Workdir config vẫn khớp project ID tổng hợp. Không thực hiện stop/remove vì không có resource mang ownership xác định; do đó không đụng `dev-postgres` hoặc bất kỳ resource có trước/không rõ owner. Cleanup status: **đã vắng mặt khi kiểm kê; không có deletion trong G3.11**.
- Không chạy lại `supabase db push --dry-run`: lần G3.10 trả exit 1 sau khi Docker không tìm thấy container; workdir không có link/project-ref và lệnh đã được gọi không có `--remote`, ở chế độ `--dry-run`; không áp dụng migration. Không lặp SQL, migration, reset, seed, DDL/DML hay history operation.

### Fail-fast runbook và role boundary

- Runbook mới: `docs/audits/TASK-DB-04E_G3_11_LOCAL_REHEARSAL_RUNBOOK.md`. PowerShell bắt buộc `$ErrorActionPreference='Stop'`, kiểm `$LASTEXITCODE` ngay sau từng native command, xác minh workdir project ID cùng exact container/volume name và labels trước cleanup, dừng hoàn toàn nếu thiếu/mismatch/ambiguous; không wildcard/prune/`stop --all`/unconditional `finally`. Chỉ stop exact container và remove exact volume sau khi ownership checks đều đạt.
- Runbook ghi rõ role `wms_backend` passwordless, `authenticated` LOGIN fixture và HBA trust rule thuộc container rehearsal local; không chuyển sang Production. Production role credential phải được operator cấp/rotate qua secret manager và policy được Owner duyệt.

### Owner/platform evidence collection

- Checklist mới: `docs/audits/TASK-DB-04E_G3_11_OWNER_PLATFORM_CHECKLIST.md`. Các mục yêu cầu sanitized evidence cho Edge slugs/deployed source/JWT/callers/DB-RPC-Storage permissions; secret names và presence only/custodian/rotation; role-admin allowlist/audit failures/session policy; Storage schema/config/buckets/consumers/object-byte restore; `public.your_table` owner/purpose/consumers/dependencies; extension/default ACL delta per owner-role/schema/object type/grantee/privileges/grant-option; và Owner-provided G2.1 full PostgreSQL restore report.
- G2.1 full PostgreSQL dump restore thành công local vẫn là xác nhận của Owner trong hội thoại, chưa được xác minh độc lập. Yêu cầu evidence report đã scrub (fingerprint, versions, exit status, scope). Tách riêng các nội dung dump DB không chứng minh: Supabase service configuration, global roles/passwords, Edge code/deployments/secrets, Storage configuration và object bytes. Không mở/đọc dump.

**Blockers cần Owner/platform operator:** deployed Edge Functions và service-role consumers/secrets inventory; role-admin operator/allowlist/revoke-session/audit handling; Storage consumers và object-byte restore scope; owner/source/dependency/callers của `your_table`; extension parity và per-entry default-privilege explanation; G2.1 sanitized restore report cùng service-level restore evidence. Checklist mới là yêu cầu thu thập, chưa có dữ liệu Owner cung cấp.

**Kết luận G3.11: CHƯA SẴN SÀNG CHO CUTOVER.** Docker inventory xác nhận không còn container/volume mang label hoặc exact name của G3.10; không resource nào bị xóa. Các blocker platform vẫn mở; dừng sau G3.11.

## 19. Giai đoạn 3.12 — MVP local gates và platform evidence

### Guard, active migration packaging và rehearsal local

- Bắt đầu bằng `git status --short`; giữ nguyên toàn bộ modified/untracked files có trước. Rehearsal tạo workdir ngoài repo `%TEMP%\smartwms-g312-rehearsal-3bd45886`, project ID tổng hợp `smartwms-g312-3bd45886`; không có link/project ref. Trước thao tác DB kiểm tra workdir config, project ID, container và volume labels/name; guard đạt. Không tác động `dev-postgres`/resource không thuộc project.
- Active `supabase/migrations/` trong repo chứa đúng năm G3.7 version `20261128100000`–`20261128104000`; archive candidate cũ vẫn giữ nguyên. Năm SHA-256 của migration rehearsal trước apply và sau đó khớp các hash repo: `B3466BF00C8F2930241F97943F1FA478F6FA889E0AD09500BA15562FCE2A425A`, `B8E03C674927260EDD3E510BC81E4410F74C3465D59A19BDC9C6A11764ECE2D6`, `7AE7EB5E24B4EA8D32F19617B35683270AE10EDC5286B4F588F1BC0EFA64ECEF`, `1C64C02FD8B50190616C1DA61AC585B8E6DE86E85A4482568A84AD9C7CA80194`, `BF0FBA6B3458A484EE4A78E49FE2C22FFB2048588625237DBBFD168D398AD5CA`. PostgreSQL local là 17.12; `schema_migrations` có đúng năm version theo thứ tự. Metadata assertions: 12 public tables, 100 columns, 62 constraints. Chứng minh Supabase CLI local nhìn thấy chain active trong workdir, không chứng minh adoption vào Production baseline.
- Role `wms_backend` được provision trước khi authz migration trong chính container local với LOGIN, NOSUPERUSER/NOCREATEDB/NOCREATEROLE/NOREPLICATION/NOBYPASSRLS. Authz migration preflight/grants/policies đạt apply; không có password/HBA trust trong migration. CP5 harness sau đó dùng fixtures login/HBA chỉ local container, network gateway cụ thể của project; đã chạy suite Prisma thật: **11/11 PASS**.
- Catalog/default ACL comparator lần đầu chạy sai cú pháp, lần thứ hai lỗi thứ tự cột; cả hai dừng trước khi có kết quả và không thay đổi DB. Lần truy vấn catalog thứ ba chạy thành công, chỉ SELECT metadata. Không sử dụng các lần lỗi như bằng chứng. Không kết nối Production trong G3.12.

### Grants, extensions và mismatch

- `20261128103000_cp5_authz_cutover.sql` yêu cầu role backend out-of-band. `wms_backend` có schema USAGE; SELECT trên các bảng cần cho CP5/order/auth; INSERT/UPDATE theo cột trên inventory/order/order items; INSERT ledger không có UPDATE/DELETE/TRUNCATE; scoped mutations cho idempotency và reservations; role registry/audit privileges theo chức năng. `authenticated` chỉ nhận app SELECT và self-profile fields/role-self insert check; không có anon app grants sau cutover. Backend role là trusted cross-row boundary nên Nest bắt buộc xác thực JWT, role, ownership/state; role này không được phát cho Flutter.
- Production extension metadata có `pg_stat_statements` 1.11, `pgcrypto` 1.3, `plpgsql` 1.0, `uuid-ossp` 1.1, `supabase_vault` 0.3.1. Local Supabase PG17.12 khớp bốn extension đầu; `supabase_vault` local 0.3.2 là version lệch. Các extension đều platform-owned; không đưa `CREATE EXTENSION`/upgrade cho chúng vào app migration. Schema-only baseline thiếu 51 extension-owned columns, 2 extension views và extension routines, nên catalog restore không xác minh đầy đủ service platform.
- So sánh exact tuple default ACL `(schema, owner/grantor, object type, grantee, privilege, grant option)` với metadata Production lưu ngoài repo: 180 Production rows, 321 local rows, 27 Production-only và 168 local-only. Chênh lệch tập trung platform schemas/owners (`storage`, `realtime`, `graphql`/`graphql_public`, `supabase_functions`, `auth`, `extensions`) cùng owner/grantee khác nhau; public defaults cũng khác. Đây là platform ACL mismatch, không được sao chép blanket vào app migrations. Owner/operator phải giải thích từng delta; checksum metadata vẫn ở artifact ngoài repo, không ghi row dump vào kế hoạch.

### MVP caller review

- **Auth:** Flutter Supabase Auth sign-up sau đó chỉ INSERT `id/full_name/phone_number` vào `profiles`; không gửi role. DB default STAFF và server-side current-role endpoint là authority. Nest xác minh Supabase access token; direct self-profile cannot set role through column grant. Test profile signup được cập nhật assertion loại role do client.
- **Inbound/outbound:** Flutter order workspace dùng Nest repository cho draft, review, cancellation, receive/ship confirmation. Legacy Supabase inbound/outbound write methods fail closed; inventory mutation contract nằm ở Nest/Prisma. Inventory overview/catalog MVP đọc Nest. Nest CP5 Prisma adapter chạy trên PostgreSQL cục bộ thật: **11/11 PASS** gồm command transaction, retry/idempotency, rollback, concurrency, state/constraint, RLS/grants/RPC/claim fixtures theo bộ test hiện có.
- **AI:** source có Edge invoke implementation cho `parse-intent`, `query-stock`, `create-draft-order`, nhưng provider đang trả `UnavailableAiRemoteDataSource`; không có call runtime từ provider MVP tới Edge. `/ai-chat` route/screen vẫn tồn tại và có thể gọi use case lỗi unavailable; do đó AI không hoạt động trong MVP, nhưng route visibility/product scope cần Owner quyết định. Deployed/legacy/external callers chưa được kiểm kê; không tắt/xóa Edge Functions.
- **Storage:** chỉ thấy constant `productImagesBucket`; không có callsite `storage.from`, upload/download trong Flutter MVP hoặc Nest source. Không xóa bucket/schema/objects. Dashboard/deployed consumer inventory và backup bytes chưa có nên platform scope còn mở.
- `public.your_table` và sequence không bị sửa/drop/rename. Owner/dependency/caller chưa xác định; giữ nguyên.

### Test và thay đổi G3.12

- `npm run test:local-db -- --reporter=dot` trên Supabase local PG17.12: **11/11 PASS** qua Prisma adapter thật. Role `authenticated` LOGIN + HBA trust cho Docker gateway chỉ là test fixture trong container task; tuyệt đối không chuyển sang Production.
- `npm test -- --reporter=dot` backend: **184/184 PASS, 33 files**.
- Flutter targeted tests: lần đầu **16/17 PASS, 1 FAIL** do async test dùng `expect(() => Future, throwsA(...))`, khiến operation không chạy trước `verify`. Đã sửa đúng test sang `await expectLater(Future, throwsA(...))`; rerun `flutter test --no-pub` ba file auth/order/workflow: **17/17 PASS**. Không chạy full analyze/build.
- Lệnh `git diff --check` PASS; chỉ cảnh báo line ending CRLF tương lai ở ba file đã modified trước đó, không chuẩn hóa/ghi lại chúng.
- Files chỉnh trong G3.12: `docs/audits/TASK-DB-04E_PHASE3_1_REMEDIATION_PLAN.md`, `docs/audits/TASK-DB-04E_G3_11_OWNER_PLATFORM_CHECKLIST.md`, `test/features/auth/data/datasources/auth_remote_datasource_test.dart`. Thay đổi test chỉ chờ Future đúng để thực thi assertion signup role-field đã có. Không thay migration/config; migration hashes giữ nguyên.

### Gates cập nhật

| Gate | Trạng thái | Bằng chứng / điều kiện còn lại |
|---|---|---|
| MVP-ready | **PARTIAL — chưa sign-off** | Core auth/inbound/lookup/CP5 Nest path có test local pass; AI source runtime provider disabled, nhưng route vẫn còn và ngoài-repo callers chưa xác minh. Operator phải xác nhận AI/Storage không nằm trong MVP và xác nhận deploy/callers ngoài repo. |
| Platform evidence complete | **BLOCKED** | Checklist Edge/service-role, role-admin operator/allowlist/session/audit, Storage consumers/config/bytes, `your_table` ownership/dependencies, extension/default ACL mismatch chưa có bằng chứng Owner/operator. |
| Migration adoption rehearsed | **PARTIAL** | Chain sạch chạy bằng CLI local trên baseline platform mới và catalog/history đúng. Chưa rehearse adoption trên Production schema-only baseline/history-absent; không marker/repair trên Production. |
| Backup/rollback ready | **BLOCKED** | G2.1 full PostgreSQL restore chỉ là xác nhận Owner trước đó, sanitized evidence chưa nộp/độc lập xác minh. Chưa chứng minh service configuration, global roles/passwords, Edge deployments/secrets, Storage config/object bytes và rollback acceptance. |

`wms_backend` Production bootstrap phải do operator qua privileged channel, xác minh không có elevated attributes, cấp credential riêng bằng phương thức interactive/secret-safe không để password trong SQL, shell history, argv hay logs; lưu secret ở secret manager, giới hạn chỉ Nest runtime, có rotation/revoke và pooler username check. Passwordless local role/HBA trust chỉ thuộc rehearsal.

**Kết luận G3.12: CHƯA SẴN SÀNG.** Bằng chứng local hỗ trợ tiến độ MVP nhưng platform evidence, AI route/scope, extension/default ACL parity, baseline adoption, restore/rollback và các consumer ngoài repo còn mở. Không kết nối Production, không chạy remote migration/history operation, không thay đổi Supabase, không commit/push. Dừng sau G3.12; không lập lệnh cutover.

## 20. Giai đoạn 3.13 — thu hẹp readiness theo phạm vi MVP Owner

### Phạm vi và nguyên tắc

- Owner giới hạn MVP vào auth, nhập kho, tra cứu tồn và xuất kho CP5 qua Nest. Flutter không ghi trực tiếp tồn/ledger. AI và Storage được hoãn; source hiện chưa dùng AI provider thật và không có Storage callsite, nhưng không tuyên bố hai tính năng đã hoàn tất. Không disable/drop Edge function hoặc bucket do chưa có bằng chứng deployed/caller.
- Một Owner được chỉ định sẽ là role operator duy nhất cho MVP. Client không thể nâng quyền; secret values chỉ nằm trong secret manager. Không ghi UUID/secret thật trong repo.
- `public.your_table` và sequence được gắn phân loại legacy/demo cho MVP; giữ nguyên, không drop/rename.
- ACL comparator chỉ bao gồm `public` app schema, role `postgres` là app migration owner trong default ACL, các API grantees và sáu bảng nghiệp vụ. Supabase-managed schemas/owners bị loại khỏi gate MVP; chỉ xử lý extension version drift khi app dependency được chứng minh.
- G2.1 full PostgreSQL dump restore local được chấp nhận là bằng chứng database-level theo báo cáo Owner trước đây. Không suy rộng thành full-project/service backup.

### Comparator offline app-owned ACL/grants

- Tạo `scripts/audits/compare-wms-app-acl.ps1` và chạy với saved `catalog_metadata.json` G3.6. Script chỉ parse JSON; không có DB client, URL hay network operation. Báo cáo kết quả ở `docs/audits/TASK-DB-04E_G3_13_APP_ACL_COMPARATOR.md`.
- Default ACL scope `public`, owner `postgres`, API grantees `PUBLIC/anon/authenticated/service_role/wms_backend`: có **36 entry** API-facing, **0 khớp** least-privilege target zero: table defaults 24 (8 quyền × anon/authenticated/service_role), function EXECUTE 3, sequence 9 (3 quyền × anon/authenticated/service_role). Grant option đều false. Canonical migration đã revoke table/function defaults, nhưng chưa revoke sequence defaults; thêm quyết định/sửa thiết kế và rehearsal sequence defaults trước khi gate migration cutover đạt.
- Existing grants trên sáu bảng MVP: **144 tuple** cho anon/authenticated/service_role. Target table-level có đúng 6 SELECT tuple cho authenticated; **6 khớp, 138 thừa** (anon 48, authenticated 42 privilege dư, service_role 48). `wms_backend` có 0 grant tuple trong metadata export; export không chứng minh role tồn tại. Canonical contract còn yêu cầu restricted backend grants. Saved export không có column-level privileges; profile self INSERT/UPDATE column grants phải được xác minh bằng metadata catalog tiếp theo trước khi adoption.
- Routine grants: **8 tuple lệch** — EXECUTE trên `confirm_outbound_order(uuid)` và `update_updated_at_column()` cho mỗi grantee PUBLIC/anon/authenticated/service_role; canonical target không cấp EXECUTE cho các grantee này. Giữ function, không drop. Không có routine body trong report.
- Loại khỏi gate: các role/schema/platform ACL ngoài `public`/owner app migration, gồm managed auth/storage/realtime/extensions/vault/graphql/supabase_functions. Metadata có 180 default ACL toàn platform; comparator không đòi local tổng thể khớp Production. `public.your_table`/sequence không nằm trong sáu bảng MVP; giữ nguyên, nhãn legacy/demo.
- Extension metadata: `supabase_vault` local 0.3.2 vs Production 0.3.1; platform-managed. Không có bằng chứng code MVP gọi Vault hoặc `uuid-ossp`; xử lý version drift chỉ khi operator xác nhận dependency/support requirement. Các extension không bị đưa vào app migrations.

### Phân loại blockers theo MVP

| Phân loại | Mục | Điều kiện đóng / xử lý |
|---|---|---|
| **Phải đóng trước MVP privilege cutover** | 138 broad table grant tuples, 8 routine EXECUTE tuples, 36 public default ACL tuples | Apply/rehearse least-privilege authz chain trên baseline đã đối chiếu; không làm thay đổi Production trong G3.13. |
| **Phải đóng trước MVP privilege cutover** | Default ACL sequence chưa có revoke trong canonical migration | Quyết định an toàn; bổ sung/rehearse nếu target là deny-by-default. Không có sequence MVP hiện tại không thay thế bằng chứng/default policy. |
| **Phải đóng trước MVP cutover** | Không có `wms_backend` grants được ghi trong saved metadata; profile column grants không có trong export | Operator xác nhận restricted role/credential chỉ cho Nest; thu catalog column grants; verify profile writes/default STAFF và role revoke/session behavior. |
| **Phải đóng trước MVP cutover** | Migration history Production vắng; canonical chain local sạch rehearsal nhưng adoption từ baseline hiện có chưa được chứng minh | Hash/fingerprint và toàn bộ app schema phải được đối chiếu; Owner/platform operator duyệt cách adoption/history. Không marker giả/repair trong G3.13. |
| **Phải đóng trước MVP cutover** | Rollback plan/current recovery point chưa được chứng minh | Ghi nhận bằng chứng G2.1 local database restore; Owner/operator chỉ định current database recovery point và phê duyệt restore/forward-recovery decision. Không yêu cầu chứng minh full-project backup cho MVP DB gate. |
| **Cần evidence Owner/platform manager** | Deployed Edge/callers/JWT và phụ thuộc service_role/bảng/RPC cũ | Trả lời ngắn cho từng slug và external callers; cần trước khi đổi grants/RPC nếu có dependency. Không disable function. |
| **Cần evidence Owner/platform manager** | Operator duy nhất, allowlist, secret names + present/absent, custodian/rotation/session revocation; credential `wms_backend` trong secret manager | Điền checklist G3.13; không cung cấp values. |
| **Có thể hoãn sang AI phase** | Source/deployment/completion của AI Edge functions và AI UX | Không tuyên bố feature hoàn tất; vẫn kiểm callers trước permission cutover. |
| **Có thể hoãn sang Storage phase** | Storage schema/config/policy/object bytes và restore | Owner xác nhận không có MVP/deployed consumer; không thay bucket/object. Nếu chưa xác nhận external consumer thì không suy luận Storage đã unused. |
| **Ngoài MVP, duy trì** | `public.your_table` + sequence owner/caller | Gắn legacy/demo, giữ nguyên. Không drop/rename; phân loại owner/dependency sau. |
| **Ngoài gate khi không có dependency app** | `supabase_vault` version drift và managed-schema/default-ACL parity | Giữ platform-managed; chỉ xử lý khi dependency được xác nhận. Không yêu cầu aggregate ACL giống local Supabase. |

### Tiêu chí chấp nhận và trạng thái

| Gate | Tiêu chí | G3.13 status |
|---|---|---|
| Canonical migrations local | Năm migration active chạy clean trên Supabase CLI/PostgreSQL 17 với hashes/history/catalog khớp | **Đạt local**; adoption từ Production baseline/history-absent còn mở |
| CP5 integration | Real Prisma adapter PG17: transaction, rollback, retry/idempotency, concurrency, reservations, state/constraints, RLS/grants fixtures | **Đạt local 11/11** |
| Auth/role | Nest JWT verification; client không set role; default STAFF; one designated role operator; restricted `wms_backend`; stale JWT không giữ business authorization khi role bị revoke | **Code/test local đã có; operator evidence và Production role provisioning còn mở** |
| Database backup | G2.1 full PostgreSQL dump restore local được ghi nhận theo báo cáo trước | **Database-level evidence được Owner chấp nhận**; không bao gồm service config/global credentials/Edge/Storage bytes |
| Rollback plan | Named recovery point, restore/forward-recovery choice, operational owner và rehearsal/evidence được duyệt | **Chưa đạt** |
| App ACL cutover | Exact app-owned comparator, target grants đã rehearsal, column grants và sequence default disposition được chứng minh | **Chưa đạt; 138 table, 8 routine, 36 default ACL mismatches cùng metadata gap** |

Checklist đã được rút gọn bằng các câu hỏi Edge deployment/caller/JWT, operator role, secret names/presence, Storage usage và database recovery/rollback. Không yêu cầu mọi Supabase managed-schema ACL khớp local. Không có SQL/migration, kết nối Production, Dashboard change hoặc thao tác dữ liệu trong G3.13.

**Kết luận G3.13: MVP local engineering gates đạt một phần, nhưng chưa đủ điều kiện cho MVP Production cutover.** Các blocker Production thực sự còn lại là app-owned grants/default ACL/RPC, adoption/history từ baseline hiện trạng, role operator/credential evidence, column-level ACL capture, và database rollback decision. AI implementation và Storage restore có thể hoãn; Edge deployed/caller evidence vẫn cần trước khi thay quyền có thể ảnh hưởng consumer. Dừng sau G3.13.

## G3.14 — Least-privilege MVP draft and rehearsal

No Production connection, Dashboard change, migration, SQL, or data operation was performed. The G3.14 review-only ACL delta is `backend/sql/task_db_04e/mvp_acl_delta_g314/20261128105000_mvp_public_acl_delta_review.sql`; the offline comparator is `scripts/audits/compare-wms-app-acl.ps1`.

Source callsites show Flutter reads `profiles` directly and currently inserts a profile after Supabase Auth signup. To honor the G3.14 SELECT-only ACL target, the draft denies that INSERT and all other direct client writes; account signup will fail until a trusted backend/database provisioning path is implemented. Catalog/stock/reports/orders and inventory/order writes use Nest. The draft revokes PUBLIC/anon access on six MVP tables, reduces authenticated to profile SELECT only, clears client column ACLs, and keeps Nest's `wms_backend` boundary. It preserves all existing service_role table/default privileges and legacy RPC EXECUTE pending deployed caller evidence. This deliberately records a compatibility hold rather than claiming least privilege for unknown consumers.

Saved-catalog target: relation grants go from 144 to 49 tuples (remove 48 anon and 47 authenticated; retain authenticated profile SELECT and 48 service_role tuples); routine grants go from 8 to 5 (preserve four fail-closed RPC EXECUTEs and service_role timestamp helper; revoke three client/PUBLIC helper EXECUTEs); app-owner defaults go from 36 to 12 (revoke 24 observed anon/authenticated defaults (and PUBLIC if granted), preserve 12 service_role defaults). Column ACLs and role inventory were absent from the saved Production export and remain evidence gaps.

Local evidence: Supabase CLI 3.4.0 applied the five G3.7 migrations and G3.14 draft in the expected sixth position on isolated PostgreSQL 17. Updated draft rerun passed; injected failure rolled back. Version history matched all six versions. CP5 real-Prisma local PG suite passed 11/11; Nest suite passed 184/184; targeted Flutter tests passed 17/17. Five G3.7 migration hashes were unchanged. No claim is made about Production parity from local tests.

Blockers: (a) Edge/job/external consumer and JWT evidence is still missing, so keep service_role and RPC compatibility rights; (b) canonical G3.7 authz migration revokes service_role earlier in the chain, creating potential interruption before this delta restores rights; resolve order against exact baseline; (c) collect read-only Production column ACL and restricted `wms_backend` role evidence; (d) finish role-operator/secret-manager and recovery/rollback gates. Keep `public.your_table`/sequence and all managed schemas unchanged. AI/Storage remain deferred, not complete.

**G3.14 readiness:** draft is ready for technical review only. It is not authorized or ready for Production application or MVP privilege cutover.

G3.14 artifact fingerprints (SHA-256):
- G3.7 baseline: `B3466BF00C8F2930241F97943F1FA478F6FA889E0AD09500BA15562FCE2A425A`
- G3.7 CP5 additive: `B8E03C674927260EDD3E510BC81E4410F74C3465D59A19BDC9C6A11764ECE2D6`
- G3.7 state/constraints: `7AE7EB5E24B4EA8D32F19617B35683270AE10EDC5286B4F588F1BC0EFA64ECEF`
- G3.7 authz: `1C64C02FD8B50190616C1DA61AC585B8E6DE86E85A4482568A84AD9C7CA80194`
- G3.7 validation: `BF0FBA6B3458A484EE4A78E49FE2C22FFB2048588625237DBBFD168D398AD5CA`
- G3.14 ACL review delta: `E4C396084497C6BC7BA1C825320AB0807CD753D4FD50434C722042627D1B8914`
- Offline comparator: `3E8148E1F68ADE1BB6EB4536917AB19F7A2FE5C218392D58F08689F673201EAB`

The temporary local Supabase project was stopped using its exact project/workdir identity; post-cleanup Docker inventory found zero containers and zero volumes carrying the G3.14 project label. No unrelated container/volume was touched.

G3.14 final verification addendum: the updated migration including owner preflights was copied into the isolated workdir; Supabase CLI 3.4.0 local `migration up` applied the six ordered versions (five G3.7 plus the review delta). Saved catalog relation grants do not carry table-owner data, while routine owner metadata says `postgres`; draft preflight enforces this owner for scoped objects. The final PostgreSQL 17 real-Prisma CP5 suite again passed 11/11. Updated draft rerun and injected-failure rollback passed. The exact final artifact SHA-256 values are listed above; five G3.7 hashes remain unchanged.

Cleanup: `supabase stop --project-id smartwms-g314b-5c812e47 --no-backup --workdir <isolated G3.14 workdir>` stopped only containers and volumes with matching workdir/project labels; post-check found zero resources for that project. No Production endpoint was used.


**G3.14 app-impact blocker:** Flutter sign-up currently INSERTs profiles directly. The strict SELECT-only ACL delta denies that write; implementation/rehearsal of trusted profile provisioning (and an end-to-end signup test) must precede MVP cutover. This is intentionally not papered over with a client grant.

G3.14 profile provisioning impact: the ACL target now keeps authenticated `SELECT` on `profiles` only. The current Flutter signup still performs a direct profile INSERT, which the draft intentionally denies. Treat trusted signup/profile provisioning and an end-to-end local signup test as a pre-cutover blocker. No client INSERT/UPDATE column exceptions remain in the final draft.

## G3.15 — Signup provisioning and Auth/ACL rehearsal

All work was repo/local-only. Production was not contacted and existing service_role/RPC rights were not changed.

### Design and code changes

- Added review migration `backend/sql/task_db_04e/mvp_signup_g315/20261128106000_auth_signup_role_provisioning_review.sql` after the G3.14 ACL delta. It changes the G3.7 role registry to record all three roles. `assignment_source=SYSTEM_SIGNUP` with nullable `granted_by` identifies system-assigned STAFF; Admin changes, including revocation to STAFF, keep `assignment_source=ADMIN` and the actor UUID. Existing MANAGER/ADMIN rows are backfilled as ADMIN-source by the default.
- The `AFTER INSERT auth.users` trigger creates `public.profiles` and a single STAFF `public.trusted_user_roles` row in the Auth transaction. It reads only string `full_name` and `phone_number` metadata, applies length limits, and ignores role fields. `SECURITY DEFINER`, empty pinned `search_path`, qualified app objects, postgres ownership, and no EXECUTE for PUBLIC/API roles are preflighted/rehearsed. Any trigger error aborts user creation.
- Flutter signup now sends only allowed display metadata and never inserts into `profiles`. A response without a session becomes `AuthConfirmationPending`; the UI tells the user to confirm email and returns to login. With a session, it reads profile data and asks Nest for the live role. Errors continue through the existing typed failure/UI path.
- Nest role provisioning now upserts an explicit STAFF row when an Admin revokes an elevated role; it no longer deletes the row. Prisma records nullable `grantedBy` and `assignmentSource`.

### Local rehearsal evidence

- Supabase CLI **3.4.0** started isolated project `smartwms-g315-local-7c812e46` with local Auth email confirmation enabled. Seven ordered migrations (five G3.7, G3.14 ACL delta, G3.15 signup provisioning) applied on PostgreSQL 17.12; local history matched versions `20261128100000` through `20261128106000`. Workdir had no linked project/ref.
- Auth API signup used a synthetic user with `full_name`, `phone_number`, and malicious `role`/`wms_role` metadata. Exactly one profile and one registry row resulted; both roles were STAFF, profile fields matched the allowlist, `granted_by` was null and source was SYSTEM_SIGNUP. Local catalog assertions confirmed SECURITY DEFINER, postgres owner, empty search path, attached trigger, and no EXECUTE for anon/authenticated/service_role.
- Repeated signup and local email-confirmation update/sign-in left one profile/assignment. A local test-only trigger forced role provisioning to fail; the signup failed and counts for synthetic `auth.users`, profile and role rows all remained zero, proving transaction rollback.
- `GET /api/v1/auth/me/role` returned STAFF via the real Nest controller/guard and DatabaseBackedPrincipalProvider querying the local registry. The test supplied an actual local Auth token to the route but stubbed cryptographic JWT verification (the existing JWT verifier is covered by separate unit tests); this proves endpoint-to-live-registry behavior, not local JWKS verification.
- Local real-Prisma PostgreSQL suite: **12/12** (CP5 plus signup/Auth end-to-end). Nest unit suite: **185/185**, Nest build passed. Flutter auth datasource: **2/2**, `flutter analyze` clean, full `flutter test --no-pub` passed **154/154**, and `dart run build_runner build` completed. `prisma validate` and client generation passed.
- The RLS integration fixture was updated to promote the trigger-created STAFF row to MANAGER instead of inserting a duplicate row.

### ACL order and remaining gate

The full production migration chain still cannot satisfy “do not revoke service_role before callers are verified”: G3.7 version `20261128103000_cp5_authz_cutover.sql` revokes existing service_role/RPC privileges before G3.14 can restore the service_role compatibility hold. Reordering only the two new drafts does not remove that committed intermediate gap. Preserve the G3.7 bytes, keep the external Edge/job inventory blocker, and do not run this chain on Production until caller evidence exists and a reviewed canonical ordering/superseding chain has no interruption window. The draft migration order in the local rehearsal is therefore not Production cutover approval.

Additional open gates remain: Production migration-history/adoption comparison; read-only table-owner, column ACL and `wms_backend` evidence; external Edge caller/JWT evidence; designated role-operator/secret-manager policy; database recovery point and approved rollback. Signup implementation and trigger semantics passed locally but have not been applied or verified on Production.

G3.15 migration SHA-256: `9B96024B50C2F9D15208D5624BB857DC449808E84B8E3BFC0AA816FB66A24D7D`. G3.7 canonical file hashes remained unchanged. Local Supabase containers/volumes were stopped and removed only after matching the exact G3.15 project/workdir labels; the post-cleanup inventory was empty.

**G3.15 conclusion:** signup/profile assignment is rehearsed locally and the Flutter direct profile write is removed. Technical draft review can proceed, but production cutover remains blocked by ACL continuity and platform/adoption evidence. No Production work was performed.

## G3.16 — ACL continuity and real local JWT verification

All work remained in the repository and an isolated local Supabase project. No Production connection, dashboard change, remote SQL, or remote migration was used.

### Migration redesign and rights matrix

The detailed per-version grant/RPC comparison and principal matrix are in [G3.16 ACL migration matrix](TASK-DB-04E_G3_16_ACL_MIGRATION_MATRIX.md). Findings:

- G3.7 `20261128103000_cp5_authz_cutover.sql` revokes service_role table/default ACLs and RPC EXECUTE at its own commit. G3.14 `20261128105000` later restores service_role and legacy RPC EXECUTE, so the later restoration cannot remove the intermediate gap.
- G3.7 `20261128102000` changes the legacy RPC body to fail closed while leaving EXECUTE grants. Thus grants alone do not preserve old consumer behavior.
- Kept all G3.7, G3.14, and G3.15 source candidates unchanged. Added review-only `backend/sql/task_db_04e/canonical_chain_g316/`: six versions for baseline, additive schema, state constraints, compatibility handoff, constraint validation, signup provisioning. The G3.16 state copy retains the old RPC body until the final gate; its compatibility ACL version adds restricted wms_backend privileges/policies only and does not revoke any existing anon/authenticated/service_role/RPC/default ACL. The gated `20261128107000` migration is outside active CLI path/history.
- The final gated transaction swaps the legacy RPC to its fail-closed body and revokes its EXECUTE, trigger-helper EXECUTE, broad app table/column/default ACLs and legacy authenticated policies atomically. It preserves authenticated self-profile SELECT and wms_backend's CP5 grants. A missing gate fails closed; GUC identifiers are not proof of evidence and cannot replace signed-off operator/Owner review.
- During the compatibility phase, existing anon/authenticated/service_role rights remain temporarily held, and the old RPC remains unsafe/callable. Therefore the compatibility chain itself must not be deployed until all callers are verified and moved to Nest. The final hardening version must not be applied until Edge/job/external inventory and Owner approval are complete.

### Local rehearsal evidence

- Docker was running. Used Supabase CLI **3.4.0**, an unlinked synthetic workdir/project, and local PostgreSQL **17**. Applied six versions with local `migration up`; migration history listed the same six versions. Catalog snapshots after baseline and each compatibility migration preserved anon/authenticated/service_role legacy table grants and RPC EXECUTE; the only intermediate privilege addition was the reviewed wms_backend grant/policy set.
- A fresh `db reset --no-seed` first exposed that `wms_backend` must exist before version `03000`; a local-only temporary `supabase/roles.sql` bootstrapped restricted roles before migrations, after which reset passed. No password or trust rule was added to a repo migration. Test-only host credential setup stayed in the disposable local DB.
- Conditional migration without evidence settings failed before ACL changes. An injected failure after its statements rolled the transaction back with ACL/RPC snapshots unchanged. With synthetic local-only gate IDs, the final hardening applied; 15/15 catalog checks passed for minimum app ACL, service_role cutback, trigger helper EXECUTE revocation, disabled legacy RPC, retained profile read, and retained wms_backend ledger insert.
- Real Supabase Auth local ES256 token was verified through the actual local JWKS endpoint by Nest's `SupabasePrincipalProvider`. Valid token plus live database role lookup returned STAFF through `/auth/me/role`; invalid signature, incorrect issuer, incorrect audience, and expired token were rejected. No verifier stub or Production token was used.
- PostgreSQL CP5/Auth signup/JWT integration: **12/12**. Nest unit tests **185/185**, build passed. Flutter auth tests **2/2**, `flutter analyze` clean. The local Supabase stack was recreated with a rotated local signing key after the CLI initially emitted generated local-only auth keys; subsequent outputs were captured without printing them.

### Remaining blockers and readiness

1. Deployed Edge Functions/jobs/external caller inventory and JWT/capability evidence remain missing. Preserve all existing app-owned `service_role`, legacy RPC, anon, and authenticated compatibility rights until the inventory resolves dependencies.
2. No safe migration can both retain legacy RPC behavior and guarantee its CP5 ledger/idempotency safety. Move every external caller to Nest before the gated migration disables its body and EXECUTE.
3. Production role/bootstrap and credential delivery for `wms_backend`, Owner approval/role operator, migration history/adoption from current baseline, exact column ACL comparison, and rollback/restore approval remain unverified.
4. G3.16 only exercised a fresh local baseline. It did not rehearse Production adoption, create a migration history marker, or authorize any Production step.

**G3.16 conclusion:** local design and rehearsal evidence is ready for technical review; Production cutover is **not ready**. Keep existing compatibility rights for now. Only the gated `20261128107000` hardening migration may revoke them, after deployed consumers are verified and migrated, the Owner approves, and adoption/rollback evidence is reviewed.

## Owner Dashboard and repository evidence update — 2026-11-29

The Owner reports from the Supabase Dashboard that no Edge Function is currently deployed, no Custom Edge Function secrets exist, and only Supabase Default secrets are present; those Default secrets were not changed. This is an Owner-provided status statement, not an independently captured Dashboard artifact. It closes the deployed-Edge-function sub-blocker for the reported time, but does not establish the state of any Nest host, workflow, cron/job, webhook, direct PostgREST/RPC caller, or other external service.

### Repo/config/docs consumer scan

- The only checked-in workflow found is `.github/workflows/flutter-ci.yml`. It creates a synthetic test `.env` with `SUPABASE_URL` and `SUPABASE_ANON_KEY`; it neither injects a service-role key nor deploys the Nest backend.
- No checked-in backend hosting manifest (Dockerfile/Compose/platform config), backend deploy workflow, cron/scheduler integration, or queue worker was found. `backend/package.json` includes generic `start:prod` and `deploy` scripts, which do not identify a host or show that the service is deployed.
- `backend/src/auth/role-provisioning.service.ts` is the only in-repo runtime use found for `SUPABASE_SERVICE_ROLE_KEY`: when `setRole` is called it sends the key to Supabase Auth Admin to mirror server-controlled role metadata. This is a possible privileged Nest consumer, but its deployment status is **unverified**. `backend/.env.example` documents the identifier only; actual `.env` values were excluded from inspection. The checked-in CP5 contract uses restricted `wms_backend` for application SQL, and no service-role database URL identifier was found in checked-in source/config/docs. The deployed `DATABASE_URL` principal remains **unverified**.
- The Owner has designated the **Owner as the sole MVP role operator**. Configure any required Nest Auth Admin/service-role credential only in the hosting platform's secret manager when the backend is deployed. No actual identity UUID or credential value is recorded here.

### Blockers before ACL hardening review

1. Confirm whether/where Nest is deployed, with sanitized host/project, immutable source/version, and enabled runtime consumers. If it is not deployed, obtain Owner/platform evidence for that status. The repository alone cannot establish it.
2. Inventory hosting cron/jobs, external workflows, webhooks and direct DB/RPC clients outside this repo; verify whether any depend on `service_role` table rights or `confirm_outbound_order(uuid)`. No consumer may be assumed absent based on the Edge Dashboard status.
3. If Nest is deployed, confirm that the Auth Admin role-mirroring call is the only `SUPABASE_SERVICE_ROLE_KEY` use and record secret name/present status/custodian/rotation owner only. Keep the value in the hosting secret manager; never send it in chat or commit it.
4. Record Owner approval and complete the full consumer inventory before considering `20261128107000_app_acl_and_legacy_rpc_hardening_review.sql`. The G3.16 hardening gate remains blocked meanwhile; do not revoke grants or apply migrations as part of this update.

**Readiness update:** deployed Edge Functions and custom Edge secrets are reported absent; default Supabase secrets remain unchanged. The broader service-role/RPC consumer inventory is still **unverified**, especially Nest hosting and consumers outside the repo. Existing compatibility grants remain held. No Production connection, Dashboard change, migration, grant change, or secret-value inspection was performed.

### PR #21 migration-path review — 2026-11-29

- The active `supabase/migrations/` path now matches G3.16 versions `20261128100000`, `010000`, `020000`, `030000`, `040000`, and G3.15 signup `060000`, in CLI filename order. G3.7 state/authz files removed from the active path are preserved as `supabase/candidate_archive/task_db_04e/*_g37.sql`; source candidates remain in `backend/sql/`.
- G3.14 remains a draft outside the active path because its preflight requires a fail-closed RPC while G3.16 compatibility intentionally retains the baseline RPC. The `070000` hardening candidate remains outside the active path pending operator evidence and approval. `supabase/roles.sql` creates or validates the restricted `wms_backend` before migrations and contains no credential or HBA rule.
- Rehearsed using Supabase CLI 3.4.0 against a fresh local PostgreSQL 17 database with `db reset --no-seed --version` at every active migration. History matched each stopping version. At every point service_role UPDATE on inventory and EXECUTE on the legacy RPC remained present; anon/authenticated inventory SELECT remained present. The wms_backend role retained LOGIN and had no superuser/create-db/create-role/replication/BYPASSRLS/inherit attributes; its CP5 ledger INSERT appeared after `030000`.
- At `060000`, the signup trigger and trigger function existed. A synthetic transaction against local `auth.users` produced a STAFF profile and a `STAFF/SYSTEM_SIGNUP` trusted-role row with null grantor despite submitted ADMIN role metadata; the transaction was rolled back. No password assignment or HBA trust rule is present in active SQL.
- This local rehearsal proves ordering and catalog behavior on a fresh local Supabase baseline only. It does not establish Production schema compatibility or authorize applying the compatibility chain to Production; the legacy RPC remains callable and external consumers remain unverified.
- Post-change checks: backend build PASS, ESLint PASS, 185/185 backend unit tests PASS, Prisma validate PASS, Flutter analyze PASS, and 154/154 Flutter tests PASS. PR CI status is tracked separately from these local results.
