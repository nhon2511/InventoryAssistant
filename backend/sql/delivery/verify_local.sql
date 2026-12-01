-- Synthetic checks ONLY on the isolated local fixture, never run on Supabase.
BEGIN;
DO $$
DECLARE name text;
BEGIN
  FOREACH name IN ARRAY ARRAY['stock_ledger','idempotency_keys','trusted_user_roles',
    'trusted_role_change_audit','order_inventory_reservations'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=name AND c.relrowsecurity) THEN
      RAISE EXCEPTION 'Missing table/RLS: %',name;
    END IF;
    IF has_table_privilege('authenticated',format('public.%I',name),'SELECT')
       OR has_table_privilege('anon',format('public.%I',name),'INSERT')
       OR has_table_privilege('service_role',format('public.%I',name),'SELECT') THEN
      RAISE EXCEPTION 'Unexpected API privilege on %',name;
    END IF;
  END LOOP;
END $$;
INSERT INTO auth.users VALUES ('11111111-1111-4111-8111-111111111111');
INSERT INTO public.products VALUES ('22222222-2222-4222-8222-222222222222');
INSERT INTO public.locations VALUES ('33333333-3333-4333-8333-333333333333');
INSERT INTO public.inventory_items VALUES ('44444444-4444-4444-8444-444444444444',
  '22222222-2222-4222-8222-222222222222','33333333-3333-4333-8333-333333333333',10,0);
INSERT INTO public.warehouse_orders(id,type,status) VALUES
  ('55555555-5555-4555-8555-555555555555','OUTBOUND','CONFIRMED');
INSERT INTO public.warehouse_order_items VALUES ('66666666-6666-4666-8666-666666666666',
  '55555555-5555-4555-8555-555555555555','22222222-2222-4222-8222-222222222222');
INSERT INTO public.stock_ledger(inventory_item_id,product_id,location_id,transaction_type,delta,balance,order_item_id)
VALUES ('44444444-4444-4444-8444-444444444444','22222222-2222-4222-8222-222222222222',
  '33333333-3333-4333-8333-333333333333','OUTBOUND',-1,9,'66666666-6666-4666-8666-666666666666');
DO $$
BEGIN
  BEGIN
    UPDATE public.stock_ledger SET balance=8;
    RAISE EXCEPTION 'TEST_FAILED: ledger update accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'stock_ledger is append-only' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.inventory_items SET quantity_reserved=11;
    RAISE EXCEPTION 'TEST_FAILED: reserved > on_hand accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    INSERT INTO public.order_inventory_reservations(order_item_id,inventory_item_id,quantity)
    VALUES ('66666666-6666-4666-8666-666666666666','44444444-4444-4444-8444-444444444444',0);
    RAISE EXCEPTION 'TEST_FAILED: zero reservation accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    INSERT INTO public.trusted_user_roles(user_id,role) VALUES
      ('11111111-1111-4111-8111-111111111111','ROOT');
    RAISE EXCEPTION 'TEST_FAILED: invalid role accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END $$;
ROLLBACK;
SELECT 'LOCAL_SYNTHETIC_CHECKS_PASS' AS result;
