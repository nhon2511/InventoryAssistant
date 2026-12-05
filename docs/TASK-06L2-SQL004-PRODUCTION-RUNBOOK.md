# TASK-06L2 — Runbook áp dụng SQL004

**GO kỹ thuật từ TASK-06L1. Chờ Owner phê duyệt riêng trước khi thực thi.** Operator là Owner. Codex hỗ trợ đối chiếu kết quả đã lọc, Owner quyết định tiếp tục hoặc dừng. Pilot giữ đóng trong cả cửa sổ. [Preflight và quyết định](TASK-06L1-SQL004-PRODUCTION-SECURITY-PREFLIGHT.md)

## 1. Chốt cửa sổ và đối tượng thay đổi

- Chọn giờ ít tải `T` có offset `+07:00`. Kết thúc tại `T+60`, trước **00:25:33 ngày 12/12/2026 (GMT+7)**, hoặc xác nhận riêng gia hạn hai đối chứng 06J2. Dùng tối đa 15 phút để hoàn tất preflight và bắt đầu apply. Đến `T+35`, nếu smoke thiết yếu chưa đạt thì giữ pilot đóng và dành 25 phút còn lại để kiểm trạng thái và recovery quyền.
- Dùng đúng [SQL004](../backend/sql/test-environment/004_direct_api_hardening.review.sql), SHA-256 `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`. File tự mở transaction, lock timeout 5 giây, statement timeout 30 giây. Thay policy/grants trên sáu bảng, tạo helper giới hạn và khóa legacy RPC. Nest vẫn đọc/ghi nghiệp vụ bằng role `postgres`. Self-profile và catalog/stock có phạm vi như báo cáo 06L1.
- Owner đối chiếu đúng Supabase Dashboard với Auth URL 06K và Session pooler của profile private hiện có. Kiểm host, port 5432, DB `postgres`, username `postgres.<project-ref>`, TLS `verify-full` và CA tại máy. Chỉ dùng profile `sql004_production_readonly` đã xác minh. Kiểm Render **Deploys/Settings** cho `smart-wms-api`, Live chính xác `9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e`, Auto-Deploy Off. HTTP health không chứa SHA. [Operator guide](TASK-06L1-PRODUCTION-BACKUP-OPERATOR-GUIDE.md) · [06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## 2. `T` đến `T+15` — final preflight chỉ đọc

Mở PowerShell 7.5+ tại worktree `InventoryAssistant-validation-02`. Dùng tài khoản test đã duyệt và JWT ngắn hạn từ phiên đăng nhập đã xác minh. Dán token tại prompt che ký tự. Giữ hồ sơ 06J2 tại thư mục private hiện có. Lệnh sau kiểm Render health/readiness, role và hai phiếu qua Nest. Cần STAFF own 200, MANAGER own 200, STAFF other 404, cùng đúng owner, trạng thái PENDING, một dòng và số lượng 1/0. Lệnh chỉ in nhãn, status và PASS/FAIL.

```powershell
pwsh -NoProfile -File .\scripts\release\verify-sql004-readonly.ps1 -Phase PreApply
```

Chạy hai catalog snapshot bằng cùng profile TLS. Nhập password tại prompt `psql`. Kết quả chỉ lưu trong hồ sơ private nếu cần lưu bằng chứng.

```powershell
$profilePath = Read-Host 'Path to the existing private profile directory with pg_service.conf'
$profilePath = (Resolve-Path -LiteralPath $profilePath -ErrorAction Stop).Path
$service = 'service=sql004_production_readonly'
$image = 'postgres:17.12'
$common = @('--rm','--read-only','--cap-drop','ALL','--tmpfs','/tmp:rw,nosuid,size=32m')
$mountProfile = "type=bind,source=$profilePath,target=/profile,readonly"
$connect = @('--mount',$mountProfile,'-e','PGSERVICEFILE=/profile/pg_service.conf')

function Invoke-Sql004Catalog([string]$SourceFile) {
  $query = (Resolve-Path -LiteralPath $SourceFile -ErrorAction Stop).Path
  $mountQuery = "type=bind,source=$query,target=/review/query.sql,readonly"
  docker run @common -it @connect --mount $mountQuery $image psql -X -W --dbname $service `
    -v ON_ERROR_STOP=1 -P pager=off -At -f /review/query.sql
  if ($LASTEXITCODE -ne 0) { throw 'STOP catalog query failed' }
}

