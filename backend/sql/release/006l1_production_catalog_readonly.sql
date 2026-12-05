-- TASK-06L1: read-only catalog evidence. The output is private metadata.
-- Change the exposed schema values only if the Dashboard shows an additional schema.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout = '8s';

WITH RECURSIVE
exposed(schema_name) AS (VALUES ('public')),
targets(schema_name, relation_name) AS (
  VALUES ('public', 'profiles'), ('public', 'products'), ('public', 'locations'),
         ('public', 'inventory_items'), ('public', 'warehouse_orders'),
         ('public', 'warehouse_order_items'), ('public', 'trusted_user_roles'),
         ('realtime', 'messages')
),
objects AS (
  SELECT t.*, c.oid, c.relowner, c.relacl, c.relrowsecurity,
         c.relforcerowsecurity, c.relreplident, c.relkind
  FROM targets t
  LEFT JOIN pg_namespace n ON n.nspname = t.schema_name
  LEFT JOIN pg_class c ON c.relnamespace = n.oid AND c.relname = t.relation_name
),
checked_roles AS (
  SELECT oid, rolname FROM pg_roles
  WHERE rolname IN ('anon', 'authenticated', 'service_role', 'postgres', 'wms_backend', current_user)
),
role_context AS (
  SELECT DISTINCT member.oid, member.rolname, member.rolbypassrls, member.rolsuper, member.rolinherit
  FROM pg_roles member
  WHERE EXISTS (
    SELECT 1 FROM checked_roles c
    WHERE member.oid = c.oid OR pg_has_role(c.oid, member.oid, 'MEMBER')
       OR pg_has_role(c.oid, member.oid, 'USAGE')
  )
),
dependent_relations(oid) AS (
  SELECT oid FROM objects WHERE oid IS NOT NULL AND schema_name = 'public'
  UNION
  SELECT r.ev_class
  FROM dependent_relations o
  JOIN pg_depend d ON d.refclassid = 'pg_class'::regclass AND d.refobjid = o.oid
  JOIN pg_rewrite r ON d.classid = 'pg_rewrite'::regclass AND d.objid = r.oid
  JOIN pg_class c ON c.oid = r.ev_class AND c.relkind IN ('v', 'm')
),
views AS (
  SELECT c.oid, n.nspname, c.relname, c.relowner, c.reloptions, c.relacl
  FROM dependent_relations d
  JOIN pg_class c ON c.oid = d.oid AND c.relkind IN ('v', 'm')
  JOIN pg_namespace n ON n.oid = c.relnamespace
),
routines AS (
  SELECT p.oid, n.nspname, p.proname, p.proowner, p.proacl, p.prosecdef, p.proconfig
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE p.prokind IN ('f', 'p')
    AND (n.nspname IN (SELECT schema_name FROM exposed)
      OR (n.nspname = 'auth' AND p.proname = 'uid')
      OR p.oid IN (SELECT tgfoid FROM pg_trigger WHERE tgrelid IN (SELECT oid FROM objects)))
),
table_access AS (
  SELECT o.schema_name, o.relation_name, c.rolname,
         has_table_privilege(c.oid, o.oid, 'SELECT') AS can_select,
         has_table_privilege(c.oid, o.oid, 'INSERT') AS can_insert,
         has_table_privilege(c.oid, o.oid, 'UPDATE') AS can_update,
         has_table_privilege(c.oid, o.oid, 'DELETE') AS can_delete,
         has_any_column_privilege(c.oid, o.oid, 'INSERT') AS any_column_insert,
         has_any_column_privilege(c.oid, o.oid, 'UPDATE') AS any_column_update,
         has_any_column_privilege(c.oid, o.oid, 'SELECT') AS any_column_select
  FROM objects o CROSS JOIN checked_roles c WHERE o.oid IS NOT NULL
)
SELECT jsonb_build_object(
  'identity', jsonb_build_object('database', current_database(), 'current_user', current_user,
    'session_user', session_user, 'read_only', current_setting('transaction_read_only'),
    'server_version', current_setting('server_version')),
  'tables', (SELECT jsonb_agg(jsonb_build_object('schema', schema_name, 'name', relation_name,
    'present', oid IS NOT NULL, 'owner', pg_get_userbyid(relowner), 'kind', relkind, 'rls', relrowsecurity,
    'force_rls', relforcerowsecurity, 'replica_identity', relreplident,
    'acl', coalesce(relacl, acldefault('r', relowner))::text)
    ORDER BY schema_name, relation_name) FROM objects),
  'columns', (SELECT jsonb_agg(jsonb_build_object('table', o.relation_name, 'column', a.attname,
    'type', format_type(a.atttypid,a.atttypmod), 'not_null', a.attnotnull,
    'default', pg_get_expr(ad.adbin,ad.adrelid), 'acl', a.attacl::text) ORDER BY o.relation_name, a.attnum)
    FROM objects o JOIN pg_attribute a ON a.attrelid=o.oid AND a.attnum>0 AND NOT a.attisdropped
    LEFT JOIN pg_attrdef ad ON ad.adrelid=a.attrelid AND ad.adnum=a.attnum
    WHERE o.schema_name='public'),
  'effective_table_grants', (SELECT jsonb_agg(to_jsonb(g) ORDER BY schema_name,relation_name,rolname) FROM table_access g),
  'schema_access', (SELECT jsonb_agg(jsonb_build_object('schema', n.nspname,'role',c.rolname,
    'usage',has_schema_privilege(c.oid,n.oid,'USAGE'),'create',has_schema_privilege(c.oid,n.oid,'CREATE')))
    FROM pg_namespace n CROSS JOIN checked_roles c
    WHERE n.nspname IN ('public','auth','realtime') OR n.nspname IN (SELECT schema_name FROM exposed)),
  'policies', (SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY schemaname,tablename,policyname),'[]'::jsonb)
    FROM pg_policies p JOIN targets t ON p.schemaname=t.schema_name AND p.tablename=t.relation_name),
  'roles', (SELECT jsonb_agg(to_jsonb(r)-'oid' ORDER BY rolname) FROM role_context r),
  'memberships', (SELECT coalesce(jsonb_agg(jsonb_build_object('member',m.rolname,'role',r.rolname,
    'grantor',pg_get_userbyid(am.grantor),'inherit',am.inherit_option,
    'set',am.set_option,'admin',am.admin_option)),'[]'::jsonb)
    FROM pg_auth_members am JOIN role_context m ON m.oid=am.member JOIN role_context r ON r.oid=am.roleid),
  'default_function_acl', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema',coalesce(n.nspname,'GLOBAL'),'definer',pg_get_userbyid(a.defaclrole),'acl',a.defaclacl::text)),'[]'::jsonb)
    FROM pg_default_acl a LEFT JOIN pg_namespace n ON n.oid=a.defaclnamespace
    WHERE a.defaclobjtype='f' AND (a.defaclnamespace=0 OR n.nspname='public')),
  'routines', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',r.nspname,'name',r.proname,
    'arguments',pg_get_function_identity_arguments(r.oid),'owner',pg_get_userbyid(r.proowner),
    'security_definer',r.prosecdef,'config',r.proconfig,'acl',coalesce(r.proacl,acldefault('f',r.proowner))::text,
    'definition_md5',md5(pg_get_functiondef(r.oid)),
    'effective_execute',(SELECT jsonb_object_agg(c.rolname,has_function_privilege(c.oid,r.oid,'EXECUTE')) FROM checked_roles c))
    ORDER BY r.nspname,r.proname,r.oid),'[]'::jsonb) FROM routines r),
  'views', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',v.nspname,'name',v.relname,
    'owner',pg_get_userbyid(v.relowner),'options',v.reloptions,'acl',coalesce(v.relacl,acldefault('r',v.relowner))::text,
    'effective_select', (SELECT jsonb_object_agg(c.rolname,has_table_privilege(c.oid,v.oid,'SELECT')) FROM checked_roles c),
    'effective_column_select', (SELECT jsonb_object_agg(c.rolname,has_any_column_privilege(c.oid,v.oid,'SELECT')) FROM checked_roles c),
    'definition_md5',md5(pg_get_viewdef(v.oid,false)) )),'[]'::jsonb) FROM views v),
  'triggers', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',o.schema_name,'table',o.relation_name,
    'name',t.tgname,'definition',pg_get_triggerdef(t.oid),'enabled',t.tgenabled)),'[]'::jsonb)
    FROM pg_trigger t JOIN objects o ON t.tgrelid=o.oid WHERE NOT t.tgisinternal),
  'publications', (SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb)
    FROM pg_publication_tables p JOIN targets t ON p.schemaname=t.schema_name AND p.tablename=t.relation_name)
) AS sql004_catalog_snapshot;

ROLLBACK;
