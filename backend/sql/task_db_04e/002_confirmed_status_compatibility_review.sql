-- REVIEW DRAFT ONLY. This expands the existing order status CHECK so the
-- CP5 state transition DRAFT -> CONFIRMED -> COMPLETED is representable.
-- Run only after baseline/catalog review, PG17 rehearsal and app workflow approval.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
DO $$
DECLARE definition text;
BEGIN
  IF to_regclass('public.warehouse_orders') IS NULL THEN
    RAISE EXCEPTION 'warehouse_orders baseline missing';
  END IF;
  SELECT pg_get_constraintdef(oid) INTO definition
  FROM pg_constraint
  WHERE conrelid='public.warehouse_orders'::regclass
    AND conname='warehouse_orders_status_check' AND contype='c' AND convalidated;
  IF definition IS NULL
     OR position('DRAFT' IN definition)=0
     OR position('PENDING' IN definition)=0
     OR position('COMPLETED' IN definition)=0
     OR position('CANCELLED' IN definition)=0
     OR position('CONFIRMED' IN definition)>0 THEN
    RAISE EXCEPTION 'warehouse_orders status constraint differs from audited baseline';
  END IF;
END;
$$;
ALTER TABLE public.warehouse_orders
  DROP CONSTRAINT warehouse_orders_status_check;
ALTER TABLE public.warehouse_orders
  ADD CONSTRAINT warehouse_orders_status_check
  CHECK (status IN ('DRAFT','PENDING','CONFIRMED','COMPLETED','CANCELLED')) NOT VALID;
COMMIT;

-- VALIDATE CONSTRAINT is a separate gate after status compatibility review.
