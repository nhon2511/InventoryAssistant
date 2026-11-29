-- G3.15 REVIEW-ONLY. Must follow the G3.14 ACL delta in an isolated rehearsal.
-- This does not alter Supabase-managed table definitions; it attaches a
-- SECURITY DEFINER trigger to auth.users and provisions app-owned rows.

BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $preflight$
BEGIN
  IF current_setting('server_version_num')::integer / 10000 <> 17 THEN
    RAISE EXCEPTION 'G3.15 review migration requires PostgreSQL 17';
  END IF;
  IF to_regclass('auth.users') IS NULL
     OR to_regclass('public.profiles') IS NULL
     OR to_regclass('public.trusted_user_roles') IS NULL THEN
    RAISE EXCEPTION 'G3.15 preflight: Auth or app role/profile tables are missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_attribute
     WHERE attrelid = 'auth.users'::regclass
       AND attname = 'raw_user_meta_data'
       AND atttypid = 'jsonb'::regtype
       AND attnum > 0 AND NOT attisdropped
  ) THEN
    RAISE EXCEPTION 'G3.15 preflight: expected Auth user metadata column is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'public.trusted_user_roles'::regclass
       AND conname = 'trusted_user_roles_role_check'
  ) OR EXISTS (
    SELECT 1 FROM pg_attribute
     WHERE attrelid = 'public.trusted_user_roles'::regclass
       AND attname = 'assignment_source'
       AND attnum > 0 AND NOT attisdropped
  ) THEN
    RAISE EXCEPTION 'G3.15 preflight: role registry is not the expected G3.7 shape';
  END IF;
  IF to_regprocedure('public.provision_auth_signup_user()') IS NOT NULL
     OR EXISTS (
       SELECT 1 FROM pg_trigger
        WHERE tgrelid = 'auth.users'::regclass
          AND tgname = 'wms_provision_auth_signup_user'
          AND NOT tgisinternal
     ) THEN
    RAISE EXCEPTION 'G3.15 preflight: signup provisioning object already exists';
  END IF;
END
$preflight$;

-- Retain an explicit STAFF registry row while recording that the system,
-- rather than an administrator or the new user, assigned it.
ALTER TABLE public.trusted_user_roles
  DROP CONSTRAINT trusted_user_roles_role_check;
ALTER TABLE public.trusted_user_roles
  ADD CONSTRAINT trusted_user_roles_role_check
  CHECK (role IN ('STAFF', 'MANAGER', 'ADMIN'));
ALTER TABLE public.trusted_user_roles
  ADD COLUMN assignment_source text NOT NULL DEFAULT 'ADMIN'
  CHECK (assignment_source IN ('SYSTEM_SIGNUP', 'ADMIN'));
ALTER TABLE public.trusted_user_roles
  ALTER COLUMN granted_by DROP NOT NULL;
ALTER TABLE public.trusted_user_roles
  ADD CONSTRAINT trusted_user_roles_assignment_audit_check
  CHECK (
    (assignment_source = 'SYSTEM_SIGNUP' AND role = 'STAFF' AND granted_by IS NULL)
    OR (assignment_source = 'ADMIN' AND granted_by IS NOT NULL)
  );

CREATE FUNCTION public.provision_auth_signup_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_full_name text;
  v_phone_number text;
BEGIN
  -- Explicit display-field allowlist. Any submitted role/wms_role or other
  -- metadata is ignored; values are type-checked and length-limited.
  v_full_name := CASE
    WHEN pg_catalog.jsonb_typeof(NEW.raw_user_meta_data -> 'full_name') = 'string'
      THEN pg_catalog.left(pg_catalog.btrim(NEW.raw_user_meta_data ->> 'full_name'), 200)
    ELSE NULL
  END;
  v_phone_number := CASE
    WHEN pg_catalog.jsonb_typeof(NEW.raw_user_meta_data -> 'phone_number') = 'string'
      THEN NULLIF(pg_catalog.left(pg_catalog.btrim(NEW.raw_user_meta_data ->> 'phone_number'), 32), '')
    ELSE NULL
  END;

  INSERT INTO public.profiles (id, full_name, role, phone_number)
  VALUES (NEW.id, COALESCE(NULLIF(v_full_name, ''), 'New user'), 'STAFF', v_phone_number)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.trusted_user_roles
    (user_id, role, granted_by, assignment_source)
  VALUES (NEW.id, 'STAFF', NULL, 'SYSTEM_SIGNUP')
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END
$function$;

ALTER FUNCTION public.provision_auth_signup_user() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.provision_auth_signup_user()
  FROM PUBLIC, anon, authenticated, service_role, wms_backend;

CREATE TRIGGER wms_provision_auth_signup_user
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.provision_auth_signup_user();

COMMIT;
