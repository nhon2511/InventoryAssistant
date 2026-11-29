# G3.11 local rehearsal cleanup runbook

This runbook applies only to disposable Docker resources created for a local Supabase rehearsal. It is not a Production procedure.

## Fail-fast requirements

1. Set `$ErrorActionPreference = 'Stop'` and check `$LASTEXITCODE` immediately after every native command. Do not rely on PowerShell's default native-command error handling.
2. Read the synthetic `project_id` from the exact temporary workdir's `supabase/config.toml`. List containers and volumes by both the expected exact name and project labels. Read only Docker labels/identity; never print container environment variables, local API keys, or connection URLs.
3. Before any stop/remove, require all of these to match: exact container ID/name, `com.docker.compose.project`, `com.supabase.cli.project`, exact volume name, both volume project labels, and workdir `project_id`. If a resource is absent, any label is absent/different, or a command exits nonzero, terminate immediately. **No later command runs after a failed guard.**
4. Do not use wildcards, `docker system prune`, `supabase stop --all`, broad compose cleanup, or cleanup in an unconditional `finally` block. Stop only the verified container. Remove only the independently verified exact volume after the container stop succeeds. Preserve all resources without exact ownership evidence.
5. After cleanup, list again by both exact project labels and exact names. Record counts and IDs; do not claim cleanup succeeded if either query failed.

Example guard pattern (fill values only from the task's temporary config and Docker labels):

```powershell
$ErrorActionPreference = 'Stop'
$projectId = '<SYNTHETIC_PROJECT_ID>'
$containerName = 'supabase_db_' + $projectId
$volumeName = 'supabase_db_' + $projectId

$rows = @(docker ps -a --filter "name=^/$containerName$" --format '{{.ID}}|{{.Names}}')
if ($LASTEXITCODE -ne 0) { throw 'Container listing failed; stop here.' }
if ($rows.Count -ne 1) { throw 'Container identity is absent/ambiguous; stop here.' }
$containerId = ($rows[0] -split '\|')[0]
$container = (docker inspect $containerId | ConvertFrom-Json)[0]
if ($LASTEXITCODE -ne 0) { throw 'Container inspect failed; stop here.' }
if ($container.Config.Labels.'com.docker.compose.project' -ne $projectId -or
    $container.Config.Labels.'com.supabase.cli.project' -ne $projectId) {
  throw 'Container project labels mismatch; stop here.'
}

$volume = (docker volume inspect $volumeName | ConvertFrom-Json)[0]
if ($LASTEXITCODE -ne 0) { throw 'Volume inspect failed; stop here.' }
if ($volume.Labels.'com.docker.compose.project' -ne $projectId -or
    $volume.Labels.'com.supabase.cli.project' -ne $projectId) {
  throw 'Volume project labels mismatch; stop here.'
}

# Only after all workdir/name/label checks pass may the task stop the exact ID
# and remove the exact volume name. Check each exit code before the next call.
```

Do not paste the sample through without checking the workdir project ID and the actual label keys/values. Do not include `docker inspect .Config.Env` or raw Supabase CLI status output in logs.

## Local-only role and network fixture boundary

The G3.10 `wms_backend` role without a password, `authenticated` login fixture, and temporary Docker-gateway `pg_hba` trust rule existed only inside the disposable local container to run Prisma integration tests. Never copy the passwordless role, trust rule, local credentials, or test settings to Production. Production role credentials and network policy require the approved secret manager and platform runbook.

## G3.10 evidence state

The G3.10 project ID was `smartwms-g310-0522da81`; its temporary workdir config still identifies that synthetic project. G3.11's Docker inventory found zero containers and zero volumes when filtering by either project label and by the exact expected database container/volume names. No resource needed deletion; no `dev-postgres` or pre-existing volume was targeted. The earlier `db push --dry-run` exit 1 is recorded in the remediation plan; do not repeat it in G3.11. Local `migration up` and the CP5 integration suite had already passed in G3.10.
