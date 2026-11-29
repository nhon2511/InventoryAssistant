-- G3.16 compatibility handoff, REVIEW ONLY.
-- Add only the restricted Nest role grants/policies. Existing PUBLIC/anon/authenticated/service_role
-- table grants, policies, default ACLs and legacy RPC EXECUTE are intentionally untouched here.
BEGIN;
DO $preflight$
BEGIN
  IF current_setting('server_version_num')::integer / 10000 <> 17 THEN
    RAISE EXCEPTION 'G3.16 compatibility handoff requires PostgreSQL 17';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wms_backend'
    AND rolcanlogin AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole
    AND NOT rolreplication AND NOT rolbypassrls) THEN
    RAISE EXCEPTION 'G3.16 requires the restricted wms_backend role';
  END IF;
  IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname = ANY(ARRAY['profiles','products','locations','inventory_items',
        'warehouse_orders','warehouse_order_items','stock_ledger','idempotency_keys','order_inventory_reservations',
        'trusted_user_roles','trusted_role_change_audit','order_admin_override_audit'])) <> 12 THEN
    RAISE EXCEPTION 'G3.16 preflight: expected CP5 relations are missing';
  END IF;
END
$preflight$;

GRANT USAGE ON SCHEMA public TO wms_backend;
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

COMMIT;
