# TASK-06L1 — Hướng dẫn backup production cho operator

Thực hiện trước cửa sổ SQL004, sau khi Owner chọn đúng project và người vận hành. Dùng archive custom cho `public` và `auth` trong thư mục private. Guard chạy trong transaction read-only của `psql`. `pg_dump` mở kết nối riêng và tự đặt transaction đọc snapshot thành read-only. Restore rehearsal 04 trên container cô lập đã đối chiếu 40/40 tập dữ liệu với owner mapping và bỏ qua ACL khi restore. Bằng chứng đó áp dụng cho **archive cũ**, với giới hạn đã ghi về owner/ACL, GoTrue và managed recovery. [Lịch sử backup](PRODUCTION-RLS-004-ROLLOUT.md) · [Restore rehearsal](RESTORE-REHEARSAL-04.md)

## 1. Tạo profile trên máy operator

Nếu đã xác thực thành công profile `sql004_production_readonly` qua Session pooler 5432 với `verify-full` và CA, giữ nguyên profile. Để tạo backup mới, chạy khối dưới đây tại PowerShell 7.5+ rồi chạy bước 2 và 3 trong cùng shell. Chọn thư mục `profile` hiện có bên trong thư mục private đã hạn chế ACL. Khối tạo một thư mục archive mới cùng cấp và giữ archive cũ để đối chiếu.

```powershell
$profile = (Resolve-Path -LiteralPath (Read-Host 'Existing private profile directory') -ErrorAction Stop).Path
if ($profile.Contains(',') -or
    !(Test-Path -LiteralPath (Join-Path $profile 'pg_service.conf') -PathType Leaf) -or
    !(Test-Path -LiteralPath (Join-Path $profile 'supabase-root.crt') -PathType Leaf)) {
  throw 'Verified private profile and CA required'
}
$privateRoot = Split-Path -Parent $profile
$archiveDir = (New-Item -ItemType Directory -Path (Join-Path $privateRoot ('archive-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))) -ErrorAction Stop).FullName
$image = 'postgres:17.12'
$service = 'service=sql004_production_readonly'
$common = @('--rm','--read-only','--cap-drop','ALL','--tmpfs','/tmp:rw,nosuid,size=32m')
$mountProfile = "type=bind,source=$profile,target=/profile,readonly"
$mountArchive = "type=bind,source=$archiveDir,target=/backup"
```

Nếu chưa có profile đã xác minh, dùng các bước tạo profile sau đây.

