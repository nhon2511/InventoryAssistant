-- G3.4 REVIEW DRAFT ONLY. Requires Owner-approved baseline and PG17 rehearsal.
-- Adds live role authority, role-change audit and outbound reservations.
-- Also makes Nest the only order/inventory write path and retires the legacy
-- SECURITY INVOKER RPC by revoking EXECUTE from every non-owner grantee.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $$
BEGIN
  IF current_setting('server_version_num')::integer / 10000 <> 17
     OR to_regclass('auth.users') IS NULL
     OR to_regclass('public.idempotency_keys') IS NULL
     OR to_regclass('public.stock_ledger') IS NULL
     OR to_regclass('public.warehouse_order_items') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='wms_backend'
                    AND rolcanlogin AND NOT rolsuper AND NOT rolbypassrls) THEN
    RAISE EXCEPTION 'G3.4 dependencies or restricted wms_backend are missing';
  END IF;
  IF to_regclass('public.trusted_user_roles') IS NOT NULL
     OR to_regclass('public.trusted_role_change_audit') IS NOT NULL
     OR to_regclass('public.order_inventory_reservations') IS NOT NULL THEN
    RAISE EXCEPTION 'G3.4 objects already exist; inspect definitions before continuing';
  END IF;
END;
$$;

CREATE TABLE public.trusted_user_roles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('MANAGER','ADMIN')),
  granted_by uuid NOT NULL,
  granted_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.trusted_user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_user_roles FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.trusted_user_roles FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.trusted_user_roles TO wms_backend;
CREATE POLICY trusted_user_roles_backend ON public.trusted_user_roles
  FOR ALL TO wms_backend USING (true) WITH CHECK (true);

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
CREATE INDEX trusted_role_change_audit_target_idx
  ON public.trusted_role_change_audit (target_user_id, requested_at DESC);
CREATE UNIQUE INDEX trusted_role_change_audit_pending_target_uidx
  ON public.trusted_role_change_audit (target_user_id) WHERE status='PENDING';
ALTER TABLE public.trusted_role_change_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trusted_role_change_audit FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.trusted_role_change_audit FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON public.trusted_role_change_audit TO wms_backend;
CREATE POLICY trusted_role_change_audit_backend ON public.trusted_role_change_audit
  FOR ALL TO wms_backend USING (true) WITH CHECK (true);

CREATE FUNCTION public.current_wms_role() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT COALESCE(
    (SELECT r.role FROM public.trusted_user_roles AS r
     WHERE r.user_id = auth.uid()),
    'STAFF'
  )
$$;
REVOKE ALL ON FUNCTION public.current_wms_role() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.current_wms_role() TO authenticated;

CREATE TABLE public.order_inventory_reservations (
  order_item_id uuid PRIMARY KEY
    REFERENCES public.warehouse_order_items(id) ON DELETE RESTRICT,
  inventory_item_id uuid NOT NULL
    REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
  quantity integer NOT NULL CHECK (quantity > 0),
  status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','RELEASED','CONSUMED')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX order_inventory_reservations_inventory_status_idx
  ON public.order_inventory_reservations (inventory_item_id, status);
ALTER TABLE public.order_inventory_reservations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_inventory_reservations FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.order_inventory_reservations FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON public.order_inventory_reservations TO wms_backend;
CREATE POLICY order_inventory_reservations_backend ON public.order_inventory_reservations
  FOR ALL TO wms_backend USING (true) WITH CHECK (true);

-- RLS reads the live role registry, so an already-issued JWT cannot retain
-- elevated business access after a role is removed from trusted_user_roles.
DROP POLICY products_authenticated_read ON public.products;
DROP POLICY locations_authenticated_read ON public.locations;
DROP POLICY inventory_authenticated_read ON public.inventory_items;
DROP POLICY orders_role_read ON public.warehouse_orders;
DROP POLICY orders_own_draft_insert ON public.warehouse_orders;
DROP POLICY order_items_visible_with_parent ON public.warehouse_order_items;
DROP POLICY order_items_add_to_own_draft ON public.warehouse_order_items;

REVOKE INSERT, UPDATE, DELETE ON public.inventory_items,
  public.warehouse_orders, public.warehouse_order_items
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.products, public.locations, public.inventory_items,
  public.warehouse_orders, public.warehouse_order_items TO authenticated;

CREATE POLICY products_authenticated_read ON public.products FOR SELECT TO authenticated
  USING (public.current_wms_role() IN ('STAFF','MANAGER','ADMIN'));
CREATE POLICY locations_authenticated_read ON public.locations FOR SELECT TO authenticated
  USING (public.current_wms_role() IN ('STAFF','MANAGER','ADMIN'));
CREATE POLICY inventory_authenticated_read ON public.inventory_items FOR SELECT TO authenticated
  USING (public.current_wms_role() IN ('STAFF','MANAGER','ADMIN'));
CREATE POLICY orders_role_read ON public.warehouse_orders FOR SELECT TO authenticated
  USING (public.current_wms_role() IN ('ADMIN','MANAGER') OR
    (public.current_wms_role()='STAFF' AND created_by=auth.uid()));
CREATE POLICY order_items_visible_with_parent ON public.warehouse_order_items
  FOR SELECT TO authenticated USING (EXISTS (
    SELECT 1 FROM public.warehouse_orders o WHERE o.id=order_id
  ));

-- Fresh submissions enter PENDING. Existing DRAFT rows remain untouched and
-- can be transitioned explicitly by the Nest workflow.
ALTER TABLE public.warehouse_orders ALTER COLUMN status SET DEFAULT 'PENDING';
DROP POLICY orders_backend_insert ON public.warehouse_orders;
CREATE POLICY orders_backend_insert ON public.warehouse_orders FOR INSERT TO wms_backend
  WITH CHECK (created_by IS NOT NULL AND status='PENDING');
DROP POLICY orders_backend_update ON public.warehouse_orders;
CREATE POLICY orders_backend_update ON public.warehouse_orders FOR UPDATE TO wms_backend
  USING (status IN ('DRAFT','PENDING','CONFIRMED'))
  WITH CHECK (status IN ('DRAFT','PENDING','CONFIRMED','CANCELLED','COMPLETED'));
DROP POLICY order_items_backend_insert ON public.warehouse_order_items;
CREATE POLICY order_items_backend_insert ON public.warehouse_order_items FOR INSERT TO wms_backend
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.warehouse_orders o WHERE o.id=order_id AND o.status='PENDING'
  ));

