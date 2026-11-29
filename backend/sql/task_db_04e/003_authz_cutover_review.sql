-- REVIEW DRAFT ONLY. Breaking authorization cutover; never run on Production
-- until Flutter/Nest/Auth dependencies, service_role uses, and PG17 tests pass.
-- Intentionally excludes CREATE/DROP FUNCTION and all row-data changes.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $$
BEGIN
  IF to_regclass('public.stock_ledger') IS NULL
     OR to_regclass('public.idempotency_keys') IS NULL
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns
       WHERE table_schema='public' AND table_name='warehouse_orders'
         AND column_name='approved_by') THEN
    RAISE EXCEPTION 'Run only after reviewed additive schema migration';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='wms_backend'
                 AND rolcanlogin AND NOT rolsuper AND NOT rolbypassrls) THEN
    RAISE EXCEPTION 'Provision a restricted wms_backend login before this draft';
  END IF;
END;
$$;

-- Remove only the six audited broad policy names; fail closed if names drift.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['profiles','products','locations','inventory_items',
    'warehouse_orders','warehouse_order_items'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_policies
      WHERE schemaname='public' AND tablename=t
        AND policyname='Allow authenticated read/write on ' || t) THEN
      RAISE EXCEPTION 'Audited policy name changed or missing on %', t;
    END IF;
  END LOOP;
END;
$$;
DROP POLICY "Allow authenticated read/write on profiles" ON public.profiles;
DROP POLICY "Allow authenticated read/write on products" ON public.products;
DROP POLICY "Allow authenticated read/write on locations" ON public.locations;
DROP POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items;
DROP POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders;
DROP POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items;

REVOKE ALL ON public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders, public.warehouse_order_items
  FROM PUBLIC, anon;
REVOKE ALL ON public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders, public.warehouse_order_items
  FROM authenticated;
GRANT SELECT (id,full_name,role,phone_number,created_at,updated_at),
  INSERT (id,full_name,role,phone_number), UPDATE (full_name,phone_number)
  ON public.profiles TO authenticated;
GRANT SELECT ON public.products, public.locations, public.inventory_items,
  public.warehouse_orders, public.warehouse_order_items TO authenticated;
GRANT INSERT (order_code,type,status,created_by,note)
  ON public.warehouse_orders TO authenticated;
GRANT INSERT (order_id,product_id,expected_quantity,location_id,lot_number,expiry_date)
  ON public.warehouse_order_items TO authenticated;
-- actual_quantity is server-confirmed by CP5; let its database default remain 0.
-- No client UPDATE/DELETE on order state/lines or inventory. Confirm through Nest.

CREATE POLICY profiles_self_read ON public.profiles FOR SELECT TO authenticated
  USING (id=(SELECT auth.uid()));
CREATE POLICY profiles_self_insert_staff ON public.profiles FOR INSERT TO authenticated
  WITH CHECK (id=(SELECT auth.uid()) AND role='STAFF');
CREATE POLICY profiles_self_update ON public.profiles FOR UPDATE TO authenticated
  USING (id=(SELECT auth.uid())) WITH CHECK (id=(SELECT auth.uid()));

CREATE POLICY products_authenticated_read ON public.products FOR SELECT TO authenticated
  USING ((SELECT auth.jwt())->'app_metadata'->>'wms_role' IN ('STAFF','MANAGER','ADMIN'));
CREATE POLICY locations_authenticated_read ON public.locations FOR SELECT TO authenticated
  USING ((SELECT auth.jwt())->'app_metadata'->>'wms_role' IN ('STAFF','MANAGER','ADMIN'));
CREATE POLICY inventory_authenticated_read ON public.inventory_items FOR SELECT TO authenticated
  USING ((SELECT auth.jwt())->'app_metadata'->>'wms_role' IN ('STAFF','MANAGER','ADMIN'));

CREATE POLICY orders_role_read ON public.warehouse_orders FOR SELECT TO authenticated
  USING (
    ((SELECT auth.jwt())->'app_metadata'->>'wms_role' IN ('ADMIN','MANAGER'))
    OR (created_by=(SELECT auth.uid())
        AND (SELECT auth.jwt())->'app_metadata'->>'wms_role'='STAFF')
  );
CREATE POLICY orders_own_draft_insert ON public.warehouse_orders FOR INSERT TO authenticated
  WITH CHECK (created_by=(SELECT auth.uid()) AND status='DRAFT'
    AND (SELECT auth.jwt())->'app_metadata'->>'wms_role' IN ('STAFF','MANAGER','ADMIN'));

CREATE POLICY order_items_visible_with_parent ON public.warehouse_order_items
  FOR SELECT TO authenticated USING (EXISTS (
    SELECT 1 FROM public.warehouse_orders o WHERE o.id=order_id
  ));
CREATE POLICY order_items_add_to_own_draft ON public.warehouse_order_items
  FOR INSERT TO authenticated WITH CHECK (EXISTS (
    SELECT 1 FROM public.warehouse_orders o WHERE o.id=order_id AND o.status='DRAFT'
      AND o.created_by=(SELECT auth.uid())
  ));

