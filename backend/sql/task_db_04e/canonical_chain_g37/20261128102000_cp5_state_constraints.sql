-- G3.7 review-only delta for CP5 state invariants.
BEGIN;

DO $preflight$
DECLARE
  old_status_check text;
BEGIN
  SELECT pg_get_constraintdef(oid)
    INTO old_status_check
    FROM pg_constraint
   WHERE conrelid = 'public.warehouse_orders'::regclass
     AND conname = 'warehouse_orders_status_check'
     AND contype = 'c';
  IF old_status_check IS NULL
     OR old_status_check NOT ILIKE '%DRAFT%'
     OR old_status_check NOT ILIKE '%PENDING%'
     OR old_status_check NOT ILIKE '%COMPLETED%'
     OR old_status_check NOT ILIKE '%CANCELLED%'
     OR old_status_check ILIKE '%CONFIRMED%' THEN
    RAISE EXCEPTION 'Order status CHECK drifted; inspect before replacing';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'public.inventory_items'::regclass
       AND conname = 'inventory_reserved_within_on_hand'
  ) THEN
    RAISE EXCEPTION 'Reserved limit CHECK already exists; compare before adoption';
  END IF;
END
$preflight$;

ALTER TABLE public.warehouse_orders
  DROP CONSTRAINT warehouse_orders_status_check;
ALTER TABLE public.warehouse_orders
  ADD CONSTRAINT warehouse_orders_status_check
  CHECK (status IN ('DRAFT', 'PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED'))
  NOT VALID;
ALTER TABLE public.inventory_items
  ADD CONSTRAINT inventory_reserved_within_on_hand
  CHECK (quantity_reserved <= quantity_on_hand) NOT VALID;

CREATE FUNCTION public.enforce_warehouse_order_transition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $order_transition$
DECLARE
  line_count bigint;
  event_count bigint;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  IF NOT (
       (OLD.status = 'DRAFT' AND NEW.status IN ('PENDING', 'CANCELLED'))
    OR (OLD.status = 'PENDING' AND NEW.status IN ('CONFIRMED', 'CANCELLED'))
    OR (OLD.status = 'CONFIRMED' AND NEW.status IN ('COMPLETED', 'CANCELLED'))
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Invalid warehouse order state transition';
  END IF;

  IF OLD.status = 'PENDING' AND NEW.status = 'CONFIRMED' THEN
    IF NEW.approved_by IS NULL OR NEW.approved_at IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Approval actor and time are required';
    END IF;
    IF NEW.type = 'OUTBOUND' AND NOT EXISTS (
      SELECT 1 FROM public.warehouse_order_items i WHERE i.order_id = NEW.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Outbound order requires lines before approval';
    END IF;
    IF NEW.type = 'OUTBOUND' AND EXISTS (
      SELECT 1
        FROM public.warehouse_order_items i
        LEFT JOIN public.order_inventory_reservations r ON r.order_item_id = i.id
       WHERE i.order_id = NEW.id
         AND (r.status IS DISTINCT FROM 'ACTIVE'
           OR r.quantity IS DISTINCT FROM i.expected_quantity)
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Outbound reservations are incomplete';
    END IF;
  END IF;

  IF OLD.status = 'CONFIRMED' AND NEW.status = 'COMPLETED' THEN
    IF NEW.completed_by IS NULL OR NEW.completed_at IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Completion actor and time are required';
    END IF;
    SELECT count(*) INTO line_count
      FROM public.warehouse_order_items i
     WHERE i.order_id = NEW.id AND i.actual_quantity > 0;
    SELECT count(*) INTO event_count
      FROM public.stock_ledger l
     WHERE l.order_id = NEW.id
       AND l.transaction_type = NEW.type
       AND l.order_item_id IS NOT NULL;
    IF line_count = 0 OR event_count <> line_count OR EXISTS (
      SELECT 1
        FROM public.warehouse_order_items i
        LEFT JOIN public.stock_ledger l
          ON l.order_item_id = i.id AND l.order_id = NEW.id
         AND l.transaction_type = NEW.type
       WHERE i.order_id = NEW.id
         AND (i.actual_quantity <= 0 OR l.id IS NULL
           OR abs(l.delta) <> i.actual_quantity)
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Completion requires one matching ledger event per line';
    END IF;
    IF NEW.type = 'OUTBOUND' AND EXISTS (
      SELECT 1
        FROM public.order_inventory_reservations r
        JOIN public.warehouse_order_items i ON i.id = r.order_item_id
       WHERE i.order_id = NEW.id AND r.status <> 'CONSUMED'
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Outbound reservations must be consumed before completion';
    END IF;
    IF NEW.completed_by IS DISTINCT FROM OLD.created_by THEN
      IF NOT EXISTS (
        SELECT 1 FROM public.trusted_user_roles r
         WHERE r.user_id = NEW.completed_by AND r.role = 'ADMIN'
      ) OR NOT EXISTS (
        SELECT 1 FROM public.order_admin_override_audit a
         WHERE a.order_id = NEW.id AND a.actor_id = NEW.completed_by
           AND a.action = 'COMPLETE' AND length(btrim(a.reason)) > 0
      ) THEN
        RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'ADMIN override role, reason, and audit are required';
      END IF;
    END IF;
  END IF;

  IF OLD.status = 'CONFIRMED' AND NEW.status = 'CANCELLED'
     AND NEW.type = 'OUTBOUND' AND EXISTS (
       SELECT 1
         FROM public.order_inventory_reservations r
         JOIN public.warehouse_order_items i ON i.id = r.order_item_id
        WHERE i.order_id = NEW.id AND r.status = 'ACTIVE'
     ) THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Release outbound reservations before cancellation';
  END IF;

  RETURN NEW;
END
$order_transition$;

CREATE TRIGGER warehouse_orders_state_transition_guard
  BEFORE UPDATE OF status ON public.warehouse_orders
  FOR EACH ROW EXECUTE FUNCTION public.enforce_warehouse_order_transition();

CREATE OR REPLACE FUNCTION public.confirm_outbound_order(p_order_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $legacy_rpc$
BEGIN
  RAISE EXCEPTION USING ERRCODE = '0A000',
    MESSAGE = 'Legacy RPC disabled; use the protected CP5 backend transaction.';
END;
$legacy_rpc$;

COMMIT;
