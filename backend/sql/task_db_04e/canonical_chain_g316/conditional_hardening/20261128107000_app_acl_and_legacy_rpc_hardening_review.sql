-- G3.16 REVIEW ONLY. Keep outside supabase/migrations until platform evidence exists.
-- This final privilege cutover must be applied atomically only after all deployed
-- Edge/job/external callers and the Owner approval are documented.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $gate$
BEGIN
  IF current_setting('wms.edge_inventory_verified', true) IS DISTINCT FROM 'true'
     OR COALESCE(current_setting('wms.edge_inventory_evidence_id', true), '') !~ '^[A-Za-z0-9][A-Za-z0-9._/-]{4,127}$'
     OR COALESCE(current_setting('wms.owner_approval_id', true), '') !~ '^[A-Za-z0-9][A-Za-z0-9._/-]{4,127}$' THEN
    RAISE EXCEPTION 'G3.16 hardening is gated: verified consumer inventory and Owner approval references are required';
  END IF;
  IF current_setting('server_version_num')::integer / 10000 <> 17 THEN
    RAISE EXCEPTION 'G3.16 hardening requires PostgreSQL 17';
  END IF;
  IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname = ANY(ARRAY['profiles','products','locations','inventory_items',
        'warehouse_orders','warehouse_order_items','stock_ledger','idempotency_keys','order_inventory_reservations',
        'trusted_user_roles','trusted_role_change_audit','order_admin_override_audit'])) <> 12 THEN
    RAISE EXCEPTION 'G3.16 hardening preflight: expected CP5 relations are missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='wms_backend' AND rolcanlogin
      AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls) THEN
    RAISE EXCEPTION 'G3.16 hardening preflight: restricted wms_backend role is missing or unsafe';
  END IF;
END
$gate$;

-- Remove the unsafe pre-CP5 RPC body and its callable surface in one transaction.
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
REVOKE ALL ON FUNCTION public.confirm_outbound_order(uuid)
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;
REVOKE ALL ON FUNCTION public.update_updated_at_column()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;
REVOKE ALL ON FUNCTION public.reject_append_only_mutation()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;
REVOKE ALL ON FUNCTION public.enforce_warehouse_order_transition()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;

-- Preserve only the verified in-repo Flutter profile read. All other MVP app
-- reads and writes are through Nest. service_role is cut back only at this gate.
REVOKE ALL ON TABLE public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders, public.warehouse_order_items,
  public.stock_ledger, public.idempotency_keys, public.order_inventory_reservations,
  public.trusted_user_roles, public.trusted_role_change_audit,
  public.order_admin_override_audit FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA public TO authenticated, wms_backend;
REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.profiles TO authenticated;

DO $column_acl$
DECLARE grant_row record;
BEGIN
  FOR grant_row IN
    SELECT t.relname AS table_name, a.attname AS column_name,
           CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantee) END AS grantee,
           acl.privilege_type
      FROM pg_attribute a JOIN pg_class t ON t.oid=a.attrelid
      JOIN pg_namespace n ON n.oid=t.relnamespace
      CROSS JOIN LATERAL aclexplode(a.attacl) acl
     WHERE n.nspname='public'
       AND t.relname = ANY(ARRAY['profiles','products','locations','inventory_items',
         'warehouse_orders','warehouse_order_items','stock_ledger','idempotency_keys',
         'order_inventory_reservations','trusted_user_roles','trusted_role_change_audit','order_admin_override_audit'])
       AND a.attnum>0 AND NOT a.attisdropped
       AND acl.grantee IN (0,'anon'::regrole::oid,'authenticated'::regrole::oid,'service_role'::regrole::oid)
  LOOP
    EXECUTE format('REVOKE %s (%I) ON TABLE public.%I FROM %s', grant_row.privilege_type,
      grant_row.column_name, grant_row.table_name,
      CASE WHEN grant_row.grantee='PUBLIC' THEN 'PUBLIC' ELSE quote_ident(grant_row.grantee) END);
  END LOOP;
END
$column_acl$;

DROP POLICY "Allow authenticated read/write on profiles" ON public.profiles;
DROP POLICY "Allow authenticated read/write on products" ON public.products;
DROP POLICY "Allow authenticated read/write on locations" ON public.locations;
DROP POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items;
DROP POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders;
DROP POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items;
CREATE POLICY profiles_authenticated_read_self ON public.profiles
  FOR SELECT TO authenticated USING (id = auth.uid());

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated, service_role;

DO $postflight$
BEGIN
  IF has_table_privilege('anon','public.profiles','SELECT')
     OR has_table_privilege('authenticated','public.inventory_items','UPDATE')
     OR has_table_privilege('service_role','public.inventory_items','UPDATE')
     OR has_function_privilege('service_role','public.confirm_outbound_order(uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.confirm_outbound_order(uuid)','EXECUTE')
     OR has_function_privilege('anon','public.update_updated_at_column()','EXECUTE')
     OR has_function_privilege('service_role','public.update_updated_at_column()','EXECUTE')
     OR has_function_privilege('anon','public.reject_append_only_mutation()','EXECUTE')
     OR has_function_privilege('service_role','public.reject_append_only_mutation()','EXECUTE')
     OR has_function_privilege('anon','public.enforce_warehouse_order_transition()','EXECUTE')
     OR has_function_privilege('service_role','public.enforce_warehouse_order_transition()','EXECUTE')
     OR NOT has_table_privilege('authenticated','public.profiles','SELECT')
     OR NOT has_table_privilege('wms_backend','public.stock_ledger','INSERT') THEN
    RAISE EXCEPTION 'G3.16 hardening postflight: ACL differs from reviewed target';
  END IF;
END
$postflight$;

COMMIT;
