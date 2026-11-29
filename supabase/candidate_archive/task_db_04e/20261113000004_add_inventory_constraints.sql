-- =============================================================================
-- Migration: 20261113000004_add_inventory_constraints.sql
-- Description: Add data integrity CHECK constraints to inventory_items
-- Status: STATIC_REVIEW_ONLY — NOT_EXECUTED on Supabase Cloud (TASK-DB-04B)
-- Safety: Non-breaking IF existing data satisfies constraints.
--         Pre-flight validation queries are included below (must be run first).
-- Author: TASK-DB-04B / InventoryAssistant Smart WMS
-- =============================================================================

-- ═══════════════════════════════════════════════════════════════════════════════
-- ⚠ PRE-FLIGHT VALIDATION (run these SELECT queries BEFORE applying migration)
-- If any query returns rows, fix the data first or adjust the constraint.
-- ═══════════════════════════════════════════════════════════════════════════════
--
-- -- 1. Check for negative quantity_on_hand
-- SELECT id, quantity_on_hand FROM public.inventory_items
-- WHERE quantity_on_hand < 0;
--
-- -- 2. Check for negative quantity_reserved
-- SELECT id, quantity_reserved FROM public.inventory_items
-- WHERE quantity_reserved < 0;
--
-- -- 3. Check for quantity_reserved > quantity_on_hand
-- SELECT id, quantity_on_hand, quantity_reserved FROM public.inventory_items
-- WHERE quantity_reserved > quantity_on_hand;
--
-- ═══════════════════════════════════════════════════════════════════════════════

-- ── Inventory quantity constraints ───────────────────────────────────────────
-- These constraints enforce core warehouse business rules at the database level,
-- complementing application-layer validation in NestJS use cases.

ALTER TABLE public.inventory_items
  ADD CONSTRAINT inventory_quantity_on_hand_non_negative
    CHECK (quantity_on_hand >= 0),
  ADD CONSTRAINT inventory_quantity_reserved_non_negative
    CHECK (quantity_reserved >= 0),
  ADD CONSTRAINT inventory_reserved_lte_on_hand
    CHECK (quantity_reserved <= quantity_on_hand);

COMMENT ON CONSTRAINT inventory_quantity_on_hand_non_negative ON public.inventory_items
  IS 'Physical stock cannot be negative';
COMMENT ON CONSTRAINT inventory_quantity_reserved_non_negative ON public.inventory_items
  IS 'Reserved quantity cannot be negative';
COMMENT ON CONSTRAINT inventory_reserved_lte_on_hand ON public.inventory_items
  IS 'Cannot reserve more stock than is physically on hand';

-- ── NULL lot_number semantics note ────────────────────────────────────────────
-- The existing UNIQUE(product_id, location_id, lot_number) allows multiple rows
-- where lot_number IS NULL for the same product+location because PostgreSQL treats
-- NULL != NULL. This is intentional: it allows receiving the same product+location
-- without a lot number multiple times (e.g., bulk stock without lot tracking).
-- If a single-NULL-lot-per-slot rule is needed in future, use a partial unique index:
--   CREATE UNIQUE INDEX ON inventory_items (product_id, location_id)
--     WHERE lot_number IS NULL;
-- Do NOT apply that index now without auditing existing data.
