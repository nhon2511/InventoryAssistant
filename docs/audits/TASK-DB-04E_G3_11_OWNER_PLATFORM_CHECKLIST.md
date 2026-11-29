# G3.11 Owner/platform evidence checklist

Return sanitized metadata and evidence references only. **Do not send secret values, connection URLs, passwords, keys, tokens, JWTs, Auth records, business rows, function payloads, Storage object keys, or object contents.** Record `present` / `absent` for secrets. Use placeholders such as `<ADMIN_UUID_n>` for operator identities; keep actual identities in the approved access system.

## Edge Functions and deployed consumers

Complete one row for each slug: `parse-intent`, `query-stock`, `create-draft-order`.

| Evidence field | Owner/operator response |
|---|---|
| Dashboard deployed / disabled / not found and deployment timestamp | `[ ]` |
| Project/region reference masked | `[ ]` |
| Source repository/ref and immutable source bundle hash | `[ ]` |
| JWT verification setting and any custom JWT checks | `[ ]` |
| Callers, active app versions, owner, jobs/webhooks/external consumers | `[ ]` |
| Database tables and operations required (read/insert/update/delete) | `[ ]` |
| RPC names and execute privileges required | `[ ]` |
| Storage calls/permissions required | `[ ]` |
| Database identity used: user JWT, anon/publishable, or privileged server identity | `[ ]` |
| Referenced secret **names** and `present` / `absent` only | `[ ]` |
| Secret custodian, rotation owner/date/version; no value | `[ ]` |
| Evidence location, reviewer and date | `[ ]` |

Include Edge Functions, backend jobs, schedules, webhooks, Dashboard jobs, mobile versions and legacy RPC callers. Do not provide request logs or payloads.

## Role-admin operations

- [ ] Owner-approved primary/backup operator process; identities are maintained outside this checklist and repo.
- [ ] `ROLE_PROVISIONER_ADMIN_IDS` allowlist presence, operator count, approver and rotation/review owner confirmed; no UUID values here.
- [ ] Auth Admin secret name and `present` / `absent`, custodian and rotation date confirmed; no secret value.
- [ ] Audit handling documented for PENDING/APPLIED/FAILED, monitoring, retention, alerting and reconciliation owner.
- [ ] Session policy states JWT maximum TTL, how stale elevated claims are handled, and whether refresh sessions are revoked on demotion/revocation.
- [ ] Partial failure handling reviewed for Auth metadata mirror success with trusted-role registry failure.
- [ ] Break-glass and two-person approval decisions recorded.
- [ ] Production `wms_backend` credential provisioning/rotation uses approved secret management; do not copy the local passwordless test role or local HBA trust rule.

## Storage scope and restore

- [ ] Storage schema/config and project-level status inventoried; schema-only baseline limitation acknowledged.
- [ ] Bucket names, policies, lifecycle/config and app/external consumers identified; omit object keys, user metadata and object contents.
- [ ] Backup/restore evidence states whether object bytes are covered, retention/frequency, restore test date and verified scope.

## `public.your_table`

- [ ] Table and sequence owner; sequence `OWNED BY`; creation source and intended purpose documented from metadata only.
- [ ] Constraints, indexes, defaults, RLS/policies, grants, triggers, routines and catalog dependency references classified without row reads.
- [ ] Repo, deployed and external consumers identified; attach source/deployment references, not row samples.
- [ ] Owner decides retain/deprecate/migrate in a future reviewed task. Do not drop or rename based on this checklist alone.

## Extensions and default privileges

For each delta, compare Production metadata with the local platform using `(owner/grantor, schema, object type, grantee, privileges, grant option)`. Explain whether it is platform-owned or app-owned, the behavior/migration/restore impact, and the disposition owner. Do not recreate platform objects in the app migration chain.

| Extension/default ACL difference | Production metadata reference | Local metadata reference | Owner class and explanation | Impact / disposition owner |
|---|---|---|---|---|
| `[ ]` | `[ ]` | `[ ]` | `[ ]` | `[ ]` |