Invoke-Sql004Catalog 'backend/sql/release/006l1_production_catalog_readonly.sql'
Invoke-Sql004Catalog 'backend/sql/release/006l1_sql004_final_catalog_readonly.sql'
```

Đối chiếu `read_only=on`, `current_user=session_user=postgres`, sáu bảng có owner/ACL/RLS baseline và sáu policy cũ đúng tên, role, biểu thức. Helper chưa tồn tại. RPC legacy tồn tại và effective EXECUTE theo baseline. Catalog cuối phải có 12 dòng client đúng grants pre-SQL004, GraphQL extension vắng và stub khớp. Dùng kết quả Dashboard và xác nhận phê duyệt hiện có cho Exposed Schemas/Realtime. Nếu phát hiện thay đổi target, role, ACL, policy, stub, publication hoặc tích hợp có thể ảnh hưởng phạm vi, dừng và đối chiếu drift. [Baseline](TASK-06L1-SQL004-PRODUCTION-SECURITY-PREFLIGHT.md#kết-quả-đối-chiếu-catalog-owner-cung-cấp)

**Backup tại thời điểm apply.** Dùng `startedUtc` trong manifest làm mốc bảo thủ cho thời điểm snapshot. Khi bắt đầu SQL004, tuổi backup tối đa **30 phút**. Archive phải hoàn tất trước apply, `targetMatched`, TOC, full decode và đối chiếu schema/owner/ACL đều đạt. Tính lại SHA-256 archive/schema extract và giữ đường dẫn private. Archive 06L1 bắt đầu `04:32:55Z` ngày 05/12/2026 nên chỉ đáp ứng mốc 30 phút đến khoảng **12:02:55 ngày 05/12/2026 GMT+7**. Nếu quá hạn, tạo archive mới vào thư mục private mới theo operator guide, tái sử dụng profile TLS. Chỉ bắt đầu apply khi backup mới cũng đạt. Nếu không kịp cutoff, dời cửa sổ. [Quy trình backup](TASK-06L1-PRODUCTION-BACKUP-OPERATOR-GUIDE.md#2-xác-minh-kết-nối-rồi-tạo-archive)

## 3. Apply một lần sau phê duyệt riêng

Chỉ Owner chạy khối sau trong shell ở bước 2 sau khi checklist đạt. Khối xác minh lại file và archive, kiểm deadline sớm hơn giữa `T+15` và `startedUtc+30 phút`, rồi dùng cùng kết nối psql để kiểm guard trong transaction riêng READ ONLY trước khi chạy SQL004. Đối chiếu trước mốc hết hạn đối chứng tại bước 1. Nhập giờ `T` gồm ngày, giờ và offset ISO 8601. File SQL004 tự BEGIN/COMMIT. Dùng `-X` và `ON_ERROR_STOP` để tránh settings cục bộ và dừng khi lỗi. [PostgreSQL psql](https://www.postgresql.org/docs/17/app-psql.html)

```powershell
& {
  $ErrorActionPreference = 'Stop'
  $reviewedSha = '0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5'
  $sqlPath = (Resolve-Path -LiteralPath 'backend/sql/test-environment/004_direct_api_hardening.review.sql').Path
  if ((Get-FileHash -LiteralPath $sqlPath -Algorithm SHA256).Hash -ine $reviewedSha) {
    throw 'STOP SQL004 SHA-256 mismatch'
  }
  if (!$common -or !$connect -or $image -cne 'postgres:17.12' -or $service -cne 'service=sql004_production_readonly') {
    throw 'STOP verified psql setup from step 2 required'
  }
  $tText = Read-Host 'Approved maintenance start ISO 8601 with explicit +07:00 offset'
  if ($tText -notmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\+07:00$') { throw 'STOP invalid maintenance start' }
  $t = [DateTimeOffset]::Parse($tText)
  $backupDir = Read-Host 'Verified private archive directory from final preflight'
  $manifest = Get-Content -LiteralPath (Join-Path $backupDir 'manifest-filtered.json') -Raw | ConvertFrom-Json -DateKind String
  $started = [DateTimeOffset]::Parse($manifest.startedUtc)
  $completed = [DateTimeOffset]::Parse($manifest.completedUtc)
  $archiveHash = (Get-FileHash -LiteralPath (Join-Path $backupDir 'public-auth.dump') -Algorithm SHA256).Hash
  $schemaHash = (Get-FileHash -LiteralPath (Join-Path $backupDir 'schema-before.sql') -Algorithm SHA256).Hash
  if ($manifest.task -cne 'TASK-06L1' -or $manifest.targetMatched -ne $true -or
      ($manifest.scopes -join ',') -cne 'public,auth' -or $manifest.tocScopePassed -ne $true -or $manifest.fullDecodePassed -ne $true -or
      $archiveHash -ine $manifest.archiveSha256 -or $schemaHash -ine $manifest.schemaSha256 -or $completed -lt $started) {
    throw 'STOP backup evidence or hash mismatch'
  }
  $now = [DateTimeOffset]::UtcNow
  $cutoff = $t.AddMinutes(15)
  $freshUntil = $started.AddMinutes(30)
  if ($freshUntil -lt $cutoff) { $cutoff = $freshUntil }
  if ($now -lt $t -or $now -ge $cutoff -or $completed -gt $now) { throw 'STOP outside approved apply/backup window' }
  $notBeforeEpoch = $t.ToUnixTimeSeconds()
  $deadlineEpoch = $cutoff.ToUnixTimeSeconds()
  $guard = @"
SELECT 1 / CASE WHEN current_database() = 'postgres' AND current_user = 'postgres' AND session_user = 'postgres'
  AND current_setting('server_version_num')::int / 10000 = 17
  AND current_setting('transaction_read_only') = 'on'
  AND clock_timestamp() >= to_timestamp($notBeforeEpoch) AND clock_timestamp() < to_timestamp($deadlineEpoch)
  AND to_regclass('auth.users') IS NOT NULL AND to_regclass('public.trusted_user_roles') IS NOT NULL
  AND to_regprocedure('public.wms_is_inventory_manager()') IS NULL
  AND to_regprocedure('public.confirm_outbound_order(uuid)') IS NOT NULL
  AND (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE n.nspname = 'public' AND c.relrowsecurity AND NOT c.relforcerowsecurity AND c.relowner = (SELECT oid FROM pg_roles WHERE rolname = 'postgres')
         AND c.relname IN ('profiles','products','locations','inventory_items','warehouse_orders','warehouse_order_items')) = 6
  AND (SELECT count(*) FROM pg_policies WHERE schemaname = 'public'
         AND tablename IN ('profiles','products','locations','inventory_items','warehouse_orders','warehouse_order_items')) = 6
  AND (SELECT count(*) FROM pg_policies WHERE schemaname = 'public' AND roles = ARRAY['authenticated'::name]
         AND cmd = 'ALL' AND permissive = 'PERMISSIVE' AND qual = 'true' AND with_check = 'true'
         AND tablename IN ('profiles','products','locations','inventory_items','warehouse_orders','warehouse_order_items')
         AND policyname = 'Allow authenticated read/write on ' || tablename) = 6
  THEN 1 ELSE 0 END AS pre_sql004_ok;
"@
  $mountSql = "type=bind,source=$sqlPath,target=/review/sql004.sql,readonly"
  docker run @common -it @connect --mount $mountSql $image psql -X -W --dbname $service -v ON_ERROR_STOP=1 -P pager=off `
    -c 'BEGIN TRANSACTION READ ONLY;' -c $guard -c 'ROLLBACK;' -f /review/sql004.sql
  if ($LASTEXITCODE -ne 0) { throw 'STOP apply failed or COMMIT state unknown. Inspect catalog in a new connection.' }
}
```

Ghi timestamps, `pre_sql004_ok=1`, kết quả COMMIT và exit code. Lỗi guard, timeout, connection hoặc thiếu COMMIT rõ ràng thì dừng. Kiểm catalog bằng kết nối mới trước khi quyết định tiếp. Khi baseline còn nguyên và helper vắng, transaction chưa commit. Nếu bảy policy mới và quyền sau apply đã hiện diện, kiểm như trạng thái đã commit. Với trạng thái lẫn lộn hoặc chưa xác định, báo Owner và giữ pilot đóng. Không tự chạy lại SQL004.

## 4. Ngay sau COMMIT — TASK-06M chỉ đọc

```powershell
& {
  Invoke-Sql004Catalog 'backend/sql/release/006l1_production_catalog_readonly.sql'
  Invoke-Sql004Catalog 'backend/sql/release/006l1_sql004_final_catalog_readonly.sql'
  pwsh -NoProfile -File .\scripts\release\verify-sql004-readonly.ps1 -Phase PostApply
  if ($LASTEXITCODE -ne 0) { throw 'STOP 06M HTTP smoke failed or blocked' }
}
```

- **Catalog.** Bảy policy mới đúng predicates và role, sáu policy cũ biến mất. Helper `postgres`, SECURITY DEFINER và `search_path=''`, hiệu lực EXECUTE chỉ `authenticated` trong ba API roles. `anon` không có quyền mức bảng/cột trên sáu bảng. `authenticated` có table SELECT, chỉ có UPDATE trên `profiles.full_name` và `profiles.phone_number`. Effective INSERT/DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN và grant option đều false cho hai client role. `legacy_rpc_exists=true`, cả ba cờ EXECUTE false. Kiểm rằng owner/Prisma không mất quyền và view/publication không drift. Nếu nghi cache PostgREST cũ, đối chiếu catalog rồi quyết định riêng trước khi reload. [PostgREST schema cache](https://docs.postgrest.org/en/v10/schema_cache.html)
- **HTTP.** Dùng publishable key hoặc legacy anon key của đúng project và JWT test ADMIN/MANAGER/STAFF. Lệnh kiểm direct REST bằng bộ lọc exact ID phiếu/dòng. Own và các đối chứng của role cao trả 200 có hàng đúng. STAFF đối với phiếu/dòng MANAGER phải trả 200 danh sách rỗng. Nest own 200 và other 404, health/readiness và self-profile/catalog/stock synthetic đạt. Chỉ chia sẻ status và cờ/count đã lọc. GraphQL chuẩn đã khớp stub trong catalog. Runtime GraphQL giữ **NOT TESTED** trừ khi cần kiểm theo approval riêng. Không gửi mutation, lệnh DML/TRUNCATE, gọi RPC legacy hoặc truy vấn dữ liệu ngoài scope.
- **Client.** Mở đúng hai artifact 06K, Web nội bộ và Android `medium_phone`. Dùng tài khoản test kiểm role, self-profile, đọc sản phẩm/tồn/phiếu own qua Nest. Quan sát Web trace và ghi giới hạn Android native trace. Nếu không dùng được emulator, ghi rõ phần Android chưa kiểm và Owner quyết định trạng thái nghiệm thu. [Artifact và thao tác 06K](TASK-06K-INTERNAL-PRODUCTION-CLIENT-CUTOVER.md)

## 5. Recovery, containment và quyết định dừng

- **Trước COMMIT.** Lỗi làm transaction abort. Đối chiếu catalog từ kết nối mới, dừng và ghi kết quả. Chưa rõ COMMIT thì xác định trạng thái trước mọi bước khác.
- **Sau COMMIT.** Nếu STAFF nhìn thấy phiếu/dòng khác chủ, ACL còn quyền dư, Nest/Auth/self-profile lỗi hoặc smoke chưa đạt ở `T+35`, giữ pilot đóng. Ưu tiên forward-fix quyền hẹp với review và approval riêng. Không khôi phục quyền rộng chỉ để sửa lỗi tương thích.
- **Nếu Owner cân nhắc revert quyền.** Phê duyệt riêng containment trước. Có thể dùng **Enable Data API Off** tạm thời. Dùng role hợp lệ và đối chứng synthetic để xác minh REST và GraphQL đều không thể trả phiếu/dòng, đồng thời xác nhận cả hai publication và đường Broadcast không phát phiếu. JWT chưa hết hạn phải có đối chứng hoạt động, vì 401 do token lỗi không chứng minh containment. Không bật lại Data API khi quyền baseline rộng còn mở. Biện pháp này có thể làm self-profile và initial inventory stream lỗi. Nếu containment không được xác minh, giữ quyền SQL004 và dùng forward-fix. [Supabase Data API](https://supabase.com/docs/guides/api/securing-your-api#disable-the-data-api) · [Rollback quyền đã review](../backend/sql/release/006l1_sql004_catalog_rollback.review.sql)
- **Free Plan.** Production không có managed backup/PITR. Sự cố mất dữ liệu dùng logical archive `public` + `auth` riêng theo approval mới và recovery target mới. Latest archive replay **NOT TESTED**. Recovery data RPO phụ thuộc snapshot và các ghi phát sinh sau đó. Cửa sổ 60 phút chỉ có dự phòng cho recovery quyền, không cam kết RTO phục hồi toàn bộ. [Giới hạn recovery](TASK-06L1-SQL004-PRODUCTION-SECURITY-PREFLIGHT.md#giới-hạn-recovery-và-yêu-cầu-rehearsal)

## Checklist phê duyệt của Owner

- [ ] Xác nhận target và SHA Live của Render, Auth project và DB user, đúng SHA-256 SQL004 `0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5`.
- [ ] Xác nhận cửa sổ `T` đến `T+60`, Owner vận hành và xác nhận, Codex hỗ trợ kiểm chứng, cutoff 15/35 phút. Hai đối chứng còn hạn trong cửa sổ.
- [ ] Xác nhận final preflight đạt và archive đã kiểm chứng còn trong 30 phút tính từ `startedUtc` đến lúc bắt đầu apply.
- [ ] Chấp nhận giới hạn Free Plan, archive replay và GraphQL runtime **NOT TESTED**. Ưu tiên forward-fix. Revert quyền cần containment REST/GraphQL/Realtime và phê duyệt riêng. Pilot giữ đóng.
- [ ] Phê duyệt rõ ràng TASK-06L2 cho exact file/target/cửa sổ trên và xác nhận phạm vi 06M chỉ đọc.
