-- OWNER REVIEW REQUIRED. Run once in Supabase SQL Editor only after approval.
-- Additive delivery schema, not an adoption migration. No history marker/data backfill.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

-- Fail on partial installation rather than silently accepting incompatible objects.
DO $$
BEGIN
  IF to_regclass('auth.users') IS NULL THEN
    RAISE EXCEPTION 'Required auth.users is missing';
  END IF;
END $$;

ALTER TABLE public.warehouse_orders
  ADD COLUMN approved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN approved_at timestamptz,
  ADD COLUMN completed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN completed_at timestamptz;

-- Retain every existing permitted state; add the state written by Nest reviewOrder.
ALTER TABLE public.warehouse_orders DROP CONSTRAINT warehouse_orders_status_check;
ALTER TABLE public.warehouse_orders ADD CONSTRAINT warehouse_orders_status_check
  CHECK (status IN ('DRAFT','PENDING','CONFIRMED','COMPLETED','CANCELLED'));
ALTER TABLE public.warehouse_orders ALTER COLUMN status SET DEFAULT 'PENDING';

-- NOT VALID preserves historical rows; future inserts/updates must satisfy this rule.
-- Validate separately after checking existing data; do not auto-correct old balances.
ALTER TABLE public.inventory_items ADD CONSTRAINT inventory_items_reserved_limit_check
  CHECK (quantity_reserved <= quantity_on_hand) NOT VALID;

CREATE TABLE public.stock_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  inventory_item_id uuid NOT NULL REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
  transaction_type text NOT NULL CHECK (transaction_type IN ('INBOUND','OUTBOUND','ADJUSTMENT','TRANSFER')),
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  location_id uuid NOT NULL REFERENCES public.locations(id) ON DELETE RESTRICT,
  order_item_id uuid REFERENCES public.warehouse_order_items(id) ON DELETE RESTRICT,
  delta integer NOT NULL CHECK (delta <> 0),
  balance integer NOT NULL CHECK (balance >= 0),
  order_id uuid REFERENCES public.warehouse_orders(id) ON DELETE RESTRICT,
  created_by uuid,
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX stock_ledger_item_history_idx ON public.stock_ledger (inventory_item_id, created_at DESC, id DESC);
CREATE INDEX stock_ledger_product_location_history_idx ON public.stock_ledger (product_id, location_id, created_at DESC, id DESC);
CREATE INDEX stock_ledger_order_id_idx ON public.stock_ledger (order_id);
CREATE UNIQUE INDEX stock_ledger_order_item_type_uidx ON public.stock_ledger (order_item_id)
  WHERE order_item_id IS NOT NULL AND transaction_type IN ('INBOUND','OUTBOUND');

CREATE FUNCTION public.delivery_reject_ledger_mutation() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  RAISE EXCEPTION 'stock_ledger is append-only';
END $$;
REVOKE ALL ON FUNCTION public.delivery_reject_ledger_mutation() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER stock_ledger_append_only BEFORE UPDATE OR DELETE ON public.stock_ledger
  FOR EACH ROW EXECUTE FUNCTION public.delivery_reject_ledger_mutation();
CREATE TRIGGER stock_ledger_no_truncate BEFORE TRUNCATE ON public.stock_ledger
  FOR EACH STATEMENT EXECUTE FUNCTION public.delivery_reject_ledger_mutation();

CREATE TABLE public.idempotency_keys (
  scope_id uuid NOT NULL,
  key text NOT NULL CHECK (length(key) BETWEEN 1 AND 200),
  http_method text NOT NULL CHECK (http_method IN ('POST','PUT','PATCH','DELETE')),
  request_path text NOT NULL CHECK (length(request_path) BETWEEN 1 AND 2048),
  request_hash char(64) NOT NULL CHECK (request_hash ~ '^[0-9a-f]{64}$'),
  processing_status text NOT NULL DEFAULT 'processing' CHECK (processing_status IN ('processing','completed')),
  status_code integer CHECK (status_code BETWEEN 100 AND 599),
  response jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  PRIMARY KEY (scope_id,key),
  CHECK ((processing_status='processing' AND status_code IS NULL AND response IS NULL)
      OR (processing_status='completed' AND status_code IS NOT NULL)),
  CHECK (expires_at > created_at)
);
CREATE INDEX idempotency_keys_expires_at_idx ON public.idempotency_keys (expires_at);

CREATE TABLE public.trusted_user_roles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('STAFF','MANAGER','ADMIN')),
  granted_by uuid,
  assignment_source text NOT NULL DEFAULT 'ADMIN' CHECK (assignment_source IN ('ADMIN','SYSTEM_SIGNUP')),
  granted_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
-- No automatic promotion from profiles.role: client-controlled legacy roles are not authority.
CREATE TABLE public.trusted_role_change_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  target_user_id uuid NOT NULL,
  actor_id uuid NOT NULL,
  old_role text NOT NULL CHECK (old_role IN ('STAFF','MANAGER','ADMIN')),
  new_role text NOT NULL CHECK (new_role IN ('STAFF','MANAGER','ADMIN')),
  status text NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING','APPLIED','FAILED')),
  requested_at timestamptz NOT NULL DEFAULT now(),
  applied_at timestamptz,
  CHECK (target_user_id <> actor_id OR old_role = new_role)
);
CREATE INDEX trusted_role_change_audit_target_idx ON public.trusted_role_change_audit (target_user_id, requested_at DESC);
CREATE UNIQUE INDEX trusted_role_change_audit_pending_target_uidx ON public.trusted_role_change_audit (target_user_id)
  WHERE status='PENDING';

CREATE TABLE public.order_inventory_reservations (
  order_item_id uuid PRIMARY KEY REFERENCES public.warehouse_order_items(id) ON DELETE RESTRICT,
  inventory_item_id uuid NOT NULL REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
  quantity integer NOT NULL CHECK (quantity > 0),
  status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','RELEASED','CONSUMED')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX order_inventory_reservations_inventory_status_idx ON public.order_inventory_reservations (inventory_item_id,status);

-- Existing unique indexes already cover SKU, barcode, location_barcode and product/lot.
CREATE INDEX inventory_items_location_id_idx ON public.inventory_items (location_id);
CREATE INDEX warehouse_order_items_order_id_idx ON public.warehouse_order_items (order_id);
CREATE INDEX warehouse_order_items_product_id_idx ON public.warehouse_order_items (product_id);
CREATE INDEX warehouse_orders_type_idx ON public.warehouse_orders (type);
CREATE INDEX warehouse_orders_status_idx ON public.warehouse_orders (status);

-- Internal tables have no direct API policy. No existing table grants/policies change.
ALTER TABLE public.stock_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.idempotency_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_role_change_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_inventory_reservations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.stock_ledger, public.idempotency_keys, public.trusted_user_roles,
  public.trusted_role_change_audit, public.order_inventory_reservations FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
