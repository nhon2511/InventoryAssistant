-- REVIEW ONLY. Recovery after the exact SQL004 transaction. Separate Owner approval required.
-- Restores the catalog observed in 06L1, including broad policies and legacy RPC EXECUTE.
-- This reopens the known P0. Require independently verified containment before enabling the guard.
-- Approval gate: smartwms.sql004_rollback_review = 06L1-approved-contained-recovery.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
SET LOCAL search_path = pg_catalog, public;

DO $guard$
DECLARE
  scoped text[] := ARRAY['profiles','products','locations','inventory_items','warehouse_orders','warehouse_order_items'];
BEGIN
  IF current_setting('smartwms.sql004_rollback_review', true) IS DISTINCT FROM '06L1-approved-contained-recovery' THEN
    RAISE EXCEPTION 'Separate rollback approval and containment required';
  END IF;
  IF current_user <> 'postgres' OR session_user <> 'postgres'
     OR current_setting('server_version_num')::integer / 10000 <> 17 THEN
    RAISE EXCEPTION 'Unexpected execution role or PostgreSQL major version';
  END IF;

  -- Lock the exact tables before comparing state. Fail on concurrent changes or timeout.
  LOCK TABLE public.profiles, public.products, public.locations, public.inventory_items,
             public.warehouse_orders, public.warehouse_order_items IN ACCESS EXCLUSIVE MODE;

  IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=ANY(scoped) AND c.relkind='r'
        AND c.relowner='postgres'::regrole AND c.relrowsecurity AND NOT c.relforcerowsecurity
        AND ARRAY(SELECT a::text FROM unnest(c.relacl) a ORDER BY 1)
          = ARRAY['authenticated=r/postgres','postgres=arwdDxtm/postgres','service_role=arwdDxtm/postgres']) <> 6 THEN
    RAISE EXCEPTION 'Table ACL drift, ownership drift or unexpected RLS flags';
  END IF;

  IF (SELECT count(*) FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
      JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=ANY(scoped)
        AND a.attnum>0 AND NOT a.attisdropped AND a.attacl IS NOT NULL) <> 2
     OR (SELECT count(*) FROM pg_attribute a
         WHERE a.attrelid='public.profiles'::regclass AND NOT a.attisdropped
           AND a.attname IN ('full_name','phone_number')
           AND a.attacl::text='{authenticated=w/postgres}') <> 2 THEN
    RAISE EXCEPTION 'Column ACL drift';
  END IF;

  IF (SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename=ANY(scoped)) <> 7
     OR (SELECT count(*) FROM pg_policies p
         JOIN (VALUES
           ('profiles','wms_profile_self_read','SELECT','(id=auth.uid())',NULL),
           ('profiles','wms_profile_self_update','UPDATE','(id=auth.uid())','(id=auth.uid())'),
           ('products','wms_products_read','SELECT','true',NULL),
           ('locations','wms_locations_read','SELECT','true',NULL),
           ('inventory_items','wms_stock_read','SELECT','true',NULL),
           ('warehouse_orders','wms_orders_scoped_read','SELECT','((created_by=auth.uid())ORwms_is_inventory_manager())',NULL),
           ('warehouse_order_items','wms_order_items_scoped_read','SELECT','(EXISTS(SELECT1FROMwarehouse_ordersoWHERE(o.id=warehouse_order_items.order_id)))',NULL)
         ) AS x(tab,policy,cmd,qual,check_expr)
           ON p.tablename=x.tab AND p.policyname=x.policy AND p.cmd=x.cmd
         WHERE p.schemaname='public' AND p.permissive='PERMISSIVE'
           AND p.roles=ARRAY['authenticated'::name]
           AND regexp_replace(p.qual,'[[:space:]]','','g')=x.qual
           AND regexp_replace(p.with_check,'[[:space:]]','','g') IS NOT DISTINCT FROM x.check_expr) <> 7 THEN
    RAISE EXCEPTION 'Policy drift or SQL004 has not fully committed';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_proc p WHERE oid=to_regprocedure('public.wms_is_inventory_manager()')
     AND proowner='postgres'::regrole AND prosecdef AND proconfig=ARRAY['search_path=""']
     AND md5(pg_get_functiondef(oid))='6502cca1d6322c72dfca58a21eb5f461'
     AND ARRAY(SELECT a::text FROM unnest(p.proacl) a ORDER BY 1)
         = ARRAY['authenticated=X/postgres','postgres=X/postgres']) THEN
    RAISE EXCEPTION 'Helper owner, definition or ACL drift';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.confirm_outbound_order(uuid)')
     AND proowner='postgres'::regrole AND NOT prosecdef AND proconfig IS NULL
     AND md5(pg_get_functiondef(oid))='d8edb6c5bc20207c6b5cf6ae8c3fddb8'
     AND proacl::text='{postgres=X/postgres}') THEN
    RAISE EXCEPTION 'Legacy RPC definition or ACL drift';
  END IF;
END
$guard$;

DROP POLICY wms_order_items_scoped_read ON public.warehouse_order_items;
DROP POLICY wms_orders_scoped_read ON public.warehouse_orders;
DROP POLICY wms_stock_read ON public.inventory_items;
DROP POLICY wms_locations_read ON public.locations;
DROP POLICY wms_products_read ON public.products;
DROP POLICY wms_profile_self_update ON public.profiles;
DROP POLICY wms_profile_self_read ON public.profiles;
DROP FUNCTION public.wms_is_inventory_manager() RESTRICT;

REVOKE UPDATE(full_name,phone_number) ON public.profiles FROM authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON public.profiles, public.products, public.locations, public.inventory_items,
     public.warehouse_orders, public.warehouse_order_items TO anon, authenticated;

CREATE POLICY "Allow authenticated read/write on profiles" ON public.profiles FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on products" ON public.products FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on locations" ON public.locations FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items FOR ALL TO authenticated USING (true) WITH CHECK (true);

GRANT EXECUTE ON FUNCTION public.confirm_outbound_order(uuid) TO PUBLIC, anon, authenticated, service_role;
COMMIT;
