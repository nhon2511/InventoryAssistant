-- TASK-06L1. Run as one batch on the verified target. Catalog only, no API or table probes.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout = '8s';

WITH RECURSIVE
target_db AS (
  SELECT oid FROM pg_database WHERE datname = current_database()
),
settings AS (
  SELECT CASE
         WHEN s.setrole <> 0 AND s.setdatabase <> 0 THEN 'authenticator_in_db'
         WHEN s.setrole <> 0 THEN 'authenticator_all_dbs'
         WHEN s.setdatabase <> 0 THEN 'db_all_roles'
         ELSE 'all_roles_all_dbs' END AS scope,
         split_part(v.setting, '=', 1) AS name,
         substr(v.setting, strpos(v.setting, '=') + 1) AS value
  FROM pg_db_role_setting s
  LEFT JOIN pg_roles r ON r.oid = s.setrole
  CROSS JOIN LATERAL unnest(s.setconfig) AS v(setting)
  WHERE (s.setrole = 0 OR r.rolname = 'authenticator')
    AND (s.setdatabase = 0 OR s.setdatabase = (SELECT oid FROM target_db))
    AND split_part(v.setting, '=', 1) IN ('pgrst.db_schemas', 'pgrst.db_extra_search_path', 'search_path')
),
client_roles AS (
  SELECT oid, rolname, rolbypassrls FROM pg_roles
  WHERE rolname IN ('anon', 'authenticated', 'service_role')
),
dependent_relations(oid) AS (
  SELECT c.oid FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relname IN ('warehouse_orders', 'warehouse_order_items', 'your_table')
  UNION
  SELECT rw.ev_class FROM dependent_relations d
  JOIN pg_depend dep ON dep.refclassid = 'pg_class'::regclass AND dep.refobjid = d.oid
    AND dep.classid = 'pg_rewrite'::regclass
  JOIN pg_rewrite rw ON rw.oid = dep.objid
  JOIN pg_class c ON c.oid = rw.ev_class AND c.relkind IN ('v', 'm')
),
relations AS (
  SELECT c.oid, n.oid AS schema_oid, n.nspname AS schema, c.relname AS name, c.relkind AS kind,
         pg_get_userbyid(c.relowner) AS owner, c.relrowsecurity AS rls, c.relforcerowsecurity AS force_rls,
         (SELECT count(*) FROM pg_policy p WHERE p.polrelid = c.oid) AS policy_count,
         c.oid IN (SELECT oid FROM dependent_relations) AS in_dependency_walk
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f')
    AND (n.nspname IN ('public', 'graphql_public') OR c.oid IN (SELECT oid FROM dependent_relations))
),
routine_flags AS (
  SELECT p.oid, n.oid AS schema_oid, n.nspname AS schema, p.proname AS name,
         pg_get_userbyid(p.proowner) AS owner, p.prosecdef AS security_definer,
         p.prosrc ~* '(warehouse_orders|warehouse_order_items)' AS order_reference,
         p.prosrc ~* '(broadcast_changes|realtime[[:space:]".]+send|pg_notify|http_request|http_post)' AS dispatch_reference,
         p.prosrc ~* 'graphql[[:space:]".]+resolve' AS graphql_resolve_reference
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE p.prokind IN ('f', 'p') AND n.nspname NOT IN ('pg_catalog', 'information_schema')
),
trigger_flags AS (
  SELECT fn.schema AS function_schema, fn.name AS function_name, n.nspname AS table_schema,
         c.relname AS table_name, t.tgname AS name, t.tgenabled AS enabled,
         fn.order_reference, fn.dispatch_reference
  FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  JOIN routine_flags fn ON fn.oid = t.tgfoid
  WHERE NOT t.tgisinternal AND (n.nspname = 'public' OR fn.order_reference OR fn.dispatch_reference
         OR (n.nspname, c.relname) IN (('auth', 'users'), ('realtime', 'messages')))
)
SELECT jsonb_build_object(
  'read_only', current_setting('transaction_read_only'),
  'settings', (SELECT COALESCE(jsonb_agg(to_jsonb(s) ORDER BY s.name, s.scope), '[]'::jsonb) FROM settings s),
  'pg_graphql_installed', EXISTS (SELECT FROM pg_extension WHERE extname = 'pg_graphql'),
  'relations', (SELECT COALESCE(jsonb_agg((to_jsonb(t) - 'oid' - 'schema_oid') || jsonb_build_object(
     'grants', (SELECT jsonb_object_agg(r.rolname, jsonb_build_object(
       'schema_usage', has_schema_privilege(r.oid, t.schema_oid, 'USAGE'), 'bypass_rls', r.rolbypassrls,
       'select', has_any_column_privilege(r.oid, t.oid, 'SELECT'),
       'insert', has_any_column_privilege(r.oid, t.oid, 'INSERT'),
       'update', has_any_column_privilege(r.oid, t.oid, 'UPDATE'),
       'delete', has_table_privilege(r.oid, t.oid, 'DELETE'),
       'truncate', has_table_privilege(r.oid, t.oid, 'TRUNCATE'))) FROM client_roles r))
     ORDER BY t.schema, t.name), '[]'::jsonb) FROM relations t),
  'routines', (SELECT COALESCE(jsonb_agg((to_jsonb(f) - 'oid' - 'schema_oid') || jsonb_build_object(
     'arguments', pg_get_function_identity_arguments(f.oid),
     'grants', (SELECT jsonb_object_agg(r.rolname, jsonb_build_object(
       'schema_usage', has_schema_privilege(r.oid, f.schema_oid, 'USAGE'),
       'execute', has_function_privilege(r.oid, f.oid, 'EXECUTE'))) FROM client_roles r))
     ORDER BY f.schema, f.name, f.oid), '[]'::jsonb) FROM routine_flags f
     WHERE f.schema IN ('public', 'graphql_public') OR (f.schema = 'graphql' AND f.name = 'resolve')
       OR f.order_reference OR f.dispatch_reference),
  'triggers', (SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.table_schema, t.table_name, t.name), '[]'::jsonb)
     FROM trigger_flags t)
) AS sql004_api_boundary;

ROLLBACK;