G3.12 local comparison (PostgreSQL 17.12 Supabase local, exact tuple `(schema, owner/grantor, object type, grantee, privilege, grant option)`): Production metadata contains 180 rows; local platform contains 321. Exact comparison: 27 Production tuples are absent locally and 168 local tuples are Production-absent. The largest classes are platform schemas/owners (`storage`, `realtime`, `graphql`, `graphql_public`, `supabase_functions`, `auth`, `extensions`) and grants to `anon`, `authenticated`, `service_role`, `postgres`, `dashboard_user`; public default ACL entries also differ by owner/grantee. This is a platform baseline mismatch requiring operator explanation per exact row before restore parity or migration adoption is accepted; do not copy platform ACL into app migrations. Detailed row data stays in saved metadata/outside repo; no SQL bodies or records are attached here. The old 96-difference count was from an earlier non-retained comparator and is superseded by this fresh 27/168 exact-set result; counts use the currently saved Production metadata and local PG17.12 catalog.

| Object / ACL delta | Classification | G3.12 evidence | Owner action |
|---|---|---|---|
| `pg_stat_statements` 1.11, `pgcrypto` 1.3, `uuid-ossp` 1.1, `plpgsql` 1.0 | Platform-managed extensions; do not create/manage in app migrations | Production and local versions/schema match | Platform operator confirms platform lifecycle/restore behavior |
| `supabase_vault` Production 0.3.1 vs local 0.3.2, in `vault` | Platform-managed extension mismatch, not app-owned | Production saved catalog vs local PG17.12 `pg_extension` metadata | Operator identifies supported pin/upgrade policy; exclude from app baseline |
| Production default ACL tuples (180) vs local (321), delta 27 Production-only / 168 local-only | Primarily platform-owned ACLs across platform schemas; `public` rows require ownership-aware review | Exact comparator executed in memory; grouped schemas/owners/grantees above | Operator explains all deltas by owner/schema/type/grantee/privilege/grant-option; no broad copy/revoke |
| 51 extension-owned columns, 2 extension views and extension routines missing from schema-only baseline restore | Platform objects omitted/unsupported in artifact scope | G3.7 baseline restore limitation, not proof of absence in Production | Platform operator supplies a supported local platform baseline and extension restore evidence |

The comparison is catalog-only and does not establish service compatibility. Do not paper over mismatches with blanket default privileges or extension version changes.

## G2.1 full PostgreSQL restore and service scope

- [ ] Reference the Owner-provided G2.1 statement that a full PostgreSQL dump restored locally; provide a sanitized report with artifact fingerprint, client/server versions, exit status, timestamp and included database scope. Do not attach/open the dump or records.
- [ ] Separately confirm backup/restore scope for Supabase service configuration, global role definitions/passwords, Dashboard/JWT settings, Edge source/deployments/secrets, Storage configuration and Storage object bytes.
- [ ] Identify the evidence owner and date for each item; mark unverified scope explicitly.

## G3.12 readiness gates

| Gate | Status | Evidence / remaining acceptance criteria |
|---|---|---|
| MVP-ready (auth, inbound, stock lookup, CP5 outbound via Nest; no Flutter stock/ledger writes) | **PARTIAL** | Backend CP5 real-Prisma local PG17 suite 11/11; Nest unit suite 184/184; targeted Flutter tests 17/17 after async expectation fix. Active code routes AI screen but its provider uses `UnavailableAiRemoteDataSource`; product route remains visible and needs Owner scope decision. External Edge callers/deployments remain unknown. |
| Platform evidence complete | **BLOCKED** | Edge/service-role inventory, role-admin operator/allowlist/session/audit runbook, Storage scope, `your_table` owner/dependencies, extension/default ACL explanations are outstanding. |
| Migration adoption rehearsed | **PARTIAL** | Supabase CLI 3.4.0 local clean-platform workflow applies the five active G3.7 versions and catalog assertions pass. Adoption onto Production's schema-only baseline/history-absent state has not been rehearsed/approved; no Production history marker. |
| Backup/rollback ready | **BLOCKED** | G2.1 full PostgreSQL restore is Owner-reported, sanitized evidence not attached/independently verified; service config, global roles/credentials, Edge and Storage bytes are outside that database restore proof. Rollback/restore decision and verified recovery point are not signed off. |

