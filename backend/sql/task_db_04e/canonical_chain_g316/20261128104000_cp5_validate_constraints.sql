-- G3.7 review-only validation gate. Never repairs data; it fails on drift.
BEGIN;
SET LOCAL row_security = off;

DO $validate_gate$
DECLARE
  invalid_reserved bigint;
  invalid_status bigint;
BEGIN
  SELECT count(*) INTO invalid_reserved
    FROM public.inventory_items
   WHERE quantity_reserved > quantity_on_hand;
  IF invalid_reserved <> 0 THEN
    RAISE EXCEPTION 'Reserved/on-hand validation gate failed; reconcile through an approved workflow';
  END IF;

  SELECT count(*) INTO invalid_status
    FROM public.warehouse_orders
   WHERE status NOT IN ('DRAFT', 'PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED');
  IF invalid_status <> 0 THEN
    RAISE EXCEPTION 'Order status validation gate failed; review existing state values';
  END IF;
END
$validate_gate$;

ALTER TABLE public.inventory_items
  VALIDATE CONSTRAINT inventory_reserved_within_on_hand;
ALTER TABLE public.warehouse_orders
  VALIDATE CONSTRAINT warehouse_orders_status_check;

COMMIT;
