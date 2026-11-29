-- Local/review custom role bootstrap consumed by Supabase CLI before migrations.
-- Deployment credentials are configured out of band and are not stored in SQL.
DO $bootstrap$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'wms_backend') THEN
    EXECUTE 'CREATE ROLE wms_backend LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT';
  ELSIF EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
     WHERE rolname = 'wms_backend'
       AND (NOT rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole
            OR rolreplication OR rolbypassrls OR rolinherit)
  ) THEN
    RAISE EXCEPTION 'wms_backend exists with unsafe role attributes';
  END IF;
END
$bootstrap$;