### G3.12 local role bootstrap boundary

- Canonical migration `20261128103000_cp5_authz_cutover.sql` has a fail-fast preflight for `wms_backend`: LOGIN and no SUPERUSER, CREATEDB, CREATEROLE, REPLICATION or BYPASSRLS. It grants schema USAGE, table SELECT needed by the Nest adapter, narrowly scoped INSERT/UPDATE column grants for orders/items/inventory, INSERT-only ledger, scoped idempotency/reservation mutations, and role/audit writes. Client-facing `authenticated` has read-only catalog/inventory/order access and own-profile fields; anon receives no app-table grants after cutover. Ledger grants do not include UPDATE/DELETE/TRUNCATE. RLS complements the SQL grants; Nest remains the business authorization boundary for this trusted cross-row DB role.
- Neither canonical SQL nor migration contains a password or an HBA trust rule. The local G3.12 role was bootstrapped with restricted attributes and no credential only inside the verified disposable Supabase container. This is not a Production credential model.
- Production operator runbook must create the role through an approved privileged channel, verify attributes/grants, set a unique credential using an interactive/secret-safe method without shell history/process arguments/log capture, place it in the approved secret manager, grant access only to Nest runtime, rotate/overlap/revoke under change control, and verify pooler username format via secret-backed configuration. Never use passwordless login or HBA trust in Production. Do not store a real role name secret, password, or token in repo/checklist.
- The current auth signup inserts only `{id, full_name, phone_number}`; it omits client-supplied `role`, relying on DB default STAFF. This matches the profile INSERT column grant after cutover.

## Sign-off

- [ ] Edge/service-role inventory complete.
- [ ] Role-admin operation and session policy accepted.
- [ ] Storage/object-byte restore scope accepted.
- [ ] `your_table` ownership and consumers classified.
- [ ] Extension/default-privilege deltas explained per role/schema/type/grantee.
- [ ] G2.1 sanitized restore evidence and service-level restore gaps recorded.
- [ ] Owner/operator, evidence references and review date: `[ ]`.

## G3.13 MVP decision checklist

Scope: MVP is auth, inbound receiving, inventory lookup, and outbound CP5 through Nest. AI and Storage are deferred; their implementation/deployment is not considered complete. Keep all deployed functions and `public.your_table`/sequence unchanged.

Please answer only with sanitized status/evidence references. Never provide secret values or user/warehouse records.

1. **Edge:** For `parse-intent`, `query-stock`, and `create-draft-order`, is each deployed? What repo/version hash and JWT-verification setting? What in-repo, mobile, job, webhook, or external callers remain? Does any caller use the six MVP tables, legacy RPC, or `service_role`? `[ ]`
2. **Role operator:** Is the single Owner-designated MVP role operator appointed? Is the server allowlist configured and reviewed? What is the access/revoke/session-refresh policy? `[ ]`
3. **Secrets:** List secret *names* and `present`/`absent`, custodian and rotation owner/date only. Confirm the `wms_backend` credential is available only to Nest through the approved secret manager. `[ ]`
4. **Storage:** Is Storage used by any deployed or external consumer? Confirm MVP deferral and retain all buckets/objects/config unchanged. `[ ]`
5. **Database recovery:** Reference the previously reported G2.1 full PostgreSQL dump restore; state the current database backup/recovery point and the Owner-approved rollback/restore decision. This answer covers database scope only. `[ ]`

### MVP acceptance gates (supersede G3.12's platform-wide scope for MVP)

