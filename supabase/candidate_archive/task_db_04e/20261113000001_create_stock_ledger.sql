-- =============================================================================
-- Migration: 20261113000001_create_stock_ledger.sql
-- Description: Create append-only stock ledger table for inventory audit trail
-- Status: STATIC_REVIEW_ONLY — NOT_EXECUTED on Supabase Cloud (TASK-DB-04B)
-- Safety: Non-breaking — adds new table, does NOT modify existing tables
-- Author: TASK-DB-04B / InventoryAssistant Smart WMS
-- =============================================================================

-- ── Create stock_ledger table ─────────────────────────────────────────────────
-- Records every inventory movement (inbound, outbound, adjustment) as immutable
-- append-only entries. Each row stores a delta and running balance per product+location.
-- This design supports audit trails and stock reconciliation without UPDATE/DELETE.

CREATE TABLE IF NOT EXISTS public.stock_ledger (
  id               uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_type text        NOT NULL,
  product_id       uuid        NOT NULL REFERENCES public.products(id)   ON DELETE RESTRICT,
  location_id      uuid        NOT NULL REFERENCES public.locations(id)  ON DELETE RESTRICT,
  delta            integer     NOT NULL,
  balance          integer     NOT NULL,
  order_id         uuid        NULL,
  created_by       uuid        NULL REFERENCES public.profiles(id)       ON DELETE SET NULL,
  note             text        NULL,
  created_at       timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE  public.stock_ledger                IS 'Append-only inventory movement audit trail';
COMMENT ON COLUMN public.stock_ledger.transaction_type IS 'INBOUND | OUTBOUND | ADJUSTMENT | TRANSFER';
COMMENT ON COLUMN public.stock_ledger.delta            IS 'Signed quantity change (+inbound / -outbound)';
COMMENT ON COLUMN public.stock_ledger.balance          IS 'Running on-hand quantity after this transaction';
COMMENT ON COLUMN public.stock_ledger.order_id         IS 'Reference to warehouse_orders.id if originated from an order';

-- ── Indexes ───────────────────────────────────────────────────────────────────
-- product_id + location_id: fast stock balance lookup per slot
-- created_at: time-series range queries for audit reports

CREATE INDEX IF NOT EXISTS stock_ledger_product_id_idx
  ON public.stock_ledger (product_id);

CREATE INDEX IF NOT EXISTS stock_ledger_location_id_idx
  ON public.stock_ledger (location_id);

CREATE INDEX IF NOT EXISTS stock_ledger_created_at_idx
  ON public.stock_ledger (created_at DESC);

CREATE INDEX IF NOT EXISTS stock_ledger_product_location_created_idx
  ON public.stock_ledger (product_id, location_id, created_at DESC);

-- ── Row Level Security ────────────────────────────────────────────────────────
-- Enable RLS. Actual policies are defined in migration 20261113000005.
-- Backend writes via service_role (bypasses RLS); Flutter reads via authenticated role.

ALTER TABLE public.stock_ledger ENABLE ROW LEVEL SECURITY;