-- Internal tables: dedicated runtime principal only; no client/service_role policy.
GRANT USAGE ON SCHEMA public TO wms_backend;
GRANT SELECT ON public.products, public.locations, public.inventory_items,
  public.warehouse_orders, public.warehouse_order_items TO wms_backend;
GRANT UPDATE (quantity_on_hand,updated_at) ON public.inventory_items TO wms_backend;
GRANT INSERT (product_id,location_id,lot_number,expiry_date)
  ON public.inventory_items TO wms_backend;
GRANT UPDATE (status,approved_by,updated_at) ON public.warehouse_orders TO wms_backend;
GRANT INSERT (id,order_code,type,status,created_by,note)
  ON public.warehouse_orders TO wms_backend;
GRANT UPDATE (actual_quantity) ON public.warehouse_order_items TO wms_backend;
GRANT INSERT (order_id,product_id,expected_quantity,actual_quantity,location_id,lot_number,expiry_date)
  ON public.warehouse_order_items TO wms_backend;
GRANT INSERT (sku,barcode,name,unit,description,min_safety_stock),
  UPDATE (sku,barcode,name,unit,description,min_safety_stock,updated_at), DELETE
  ON public.products TO wms_backend;
GRANT INSERT (zone_code,aisle_code,rack_code,bin_code,location_barcode,max_capacity_kg),
  UPDATE (zone_code,aisle_code,rack_code,bin_code,location_barcode,max_capacity_kg), DELETE
  ON public.locations TO wms_backend;
GRANT SELECT, INSERT ON public.stock_ledger TO wms_backend;
GRANT SELECT ON public.idempotency_keys TO wms_backend;
GRANT INSERT (scope_id,key,http_method,request_path,request_hash,expires_at)
  ON public.idempotency_keys TO wms_backend;
GRANT UPDATE (processing_status,status_code,response,updated_at)
  ON public.idempotency_keys TO wms_backend;

CREATE POLICY ledger_backend_insert ON public.stock_ledger FOR INSERT TO wms_backend
  WITH CHECK (delta<>0 AND balance>=0);
CREATE POLICY ledger_backend_read ON public.stock_ledger FOR SELECT TO wms_backend
  USING (true);
CREATE POLICY idempotency_backend_read ON public.idempotency_keys FOR SELECT TO wms_backend
  USING (true);
CREATE POLICY idempotency_backend_insert ON public.idempotency_keys FOR INSERT TO wms_backend
  WITH CHECK (scope_id IS NOT NULL);
CREATE POLICY idempotency_backend_update ON public.idempotency_keys FOR UPDATE TO wms_backend
  USING (true) WITH CHECK (true);
CREATE POLICY products_backend_read ON public.products FOR SELECT TO wms_backend USING (true);
CREATE POLICY locations_backend_read ON public.locations FOR SELECT TO wms_backend USING (true);
CREATE POLICY products_backend_insert ON public.products FOR INSERT TO wms_backend
  WITH CHECK (true);
CREATE POLICY products_backend_update ON public.products FOR UPDATE TO wms_backend
  USING (true) WITH CHECK (true);
CREATE POLICY products_backend_delete ON public.products FOR DELETE TO wms_backend
  USING (true);
CREATE POLICY locations_backend_insert ON public.locations FOR INSERT TO wms_backend
  WITH CHECK (true);
CREATE POLICY locations_backend_update ON public.locations FOR UPDATE TO wms_backend
  USING (true) WITH CHECK (true);
CREATE POLICY locations_backend_delete ON public.locations FOR DELETE TO wms_backend
  USING (true);
CREATE POLICY inventory_backend_read ON public.inventory_items FOR SELECT TO wms_backend USING (true);
CREATE POLICY inventory_backend_update ON public.inventory_items FOR UPDATE TO wms_backend
  USING (true) WITH CHECK (true);
CREATE POLICY inventory_backend_insert_zero ON public.inventory_items FOR INSERT TO wms_backend
  WITH CHECK (quantity_on_hand=0 AND quantity_reserved=0);
CREATE POLICY orders_backend_read ON public.warehouse_orders FOR SELECT TO wms_backend USING (true);
CREATE POLICY orders_backend_update ON public.warehouse_orders FOR UPDATE TO wms_backend
  USING (status IN ('DRAFT','CONFIRMED'))
  WITH CHECK (status IN ('DRAFT','CONFIRMED','CANCELLED','COMPLETED'));
CREATE POLICY orders_backend_insert ON public.warehouse_orders FOR INSERT TO wms_backend
  WITH CHECK (created_by IS NOT NULL AND status='DRAFT');
CREATE POLICY order_items_backend_read ON public.warehouse_order_items FOR SELECT TO wms_backend USING (true);
CREATE POLICY order_items_backend_update ON public.warehouse_order_items FOR UPDATE TO wms_backend
  USING (true) WITH CHECK (true);
CREATE POLICY order_items_backend_insert ON public.warehouse_order_items FOR INSERT TO wms_backend
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.warehouse_orders o WHERE o.id=order_id AND o.status='DRAFT'
  ));

-- Retain the RPC definition for audit/dependency review; block direct invocation
-- only at the cutover. This revocation must not precede the new API release.
REVOKE EXECUTE ON FUNCTION public.confirm_outbound_order(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
COMMIT;
