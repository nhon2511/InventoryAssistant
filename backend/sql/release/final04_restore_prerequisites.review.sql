-- OWNER REVIEW: only the new offline recovery sandbox; never production/test business DB.
BEGIN;
DO $$
BEGIN
  IF current_setting('wms.restore_target',true) IS DISTINCT FROM 'smartwms-release-restore-04'
     OR current_database() <> 'wms_restore_04'
     OR inet_server_addr() IS NOT NULL
     OR to_regclass('public.products') IS NOT NULL
     OR EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='auth') THEN
    RAISE EXCEPTION 'Fresh offline restore target required';
  END IF;
END $$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
COMMIT;
