$ErrorActionPreference = 'Stop'
$containerName = 'smartwms-phase33-pg17'
$started = $false
$backendRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path

function Invoke-LocalPsql([string]$Database, [string]$Sql) {
  $Sql | docker exec -i $containerName psql -X -q -U postgres -d $Database -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) { throw "Local psql operation failed for $Database" }
}

try {
  docker info --format '{{.ServerVersion}}' *> $null
  if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop is unavailable' }
  docker image inspect postgres:17.12 *> $null
  if ($LASTEXITCODE -ne 0) { throw 'Required local image postgres:17.12 is unavailable' }
  if (docker ps -a --filter "name=^/$containerName$" --format '{{.ID}}') {
    throw 'A container with the rehearsal name already exists; it was left untouched'
  }

  docker run -d --rm --name $containerName -e POSTGRES_HOST_AUTH_METHOD=trust `
    -p 127.0.0.1:55432:5432 postgres:17.12 | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'Could not start isolated PostgreSQL 17.12' }
  $started = $true
  $ready = $false
  for ($attempt = 0; $attempt -lt 40; $attempt++) {
    docker exec $containerName pg_isready -U postgres -d postgres *> $null
    if ($LASTEXITCODE -eq 0) { $ready = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $ready) { throw 'Local PostgreSQL readiness check failed' }

  $additive = Get-Content (Join-Path $backendRoot 'sql/task_db_04e/001_additive_schema_review.sql') -Raw
  $additive | docker exec -i $containerName psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 *> $null
  if ($LASTEXITCODE -eq 0) { throw 'Additive draft unexpectedly accepted a blank database' }
  $blankCheck = docker exec $containerName psql -X -U postgres -d postgres -Atc `
    "SELECT to_regclass('public.stock_ledger') IS NULL AND to_regclass('public.idempotency_keys') IS NULL"
  if ($blankCheck -ne 't') { throw 'Blank database rejection left schema objects' }
  'BLANK_DATABASE_FAIL_CLOSED_PASS'

  Get-Content (Join-Path $PSScriptRoot 'phase33_synthetic_baseline.sql') -Raw |
    docker exec -i $containerName psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 *> $null
  if ($LASTEXITCODE -ne 0) { throw 'Synthetic schema-only baseline failed' }
  'SYNTHETIC_BASELINE_APPLIED'

  $faulted = $additive.Replace('COMMIT;', "SELECT 1/0;`r`nCOMMIT;")
  $faulted | docker exec -i $containerName psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 *> $null
  if ($LASTEXITCODE -eq 0) { throw 'Injected transactional fault unexpectedly succeeded' }
  $rollbackCheck = docker exec $containerName psql -X -U postgres -d postgres -Atc `
    "SELECT to_regclass('public.stock_ledger') IS NULL AND to_regclass('public.idempotency_keys') IS NULL"
  if ($rollbackCheck -ne 't') { throw 'Injected fault did not roll back additive DDL' }
  'MID_MIGRATION_ROLLBACK_PASS'

  $drafts = @(
    '001_additive_schema_review.sql',
    '002_confirmed_status_compatibility_review.sql',
    '003_authz_cutover_review.sql',
    '004_reserved_limit_review.sql',
    '005_role_authority_reservations_rpc_review.sql'
  )
  foreach ($draft in $drafts) {
    Get-Content (Join-Path $backendRoot "sql/task_db_04e/$draft") -Raw |
      docker exec -i $containerName psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 *> $null
    if ($LASTEXITCODE -ne 0) { throw "Draft failed locally: $draft" }
    "DRAFT_APPLIED $draft"
  }
  $historyAbsent = docker exec $containerName psql -X -U postgres -d postgres -Atc `
    "SELECT to_regclass('supabase_migrations.schema_migrations') IS NULL"
  if ($historyAbsent -ne 't') { throw 'Synthetic migration history state differed from empty baseline' }
  'MIGRATION_HISTORY_BOOTSTRAP_NOT_PROVIDED'
  foreach ($draft in $drafts) {
    Get-Content (Join-Path $backendRoot "sql/task_db_04e/$draft") -Raw |
      docker exec -i $containerName psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 *> $null
    if ($LASTEXITCODE -eq 0) { throw "Draft rerun unexpectedly succeeded: $draft" }
    "RERUN_FAIL_CLOSED $draft"
  }

  docker exec $containerName pg_dump -Fc --schema-only --no-owner -U postgres -d postgres `
    -f /tmp/phase33-schema.dump
  if ($LASTEXITCODE -ne 0) { throw 'Schema-only local snapshot failed' }
  docker exec $containerName createdb -U postgres restorecheck
  if ($LASTEXITCODE -ne 0) { throw 'Local restore database creation failed' }
  docker exec $containerName pg_restore --schema-only --no-owner -U postgres -d restorecheck `
    /tmp/phase33-schema.dump
  if ($LASTEXITCODE -ne 0) { throw 'Schema-only local restore failed' }
  $restoreCheck = docker exec $containerName psql -X -U postgres -d restorecheck -Atc `
    "SELECT to_regclass('public.stock_ledger') IS NOT NULL AND to_regclass('public.idempotency_keys') IS NOT NULL AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='warehouse_orders')"
  if ($restoreCheck -ne 't') { throw 'Restored schema assertions failed' }
  'SCHEMA_ONLY_RESTORE_PASS'

  Push-Location $backendRoot
  try {
    $env:PHASE33_LOCAL_PG_APPROVED = 'YES'
    $env:PHASE33_LOCAL_ADMIN_URL = 'postgresql://postgres@127.0.0.1:55432/postgres?schema=public'
    $env:PHASE33_LOCAL_BACKEND_URL = 'postgresql://wms_backend@127.0.0.1:55432/postgres?schema=public'
    $env:PHASE33_LOCAL_CLIENT_URL = 'postgresql://authenticated@127.0.0.1:55432/postgres?schema=public'
    npm run test:local-db
    if ($LASTEXITCODE -ne 0) { throw 'Local PostgreSQL adapter integration tests failed' }
  }
  finally {
    Remove-Item Env:PHASE33_LOCAL_PG_APPROVED, Env:PHASE33_LOCAL_ADMIN_URL, `
      Env:PHASE33_LOCAL_BACKEND_URL, Env:PHASE33_LOCAL_CLIENT_URL -ErrorAction SilentlyContinue
    Pop-Location
  }
}
finally {
  if ($started) { docker stop $containerName | Out-Null }
}
