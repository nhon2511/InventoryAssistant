# G3.16 canonical chain review

This reviewed compatibility chain is now the active local Supabase CLI path. It supersedes G3.7 for review; it does not rewrite G3.7 history or authorize Production adoption.

| G3.16 version | Source / disposition |
| --- | --- |
| `20261128100000` baseline | Byte copy of G3.7 baseline. |
| `20261128101000` additive contract | Byte copy of G3.7 additive contract. |
| `20261128102000` state constraints | Derived copy: preserves the baseline legacy RPC body until the final gated cutover. G3.7 version replaces it early with fail-closed behavior, which breaks unknown callers despite retaining EXECUTE. |
| `20261128103000` compatibility handoff | Replaces G3.7 authz cutover. Adds restricted `wms_backend` grants/policies only; does not revoke old API/service_role/RPC ACLs, alter defaults, or drop existing broad policies. |
| `20261128104000` validation | Byte copy of G3.7 constraint validation. |
| `20261128106000` signup provisioning | Copy of the G3.15 review migration. |
| `conditional_hardening/20261128107000` | Not in the active CLI migration path. Replaces legacy RPC with fail-closed body and revokes legacy/API/service_role/default ACLs and public helper EXECUTE only when consumer inventory and Owner approval references are supplied. |

G3.14 ACL review migration remains a draft outside the active path: its preflight requires a fail-closed legacy RPC, while this G3.16 compatibility chain intentionally keeps the baseline RPC implementation callable until the gated cutover. Applying it here would violate the reviewed compatibility state. G3.15 signup provisioning is included unchanged as `20261128106000`. The unconditional G3.7 `20261128103000_cp5_authz_cutover.sql` is archived because its commit revokes service_role and RPC rights. No legacy EXECUTE grant is added or removed before the final gate. The unsafe RPC body remains callable in the compatibility phase, so the entire compatibility chain is **not safe for Production** until all callers have moved to Nest; do not mistake preserved grants for an endorsement of the RPC.

`supabase/roles.sql` is the CLI custom-role bootstrap that runs before migrations. It creates or validates the restricted `wms_backend` role without embedding a credential or HBA rule. The role is included in the local rehearsal setup; a deployment credential remains an operator-managed concern outside this repository.

## Preconditions / caveats

- All migrations are transactional; permissions are checked after each committed version in the local rehearsal. Additive Nest grants are introduced before any revoke.
- The gated hardening's custom settings are guardrails, not proof. Production use would require the matching signed-off Owner/platform evidence outside SQL, an approved maintenance window, and an independently reviewed restore/rollback plan.
- The current baseline is for an empty local platform app schema. Adoption of the existing Production schema/history is a distinct, unproven workflow. No remote link or Production action is permitted from this draft.
- Production may have callers outside this repository. Keep service_role, RPC, anon, and authenticated compatibility grants until the inventory covers those callers.