| Gate | Acceptance evidence | Status |
|---|---|---|
| Canonical migrations | Five active canonical versions apply in isolated Supabase CLI/PostgreSQL 17 clean-platform rehearsal; hash/history/catalog assertions pass. Production adoption still requires exact baseline comparison and an approved history/adoption method. | Local PASS; Production adoption OPEN |
| CP5 integration | Real Prisma adapter on PostgreSQL 17 passes confirmation, reservation, idempotency/retry, rollback, concurrency, constraints and permission fixtures. | PASS, 11/11 local |
| Auth/role | JWT verified by Nest; client cannot set role; STAFF is default; one designated server-side role operator; restricted `wms_backend` with secret-manager credential; revoke/demotion invalidates server authorization despite old JWT. | Code/local tests PASS; Operator evidence OPEN |
| Database backup and rollback | G2.1 local full-database restore is accepted as previously reported database-level evidence. Before MVP cutover, name the current database recovery point, demonstrate restore assurance for that scope, and approve a concrete rollback/forward-recovery decision. | Prior report recorded; current recovery/rollback OPEN |
| App ACL/RPC | Rehearse the least-privilege cutover on an exact reviewed baseline; close 138 excessive core table grant tuples, eight routine EXECUTE grants and 36 exposed public default ACL entries; decide/rehearse sequence defaults; verify column grants. | OPEN; no Production change |
| External caller compatibility | Owner/operator confirms whether any deployed consumer depends on the current broad table grants or legacy RPC before those privileges change. Do not disable/remove Edge functions. | Evidence OPEN; blocks privilege cutover if dependent caller exists |

### Deferred or outside the MVP gate

- AI model/Edge integration, deployment/source/JWT and external caller completion: deferred to AI phase. The short Edge question above remains necessary before a privilege cutover that might affect an existing caller; lack of evidence is not permission to disable a function.
- Storage schema/configuration, bucket policy, external consumers and object-byte backup: deferred to Storage phase if the answer confirms no MVP dependency. No bucket/object is changed here.
- `supabase_vault` version drift: platform-managed; address only if a verified MVP dependency or platform support requirement is identified. Other extensions remain platform-managed and are not recreated by app migrations.
- Supabase-managed schema/owner default ACL differences are excluded from MVP parity; review them only for a confirmed service/platform dependency. The offline app comparator is `docs/audits/TASK-DB-04E_G3_13_APP_ACL_COMPARATOR.md` and reads only saved metadata.
- `public.your_table` and its sequence are retained and classified legacy/demo for MVP. Owner/dependency classification may continue as platform housekeeping; do not drop/rename them.

### G3.14 ACL delta evidence update

- [x] Local-only ACL draft and rehearsal documented at `docs/audits/TASK-DB-04E_G3_13_APP_ACL_COMPARATOR.md`.
- [ ] Edge/platform operator: provide deployed status, source/hash, JWT setting, callers, and DB/RPC rights for each slug and external job. Do not send secret values.
- [ ] Confirm whether any deployed caller depends on service_role grants or `confirm_outbound_order(uuid)`; until confirmed, these rights remain on hold and the G3.7 revocation ordering blocks privilege cutover.
- [ ] Provide sanitized read-only column ACL evidence and confirm restricted `wms_backend` role attributes/grants; never provide its credential.
- [ ] Review the G3.7 intermediate revocation window, exact baseline/adoption method, sole role operator/session policy, current recovery point, and rollback decision.

G3.14 local outcomes: updated ACL draft rerun succeeded; injected failure rolled back; CP5 real-Prisma PostgreSQL 17 tests 11/11, Nest tests 184/184, targeted Flutter tests 17/17. These do not verify remote state. Service role, Edge, Storage and `your_table` are not marked verified by this checklist.

G3.14 app-impact gate: Flutter auth source still INSERTs a profile after Supabase Auth signup. The draft denies this write and preserves only `profiles SELECT`; move profile creation to a trusted provisioning path and test signup end-to-end before any cutover. This checklist does not treat the current signup flow as ready.

### G3.15 signup provisioning update

