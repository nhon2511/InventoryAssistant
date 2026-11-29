# G3.16 ACL/RPC migration matrix

Scope is application-owned objects in `public`. Supabase-managed schemas and roles are outside this ACL comparison. This is a local/review artifact; no Production operation was performed.

## Existing G3.7/G3.14/G3.15 chain

| Version | Effect on existing callers / grants | Review finding |
| --- | --- | --- |
| G3.7 `20261128100000` baseline | Establishes broad anon/authenticated/service_role table grants and authenticated `FOR ALL` policies; legacy RPC is executable. | Starting-state behavior; not a least-privilege target. |
| G3.7 `20261128101000` additive | Revokes API/service_role ACL on newly introduced CP5 tables only; those relations did not exist before this version. | No existing-table consumer interruption; preserves the six legacy tables/RPC. |
| G3.7 `20261128102000` state constraints | Replaces `confirm_outbound_order(uuid)` with exception-only body but keeps its EXECUTE grants. | Behavior is broken for an unknown caller before the ACL revocation version. This is not a true compatibility hold. |
| G3.7 `20261128103000` authz cutover | Drops six broad authenticated policies; revokes PUBLIC/anon/authenticated/service_role access on MVP and CP5 tables; revokes helper/RPC EXECUTE; revokes table/function default ACLs. Then grants wms_backend and a limited authenticated surface. | **Committed intermediate outage/security transition.** service_role and RPC compatibility rights are gone at this migration's commit. Sequence defaults are not included in this historical revoke. |
| G3.7 `20261128104000` validation | Validates constraints. No ACL restoration. | Does not close the gap. |
| G3.14 `20261128105000` ACL delta | Revokes anon/authenticated broad table rights; restores ALL service_role rights on the six existing business tables, service_role defaults, and RPC EXECUTE for PUBLIC/anon/authenticated/service_role. | Runs only later; it cannot prevent the G3.7 `03000` commit gap. The RPC is still exception-only after G3.7 `02000`. |
| G3.15 `20261128106000` signup | Revokes EXECUTE on the newly created signup trigger function from API/service roles. | Safe for existing consumers because this routine is new and trigger invocation does not require caller EXECUTE. |

## G3.16 review chain

| Version | ACL/RPC effect | Required state after commit |
| --- | --- | --- |
| `20261128100000` | Same baseline bytes as G3.7. | Legacy grants/RPC present. |
| `20261128101000` | New CP5 tables remain inaccessible to anon/authenticated/service_role; no revocation on the six pre-existing tables. | Existing consumers unchanged. |
| `20261128102000` | Schema/state changes only. Derived copy intentionally leaves the baseline RPC body and EXECUTE grants untouched. | Existing consumers unchanged; legacy RPC remains unsafe, so the chain is not Production-ready. |
| `20261128103000` | Adds `wms_backend` table/column grants and policies only. No DROP POLICY, REVOKE, or default-ACL mutation. | Existing anon/authenticated/service_role access and RPC EXECUTE remain as before; Nest gains its restricted path. |
| `20261128104000` | Constraint validation only. | Compatibility grants unchanged. |
| `20261128106000` | Signup profile/STAFF trigger; withholds EXECUTE on the new trigger routine. | Existing table/RPC grants unchanged. |
| `conditional_hardening/20261128107000` | In one transaction, swaps legacy RPC to fail-closed, revokes EXECUTE on it and trigger helpers, removes broad API/service_role table/column/default ACLs and policies, and keeps only authenticated self-profile SELECT plus wms_backend command grants. | Only after the full Edge/job/external caller inventory and Owner approval. This file is outside the active Supabase CLI path. Its GUC gate is a guardrail, not proof of approval. |

## Rights held until final hardening

