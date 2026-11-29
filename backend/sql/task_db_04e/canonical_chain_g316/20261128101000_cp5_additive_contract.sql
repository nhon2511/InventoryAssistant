-- G3.7 review-only delta. Apply only after baseline comparison or on a clean platform DB.
BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('public.products') IS NULL
     OR to_regclass('public.warehouse_orders') IS NULL
     OR to_regclass('public.warehouse_order_items') IS NULL
     OR to_regclass('public.inventory_items') IS NULL THEN
    RAISE EXCEPTION 'G3.7 application baseline is incomplete';
  END IF;
  IF to_regclass('public.stock_ledger') IS NOT NULL
     OR to_regclass('public.idempotency_keys') IS NOT NULL
     OR to_regclass('public.order_inventory_reservations') IS NOT NULL
     OR to_regclass('public.trusted_user_roles') IS NOT NULL
     OR to_regclass('public.trusted_role_change_audit') IS NOT NULL
     OR to_regclass('public.order_admin_override_audit') IS NOT NULL THEN
    RAISE EXCEPTION 'A CP5 object already exists; compare its definition before adoption';
  END IF;
END
$preflight$;

ALTER TABLE public.warehouse_orders
  ADD COLUMN approved_by uuid,
  ADD COLUMN approved_at timestamptz,
  ADD COLUMN completed_by uuid,
  ADD COLUMN completed_at timestamptz,
  ADD CONSTRAINT warehouse_orders_approved_by_fkey
    FOREIGN KEY (approved_by) REFERENCES auth.users(id) ON DELETE SET NULL;
CREATE INDEX warehouse_orders_approved_by_idx
  ON public.warehouse_orders (approved_by) WHERE approved_by IS NOT NULL;
CREATE INDEX warehouse_orders_completed_by_idx
  ON public.warehouse_orders (completed_by) WHERE completed_by IS NOT NULL;

CREATE TABLE public.stock_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  inventory_item_id uuid NOT NULL,
  transaction_type text NOT NULL,
  product_id uuid NOT NULL,
  location_id uuid NOT NULL,
  order_item_id uuid,
  delta integer NOT NULL,
  balance integer NOT NULL,
  order_id uuid,
  created_by uuid,
  note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT stock_ledger_inventory_item_fkey
    FOREIGN KEY (inventory_item_id) REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
  CONSTRAINT stock_ledger_product_fkey
    FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE RESTRICT,
  CONSTRAINT stock_ledger_location_fkey
    FOREIGN KEY (location_id) REFERENCES public.locations(id) ON DELETE RESTRICT,
  CONSTRAINT stock_ledger_order_fkey
    FOREIGN KEY (order_id) REFERENCES public.warehouse_orders(id) ON DELETE RESTRICT,
  CONSTRAINT stock_ledger_order_item_fkey
    FOREIGN KEY (order_item_id) REFERENCES public.warehouse_order_items(id) ON DELETE RESTRICT,
  CONSTRAINT stock_ledger_transaction_type_check
    CHECK (transaction_type IN ('INBOUND', 'OUTBOUND')),
  CONSTRAINT stock_ledger_delta_sign_check
    CHECK ((transaction_type = 'INBOUND' AND delta > 0)
        OR (transaction_type = 'OUTBOUND' AND delta < 0)),
  CONSTRAINT stock_ledger_balance_nonnegative_check CHECK (balance >= 0),
  CONSTRAINT stock_ledger_order_line_scope_check
    CHECK (order_item_id IS NULL OR order_id IS NOT NULL)
);
CREATE INDEX stock_ledger_item_history_idx
  ON public.stock_ledger (inventory_item_id, created_at DESC, id DESC);
CREATE INDEX stock_ledger_product_location_history_idx
  ON public.stock_ledger (product_id, location_id, created_at DESC, id DESC);
CREATE INDEX stock_ledger_order_id_idx ON public.stock_ledger (order_id);
CREATE UNIQUE INDEX stock_ledger_order_line_once_idx
  ON public.stock_ledger (order_item_id, transaction_type)
  WHERE order_item_id IS NOT NULL;

CREATE TABLE public.idempotency_keys (
  scope_id uuid NOT NULL,
  key varchar(200) NOT NULL,
  http_method text NOT NULL,
  request_path text NOT NULL,
  request_hash char(64) NOT NULL,
  processing_status text NOT NULL DEFAULT 'processing',
  status_code integer,
  response jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  CONSTRAINT idempotency_keys_pkey PRIMARY KEY (scope_id, key),
  CONSTRAINT idempotency_keys_key_check CHECK (length(key) BETWEEN 1 AND 200),
  CONSTRAINT idempotency_keys_method_check CHECK (http_method IN ('POST', 'PUT', 'PATCH', 'DELETE')),
  CONSTRAINT idempotency_keys_path_check CHECK (length(request_path) BETWEEN 1 AND 512),
  CONSTRAINT idempotency_keys_hash_check CHECK (request_hash ~ '^[0-9a-f]{64}$'),
  CONSTRAINT idempotency_keys_state_check CHECK (processing_status IN ('processing', 'completed')),
  CONSTRAINT idempotency_keys_completion_check CHECK (
    (processing_status = 'processing' AND status_code IS NULL AND response IS NULL)
    OR (processing_status = 'completed' AND status_code BETWEEN 100 AND 599 AND response IS NOT NULL)
  ),
  CONSTRAINT idempotency_keys_expiry_check CHECK (expires_at > created_at)
);
CREATE INDEX idempotency_keys_expires_at_idx ON public.idempotency_keys (expires_at);

