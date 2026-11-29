# G3.13 offline application ACL comparison

Date: 2026-11-28. Source: saved G3.6 Production `catalog_metadata.json` outside the repository. This is a deterministic offline comparison; it does not connect to Supabase or inspect records.

Run from the repository root:

```powershell
pwsh -NoProfile -File scripts/audits/compare-wms-app-acl.ps1 `
  -CatalogMetadataPath '<protected-path-to-catalog_metadata.json>'
```

## Scope and exclusions

- Default ACL: `public` schema, owner `postgres` (the app migration owner), API grantees `PUBLIC`, `anon`, `authenticated`, `service_role`, and `wms_backend`.
- Relation grants: six MVP business tables `profiles`, `products`, `locations`, `inventory_items`, `warehouse_orders`, and `warehouse_order_items`, for `anon`, `authenticated`, `service_role`, and `wms_backend`.
- Routine grants: `public.confirm_outbound_order(uuid)` and `public.update_updated_at_column()` for `PUBLIC`, `anon`, `authenticated`, `service_role`, and `wms_backend`.
- Supabase-managed schemas/owners and their ACLs are excluded. `public.your_table` and its sequence are classified legacy/demo and excluded from the MVP comparison; they remain untouched and must not be dropped.
- The saved export does not contain column-level grants or a complete role inventory. The comparator cannot prove profile column-grant parity or whether `wms_backend` exists; it reports the absence of observed grants only.

## Exact comparison result

### Default privileges

Production has **48** default ACL entries on `public` owned by `postgres`; **36** entries concern API grantees and fail the least-privilege target. The target is no default access for API roles on future app tables, sequences, or functions.

| Object type | Grantee | Privileges present | Entries | Result |
|---|---|---|---:|---|
| table (`r`) | `anon` | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | 8 | Mismatch |
| table (`r`) | `authenticated` | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | 8 | Mismatch |
| table (`r`) | `service_role` | DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE | 8 | Mismatch |
| sequence (`S`) | `anon` | SELECT, UPDATE, USAGE | 3 | Mismatch; canonical migration has no sequence-default revoke |
| sequence (`S`) | `authenticated` | SELECT, UPDATE, USAGE | 3 | Mismatch; canonical migration has no sequence-default revoke |
| sequence (`S`) | `service_role` | SELECT, UPDATE, USAGE | 3 | Mismatch; canonical migration has no sequence-default revoke |
| function (`f`) | `anon` | EXECUTE | 1 | Mismatch |
| function (`f`) | `authenticated` | EXECUTE | 1 | Mismatch |
| function (`f`) | `service_role` | EXECUTE | 1 | Mismatch |

All grant options are false. The canonical cutover migration revokes default table privileges and function EXECUTE from these API roles, but does not revoke sequence defaults. The sequence discrepancy needs an explicit reviewed decision before the migration-adoption gate passes. Current MVP tables use UUID keys; this does not excuse unreviewed defaults or establish safety for future sequences.

### Existing table grants

For each of the six tables, Production grants all eight PostgreSQL 17 table privileges to each of `anon`, `authenticated`, and `service_role`: `DELETE`, `INSERT`, `MAINTAIN`, `REFERENCES`, `SELECT`, `TRIGGER`, `TRUNCATE`, `UPDATE`.

- Observed: **144** tuples.
- Desired table-level tuples from the canonical cutover: `authenticated|<each of six tables>|SELECT|grantable=false` (**6** tuples).
- Exact matches: **6** SELECT tuples for `authenticated`.
- Excess: **138** tuples: 48 for `anon`, 42 for `authenticated` (seven extra privileges on each table), and 48 for `service_role`.
- Observed grants to `wms_backend`: **0** in this export. The migration requires a separately provisioned restricted role and then grants CP5-specific SELECT/INSERT/UPDATE rights. This export alone cannot establish role existence.
- The expected self-profile `INSERT(id, full_name, phone_number)` and `UPDATE(full_name, phone_number)` column grants are not represented by the saved relation-grants section. They need a column-privileges catalog capture before adopting the change.

### Existing routine grants

The saved catalog contains **8** application-role grants: EXECUTE on each of `confirm_outbound_order(uuid)` and `update_updated_at_column()` for `PUBLIC`, `anon`, `authenticated`, and `service_role`. The canonical authz cutover target is zero for these grantees (and `wms_backend`); all eight are mismatches. Do not drop or alter functions as part of this comparison.

## MVP gate disposition

- **Must close before MVP cutover:** apply/rehearse the canonical least-privilege authz chain against a verified baseline; confirm `wms_backend` restricted role and credentials through operator evidence; close all 138 broad table-grant tuples and all eight routine grants; decide/rehearse future sequence default ACL; obtain column-level ACL metadata; pass CP5 integration and auth/role acceptance; have a database backup/restore reference plus an accepted rollback plan.
- **Can defer to AI/Storage phase:** deployed Edge Function source/callers/JWT/permissions and AI integration readiness; Storage schema/config/consumers/object-byte backup. Do not disable/delete deployed functions without evidence. Repo shows AI provider disabled and no Storage callsite, but this does not prove external callers are absent.
- **Needs Supabase manager/operator evidence:** which Edge slugs are deployed and their caller inventory; sole named role operator/allowlist and session/revoke policy; secret names and presence only/custodian/rotation; confirm Storage is unused by deployed/external consumers; privileged database-role provisioning and secret-manager wiring; column-level grants and baseline/history adoption evidence; database backup/rollback scope and recovery point.

G2.1 is accepted as prior Owner-reported evidence that a full PostgreSQL database dump restored locally. It is database-level only and is not evidence for project/service configuration, global roles/passwords, Edge Functions, Storage configuration, or Storage object bytes.

This report narrows the earlier G3.12 platform-wide ACL comparison: managed schemas and owners do not gate MVP parity. It does not make the current Production grants safe or ready. No Production operation was performed.

## G3.14 — MVP ACL delta review (local/draft only)

Date: 2026-11-28. This section supersedes the G3.13 *target* of zero `service_role` access and authenticated direct reads for all six tables. It does not alter the saved Production evidence or claim any Production change.

### Consumer evidence and selected target

- Current Flutter direct Supabase access verified in source: `profiles` SELECT plus signup INSERT of `id`, `full_name`, `phone_number`. G3.14 intentionally removes all direct client writes, including profile provisioning, to honor the SELECT-only target. Signup will fail until profile provisioning moves to a trusted backend/database path. Flutter does not send or update `profiles.role`. Catalog, stock, report and order workflows use Nest; inventory/order writes use Nest with `wms_backend`.
- Deployed Edge Function/job/external caller evidence is still absent. Therefore preserve all observed `service_role` table grants on six existing MVP tables (48 tuples), 12 saved `service_role` default ACL entries, `service_role` EXECUTE on the legacy RPC, and its current function object. This is a compatibility hold, not a least-privilege approval.
- `confirm_outbound_order(uuid)` stays executable by existing principals only because its G3.7 body is fail-closed; local tests prove it raises and does not perform a write. Do not revoke EXECUTE until callers are inventoried. The helper `update_updated_at_column()` retains service_role EXECUTE, while PUBLIC/anon/authenticated EXECUTE is removed.
- Public/anon/authenticated future defaults are revoked for app-owned public tables, sequences and functions. No defaults are changed in Supabase-managed schemas. `public.your_table` and its sequence remain untouched.

### Saved-catalog before/after comparison

| ACL scope | Saved Production evidence before | Draft target after | Delta / disposition |
|---|---:|---:|---|
| Six MVP relation grants | 144 tuples: anon 48, authenticated 48, service_role 48 | 49: authenticated profile SELECT 1 + service_role 48 | Revoke 48 anon + 47 authenticated tuples; retain service_role pending external caller evidence |
| `confirm_outbound_order(uuid)` and timestamp helper | 8 EXECUTE tuples | 5 | Preserve all four fail-closed legacy RPC EXECUTEs plus helper for service_role; revoke helper EXECUTE from PUBLIC/anon/authenticated |
| `public` defaults for API roles | 36 entries: anon/authenticated 24; no PUBLIC tuple appears in the export, and the draft also revokes PUBLIC, service_role 12 | 12 | Revoke 24 client/PUBLIC table, sequence and function defaults; preserve service_role pending caller evidence |
| Explicit column ACLs | Not included in saved export | No client column ACLs; remove all PUBLIC/anon/authenticated column ACLs on the six MVP tables | Local catalog rehearsal passes; Production column ACL evidence is still required before approval |
| `wms_backend` | No grant tuple in saved export | Canonical Nest role grants remain governed by G3.7; no credential is included | Production existence, attributes, grants and secret-manager wiring need operator evidence |
| `public.your_table` and sequence | Not part of the six-table comparison | Unchanged | Preserve as legacy/demo; owner/dependency open |

The offline comparator now scopes relation ACLs to app-owned `public` objects and roles, reports the saved exact tuple counts above, and explicitly holds service_role grants rather than assuming its consumer list is empty. Saved metadata has no column-level grants, so it cannot prove that portion of the delta.

### Local verification

- Supabase CLI 3.4.0 local-only workflow applied versions `20261128100000` through `20261128105000` in order in isolated project `smartwms-g314b-5c812e47`; no remote link was present. Five G3.7 migrations remained byte-identical (hashes recorded in the remediation plan artifact-fingerprint section); sixth was the review-only G3.14 delta.
- Reapplying the updated ACL draft on local PostgreSQL 17 succeeded. An injected division-by-zero before COMMIT returned nonzero and transaction rollback was verified by unchanged local ACL fingerprint. Migration history contained the six expected versions.
- Local role/claim and legacy RPC fixtures: `backend/test/local-postgres/cp5_prisma.dbtest.ts` passed 11/11 against the real local Prisma adapter/PostgreSQL 17. It checks profile SELECT-only client grants, profile INSERT/UPDATE denial, other client denials, backend grants, service_role compatibility hold and fail-closed RPC behavior.
- Offline Nest suite: 184/184 tests; targeted Flutter auth/order/workflow suite: 17/17. These are local tests; they do not establish Production role/column ACLs or external consumer compatibility.

### Review blockers and disposition

1. **External consumer evidence:** Owner/platform operator must inventory deployed status, source/hash, JWT verification, callers and database/RPC privileges for `parse-intent`, `query-stock`, `create-draft-order`, plus jobs/webhooks. Until then the compatibility hold remains and no service_role or legacy RPC revoke is approved.
2. **Canonical-chain interruption:** G3.7 migration `20261128103000_cp5_authz_cutover.sql` revokes service_role privileges before this later delta would restore compatibility grants. A sequential Production run could interrupt an unknown consumer. Review/reorder the chain against the exact baseline before adoption; this draft does not make the chain safe for Production.
3. **Production evidence gaps:** saved catalog has no column-level ACLs and no role inventory. Obtain sanitized read-only evidence for profile columns, `wms_backend` attributes/grants, exact app-owner defaults and current migration-history/adoption state.
4. **Operational readiness:** single role operator/allowlist and session invalidation policy, secret names/presence/custodian only, current database recovery point and approved rollback/restore remain open.

**G3.14 conclusion:** the SQL delta and comparator are technically reviewable based on local rehearsal. They are **not approved for Production**. External consumer evidence, exact Production column/role evidence, canonical-chain ordering, adoption rehearsal and the separate operational/rollback gates remain blockers. No Production connection or operation occurred.

G3.14 owner / ACL granularity note: the saved `relation_grants` export has no owner field. The comparator now states that limitation. Routine catalog metadata identifies both scoped functions as owned by `postgres`; default ACL rows are explicitly owned by `postgres`. The review SQL now preflights all six scoped table owners and both routine owners as `postgres`, aborting without ACL changes if actual ownership differs. Production table-owner evidence still needs a read-only catalog capture.

| Grantee / owner / object type | Before (saved evidence) | Draft after | Consumer / decision |
|---|---|---|---|
| `anon` / relation owner not represented / six public MVP tables | 48 tuples (all eight table privileges per table) | 0; `REVOKE ALL` from `PUBLIC, anon` covers this principal | No verified MVP direct consumer; anon access removed in draft |
| `authenticated` / relation owner not represented / six public MVP tables | 48 tuples | Only `profiles SELECT`; no client column writes | Flutter profile reads; signup direct profile INSERT is denied and must be replaced with trusted provisioning before cutover. Order/catalog/stock use Nest |
| `service_role` / relation owner not represented / six public MVP tables | 48 tuples | 48 retained | Edge/job/deployed consumer unknown; deliberately held |
| `PUBLIC` / relation owner not represented / six public MVP tables | No tuple in saved relation export | Revoked across six tables | No in-repo direct consumer identified |
| `wms_backend` / canonical app role / CP5 tables | No tuple in saved grant export | Nest adapter rights are established only by canonical local chain; no saved Production tuple to reconcile | Nest CP5 only; Production role/grants/credential availability unverified |
| `PUBLIC`, `anon`, `authenticated` / default ACL owner `postgres` / public future tables, sequences, functions | 24 tuples | 0 | Remove client/PUBLIC inheritance for future app-owned objects |
| `service_role` / default ACL owner `postgres` / same object types | 12 tuples | 12 retained | External consumer evidence incomplete |
| `PUBLIC`, `anon`, `authenticated` / routine owner `postgres` / `update_updated_at_column()` | 3 EXECUTE tuples | 0 | No client direct callsite; preserve trigger function object |
| `PUBLIC`, `anon`, `authenticated`, `service_role` / routine owner `postgres` / `confirm_outbound_order(uuid)` | 4 EXECUTE tuples | 4 retained; implementation is exception-only/fail-closed | Caller inventory missing; no path to bypass ledger/idempotency |
| `public.your_table` owner/dependency | Not included in MVP ACL export | Unchanged | Preserve legacy/demo object and sequence pending owner/caller evidence |

The PostgreSQL role inventory, exact Production table owners, and column ACLs are not in the saved artifact. These are evidence blockers, not inferred matches. The draft still requires a separate technical/security review because canonical migration 003 temporarily revokes held service_role rights before the new delta.
