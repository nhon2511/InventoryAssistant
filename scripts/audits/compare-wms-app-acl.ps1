param(
  [Parameter(Mandatory = $true)]
  [string]$CatalogMetadataPath
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $CatalogMetadataPath -PathType Leaf)) {
  throw 'Catalog metadata file is missing.'
}

# Offline only: this script reads an already-saved catalog JSON file. It has no
# database client or network calls. Scope is public app objects and the
# Postgres migration owner; managed schemas/owners are deliberately excluded.
$catalog = Get-Content -Raw -LiteralPath $CatalogMetadataPath | ConvertFrom-Json
$apiRoles = @('PUBLIC', 'anon', 'authenticated', 'service_role', 'wms_backend')
$coreTables = @(
  'profiles', 'products', 'locations', 'inventory_items',
  'warehouse_orders', 'warehouse_order_items'
)
$tablePrivileges = @(
  'DELETE', 'INSERT', 'MAINTAIN', 'REFERENCES', 'SELECT', 'TRIGGER',
  'TRUNCATE', 'UPDATE'
)
$sequencePrivileges = @('SELECT', 'UPDATE', 'USAGE')

$defaultAcl = @($catalog.default_privileges | Where-Object {
  $_.schema -eq 'public' -and $_.owner -eq 'postgres' -and
  $_.grantee -in $apiRoles -and $_.object_type -in @('r', 'S', 'f')
})
$defaultPreserved = @($defaultAcl | Where-Object {
  $_.grantee -eq 'service_role'
})
$defaultRevoked = @($defaultAcl | Where-Object {
  $_.grantee -in @('PUBLIC', 'anon', 'authenticated')
})

$coreRelationGrants = @($catalog.relation_grants | Where-Object {
  $_.schema -eq 'public' -and $_.object -in $coreTables -and
  $_.grantee -in @('PUBLIC', 'anon', 'authenticated', 'service_role', 'wms_backend')
})
$expectedRelationTuples = @(
  'authenticated|profiles|SELECT|false'
  foreach ($table in $coreTables) {
    foreach ($privilege in $tablePrivileges) {
      'service_role|{0}|{1}|false' -f $table, $privilege
    }
  }
)
$observedRelationTuples = @($coreRelationGrants | ForEach-Object {
  '{0}|{1}|{2}|{3}' -f $_.grantee, $_.object, $_.privilege, $_.grantable.ToString().ToLowerInvariant()
})
$relationMatches = @($observedRelationTuples | Where-Object { $_ -in $expectedRelationTuples })
$relationUnexpected = @($observedRelationTuples | Where-Object { $_ -notin $expectedRelationTuples })
$relationMissing = @($expectedRelationTuples | Where-Object { $_ -notin $observedRelationTuples })

$routineGrants = @($catalog.routine_grants | Where-Object {
  $_.schema -eq 'public' -and $_.routine -in @('confirm_outbound_order', 'update_updated_at_column') -and
  $_.grantee -in @('PUBLIC', 'anon', 'authenticated', 'service_role', 'wms_backend')
})
$expectedRoutineTuples = @(
  foreach ($role in @('PUBLIC', 'anon', 'authenticated', 'service_role')) {
    'confirm_outbound_order|{0}|EXECUTE|false' -f $role
  }
  'update_updated_at_column|service_role|EXECUTE|false'
)
$observedRoutineTuples = @($routineGrants | ForEach-Object {
  '{0}|{1}|{2}|{3}' -f $_.routine, $_.grantee, $_.privilege, $_.grantable.ToString().ToLowerInvariant()
})
$routineMatches = @($observedRoutineTuples | Where-Object { $_ -in $expectedRoutineTuples })
$routineUnexpected = @($observedRoutineTuples | Where-Object { $_ -notin $expectedRoutineTuples })
$routineMissing = @($expectedRoutineTuples | Where-Object { $_ -notin $observedRoutineTuples })

