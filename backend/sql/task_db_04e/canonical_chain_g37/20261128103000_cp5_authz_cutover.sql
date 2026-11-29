-- G3.7 review-only security cutover. Flutter cannot mutate inventory or ledger.
BEGIN;

DO $preflight$
DECLARE
  safe_role boolean;
  broad_policy_count integer;
BEGIN
  SELECT rolcanlogin AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole
         AND NOT rolreplication AND NOT rolbypassrls
    INTO safe_role
    FROM pg_roles WHERE rolname = 'wms_backend';
  IF safe_role IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Provision wms_backend out of band with LOGIN and no elevated role attributes';
  END IF;

  SELECT count(*) INTO broad_policy_count
    FROM pg_policy p
    JOIN pg_class c ON c.oid = p.polrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relname IN ('profiles','products','locations','inventory_items',
                       'warehouse_orders','warehouse_order_items')
     AND p.polname = 'Allow authenticated read/write on ' || c.relname
     AND p.polcmd = '*';
  IF broad_policy_count <> 6 THEN
    RAISE EXCEPTION 'Expected the six audited broad policies; policy drift requires review';
  END IF;
END
$preflight$;

DROP POLICY "Allow authenticated read/write on profiles" ON public.profiles;
DROP POLICY "Allow authenticated read/write on products" ON public.products;
DROP POLICY "Allow authenticated read/write on locations" ON public.locations;
DROP POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items;
DROP POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders;
DROP POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items;

ALTER TABLE public.profiles FORCE ROW LEVEL SECURITY;
ALTER TABLE public.products FORCE ROW LEVEL SECURITY;
ALTER TABLE public.locations FORCE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.warehouse_orders FORCE ROW LEVEL SECURITY;
ALTER TABLE public.warehouse_order_items FORCE ROW LEVEL SECURITY;

REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA public TO authenticated, wms_backend;
REVOKE ALL ON public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders, public.warehouse_order_items,
  public.stock_ledger, public.idempotency_keys, public.order_inventory_reservations,
  public.trusted_user_roles, public.trusted_role_change_audit,
  public.order_admin_override_audit
  FROM PUBLIC, anon, authenticated, service_role;

-- Client read surface; order visibility is limited to the creator.
GRANT SELECT ON public.products, public.locations, public.inventory_items TO authenticated;
GRANT SELECT, INSERT (id, full_name, phone_number), UPDATE (full_name, phone_number)
  ON public.profiles TO authenticated;
GRANT SELECT ON public.warehouse_orders, public.warehouse_order_items TO authenticated;
GRANT SELECT (user_id, role) ON public.trusted_user_roles TO authenticated;

CREATE POLICY products_authenticated_read
  ON public.products FOR SELECT TO authenticated USING (true);
CREATE POLICY locations_authenticated_read
  ON public.locations FOR SELECT TO authenticated USING (true);
CREATE POLICY inventory_items_authenticated_read
  ON public.inventory_items FOR SELECT TO authenticated USING (true);
CREATE POLICY profiles_authenticated_read_self
  ON public.profiles FOR SELECT TO authenticated USING (id = auth.uid());
CREATE POLICY profiles_authenticated_insert_self
  ON public.profiles FOR INSERT TO authenticated
  WITH CHECK (id = auth.uid() AND role = 'STAFF');
CREATE POLICY profiles_authenticated_update_self
  ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid()) WITH CHECK (id = auth.uid());
CREATE POLICY warehouse_orders_authenticated_read_own
  ON public.warehouse_orders FOR SELECT TO authenticated
  USING (created_by = auth.uid() OR EXISTS (
    SELECT 1 FROM public.trusted_user_roles r
     WHERE r.user_id = auth.uid() AND r.role IN ('MANAGER', 'ADMIN')
  ));
CREATE POLICY warehouse_order_items_authenticated_read_own
  ON public.warehouse_order_items FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.warehouse_orders o
     WHERE o.id = order_id AND (o.created_by = auth.uid() OR EXISTS (
       SELECT 1 FROM public.trusted_user_roles r
        WHERE r.user_id = auth.uid() AND r.role IN ('MANAGER', 'ADMIN')
     ))
  ));

-- Trusted Nest role: statement-specific policies, no DELETE/TRUNCATE grants
-- except the role registry demotion operation.
GRANT SELECT ON public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders, public.warehouse_order_items,
  public.stock_ledger, public.idempotency_keys, public.order_inventory_reservations,
  public.trusted_user_roles, public.trusted_role_change_audit,
  public.order_admin_override_audit TO wms_backend;
GRANT INSERT (id, full_name, role, phone_number) ON public.profiles TO wms_backend;
GRANT INSERT ON public.inventory_items TO wms_backend;
GRANT UPDATE (quantity_on_hand, quantity_reserved, updated_at)
  ON public.inventory_items TO wms_backend;
GRANT INSERT (order_code, type, status, created_by, approved_by, approved_at,
              completed_by, completed_at, note)
  ON public.warehouse_orders TO wms_backend;
GRANT UPDATE (status, approved_by, approved_at, completed_by, completed_at, updated_at)
  ON public.warehouse_orders TO wms_backend;
