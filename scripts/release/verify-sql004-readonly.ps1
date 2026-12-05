# Requires PowerShell 7.5+ for ConvertFrom-Json -DateKind.
param(
  [Parameter(Mandatory)] [ValidateSet('Health', 'PreApply', 'PostApply')] [string]$Phase
)

$ErrorActionPreference = 'Stop'
$nest = 'https://smart-wms-api.onrender.com/api/v1'
$liveSha = '9caf4fe428a25b9d3a937b7999bb7a2126cf5e3e'
$uuid = '^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$'

function Confirm-Check([bool]$Passed, [string]$Case) {
  if (!$Passed) { throw "FAIL $Case" }
  Write-Host "PASS $Case"
}

function Get-SmokeJson([string]$Case, [string]$Uri, [hashtable]$Headers = @{}, [int]$Expected = 200) {
  try {
    $response = Invoke-WebRequest -Uri $Uri -Method Get -Headers $Headers -SkipHttpErrorCheck `
      -MaximumRedirection 0 -TimeoutSec 15 -ErrorAction Stop
  } catch { throw "BLOCKED $Case (transport unavailable)" }
  Confirm-Check ($response.StatusCode -eq $Expected) "$Case (HTTP $($response.StatusCode))"
  if ($Expected -eq 200) {
    try { ConvertFrom-Json -InputObject $response.Content -NoEnumerate -DateKind String }
    catch { throw "FAIL $Case (invalid JSON)" }
  }
}

function Read-JwtClaims([string]$Token) {
  try {
    $parts = $Token.Split('.')
    if ($parts.Length -ne 3) { throw 'Invalid JWT' }
    $payload = $parts[1].Replace('-', '+').Replace('_', '/')
    $payload += '=' * ((4 - $payload.Length % 4) % 4)
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
  } catch { throw 'BLOCKED invalid token structure' }
}

function Confirm-VisibleFixture([string]$Case, [string]$Uri, [hashtable]$Headers, [string]$Id, [bool]$Visible) {
  $rows = Get-SmokeJson $Case $Uri $Headers
  $passed = $rows -is [array] -and (($Visible -and $rows.Count -eq 1 -and $rows[0].id -ceq $Id) -or
                                    (!$Visible -and $rows.Count -eq 0))
  Confirm-Check $passed "$Case (expected visibility)"
}

$health = Get-SmokeJson 'Nest health' "$nest/health"
$ready = Get-SmokeJson 'Nest readiness' "$nest/health/readiness"
Confirm-Check ($health.data.status -ceq 'ok' -and $ready.data.status -ceq 'ready' -and
               $ready.data.database -ceq 'connected') 'Nest health/readiness payload'
if ($Phase -eq 'Health') { return }

$recordPath = Join-Path $env:LOCALAPPDATA 'InventoryAssistant-private/TASK-06J2/order-controls.json'
try {
  $control = Get-Content -LiteralPath $recordPath -Raw | ConvertFrom-Json -DateKind String
  $expiry = [DateTimeOffset]::Parse($control.cleanupAfterOrAt)
} catch { throw 'BLOCKED private 06J2 control file missing or invalid' }
Confirm-Check ($control.target -ceq $nest -and $control.liveSha -ceq $liveSha -and
               $expiry -gt [DateTimeOffset]::UtcNow -and $control.records.Count -eq 2 -and
               $control.productId -match $uuid -and $control.locationId -match $uuid) '06J2 fixture provenance and expiry'
$staff = @($control.records | Where-Object role -CEQ 'STAFF')
$manager = @($control.records | Where-Object role -CEQ 'MANAGER')
Confirm-Check ($staff.Count -eq 1 -and $manager.Count -eq 1 -and
               $staff[0].id -match $uuid -and $manager[0].id -match $uuid -and $staff[0].id -ne $manager[0].id -and
               $staff[0].lineId -match $uuid -and $manager[0].lineId -match $uuid -and
               $staff[0].lineId -ne $manager[0].lineId) '06J2 fixture identifiers'

$projectRef = (Read-Host 'Approved Supabase project ref from the matched Dashboard/profile').Trim()
if ($projectRef -cnotmatch '^[a-z0-9]+$') { throw 'BLOCKED unexpected Supabase project ref' }
$supabase = "https://$projectRef.supabase.co"
$roles = if ($Phase -eq 'PreApply') { 'MANAGER', 'STAFF' } else { 'ADMIN', 'MANAGER', 'STAFF' }
$sessions = @{}
try {
  foreach ($role in $roles) {
    $token = Read-Host "Access token for approved $role test account" -MaskInput
    $claims = Read-JwtClaims $token
    if ($claims.iss -cne "$supabase/auth/v1" -or $claims.role -cne 'authenticated' -or
        $claims.sub -notmatch $uuid -or [long]$claims.exp -le [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) {
      throw 'BLOCKED token project, expiry or subject check'
    }
    $headers = @{ Authorization = "Bearer $token" }
    $actual = Get-SmokeJson "$role Nest role" "$nest/auth/me/role" $headers
    Confirm-Check ($actual.data.role -ceq $role) "$role trusted role"
    $sessions[$role] = @{ Headers = $headers; Subject = $claims.sub }
  }
  Confirm-Check ($sessions.STAFF.Subject -ne $sessions.MANAGER.Subject) 'Different fixture owners'
  foreach ($fixture in $control.records) {
    $session = $sessions[$fixture.role]
    $order = (Get-SmokeJson "$($fixture.role) Nest own order" "$nest/orders/$($fixture.id)" $session.Headers).data
    Confirm-Check ($order.id -ceq $fixture.id -and $order.createdBy -ceq $session.Subject -and
                   $order.type -ceq 'INBOUND' -and $order.status -ceq 'PENDING' -and $order.items.Count -eq 1 -and
                   $order.items[0].id -ceq $fixture.lineId -and $order.items[0].orderId -ceq $fixture.id -and
                   $order.items[0].productId -ceq $control.productId -and $order.items[0].locationId -ceq $control.locationId -and
                   $order.items[0].expectedQuantity -eq 1 -and $order.items[0].actualQuantity -eq 0) "$($fixture.role) fixture match"
  }
  Get-SmokeJson 'STAFF Nest other order' "$nest/orders/$($manager[0].id)" $sessions.STAFF.Headers 404
  if ($Phase -eq 'PreApply') { return }

  $apiKey = Read-Host 'Publishable or legacy anon API key from the matched project (never service-role)' -MaskInput
  if (!$apiKey) { throw 'BLOCKED project API key is absent' }
  if (!$apiKey.StartsWith('sb_publishable_', [StringComparison]::Ordinal)) {
    $claims = Read-JwtClaims $apiKey
    if ($claims.role -cne 'anon' -or $claims.ref -cne $projectRef -or
        [long]$claims.exp -le [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) {
      throw 'BLOCKED use the selected project publishable key or legacy anon key'
    }
  }
  foreach ($role in $roles) {
    $restHeaders = $sessions[$role].Headers.Clone()
    $restHeaders.apikey = $apiKey
    foreach ($fixture in $control.records) {
      $visible = $role -cne 'STAFF' -or $fixture.role -ceq 'STAFF'
      $label = "$role REST $($fixture.role) fixture"
      Confirm-VisibleFixture "$label order" "$supabase/rest/v1/warehouse_orders?select=id&id=eq.$($fixture.id)&limit=1" `
        $restHeaders $fixture.id $visible
      Confirm-VisibleFixture "$label line" "$supabase/rest/v1/warehouse_order_items?select=id&id=eq.$($fixture.lineId)&order_id=eq.$($fixture.id)&limit=1" `
        $restHeaders $fixture.lineId $visible
    }
    if ($role -cne 'STAFF') { continue }
    Confirm-VisibleFixture 'STAFF REST self-profile' "$supabase/rest/v1/profiles?select=id&id=eq.$($sessions.STAFF.Subject)&limit=1" `
      $restHeaders $sessions.STAFF.Subject $true
    $product = (Get-SmokeJson 'STAFF Nest product' "$nest/products/$($control.productId)" $sessions.STAFF.Headers).data
    $location = (Get-SmokeJson 'STAFF Nest location' "$nest/locations/$($control.locationId)" $sessions.STAFF.Headers).data
    $stock = (Get-SmokeJson 'STAFF Nest stock' "$nest/inventory/stock?productId=$($control.productId)&locationId=$($control.locationId)" `
      $sessions.STAFF.Headers).data
    Confirm-Check ($product.id -ceq $control.productId -and $location.id -ceq $control.locationId -and
                   $stock -is [array] -and $stock.Count -gt 0) 'STAFF catalog/stock fixture reads'
  }
} finally {
  Remove-Variable token, apiKey, claims, headers, restHeaders, sessions, session -ErrorAction SilentlyContinue
}
