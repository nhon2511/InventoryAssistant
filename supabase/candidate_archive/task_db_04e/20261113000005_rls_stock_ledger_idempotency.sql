-- =============================================================================
-- Migration: 20261113000005_rls_stock_ledger_idempotency.sql
-- Description: Row Level Security policies for stock_ledger and idempotency_keys
-- Status: STATIC_REVIEW_ONLY — NOT_EXECUTED on Supabase Cloud (TASK-DB-04B)
-- Safety: Non-breaking — policies on new tables only
-- Note: Tables already have ENABLE ROW LEVEL SECURITY (migration 000001/000002)
-- Author: TASK-DB-04B / InventoryAssistant Smart WMS
-- =============================================================================

-- ═══════════════════════════════════════════════════════════════════════════════
-- SECURITY DESIGN RATIONALE
-- ─────────────────────────────────────────────────────────────────────────────
-- stock_ledger:
--   - Backend (service_role) writes entries via NestJS use cases.
--   - Flutter (authenticated) reads for stock history display.
--   - No direct Flutter writes (append-only audit trail enforcement).
--
-- idempotency_keys:
--   - Backend (service_role) writes and reads via NestJS IdempotencyInterceptor.
--   - Flutter (authenticated) has no direct access (internal backend concern).
--   - Users can only read their own keys (user_id = auth.uid()).
-- ═══════════════════════════════════════════════════════════════════════════════

-- ── stock_ledger RLS policies ─────────────────────────────────────────────────

-- Allow authenticated users (Flutter) to SELECT any stock_ledger entry.
-- Backend filters by product/location/date in application layer.
CREATE POLICY "stock_ledger_authenticated_read"
  ON public.stock_ledger
  FOR SELECT
  TO authenticated
  USING (true);

-- Backend service_role bypasses RLS by design (Supabase default).
-- No explicit INSERT/UPDATE/DELETE policy for authenticated role:
-- Flutter must NOT write to stock_ledger directly.

-- ── idempotency_keys RLS policies ────────────────────────────────────────────

-- Allow authenticated users to SELECT only their own idempotency keys.
CREATE POLICY "idempotency_keys_user_own_read"
  ON public.idempotency_keys
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

-- Backend service_role handles all INSERT/UPDATE/DELETE via NestJS interceptor.
-- No Flutter write policies for idempotency_keys.

-- ═══════════════════════════════════════════════════════════════════════════════
-- FUTURE CONSIDERATION: stock_ledger append-only enforcement
-- Uncomment the following after confirming service_role write path is in place:
--
-- CREATE POLICY "stock_ledger_no_delete_authenticated"
--   ON public.stock_ledger
--   FOR DELETE
--   TO authenticated
--   USING (false);
--
-- CREATE POLICY "stock_ledger_no_update_authenticated"
--   ON public.stock_ledger
--   FOR UPDATE
--   TO authenticated
--   USING (false);
-- ═══════════════════════════════════════════════════════════════════════════════
