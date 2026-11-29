# G3.7 canonical chain — review only

This directory is a new, isolated review chain. It does not replace, rename, delete, or edit the five historical files in `supabase/migrations/` or review drafts 001–005. Those files remain preserved as historical candidates and are **superseded as deployment proposals only** because their baseline assumptions and CP5 contract differ from the chain below. No Production history is changed by this review.

## Order and intent

1. `20261128100000_baseline_public_app.sql` reproduces the app-owned objects found in the schema-only baseline for `public`: the six Smart WMS tables, their existing constraints/indexes/RLS/policies/grants, and the two public routines. It preserves the old `confirm_outbound_order(uuid)` definition so the next delta can close that legacy path. It deliberately excludes `public.your_table` and its dependent sequence because their provenance and consumer are unresolved. It does not create or manage Supabase platform schemas, extension members, extension versions, or default privileges owned by Supabase roles.
2. `20261128101000_cp5_additive_contract.sql` adds append-only `stock_ledger` with inventory/order-line identities, `(scope_id, key)` idempotency, order reservations, trusted live role records and role-change audit, Admin override audit, and approval/completion actor timestamps.
3. `20261128102000_cp5_state_constraints.sql` installs the outbound transition guard and nonvalidated status/reservation checks. Approval is MANAGER/ADMIN; completion is by creator while assignment is absent; ADMIN can override only with reason and an audit row. Reservation, release, stock decrement, ledger, idempotency and status changes are expected in one backend transaction.
4. `20261128103000_cp5_authz_cutover.sql` removes the six broad policies, limits client grants, grants statement-specific access to `wms_backend`, forces RLS, revokes legacy RPC execution, and asserts backend schema access. Client Flutter mutations must use Nest; the client cannot write inventory, reservations, ledger, or idempotency records.
5. `20261128104000_cp5_validate_constraints.sql` validates the deferred checks. It is an explicit data gate: any invalid existing row stops the chain. Do not disable or drop a check to pass the gate; investigate and resolve legacy data only under a separately reviewed/approved operation.

All five files use transaction boundaries and are intended to run once in timestamp order. For a clean deployment, keep API/app traffic and user access disabled until the entire chain and validation have completed: the baseline faithfully creates the legacy broad policies/RPC grants, and migration 003 removes them. A failed migration is rolled back by PostgreSQL; remove the isolated failure cause and rerun the same pending version. A successfully recorded version must not be edited in place. In the rehearsed Supabase image, the history table stores version, statement count and name; it has neither timestamp nor content checksum. Review SHA-256 values are recorded separately in the remediation plan.

## Adoption and clean deployment

### Existing schema adoption

The baseline version may be marked applied **only after** a reviewed, object-by-object comparison proves the target app-owned `public` schema is equivalent to this baseline, including dependency and ACL assumptions. The G3.7 local rehearsal first restored the schema-only archive, compared catalog metadata, then used Supabase CLI `migration repair --status applied` only on that isolated database before applying the four deltas. This local action is evidence of the workflow, not authorization or a Production marker. `public.your_table`, Storage, extension-managed schemas, platform-owned default ACLs, and external consumers are outside the baseline and remain explicit review gates.

Never use an empty or fabricated marker. If any baseline object is missing, extra, or differs, stop before adoption and prepare a reviewed forward-only reconciliation. Do not rerun baseline DDL against an adopted database.

### New database

Start from the approved Supabase platform baseline (required roles and `auth.uid()` support, plus the explicitly approved extension set), provision the least-privileged `wms_backend` login out of band, and apply all five files through the pinned Supabase CLI. The baseline file creates only app-owned `public` objects; it must not recreate Supabase-managed schemas/extensions. Confirm migrations, grants/RLS, validation gates and CP5 integration before application deployment.

## Security and operational gates

- JWT `app_metadata.wms_role` and `profiles.role` are not the database authority for current role assignment. The reviewed authorization path checks the live `trusted_user_roles` row, so a stale elevated JWT does not preserve manager/admin RLS visibility after revocation. Only the trusted backend may mutate this registry; operator allowlist, credential custody, audit monitoring and emergency revocation remain deployment decisions.
- `service_role` receives no Smart WMS ledger or inventory mutation grants in this chain. Deployed Edge Functions, scheduled jobs, external clients, and Dashboard secret bindings were not inspectable from this repository and must be inventoried before cutover.
- Storage schema/configuration was excluded from the baseline artifact; nothing here claims Storage was verified or reconciled.
- The restored archive contains `public.your_table` and its dependent sequence; their source is unknown. A repository demo/helper (`testSupabase.js`) references the table, but no active app dependency or deployed consumer was established. This chain preserves both during adoption by not touching them. Their purpose and safe future disposition require separate evidence; do not drop them as part of this chain.
- This directory is a draft outside the active `supabase/migrations/` deployment path. Promotion requires independent review, a complete external consumer/Storage/restore assessment, and a separately approved Production runbook.
