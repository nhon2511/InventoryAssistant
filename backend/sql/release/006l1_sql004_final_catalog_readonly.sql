-- TASK-06L1/06M. Catalog only. No wrapper or business routine is executed.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout = '8s';

WITH
targets(name) AS (
  VALUES ('profiles'), ('products'), ('locations'), ('inventory_items'),
         ('warehouse_orders'), ('warehouse_order_items')
),
client_roles AS (
  SELECT oid, rolname FROM pg_roles WHERE rolname IN ('anon', 'authenticated')
),
table_rights AS (
  SELECT t.name, r.rolname AS role, c.oid IS NOT NULL AS present,
         has_table_privilege(r.oid, c.oid, 'SELECT') AS table_select,
         has_table_privilege(r.oid, c.oid, 'SELECT WITH GRANT OPTION') AS select_grant_option,
         has_any_column_privilege(r.oid, c.oid, 'SELECT') AS any_select,
         has_any_column_privilege(r.oid, c.oid, 'INSERT') AS any_insert,
         has_table_privilege(r.oid, c.oid, 'UPDATE') AS table_update,
         ARRAY(SELECT a.attname FROM pg_attribute a
               WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
                 AND has_column_privilege(r.oid, c.oid, a.attnum, 'UPDATE')
               ORDER BY a.attname) AS update_columns,
         has_any_column_privilege(r.oid, c.oid, 'UPDATE WITH GRANT OPTION') AS update_grant_option,
         has_table_privilege(r.oid, c.oid, 'DELETE') AS can_delete,
         has_table_privilege(r.oid, c.oid, 'TRUNCATE') AS can_truncate,
         has_any_column_privilege(r.oid, c.oid, 'REFERENCES') AS any_references,
         has_table_privilege(r.oid, c.oid, 'TRIGGER') AS can_trigger,
         has_table_privilege(r.oid, c.oid, 'MAINTAIN') AS can_maintain
  FROM targets t CROSS JOIN client_roles r
  LEFT JOIN pg_class c ON c.oid = to_regclass(format('public.%I', t.name))
),
graphql_entrypoint AS (
  SELECT p.prosecdef AS security_definer, p.prokind AS routine_kind, l.lanname AS language,
         p.proconfig IS NOT NULL AS has_config,
         encode(sha256(convert_to(btrim(replace(p.prosrc, E'\r\n', E'\n'), E' \t\r\n'), 'UTF8')), 'hex')
           AS normalized_body_sha256
  FROM pg_proc p JOIN pg_language l ON l.oid = p.prolang
  WHERE p.oid = to_regprocedure('graphql_public.graphql(text,text,jsonb,jsonb)')
)
SELECT jsonb_build_object(
  'read_only', current_setting('transaction_read_only'),
  'table_rights', (SELECT jsonb_agg(to_jsonb(t) ORDER BY t.name, t.role) FROM table_rights t),
  'legacy_rpc_exists', to_regprocedure('public.confirm_outbound_order(uuid)') IS NOT NULL,
  'legacy_rpc_execute', (SELECT jsonb_object_agg(r.rolname,
    has_function_privilege(r.oid, to_regprocedure('public.confirm_outbound_order(uuid)'), 'EXECUTE'))
    FROM pg_roles r WHERE r.rolname IN ('anon', 'authenticated', 'service_role')),
  'pg_graphql_installed', EXISTS (SELECT FROM pg_extension WHERE extname = 'pg_graphql'),
  'graphql_entrypoint', (SELECT to_jsonb(g) || jsonb_build_object('matches_upstream_placeholder',
    g.language = 'plpgsql' AND g.routine_kind = 'f' AND NOT g.security_definer AND NOT g.has_config
    AND g.normalized_body_sha256 = 'c8ebf8910e9f5ada01d3e94cbdaf1777a43371076370fb7f03aeb7be7493abcb')
    FROM graphql_entrypoint g)
) AS sql004_final_catalog;

ROLLBACK;