CREATE FUNCTION public.guard_warehouse_order_status_transition() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.status = OLD.status THEN RETURN NEW; END IF;
  IF NOT (
    (OLD.status='DRAFT' AND NEW.status IN ('PENDING','CANCELLED')) OR
    (OLD.status='PENDING' AND NEW.status IN ('CONFIRMED','CANCELLED')) OR
    (OLD.status='CONFIRMED' AND NEW.status IN ('COMPLETED','CANCELLED'))
  ) THEN
    RAISE EXCEPTION 'invalid warehouse order status transition: % -> %', OLD.status, NEW.status;
  END IF;
  IF OLD.type='OUTBOUND' AND NEW.status='CONFIRMED' AND (
    NOT EXISTS (SELECT 1 FROM public.warehouse_order_items i WHERE i.order_id=OLD.id)
    OR EXISTS (
      SELECT 1 FROM public.warehouse_order_items i
      WHERE i.order_id=OLD.id AND NOT EXISTS (
      SELECT 1 FROM public.order_inventory_reservations r
      WHERE r.order_item_id=i.id AND r.status='ACTIVE' AND r.quantity=i.expected_quantity
      )
    )
  ) THEN
    RAISE EXCEPTION 'outbound confirmation requires active reservations';
  END IF;
  IF OLD.type='OUTBOUND' AND NEW.status='COMPLETED' AND EXISTS (
    SELECT 1 FROM public.warehouse_order_items i
    LEFT JOIN public.order_inventory_reservations r ON r.order_item_id=i.id
    WHERE i.order_id=OLD.id AND (r.status IS DISTINCT FROM 'CONSUMED')
  ) THEN
    RAISE EXCEPTION 'outbound completion requires consumed reservations';
  END IF;
  IF OLD.type='OUTBOUND' AND OLD.status='CONFIRMED' AND NEW.status='CANCELLED' AND EXISTS (
    SELECT 1 FROM public.warehouse_order_items i
    LEFT JOIN public.order_inventory_reservations r ON r.order_item_id=i.id
    WHERE i.order_id=OLD.id AND (r.status IS DISTINCT FROM 'RELEASED')
  ) THEN
    RAISE EXCEPTION 'confirmed outbound cancellation requires released reservations';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.guard_warehouse_order_status_transition() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER warehouse_order_status_transition_guard
  BEFORE UPDATE OF status ON public.warehouse_orders
  FOR EACH ROW EXECUTE FUNCTION public.guard_warehouse_order_status_transition();
GRANT UPDATE (quantity_reserved) ON public.inventory_items TO wms_backend;

-- Retain the old function definition for dependency review, but remove its
-- execute right from every grantee except its owner. There is no bypass path.
DO $$
DECLARE owner_oid oid; grantee_oid oid; grantee_name text;
BEGIN
  SELECT proowner INTO owner_oid FROM pg_proc
  WHERE oid=to_regprocedure('public.confirm_outbound_order(uuid)');
  IF owner_oid IS NULL THEN RAISE EXCEPTION 'legacy outbound RPC is missing'; END IF;
  FOR grantee_oid IN
    SELECT DISTINCT x.grantee
    FROM pg_proc p CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) AS x
    WHERE p.oid=to_regprocedure('public.confirm_outbound_order(uuid)')
      AND x.privilege_type='EXECUTE' AND x.grantee<>owner_oid
  LOOP
    IF grantee_oid=0 THEN
      EXECUTE 'REVOKE EXECUTE ON FUNCTION public.confirm_outbound_order(uuid) FROM PUBLIC';
    ELSE
      SELECT rolname INTO grantee_name FROM pg_roles WHERE oid=grantee_oid;
      IF grantee_name IS NOT NULL THEN
        EXECUTE format('REVOKE EXECUTE ON FUNCTION public.confirm_outbound_order(uuid) FROM %I', grantee_name);
      END IF;
    END IF;
  END LOOP;
END;
$$;
DO $$
BEGIN
  IF has_function_privilege('anon','public.confirm_outbound_order(uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.confirm_outbound_order(uuid)','EXECUTE')
     OR has_function_privilege('service_role','public.confirm_outbound_order(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'legacy RPC still executable by a client/runtime role';
  END IF;
END;
$$;
COMMIT;
