-- REVIEW DRAFT ONLY. Separate approval after all inventory write paths are safe.
-- NOT VALID avoids a table scan during ADD; it still applies to new/updated rows.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='inventory_items'
      AND column_name='quantity_reserved')
     OR EXISTS (SELECT 1 FROM pg_constraint
       WHERE conrelid='public.inventory_items'::regclass
         AND conname='inventory_reserved_within_on_hand') THEN
    RAISE EXCEPTION 'Inventory baseline drift; stop and review';
  END IF;
END;
$$;
ALTER TABLE public.inventory_items
  ADD CONSTRAINT inventory_reserved_within_on_hand
  CHECK (quantity_reserved <= quantity_on_hand) NOT VALID;
COMMIT;

-- VALIDATE CONSTRAINT is intentionally a separate, gated migration after
-- aggregate preflight and reconciliation. Never silently repair or delete rows.