Profile cần dùng sau rotation là profile backup **cục bộ** `sql004_production_readonly`, cùng project và role `postgres` đã đối chiếu với Render. File cấu hình cục bộ được dùng ở lần backup cũ có trước rotation. Tạo profile riêng theo hướng dẫn này để giữ nguyên các file ứng dụng/Render. Chỉ ghi host, port, role, DB và đường dẫn CA. Mật khẩu mới được nhập trực tiếp tại hai prompt che ký tự của `psql` và `pg_dump`. Giữ password trong credential store nếu cần sử dụng lại. [Supabase SSL với psql](https://supabase.com/docs/guides/database/psql) · [libpq service file](https://www.postgresql.org/docs/17/libpq-pgservice.html)

1. Mở Supabase Dashboard đúng project theo hostname Auth đã xác nhận qua Render. Mở **Connect → Direct connection** hoặc **Session pooler** nếu máy chỉ có IPv4. Chép riêng host, port 5432, DB `postgres` và username vào máy: direct dùng `postgres`; session pooler dùng `postgres.<project-ref>`. Lấy host chính xác từ Dashboard. Port 6543 là transaction pooler, tránh dùng cho quy trình này. [Supabase connection modes](https://supabase.com/docs/guides/database/connecting-to-postgres)
2. Tải **CA certificate** của project từ **Database Settings**. Trong PowerShell 7 tại máy operator, chạy khối sau. Khi được hỏi đường dẫn CA, nhập đường dẫn file CA vừa tải. Giữ shell này cho các bước tiếp theo.

```powershell
$work = Join-Path $env:LOCALAPPDATA ('InventoryAssistant-private/SQL004-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
if (Test-Path -LiteralPath $work) { throw 'Use a fresh private directory' }
New-Item -ItemType Directory -Path $work -ErrorAction Stop | Out-Null
$sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
& icacls $work /inheritance:r /grant:r "*${sid}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Could not protect backup directory' }
$profile = (New-Item -ItemType Directory -Path (Join-Path $work 'profile')).FullName
$archiveDir = (New-Item -ItemType Directory -Path (Join-Path $work 'archive')).FullName
if ($profile.Contains(',') -or $archiveDir.Contains(',')) { throw 'Use a private path without commas' }
$projectRef = (Read-Host 'Project ref from approved Render SUPABASE_URL').Trim()
$dashboardRef = (Read-Host 'Project ref from this Supabase Dashboard').Trim()
$dbHost = (Read-Host 'Host from Dashboard Connect, Direct or Session pooler').Trim()
$dbUser = (Read-Host 'Username shown by Dashboard Connect').Trim()
if ($projectRef -notmatch '^[a-z0-9]+$' -or $projectRef -cne $dashboardRef) {
  throw 'Production project does not match'
}
$isDirect = $dbHost -ceq "db.$projectRef.supabase.co" -and $dbUser -ceq 'postgres'
$isSession = $dbHost -match '^[a-z0-9-]+\.pooler\.supabase\.com$' -and $dbUser -ceq "postgres.$projectRef"
if (!$isDirect -and !$isSession) { throw 'Unexpected host or role' }
$caFile = Read-Host 'Local path to CA certificate downloaded from this Supabase project'
if (!(Test-Path -LiteralPath $caFile -PathType Leaf)) { throw 'CA file required' }
Copy-Item -LiteralPath $caFile -Destination (Join-Path $profile 'supabase-root.crt') -ErrorAction Stop
@(
  '[sql004_production_readonly]'
  "host=$dbHost"
  'port=5432'
  'dbname=postgres'
  "user=$dbUser"
  'sslmode=verify-full'
  'sslrootcert=/profile/supabase-root.crt'
  'connect_timeout=10'
) | Set-Content -LiteralPath (Join-Path $profile 'pg_service.conf') -Encoding ascii
$image = 'postgres:17.12'
$mountProfile = "type=bind,source=$profile,target=/profile,readonly"
$mountArchive = "type=bind,source=$archiveDir,target=/backup"
$common = @('--rm','--read-only','--cap-drop','ALL','--tmpfs','/tmp:rw,nosuid,size=32m')
$service = 'service=sql004_production_readonly'
docker image inspect $image --format '{{.Id}}'
if ($LASTEXITCODE -ne 0) { throw 'Approved PostgreSQL client image is unavailable' }
```

## 2. Xác minh kết nối rồi tạo archive

`PGOPTIONS` gửi tham số lúc libpq khởi tạo kết nối. Supavisor lọc startup options ở cả session mode lẫn transaction mode, gồm `default_transaction_read_only`. Điều này phù hợp kết quả Owner quan sát trên Session pooler 5432. `BEGIN TRANSACTION READ ONLY` đặt quyền cho transaction guard ngay trong backend. `session_default_read_only=off` vẫn hợp lệ khi `read_only=on` trong transaction đó. [PostgreSQL libpq](https://www.postgresql.org/docs/17/libpq-envars.html) · [Supavisor #1272](https://github.com/supabase/supavisor/issues/1272) · [Supavisor #1273](https://github.com/supabase/supavisor/pull/1273) · [PostgreSQL SET TRANSACTION](https://www.postgresql.org/docs/17/sql-set-transaction.html)

`pg_dump` 17.12 chạy `BEGIN` rồi `SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY` trong kết nối dump riêng với các tùy chọn bên dưới. Guard của `psql` xác minh mục tiêu và dấu vết pre-SQL004 trên cùng profile. Bằng chứng về transaction của `pg_dump` đến từ mã nguồn phiên bản 17.12 và log PostgreSQL synthetic. [PostgreSQL 17.12 `setup_connection`](https://github.com/postgres/postgres/blob/REL_17_12/src/bin/pg_dump/pg_dump.c) · [PostgreSQL pg_dump](https://www.postgresql.org/docs/17/app-pgdump.html)

Nhập mật khẩu database mới tại mỗi prompt `Password:`. Guard phải trả `target_ok=1`, `current_user=session_user=postgres`, `read_only=on` rồi `ROLLBACK` thành công trước khi khối chạy dump. Nếu TLS, login, profile hoặc guard lỗi, dừng và đối chiếu Dashboard. Hai lệnh dùng cùng profile mount chỉ đọc, giữ `verify-full` và CA.

```powershell
. {
  if (!$common -or !$mountProfile -or !$mountArchive -or !$archiveDir -or
      $image -cne 'postgres:17.12' -or $service -cne 'service=sql004_production_readonly') {
    throw 'Load the variables for the verified profile and private archive directory.'
  }
  $connect = @('--mount',$mountProfile,'-e','PGSERVICEFILE=/profile/pg_service.conf')
  if (Test-Path -LiteralPath (Join-Path $archiveDir 'public-auth.dump')) {
    throw 'An archive already exists. Use a fresh private archive directory before retrying.'
  }
  $identitySql = @'
SELECT 1 / CASE WHEN current_database() = 'postgres'
  AND current_user = 'postgres' AND session_user = 'postgres'
  AND current_setting('server_version_num')::int / 10000 = 17
  AND current_setting('transaction_read_only') = 'on'
  AND to_regclass('auth.users') IS NOT NULL
  AND to_regclass('public.trusted_user_roles') IS NOT NULL
  AND to_regprocedure('public.wms_is_inventory_manager()') IS NULL
  AND (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname='public' AND c.relrowsecurity AND NOT c.relforcerowsecurity
         AND c.relname IN ('profiles','products','locations','inventory_items',
                           'warehouse_orders','warehouse_order_items')) = 6
  AND (SELECT count(*) FROM pg_policies
       WHERE schemaname = 'public' AND roles = ARRAY['authenticated'::name]
         AND cmd = 'ALL' AND permissive = 'PERMISSIVE' AND qual = 'true' AND with_check = 'true'
         AND tablename IN ('profiles','products','locations','inventory_items',
                           'warehouse_orders','warehouse_order_items')
         AND policyname = 'Allow authenticated read/write on ' || tablename) = 6
  THEN 1 ELSE 0 END AS target_ok,
  current_user, session_user, current_setting('server_version') AS server_version,
  current_setting('transaction_read_only') AS read_only,
  current_setting('default_transaction_read_only') AS session_default_read_only;
'@
  docker run @common -it @connect $image psql -X -W --dbname $service -v ON_ERROR_STOP=1 -P pager=off `
    -c 'BEGIN TRANSACTION READ ONLY;' -c $identitySql -c 'ROLLBACK;'
  if ($LASTEXITCODE -ne 0) { throw 'Target verification failed. Stop before backup.' }
  $startedUtc = [DateTimeOffset]::UtcNow.ToString('o')
  docker run @common -it @connect --mount $mountArchive $image pg_dump -W --dbname $service --format custom --schema public --schema auth --lock-wait-timeout 5s --file /backup/public-auth.dump
  if ($LASTEXITCODE -ne 0) { throw 'Backup failed. Treat any partial archive as invalid.' }
  $completedUtc = [DateTimeOffset]::UtcNow.ToString('o')
}
```

Custom archive giữ metadata owner và ACL để review. Role mapping cần được kiểm trước mọi restore. Archive có dữ liệu `public` và `auth`, nên giữ ACL private và retention theo Owner. [PostgreSQL pg_dump](https://www.postgresql.org/docs/17/app-pgdump.html)

## 3. Xác minh archive offline và tạo manifest đã lọc

Khối sau dùng container **network none**. Kiểm TOC, trích schema gồm owner/ACL và giải mã đầy đủ archive về `/dev/null`. Kiểm tra này phát hiện archive không đọc được hoặc thiếu phần cần đối chiếu; chưa thử replay vào PostgreSQL khác. So schema extract private với catalog preflight để kiểm policies, triggers, ACL và owner. Nếu thấy sai lệch, dừng. [PostgreSQL pg_restore](https://www.postgresql.org/docs/17/app-pgrestore.html)

```powershell
$offline = @('--network','none','--mount',$mountArchive)
docker run @common @offline $image pg_restore --exit-on-error --list --file=/backup/archive-list.txt /backup/public-auth.dump
if ($LASTEXITCODE -ne 0) { throw 'TOC validation failed' }
docker run @common @offline $image pg_restore --exit-on-error --schema-only --file=/backup/schema-before.sql /backup/public-auth.dump
if ($LASTEXITCODE -ne 0) { throw 'Schema extraction failed' }
docker run @common @offline $image pg_restore --exit-on-error --file=/dev/null /backup/public-auth.dump
if ($LASTEXITCODE -ne 0) { throw 'Full archive decode failed' }
$toc = Get-Content -LiteralPath (Join-Path $archiveDir 'archive-list.txt') -Raw
$expected = @('profiles','products','locations','inventory_items','warehouse_orders','warehouse_order_items')
foreach ($name in $expected) {
  foreach ($entry in @("TABLE public $name", "TABLE DATA public $name", "ROW SECURITY public $name",
                       "ACL public TABLE $name", "POLICY public $name Allow authenticated read/write on $name")) {
    if ($toc -notmatch ('(?m)^\d+;\s+\d+\s+\d+\s+' + [regex]::Escape($entry) + '\s')) {
      throw 'SQL004 object is missing from archive TOC'
    }
  }
}
if ($toc -notmatch '(?m)^\d+;\s+\d+\s+\d+\s+TABLE DATA auth users\s' -or
    $toc -notmatch '(?m)^\d+;\s+\d+\s+\d+\s+TABLE DATA public trusted_user_roles\s') {
  throw 'Missing Auth or trusted role data'
}
$dump = Get-Item -LiteralPath (Join-Path $archiveDir 'public-auth.dump')
$schema = Get-Item -LiteralPath (Join-Path $archiveDir 'schema-before.sql')
if ($dump.Length -le 0 -or $schema.Length -le 0) { throw 'Empty backup artifact' }
[ordered]@{
  task = 'TASK-06L1'
  startedUtc = $startedUtc
  completedUtc = $completedUtc
  targetMatched = $true
  guardTransactionReadOnly = $true
  dumpTransactionMode = 'REPEATABLE READ, READ ONLY (pg_dump 17.12)'
  postgresClient = '17.12'
  scopes = @('public','auth')
  archiveBytes = $dump.Length
  archiveSha256 = (Get-FileHash -LiteralPath $dump.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  schemaSha256 = (Get-FileHash -LiteralPath $schema.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  tocScopePassed = $true
  fullDecodePassed = $true
  restorePerformed = $false
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $archiveDir 'manifest-filtered.json') -Encoding utf8
```

Chỉ gửi `manifest-filtered.json` và kết luận đối chiếu schema/owner/ACL `PASS` hoặc `DRIFT`. Production dùng Free Plan. Chốt retention của logical archive, bản sao mã hóa, quyền phục hồi, RPO/RTO và người phụ trách. Giữ archive, schema extract, TOC, log thô và config ở thư mục private. Xác minh SHA-256 trên bản sao trước khi dùng recovery. Logical dump hai schema chưa bao phủ global roles, cấu hình managed, hạ tầng Auth hay Storage objects. [Supabase Free Plan](https://supabase.com/kb/faqs/platform/free-plan-backups)

## 4. Recovery và cửa sổ đề xuất

- Operator đề xuất là Owner hoặc DBA có quyền DB trên đúng project, với một người kiểm tra độc lập. Chốt cửa sổ bảo trì trước **00:25:33 ngày 12/12/2026 (GMT+7)** để còn cặp đối chứng 06J2, hoặc xin gia hạn riêng. Mốc đề xuất trong báo cáo dành 15 phút đầu cho preflight, chốt kết quả 06M vào phút 35 và dành 25 phút cuối cho recovery quyền. [Cửa sổ và cutoff](TASK-06L1-SQL004-PRODUCTION-SECURITY-PREFLIGHT.md#cửa-sổ-và-điều-kiện-dừng)
- Dừng khi target/TLS/role không khớp, có drift chưa giải thích, archive thiếu TOC/ACL hoặc decode/hash lỗi, thiếu phương án recovery, phiếu đối chứng không còn hợp lệ hoặc có lock timeout. Giữ pilot đóng đến khi smoke và scope đạt.
- Nếu lỗi trước COMMIT, rollback transaction và đối chiếu catalog trong kết nối mới. Sau COMMIT, ưu tiên forward-fix quyền hẹp. Rollback đã rehearsal khôi phục quyền cũ và mở lại P0, nên cần containment độc lập và phê duyệt riêng trước khi dùng. Sự cố mất dữ liệu cần kế hoạch logical restore vào target riêng và approval riêng.
- Để cam kết full data recovery từ **archive mới**, thử replay với instance/container và volume mới cô lập, network none, không port, mount archive read-only và phê duyệt riêng. Không restore vào DB hiện có hoặc đưa dữ liệu production vào demo/test. [Restore limits](RESTORE-REHEARSAL-04.md) · [Preflight và ma trận 06M](TASK-06L1-SQL004-PRODUCTION-SECURITY-PREFLIGHT.md)
