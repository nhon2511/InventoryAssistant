# Inventory command and transaction paths

`inventory-command.contract.ts` is pure orchestration behind ports. The Prisma adapter now runs it for Nest `/inventory/receive` and `/inventory/ship`; CP5 order confirmation uses a related Prisma adapter with the same idempotency and ledger port. Flutter's legacy outbound RPC and inbound status-only confirmation are disabled in this checkout. Previously installed clients and Production RPC grants remain separate cutover concerns; this code change does not revoke them.

## Micro-tasks and acceptance criteria

1. **Authenticated request contract:** derive `scopeId` and `actorId` from verified server-side identity; canonicalize the actual route/path and finite JSON body, cap body/key sizes, hash with `requestFingerprint`. Never trust client-supplied scope/role. Acceptance: same canonical request hashes identically; changed method/path/body conflicts; no raw body or token stored in keys table.
2. **Idempotency adapter:** implement `claimOrLock` with parameterized `INSERT ... ON CONFLICT DO NOTHING RETURNING` then `SELECT ... FOR UPDATE` in the **same** transaction. Compare hash/method/path and refuse expired-key reuse; define lock wait and retention/cleanup policy. Acceptance: concurrent same-key request executes one side effect, same hash replays, different hash conflicts, timeout/rollback retry is safe, completion updates exactly one row.
3. **Inventory adapter:** implement `lockInventory` as `SELECT ... FOR UPDATE`, verify item/product/location identity, then update inventory and append ledger in one Prisma interactive transaction. Lock multiple item IDs in a stable order. Acceptance: concurrent decrements serialize, negative/over-reserved/overflow values reject, failure at any step rolls back inventory, ledger and claim; ledger balance equals committed inventory state.
4. **Approval authorization:** `assertApproverRole` is only a final pure guard. Source the ADMIN/MANAGER role from a trusted server-side authority. The current `profiles` table has broad authenticated UPDATE according to the schema audit; therefore `profiles.role` alone is **not trusted** until RLS/ACL is hardened. Acceptance: a client cannot self-promote or set `approved_by`, and server verifies actor/role before writing approval; test through real PostgREST role context.
5. **Cutover/audit:** audit Flutter order creation, installed-client versions, and external RPC callers before relying on ledger completeness. Do not revoke Production RPC grants without a separately approved cutover. Acceptance: every authorized stock mutation has exactly one ledger event and no bypass path; Flutter CP5 API client and actual-quantity UI are implemented and verified.

`InventoryTransactionPort` is an interface; the in-memory test runner simulates commit/rollback but cannot prove PostgreSQL locking, RLS, grants, FK behavior, or Supabase session pooler compatibility. Those require a separately approved PG17/Cloud Development validation plan.

## TASK-DB-04D-B4 implementation status

- `PrismaInventoryTransactionAdapter` implements the port with one Prisma v6 interactive transaction. It uses parameterized SQL for idempotency claims, row locks for existing inventory, and a transaction advisory lock to serialize missing-row receives and wildcard lot selection. A new row starts at zero before inbound delta, stock update, ledger insert, and key completion occur in the same Serializable transaction. Retry remains bounded to Prisma P2034 or P2010 with SQLSTATE 40001/40P01/55P03.
- `InventoryCommandService` derives actor/scope from a verified principal. `InventoryModule` wires it to receive/ship routes behind JWT and trusted-role guards. Missing trusted role, missing/ambiguous stock, over-reservation, and idempotency conflicts fail closed. `profiles.role` is never an authority.
- `InventoryWorkflowRepository` and `InventoryWorkflowTransactionPort` reserve interfaces for reservation and order state transitions within the same transaction. There is no implementation because the existing Flutter/RPC workflow has not been audited; no new status transition is enabled.

### B4 acceptance checklist

| Micro-task | Offline acceptance | Remaining gate |
| --- | --- | --- |
| Interactive transaction | All adapter methods receive the same `tx`; timeout and bounded retry unit-tested | PostgreSQL 17 commit/rollback/retry tests |
| Idempotency | Parameterized INSERT conflict, locked duplicate, hash/replay/conflict tests | Concurrent requests and expiry policy on database |
| Stock movement | Lock item before update; signed delta, int4, negative/over-reservation checks; ledger and key completion in same callback | Real FK/RLS/trigger and concurrent stock tests |
| Authorization | Verified-principal interface, no caller-provided actor/scope; approval fails without trusted role | JWT verifier and trusted approval authority |
| Reservation/order | Interface names transaction boundary; no endpoint or write path | Owner-approved workflow and Flutter/RPC cutover |

The B4 mock concurrency test models a unique-key wait, but does not establish actual PostgreSQL or pooler behavior. The separate G3.3 local PostgreSQL suite uses a disposable PG17 container and the real Prisma adapter; it does not verify Production, Supabase Auth provisioning, or external consumers.

## Order confirmation workflow (CP5)

`OrdersModule` registers `POST /orders/:orderId/confirm` with `OrderConfirmationService` and `PrismaOrderConfirmationAdapter`. The request carries one positive `actualQuantity` per order line. The service verifies the Supabase JWT, ADMIN/MANAGER role, exact creator ownership and CONFIRMED status. A serializable transaction claims the idempotency key, locks the order and its lines, validates every line, updates actual quantities, locks inventory identities, updates balances, appends one ledger row per line, sets COMPLETED and completes the claim. The same key and payload replays; a changed payload conflicts.

The service requires **exactly one existing inventory item** for each product/location/lot and matching expiry; it does not create inventory rows. Actual quantity may be less than expected but cannot exceed it. CANCELLED, DRAFT and COMPLETED cannot confirm. Unit tests use in-memory transactions and adapter mocks; the G3.3 local suite additionally exercises the real adapter against synthetic PG17 rows. No Production migration or connection is part of these tests. The five user-owned SQL candidates in `supabase/` remain unchanged and do not match this reviewed contract.

## Giai đoạn 3.3 local verification

`test:local-db` accepts only loopback PostgreSQL on port 55432, an explicit local approval flag, and three separate database roles: `postgres`, `wms_backend`, and `authenticated`. `rehearse.ps1` starts a disposable `postgres:17.12` container, confirms the blank-database draft gate, applies a synthetic schema-only baseline and review drafts, tests rollback/replay/restore, runs the actual-Prisma suite, then removes only the container it created. It never reads `.env` connection values or contacts Supabase. The suite leaves synthetic rows in its disposable database because the ledger append-only trigger correctly rejects row cleanup.

This rehearsal does not bootstrap `supabase_migrations.schema_migrations`: the repository has no Supabase CLI/config and the drafts are intentionally not marked applied. Baseline adoption remains blocked until an exact approved baseline and CLI-versioned bootstrap procedure can be rehearsed without rerunning baseline DDL.
