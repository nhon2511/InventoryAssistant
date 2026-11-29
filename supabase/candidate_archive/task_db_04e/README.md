# TASK-DB-04E legacy migration candidates archive

The five `20261113` SQL files in this folder are preserved byte-for-byte from the former Supabase CLI active path. Their SHA-256 values are in `SHA256SUMS.txt`. They are historical deployment candidates only; their presence here does not mean they were applied or recorded in migration history.

They were superseded as deployment proposals by the reviewed G3.16 compatibility chain now under `supabase/migrations/`:

| Archived candidate | Replacing canonical files | Reason superseded |
|---|---|---|
| `20261113000001_create_stock_ledger.sql` | `20261128100000_baseline_public_app.sql`, `20261128101000_cp5_additive_contract.sql` | Candidate ledger omitted item/line identity and audit/append-only invariants; the baseline plus additive contract defines the reviewed CP5 shape. |
| `20261113000002_create_idempotency_keys.sql` | `20261128101000_cp5_additive_contract.sql` | Global key/user contract did not match scoped `(scope_id, key)` Prisma idempotency contract. |
| `20261113000003_add_approved_by_to_warehouse_orders.sql` | `20261128101000_cp5_additive_contract.sql`, `20261128102000_cp5_state_constraints.sql` | Standalone nullable column did not define the approval/completion state and audit contract. |
| `20261113000004_add_inventory_constraints.sql` | `20261128102000_cp5_state_constraints.sql`, `20261128104000_cp5_validate_constraints.sql` | Immediate duplicate checks lacked the reviewed `NOT VALID` and explicit validation gate. |
| `20261113000005_rls_stock_ledger_idempotency.sql` | `20261128103000_cp5_authz_compatibility_hold.sql` | Candidate policy/ACL changes are superseded by the additive restricted-backend handoff; compatibility rights remain held until a separately gated cutover. |

The previously active G3.7 state and authz candidates are also preserved here as `20261128102000_cp5_state_constraints_g37.sql` and `20261128103000_cp5_authz_cutover_g37.sql`. The authz candidate revoked `service_role` table access and RPC EXECUTE before a later ACL delta could restore compatibility, so it must not be reactivated.

Do not restore archived candidates into `supabase/migrations/` alongside the G3.16 chain. The gated G3.16 hardening migration and incompatible G3.14 draft remain outside the active CLI path; production adoption/cutover remains a separate gated activity.
