# G3.9 CLI packaging proposal — review only

Status: **proposal only; no migration files were moved, copied into the active path, or executed in G3.9.** Docker daemon was unavailable, so no local Supabase workdir/database was created.

## Current CLI input

The pinned CLI is Supabase 3.4.0. Its `db push --help` and `db reset --help` show that local is the default target and that `--remote` is an explicit alternative. The active repo config is `supabase/config.toml`; it has no migration-path override, uses a synthetic project id, and no `supabase/.temp/project-ref` is present. Supabase CLI scans `<workdir>/supabase/migrations/`.

| Current active candidate | SHA-256 | Proposed treatment |
|---|---|---|
| `20261113000001_create_stock_ledger.sql` | `37571733D11F5E67A69061C5CD86329FB5861575F4BB30A4CCBFDEA7174772B9` | Preserve exact bytes in archive outside active migration folder |
| `20261113000002_create_idempotency_keys.sql` | `603955A050D1A703BC4E1EDAEA185111FE16E145AE12C7911148B8F84D2A96BF` | Preserve exact bytes in archive outside active migration folder |
| `20261113000003_add_approved_by_to_warehouse_orders.sql` | `F639EBF293C4BC365E1243DC4FE678EA02E88D63003960A436CDC1F8A8BC2CAA` | Preserve exact bytes in archive outside active migration folder |
| `20261113000004_add_inventory_constraints.sql` | `D7983B36C345C61052D98F4E35FA546B791CC2340F4C8379E0163CD310BD8DC3` | Preserve exact bytes in archive outside active migration folder |
| `20261113000005_rls_stock_ledger_idempotency.sql` | `CF5AE73B5E82F9E969D5BCBB770928CAD66FB0DB6610C5F326180AD91399DBFC` | Preserve exact bytes in archive outside active migration folder |

The G3.7 chain currently lives under `backend/sql/task_db_04e/canonical_chain_g37/`, not in the CLI input directory. If both sets are placed in the active directory, the older 20261113 candidates sort before the 20261128 chain and are eligible to run first when absent from history. Do not simply copy the G3.7 SQL files into the current directory.

## Proposed review diff for a later phase

Subject to independent approval of the G3.7 chain and its external blockers:

1. Create an archive sibling outside `supabase/migrations/`, for example `supabase/candidate_archive/task-db-04e/`.
2. Copy the five old candidate files byte-for-byte into that archive and add a manifest containing the names and hashes above. Verify source and archive SHA-256 equality before changing the active directory.
3. In one reviewable diff, remove the five originals from the active CLI input folder and install only the five approved G3.7 canonical files there. Keep the archive copies; do not rewrite their contents or rename them to appear applied.
4. Verify the active folder contains exactly the five intended canonical timestamps; verify archive hashes match this manifest; verify the G3.7 chain hashes match the remediation plan.
5. In a new temporary workdir, validate `remotes=[]`, no link/project-ref cache, `seed.enabled=false`, and only the intended migrations. After Docker is available, run local `supabase db reset --no-seed` and `supabase db push --dry-run --skip-vault` without `--remote`; verify the migration history and catalog locally. Never use this workdir with a linked project.

This proposal has **not** performed the copy/move or selected a production strategy. The baseline intentionally mirrors legacy broad policies/RPC grants; keep application/API traffic disabled until all five migrations and the validation gate finish. Existing baseline adoption also requires exact object-by-object schema comparison before a local-only history rehearsal.

## G3.9 checks performed

- CLI 3.4.0 version and help read; no `db reset` or other mutating command invoked.
- All five old candidate hashes and all five G3.7 chain hashes computed. Old candidates still have the hashes listed above.
- `docker info` failed because the Docker Desktop Linux engine named pipe is unavailable. No workdir/container was created and no rehearsal command was run. This is a hard stop for local packaging validation in this phase.
- No project was linked; no remote target was used; no migration/history/DDL/DML/seed command was executed.