- [x] Local draft trigger provisions exactly one profile and STAFF registry row on `auth.users` insert, ignores role metadata, and rolls back the Auth insert when provisioning fails.
- [x] Flutter no longer writes `profiles` directly; pending email confirmation has a dedicated UI state and confirmation message.
- [x] Local Nest `/api/v1/auth/me/role` reads the live local registry and returns STAFF; local CP5/Auth suite passed 12/12.
- [ ] Production migration order remains blocked: G3.7 authz migration revokes service_role grants before the later compatibility hold. Resolve Edge/job caller inventory and produce a reviewed no-interruption chain before any cutover.
- [ ] Verify Production adoption/history, table owner/column ACL and `wms_backend` role evidence. Confirm role operator/secret-manager and recovery/rollback gates.

The local Auth test used synthetic users and loopback-only credentials held in process memory. It stubbed JWT cryptographic verification for the Nest route assertion, so the endpoint-to-database role lookup is proven locally while JWKS verification remains separately covered. No secrets are recorded in this checklist.

## Dashboard and repository evidence update — 2026-11-29

Dashboard facts below are **Owner-reported** in this task; the agent did not access the Production Dashboard or independently capture its state. They describe the state reported by the Owner at that time.

| Edge Function | Owner-reported Dashboard deployment state | Source/hash and deployed JWT settings | Consumer/privilege status |
|---|---|---|---|
| `parse-intent` | Not deployed | Not applicable to a currently deployed function | Current deployed Edge consumer closed by Owner report; other repo/external consumers still require inventory. |
| `query-stock` | Not deployed | Not applicable to a currently deployed function | Current deployed Edge consumer closed by Owner report; other repo/external consumers still require inventory. |
| `create-draft-order` | Not deployed | Not applicable to a currently deployed function | Current deployed Edge consumer closed by Owner report; other repo/external consumers still require inventory. |

- Owner reports **no Edge Functions are deployed** and **no Custom Edge Function secrets** exist. Only Supabase Default secrets are present; leave them unchanged. No secret values or names were requested or recorded.
- This closes the currently deployed Edge Function branch of the blocker only. It does not establish that Nest is not deployed, or rule out hosting cron/jobs, webhooks, manually configured workflows, direct PostgREST/RPC clients, or other projects/external services.
- Repo/config/docs scan: only `.github/workflows/flutter-ci.yml` was found. It creates a test `.env` using synthetic `SUPABASE_URL` and `SUPABASE_ANON_KEY` values; it does not configure the service-role key or deploy Nest. No Dockerfile, Compose file, platform hosting manifest, backend deployment workflow, cron/scheduler integration, or queue worker was found. `backend/package.json` has generic `start:prod` and `deploy` scripts, which do not establish whether or where a backend is deployed.
- One in-repo privileged Nest callsite exists: `backend/src/auth/role-provisioning.service.ts` reads configured `SUPABASE_SERVICE_ROLE_KEY` and uses it for Supabase Auth Admin `PUT /auth/v1/admin/users/{id}` to mirror a role claim. The key is optional in environment validation; if absent, role provisioning returns unavailable. This code path is not evidence of a deployed consumer. Actual `.env` contents were not inspected.
- MVP role operator decision: **the Owner is the sole role operator**. Keep the Owner identity in the approved access system; do not add a UUID/name here. When Nest is deployed, configure its required credential only in that hosting platform's secret manager. No credential has been supplied, read, or configured by this task.

### Updated ACL-hardening blocker

The absence of deployed Edge Functions and Custom Edge secrets is not sufficient to revoke existing database `service_role`/RPC grants. Before reviewing/applying the gated hardening migration, obtain sanitized evidence for Nest deployment status and host/source version, any host cron/job/workflow/webhook consumers, and any direct database/RPC consumers outside this repository. Confirm whether the Nest role-admin Auth Admin call is active in a deployed host. Record only secret **names** and present/absent status, never values. If Nest is deployed, keep its Auth Admin credential in that host's secret manager. Continue to preserve compatibility grants until the complete consumer inventory and Owner approval are recorded.