| Principal | Compatibility-phase rights | Final gated target |
| --- | --- | --- |
| `anon` | Existing audited Production grants and legacy RPC EXECUTE are not changed by G3.16 compatibility migrations. | No app-owned `public` table/column/routine privileges. |
| `authenticated` | Existing rights remain unchanged during compatibility phase. In-repo Flutter direct data calls have moved to Nest except profile reads, but external callers remain unknown. | Self-profile SELECT only; no direct inventory/order/ledger write or RPC execution. |
| `service_role` | Existing rights on six legacy tables and RPC/helper routines remain unchanged; no grants are added to newly introduced CP5 tables. | No app-owned `public` table/routine/default ACL. Keep Supabase platform role itself. |
| `wms_backend` | Added before any revocation: CP5 SELECT and scoped command grants plus corresponding backend RLS policies. | Retained; runtime credential must be provisioned out of band in the secret manager. |

## Rehearsal evidence

- Supabase CLI `3.4.0`, isolated local Supabase/PostgreSQL 17, project/workdir labels checked, no linked project ref. The active rehearsal workdir had six G3.16 versions (`00000`, `01000`, `02000`, `03000`, `04000`, `06000`); local-only `roles.sql` bootstrapped the restricted `wms_backend` role before migrations. The `07000` file was never put in the active path or history.
- Catalog grant snapshot after baseline and after each of `01000`, `02000`, `03000`, `04000`, `06000` remained `anon profile INSERT=yes`, `authenticated profile INSERT=yes`, `service_role inventory UPDATE=yes`, anon/service_role legacy RPC EXECUTE=yes, and legacy RPC body unchanged. This is intentional compatibility hold, not approval of those rights.
- Gated hardening without the evidence settings failed closed and left ACL snapshot unchanged. An injected error at the end of the hardening transaction rolled all ACL/RPC changes back. Local synthetic gate identifiers then applied hardening successfully; 15/15 catalog postchecks passed, including no anon/authenticated/service_role legacy RPC EXECUTE, no service_role stock update, trigger helper EXECUTE withheld, authenticated profile SELECT retained, and wms_backend ledger INSERT retained.
- Fresh local `db reset --no-seed` initially stopped at compatibility preflight because the disposable DB role was absent. Adding a passwordless `wms_backend` and `wms_test_authenticated` only to that temporary workdir's `supabase/roles.sql` made the fresh reset pass. This confirms a necessary role-bootstrap ordering requirement; do not copy local trust/passwordless settings to Production.
- Real local Auth E2E used an isolated ES256 signing key and the local JWKS endpoint. Valid Auth token passed through the Nest guard and live DB role lookup. Invalid signature, wrong issuer, wrong audience, and expired tokens were rejected. Signup, CP5 real Prisma adapter, and Auth/JWT suite passed 12/12.
- Nest unit tests passed 185/185 and build passed. Flutter auth tests passed 2/2 and `flutter analyze` passed.

## Blockers and disposition

1. No deployed Edge Function, job, or external consumer inventory was supplied. Keep all existing service_role, RPC, anon, and authenticated compatibility rights until those consumers and their JWT/caller requirements are verified. Do not apply `20261128107000` before that evidence and Owner approval.
2. The old RPC is functionally unsafe and bypasses CP5 ledger/idempotency. G3.16 keeps it only through compatibility versions to avoid silently removing unknown call paths; therefore do not apply the compatibility chain to Production until every caller has moved to Nest. The final gated migration must replace its body and revoke EXECUTE atomically.
3. Production `wms_backend` role, restricted attributes, credential issuance/storage, and operator process were not tested or changed. Credentials must be delivered through the approved secret manager/out-of-band process, not SQL or a migration.
4. Production history/adoption from the schema-only baseline, exact column ACL comparison, rollback/restore operation, and Owner/platform evidence remain outstanding. Local migration history is not evidence that Production has been adopted.

**G3.16 conclusion:** local technical review evidence is available. Production cutover is **not ready**; only the final hardening migration may revoke the listed compatibility rights, and it remains blocked on external caller inventory/approval.