Write-Output 'Offline app ACL comparison; no database connection performed.'
Write-Output ('Scope: schema=public; default ACL owner=postgres; API grantees=' + ($apiRoles -join ','))
Write-Output ('Default ACL observed={0}; preserve service_role={1}; revoke client/PUBLIC={2}; grantable rows={3}' -f $defaultAcl.Count, $defaultPreserved.Count, $defaultRevoked.Count, @($defaultAcl | Where-Object {$_.grantable -eq $true}).Count)
Write-Output 'Default ACL exact revoke tuples (schema|owner|object_type|grantee|privilege|grantable):'
$defaultRevoked | Sort-Object object_type,grantee,privilege | ForEach-Object {
  '{0}|{1}|{2}|{3}|{4}|{5}' -f $_.schema, $_.owner, $_.object_type, $_.grantee, $_.privilege, $_.grantable.ToString().ToLowerInvariant()
}
Write-Output 'Default ACL preserved tuples by service_role/object_type:'
$defaultPreserved | Group-Object object_type,grantee | Sort-Object Name | ForEach-Object { '{0}|entries={1}' -f $_.Name, $_.Count }

Write-Output ('Core table ACL observed={0}; target profile SELECT + preserved service_role={1}; exact matches={2}; unexpected={3}; expected missing={4}' -f $observedRelationTuples.Count, $expectedRelationTuples.Count, $relationMatches.Count, $relationUnexpected.Count, $relationMissing.Count)
Write-Output 'Core relation ACL unexpected tuples grouped by grantee/privilege (each row count is distinct table tuples):'
$relationUnexpected | ForEach-Object { ($_ -split '\|')[0,2] -join '|' } |
  Group-Object | Sort-Object Name | ForEach-Object { '{0}|tables={1}' -f $_.Name, $_.Count }
Write-Output ('wms_backend grant tuples observed on core tables={0}; role existence is not represented by this grants export.' -f @($coreRelationGrants | Where-Object { $_.grantee -eq 'wms_backend' }).Count)
Write-Output 'Column-level grants are not present in this metadata export and cannot be compared here.'
$relationAclOwnerField = @($catalog.relation_grants[0].PSObject.Properties.Name)
if ('owner' -notin $relationAclOwnerField) {
  Write-Output 'Owner evidence gap: saved relation_grants rows have no owner field; do not assume table owner from grant rows. Draft preflight requires postgres ownership and aborts otherwise.'
}
$catalogRoutineOwners = @($catalog.routines | Where-Object {
  $_.schema -eq 'public' -and $_.name -in @('confirm_outbound_order', 'update_updated_at_column')
})
$catalogRoutineOwners | Sort-Object name | ForEach-Object {
  'Routine owner metadata: public|{0}|owner={1}' -f $_.name, $_.owner
}

Write-Output ('Routine ACL observed={0}; target fail-closed RPC compatibility plus service_role helper={1}; exact matches={2}; revoke={3}; expected missing={4}' -f $routineGrants.Count, $expectedRoutineTuples.Count, $routineMatches.Count, $routineUnexpected.Count, $routineMissing.Count)
$routineUnexpected | Sort-Object | ForEach-Object {
  $parts = $_ -split '\|'
  'public|{0}|{1}|{2}|grantable={3}' -f $parts[0], $parts[1], $parts[2], $parts[3]
}
$routineMatches | Sort-Object | ForEach-Object {
  'public|PRESERVE|{0}|{1}|{2}' -f $_, 'current observed tuple', 'consumer evidence incomplete'
}

Write-Output 'Excluded from MVP ACL gate: Supabase-managed schemas and owners (auth, storage, realtime, extensions, vault, graphql*, supabase_*); owner=superuser/platform grantor rows; public.your_table (legacy/demo, retained and separately tracked).'
Write-Output "Compatibility hold: service_role's current grants are preserved pending Edge/job consumer evidence. The G3.7 chain revokes them in migration 003 before this delta can restore them; the chain remains blocked from Production until that ordering and potential interruption are reviewed."
Write-Output 'Direct Supabase profile reads remain; Flutter signup currently INSERTs a profile, but the G3.14 target intentionally denies that write. Profile provisioning must move to a trusted backend/database path before cutover. Catalog, stock, reports, and order workflows use Nest.'
Write-Output 'Column ACLs are absent in this export and require separate verification; the review draft removes all client column writes on the six MVP tables.'