CREATE TABLE public.order_inventory_reservations (
  order_item_id uuid PRIMARY KEY,
  inventory_item_id uuid NOT NULL,
  quantity integer NOT NULL,
  status text NOT NULL DEFAULT 'ACTIVE',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT order_inventory_reservations_order_item_fkey
    FOREIGN KEY (order_item_id) REFERENCES public.warehouse_order_items(id) ON DELETE RESTRICT,
  CONSTRAINT order_inventory_reservations_inventory_item_fkey
    FOREIGN KEY (inventory_item_id) REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
  CONSTRAINT order_inventory_reservations_quantity_check CHECK (quantity > 0),
  CONSTRAINT order_inventory_reservations_status_check CHECK (status IN ('ACTIVE', 'RELEASED', 'CONSUMED'))
);
CREATE INDEX order_inventory_reservations_inventory_status_idx
  ON public.order_inventory_reservations (inventory_item_id, status);

-- Missing row means STAFF. Profiles.role and JWT metadata are not authority.
CREATE TABLE public.trusted_user_roles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('MANAGER', 'ADMIN')),
  granted_by uuid NOT NULL,
  granted_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.trusted_role_change_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  target_user_id uuid NOT NULL,
  actor_id uuid NOT NULL,
  old_role text NOT NULL CHECK (old_role IN ('STAFF', 'MANAGER', 'ADMIN')),
  new_role text NOT NULL CHECK (new_role IN ('STAFF', 'MANAGER', 'ADMIN')),
  status text NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'APPLIED', 'FAILED')),
  requested_at timestamptz NOT NULL DEFAULT now(),
  applied_at timestamptz,
  CONSTRAINT trusted_role_change_audit_applied_check CHECK (
    (status = 'APPLIED' AND applied_at IS NOT NULL)
    OR (status <> 'APPLIED' AND applied_at IS NULL)
  )
);
CREATE INDEX trusted_role_change_audit_target_idx
  ON public.trusted_role_change_audit (target_user_id, requested_at DESC);
CREATE UNIQUE INDEX trusted_role_change_audit_one_pending_per_target_idx
  ON public.trusted_role_change_audit (target_user_id) WHERE status = 'PENDING';

CREATE TABLE public.order_admin_override_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.warehouse_orders(id) ON DELETE RESTRICT,
  actor_id uuid NOT NULL,
  action text NOT NULL CHECK (action = 'COMPLETE'),
  reason varchar(500) NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 500),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX order_admin_override_audit_order_idx
  ON public.order_admin_override_audit (order_id, created_at DESC);

CREATE FUNCTION public.reject_append_only_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $append_only$
BEGIN
  RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'This audit table is append-only';
END;
$append_only$;
CREATE TRIGGER stock_ledger_no_row_mutation
  BEFORE UPDATE OR DELETE ON public.stock_ledger
  FOR EACH ROW EXECUTE FUNCTION public.reject_append_only_mutation();
CREATE TRIGGER stock_ledger_no_truncate
  BEFORE TRUNCATE ON public.stock_ledger
  FOR EACH STATEMENT EXECUTE FUNCTION public.reject_append_only_mutation();
CREATE TRIGGER order_admin_override_audit_no_row_mutation
  BEFORE UPDATE OR DELETE ON public.order_admin_override_audit
  FOR EACH ROW EXECUTE FUNCTION public.reject_append_only_mutation();
CREATE TRIGGER order_admin_override_audit_no_truncate
  BEFORE TRUNCATE ON public.order_admin_override_audit
  FOR EACH STATEMENT EXECUTE FUNCTION public.reject_append_only_mutation();

ALTER TABLE public.stock_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_ledger FORCE ROW LEVEL SECURITY;
ALTER TABLE public.idempotency_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.idempotency_keys FORCE ROW LEVEL SECURITY;
ALTER TABLE public.order_inventory_reservations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_inventory_reservations FORCE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_user_roles FORCE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_role_change_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_role_change_audit FORCE ROW LEVEL SECURITY;
ALTER TABLE public.order_admin_override_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_admin_override_audit FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.stock_ledger, public.idempotency_keys,
  public.order_inventory_reservations, public.trusted_user_roles,
  public.trusted_role_change_audit, public.order_admin_override_audit
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
