-- =============================================================================
-- Migration: 20261113000003_add_approved_by_to_warehouse_orders.sql
-- Description: Add approved_by column to warehouse_orders for approval workflow
-- Status: STATIC_REVIEW_ONLY — NOT_EXECUTED on Supabase Cloud (TASK-DB-04B)
-- Safety: Non-breaking — ADD COLUMN IF NOT EXISTS, nullable, no default change
-- Flutter compatibility: Flutter WarehouseOrderModel.fromJson reads approved_by
-- Author: TASK-DB-04B / InventoryAssistant Smart WMS
-- =============================================================================

-- ── Add approved_by column ────────────────────────────────────────────────────
-- References profiles(id) → ensures only valid staff UUIDs are stored.
-- ON DELETE SET NULL: if the approver profile is deleted, approval record is preserved
-- as NULL (order history is not destroyed).
-- Nullable: existing orders without approval remain valid (no data migration needed).

ALTER TABLE public.warehouse_orders
  ADD COLUMN IF NOT EXISTS approved_by uuid NULL
    REFERENCES public.profiles(id) ON DELETE SET NULL;

COMMENT ON COLUMN public.warehouse_orders.approved_by
  IS 'UUID of the warehouse manager or admin who approved this order (NULL = not yet approved)';

-- ── Index ─────────────────────────────────────────────────────────────────────
-- Supports filtering/auditing all orders approved by a specific user

CREATE INDEX IF NOT EXISTS warehouse_orders_approved_by_idx
  ON public.warehouse_orders (approved_by)
  WHERE approved_by IS NOT NULL;
