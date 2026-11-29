# G3.9 platform evidence checklist

For Owner/platform operator completion. Return sanitized findings only. **Never attach secret values, connection URLs, JWTs, Auth user records, function payloads, object keys, or Storage object contents.** Use `present`/`absent` for secrets and `<ADMIN_UUID_n>` placeholders in any local notes.

## Edge Function inventory

Repo evidence: three slugs appear in Flutter's `AiRemoteDataSourceImpl`; Riverpod currently binds `UnavailableAiRemoteDataSource`, and `supabase/functions/` source is absent. No deployed status or source was verified.

| Field | `parse-intent` | `query-stock` | `create-draft-order` |
|---|---|---|---|
| Deployed status (deployed/disabled/not found) | `[ ]` | `[ ]` | `[ ]` |
| Project/region reference (masked) | `[ ]` | `[ ]` | `[ ]` |
| Deploy timestamp and source repository/ref | `[ ]` | `[ ]` | `[ ]` |
| Source bundle SHA-256 / immutable version | `[ ]` | `[ ]` | `[ ]` |
| JWT verification (`verify_jwt`) and custom verification | `[ ]` | `[ ]` | `[ ]` |
| Caller(s), owner and active app version(s) | `[ ]` | `[ ]` | `[ ]` |
| Tables / RPCs / Storage operations and least privileges | `[ ]` | `[ ]` | `[ ]` |
| Referenced secret names + present/absent only | `[ ]` | `[ ]` | `[ ]` |
| Rotation owner and last-rotated metadata (no value) | `[ ]` | `[ ]` | `[ ]` |
| Evidence reference and reviewer | `[ ]` | `[ ]` | `[ ]` |

For each function, confirm whether it creates a Supabase client with a user token, anon/publishable key, or `service_role`; report the identity and permissions, never the credential. Include sanitized function/deployment inventory, not request or Auth logs. Record any cron, webhook, job, mobile release, external integration, legacy RPC caller, or Dashboard consumer.

## Other service-role consumers

- [ ] Nest `RoleProvisioningService`: confirm deployed runtime secret name is present/absent, custodian, version/rotation date and access boundary; do not disclose value.
- [ ] Edge functions and Dashboard jobs: identify any `service_role` use with source hash and required operations; if none, record how that was verified.
- [ ] Root helper `supabaseClient.js` reads generic `SUPABASE_KEY`; identify key class/presence without sending the value. Do not run `testSupabase.js` (it selects and logs rows from `your_table`).
- [ ] Confirm no Flutter/browser bundle contains a privileged key; provide static scan result only.

## Role-admin operations

- [ ] Owner-approved primary/backup operators and their identity verification/MFA process; keep IDs in the approved secret system, not this file.
- [ ] Runtime allowlist `ROLE_PROVISIONER_ADMIN_IDS` confirmed present and limited to designated operators; provide count/status only.
- [ ] Server-side Auth Admin key presence, custodian, rotation owner/date and deployed service boundary confirmed; never include value.
- [ ] `trusted_role_change_audit` retention, monitoring/alerts for PENDING/FAILED, and reconciliation owner confirmed.
- [ ] Role change/revocation procedure approved: DB role registry is live authority; next Nest request observes revoke; identity JWT may remain valid until expiry. State maximum JWT TTL and whether refresh sessions are revoked.
- [ ] Partial failure procedure tested/reviewed for Auth metadata mirror succeeding while DB registry update fails; no direct client/SQL repair.
- [ ] Break-glass and two-person approval decisions recorded; `wms_backend` provisioning/credential rotation owner identified.

## Storage, extensions and default ACLs

- [ ] Storage schema/config, buckets, policies and external callers inventoried; report metadata scope only, not bucket object keys or bytes.
- [ ] For each extension below, platform operator confirms Production version/schema/owner and local Supabase version/schema; no extension-owned DDL is added to the app migration chain.

