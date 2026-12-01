-- OWNER REVIEW REQUIRED. Necessary Auth signup provisioning, not yet approved/applied.
-- Creates one INSERT trigger on auth.users; no existing Auth records are changed.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
CREATE FUNCTION public.delivery_provision_signup() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  INSERT INTO public.profiles(id,full_name,role,phone_number)
  VALUES (NEW.id,coalesce(nullif(left(btrim(NEW.raw_user_meta_data->>'full_name'),200),''),'Người dùng'),
    'STAFF',left(NEW.raw_user_meta_data->>'phone_number',50));
  INSERT INTO public.trusted_user_roles(user_id,role,assignment_source)
  VALUES (NEW.id,'STAFF','SYSTEM_SIGNUP');
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.delivery_provision_signup() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER delivery_provision_signup AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.delivery_provision_signup();
COMMIT;
