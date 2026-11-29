-- G3.14 REVIEW-ONLY ACL delta. Do not apply to Production.
--
-- Client-facing direct PostgREST use in the active MVP is limited to profile
-- read/provisioning. Inventory/catalog/order reads and all inventory/order
-- writes use Nest. Keep existing service_role privileges and legacy RPC
-- EXECUTE because deployed Edge/job consumers have not been inventoried.
-- The earlier G3.7 authz migration revokes them; therefore the entire canonical
-- chain remains blocked from Production until that cutover ordering is
-- reviewed with the Owner/platform operator.

BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $preflight$
DECLARE
  missing_count integer;
  rpc_is_fail_closed boolean;
BEGIN
  IF current_setting('server_version_num')::integer / 10000 <> 17 THEN
    RAISE EXCEPTION 'G3.14 review delta requires PostgreSQL 17';
  END IF;

  SELECT count(*) INTO missing_count
  FROM unnest(ARRAY[
    'profiles', 'products', 'locations', 'inventory_items',
    'warehouse_orders', 'warehouse_order_items'
  ]) AS required(name)
  WHERE to_regclass(format('public.%I', required.name)) IS NULL;
  IF missing_count <> 0 THEN
    RAISE EXCEPTION 'G3.14 preflight: required MVP public tables are missing';
  END IF;

  SELECT count(*) INTO missing_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relname IN (
      'profiles', 'products', 'locations', 'inventory_items',
      'warehouse_orders', 'warehouse_order_items'
    )
    AND c.relowner <> 'postgres'::regrole::oid;
  IF missing_count <> 0 THEN
    RAISE EXCEPTION 'G3.14 preflight: MVP table owner differs from reviewed migration owner postgres';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon')
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated')
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role')
     OR NOT EXISTS (
       SELECT 1 FROM pg_roles
        WHERE rolname = 'wms_backend' AND rolcanlogin AND NOT rolsuper
          AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
          AND NOT rolbypassrls
     ) THEN
    RAISE EXCEPTION 'G3.14 preflight: expected API and restricted backend roles are missing or unsafe';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'confirm_outbound_order'
      AND pg_get_function_identity_arguments(p.oid) = 'p_order_id uuid'
      AND p.prosrc LIKE '%Legacy RPC disabled; use the protected CP5 backend transaction.%'
  ) INTO rpc_is_fail_closed;
  IF rpc_is_fail_closed IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'G3.14 preflight: legacy RPC is not the reviewed fail-closed implementation';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('confirm_outbound_order', 'update_updated_at_column')
      AND p.proowner <> 'postgres'::regrole::oid
  ) THEN
    RAISE EXCEPTION 'G3.14 preflight: reviewed routine owner differs from postgres';
  END IF;
END
$preflight$;

-- No PUBLIC or anonymous client access to the six MVP tables.
REVOKE ALL ON TABLE public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders,
  public.warehouse_order_items FROM PUBLIC, anon;

-- All active MVP catalog, stock, report, and order reads go through Nest.
-- Preserve only profile reads. The current Flutter signup still inserts a
-- profile directly, which will fail after this cutover until provisioning is
-- moved to a trusted backend/database path; do not retain client write grants.
REVOKE ALL ON TABLE public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders,
  public.warehouse_order_items FROM authenticated;
GRANT SELECT ON TABLE public.profiles TO authenticated;

-- Clear legacy client column grants except the profile fields above. PostgreSQL
-- table-level REVOKE does not remove column ACLs, so remove any other saved
-- column grants explicitly. `your_table` is intentionally outside this scope.
DO $column_acl$
DECLARE
  grant_row record;
  grantee_sql text;
BEGIN
  FOR grant_row IN
    SELECT t.relname AS table_name, a.attname AS column_name,
           CASE WHEN acl.grantee = 0 THEN 'PUBLIC'
                ELSE pg_get_userbyid(acl.grantee) END AS grantee,
           acl.privilege_type
      FROM pg_attribute a
      JOIN pg_class t ON t.oid = a.attrelid
      JOIN pg_namespace n ON n.oid = t.relnamespace
      CROSS JOIN LATERAL aclexplode(a.attacl) acl
     WHERE n.nspname = 'public'
       AND t.relname IN (
         'profiles', 'products', 'locations', 'inventory_items',
         'warehouse_orders', 'warehouse_order_items'
       )
       AND a.attnum > 0 AND NOT a.attisdropped
       AND acl.grantee IN (0, 'anon'::regrole::oid, 'authenticated'::regrole::oid)
  LOOP
    grantee_sql := CASE WHEN grant_row.grantee = 'PUBLIC'
                        THEN 'PUBLIC' ELSE quote_ident(grant_row.grantee) END;
    EXECUTE format(
      'REVOKE %s (%I) ON TABLE %I.%I FROM %s',
      grant_row.privilege_type, grant_row.column_name,
      'public', grant_row.table_name, grantee_sql
    );
  END LOOP;
END
$column_acl$;

-- Compatibility hold: G3.13 metadata records all PostgreSQL table privileges
-- for service_role on these six existing tables. The external consumer list
-- is missing, so preserve those existing grants and do not infer narrower use.
-- This is not an endorsement of service_role as a new Nest/client credential.
GRANT ALL PRIVILEGES ON TABLE public.profiles, public.products, public.locations,
  public.inventory_items, public.warehouse_orders,
  public.warehouse_order_items TO service_role;

-- Restrict future default privileges for client roles. Preserve service_role's
-- existing default ACLs; the prior canonical authz migration revoked these,
-- so restore the saved behavior pending Edge/job consumer evidence.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT ALL ON TABLES TO service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO service_role;

-- The G3.7 state migration replaces this RPC with an exception-only body.
-- Keep the old EXECUTE surface until deployed callers are known; the function
-- must remain fail-closed and must never mutate inventory or orders.
GRANT EXECUTE ON FUNCTION public.confirm_outbound_order(uuid)
  TO PUBLIC, anon, authenticated, service_role;

-- Preserve the pre-existing service_role execute privilege on the trigger
-- helper while excluding client execution. Trigger attachment remains intact.
REVOKE ALL ON FUNCTION public.update_updated_at_column()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role;

DO $postflight$
BEGIN
  IF has_table_privilege('anon', 'public.profiles', 'SELECT')
     OR has_table_privilege('anon', 'public.inventory_items', 'INSERT')
     OR has_table_privilege('authenticated', 'public.inventory_items', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.warehouse_orders', 'INSERT')
     OR has_column_privilege('authenticated', 'public.profiles', 'role', 'INSERT')
     OR has_column_privilege('authenticated', 'public.profiles', 'role', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.profiles', 'id', 'INSERT')
     OR has_column_privilege('authenticated', 'public.profiles', 'full_name', 'INSERT')
     OR has_column_privilege('authenticated', 'public.profiles', 'phone_number', 'INSERT')
     OR has_column_privilege('authenticated', 'public.profiles', 'full_name', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.profiles', 'phone_number', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.profiles', 'INSERT')
     OR has_table_privilege('authenticated', 'public.profiles', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.profiles', 'SELECT')
     OR NOT has_table_privilege('service_role', 'public.inventory_items', 'UPDATE')
     OR NOT has_function_privilege('anon', 'public.confirm_outbound_order(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'G3.14 postflight: client, service_role, or legacy RPC ACL differs from review target';
  END IF;
END
$postflight$;

COMMIT;