| Extension | Production metadata | Owner class | Local comparison |
|---|---|---|---|
| `pg_stat_statements` | 1.11, `extensions` | Platform-managed | `[ ]` |
| `pgcrypto` | 1.3, `extensions` | Platform-managed | `[ ]` |
| `uuid-ossp` | 1.1, `extensions` | Platform-managed | `[ ]` |
| `plpgsql` | 1.0, `pg_catalog` | PostgreSQL core | `[ ]` |
| `supabase_vault` | 0.3.1, `vault` | Supabase-managed; local G3.7 image recorded as 0.3.2 | `[ ]` |

The baseline dump did not restore extension members (51 extension columns, two extension views and extension routines). The `vault` schema was out of scope. Confirm the remaining local version parity and required extension dependencies from metadata only.

The table below is the Production-side `default_privileges` catalog inventory grouped by grantor/owner, schema, object type and grantee. It is an expected-side reference, **not** a complete local-vs-Production diff: G3.7 recorded 96 differing ACL entries but did not retain the per-entry local comparator. Operator: provide a similarly grouped, scrubbed local result and classify each delta before declaring parity. `f` = functions, `r` = tables, `S` = sequences.

| Ownership class | Owner/grantor | Schema | Object type | Grantee | Privileges | Grantable | ACL rows | Local comparison |
|---|---|---|---|---|---:|---:|
| App migration principal | postgres | public | f | anon | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | f | authenticated | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | f | postgres | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | f | service_role | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | r | anon | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | r | authenticated | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | r | postgres | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | r | service_role | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | S | anon | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | S | authenticated | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | S | postgres | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| App migration principal | postgres | public | S | service_role | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | extensions | f | postgres | EXECUTE | yes | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | extensions | r | postgres | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | yes | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | extensions | S | postgres | SELECT, UPDATE, USAGE | yes | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | f | anon | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | f | authenticated | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | f | postgres | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | f | service_role | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | r | anon | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | r | authenticated | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | r | postgres | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | r | service_role | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | S | anon | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | S | authenticated | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | S | postgres | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | graphql_public | S | service_role | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | f | anon | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | f | authenticated | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | f | postgres | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | f | service_role | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | r | anon | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | r | authenticated | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | r | postgres | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | r | service_role | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | S | anon | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | S | authenticated | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | S | postgres | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_admin | public | S | service_role | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_auth_admin | auth | f | dashboard_user | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_auth_admin | auth | f | postgres | EXECUTE | no | 1 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_auth_admin | auth | r | dashboard_user | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_auth_admin | auth | r | postgres | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | no | 8 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_auth_admin | auth | S | dashboard_user | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |
| Supabase/platform-managed | supabase_auth_admin | auth | S | postgres | SELECT, UPDATE, USAGE | no | 3 | Pending: local comparator unavailable (Docker off) |

## `public.your_table` and backup/restore

- [ ] Owner/schema owner, relation and sequence owner, sequence `OWNED BY`, dependencies, constraints/indexes/defaults, RLS/policies/grants and triggers/routines documented from catalog metadata only.
- [ ] Repo has a `testSupabase.js` helper reference; identify external/deployed callers and the table's creation source. Do not select table rows or drop/rename the table or sequence.
- [ ] G2.1 evidence (Owner statement in this conversation): full PostgreSQL dump restored successfully on local environment. This is separate from the G3.7 schema-only restore. Confirm only sanitized restore metadata if needed.
- [ ] Separately document whether service config, global roles/passwords, Dashboard/JWT settings, Edge source/secrets, Storage metadata and Storage object bytes have recoverable backups. A PostgreSQL dump alone does not establish those service-level restores.

## Owner/platform sign-off

- [ ] Edge and deployed `service_role` consumer inventory complete.
- [ ] Role-admin allowlist, audit/reconciliation, rotation and revoke/session policy accepted.
- [ ] Storage scope and extension/default-ACL deltas reviewed.
- [ ] `your_table` owner/dependency/callers classified without data reads.
- [ ] CLI packaging proposal reviewed; local-only chain replay passes on a fresh unlinked workdir after Docker is available.
- [ ] Evidence references and sign-off owner/date: `[ ]`