GRANT INSERT (order_id, product_id, location_id, expected_quantity, actual_quantity,
              lot_number, expiry_date)
  ON public.warehouse_order_items TO wms_backend;
GRANT UPDATE (actual_quantity) ON public.warehouse_order_items TO wms_backend;
GRANT INSERT ON public.stock_ledger TO wms_backend;
GRANT INSERT, UPDATE (processing_status, status_code, response, updated_at)
  ON public.idempotency_keys TO wms_backend;
GRANT INSERT, UPDATE (quantity, status, updated_at)
  ON public.order_inventory_reservations TO wms_backend;
GRANT INSERT, UPDATE (role, granted_by, granted_at, updated_at), DELETE
  ON public.trusted_user_roles TO wms_backend;
GRANT INSERT, UPDATE (status, applied_at)
  ON public.trusted_role_change_audit TO wms_backend;
GRANT INSERT ON public.order_admin_override_audit TO wms_backend;

CREATE POLICY profiles_backend_select ON public.profiles FOR SELECT TO wms_backend USING (true);
CREATE POLICY profiles_backend_insert ON public.profiles FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY profiles_backend_update ON public.profiles FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY products_backend_select ON public.products FOR SELECT TO wms_backend USING (true);
CREATE POLICY locations_backend_select ON public.locations FOR SELECT TO wms_backend USING (true);
CREATE POLICY inventory_items_backend_select ON public.inventory_items FOR SELECT TO wms_backend USING (true);
CREATE POLICY inventory_items_backend_insert ON public.inventory_items FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY inventory_items_backend_update ON public.inventory_items FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY warehouse_orders_backend_select ON public.warehouse_orders FOR SELECT TO wms_backend USING (true);
CREATE POLICY warehouse_orders_backend_insert ON public.warehouse_orders FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY warehouse_orders_backend_update ON public.warehouse_orders FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY warehouse_order_items_backend_select ON public.warehouse_order_items FOR SELECT TO wms_backend USING (true);
CREATE POLICY warehouse_order_items_backend_insert ON public.warehouse_order_items FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY warehouse_order_items_backend_update ON public.warehouse_order_items FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY stock_ledger_backend_select ON public.stock_ledger FOR SELECT TO wms_backend USING (true);
CREATE POLICY stock_ledger_backend_insert ON public.stock_ledger FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY idempotency_keys_backend_select ON public.idempotency_keys FOR SELECT TO wms_backend USING (true);
CREATE POLICY idempotency_keys_backend_insert ON public.idempotency_keys FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY idempotency_keys_backend_update ON public.idempotency_keys FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY reservations_backend_select ON public.order_inventory_reservations FOR SELECT TO wms_backend USING (true);
CREATE POLICY reservations_backend_insert ON public.order_inventory_reservations FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY reservations_backend_update ON public.order_inventory_reservations FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY trusted_user_roles_backend_select ON public.trusted_user_roles FOR SELECT TO wms_backend USING (true);
CREATE POLICY trusted_user_roles_backend_insert ON public.trusted_user_roles FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY trusted_user_roles_backend_update ON public.trusted_user_roles FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY trusted_user_roles_backend_delete ON public.trusted_user_roles FOR DELETE TO wms_backend USING (true);
CREATE POLICY trusted_user_roles_authenticated_read_self
  ON public.trusted_user_roles FOR SELECT TO authenticated
  USING (user_id = auth.uid());
CREATE POLICY role_change_audit_backend_select ON public.trusted_role_change_audit FOR SELECT TO wms_backend USING (true);
CREATE POLICY role_change_audit_backend_insert ON public.trusted_role_change_audit FOR INSERT TO wms_backend WITH CHECK (true);
CREATE POLICY role_change_audit_backend_update ON public.trusted_role_change_audit FOR UPDATE TO wms_backend USING (true) WITH CHECK (true);
CREATE POLICY order_override_audit_backend_select ON public.order_admin_override_audit FOR SELECT TO wms_backend USING (true);
CREATE POLICY order_override_audit_backend_insert ON public.order_admin_override_audit FOR INSERT TO wms_backend WITH CHECK (true);

-- The legacy PostgREST RPC remains present only as a fail-closed signature.
REVOKE ALL ON FUNCTION public.confirm_outbound_order(uuid)
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;
REVOKE ALL ON FUNCTION public.update_updated_at_column()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;
REVOKE ALL ON FUNCTION public.reject_append_only_mutation()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;
REVOKE ALL ON FUNCTION public.enforce_warehouse_order_transition()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated, service_role;

-- The baseline explicitly revokes schema USAGE from PUBLIC. Reassert the
-- backend's namespace access after all baseline ACLs have been replaced.
GRANT USAGE ON SCHEMA public TO wms_backend;

DO $privilege_check$
BEGIN
  IF NOT has_schema_privilege('wms_backend', 'public', 'USAGE') THEN
    RAISE EXCEPTION 'wms_backend must retain USAGE on public for the CP5 adapter';
  END IF;
END
$privilege_check$;

COMMIT;
