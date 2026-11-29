-- Synthetic schema-only fixture for the explicitly local PG17 rehearsal.
-- Contains no warehouse rows, users, credentials, or Production exports.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated LOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE ROLE wms_backend LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;

CREATE SCHEMA auth;
CREATE SCHEMA supabase_migrations;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
  $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS
  $$ SELECT coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb) $$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY, full_name text NOT NULL, role text NOT NULL DEFAULT 'STAFF',
  phone_number text, created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.products (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), sku text UNIQUE NOT NULL,
  barcode text UNIQUE NOT NULL, name text NOT NULL, unit text NOT NULL DEFAULT 'Pcs',
  description text, min_safety_stock integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.locations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), zone_code text NOT NULL,
  aisle_code text NOT NULL, rack_code text NOT NULL, bin_code text NOT NULL,
  location_barcode text UNIQUE NOT NULL, max_capacity_kg numeric,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.inventory_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), product_id uuid NOT NULL REFERENCES public.products(id),
  location_id uuid NOT NULL REFERENCES public.locations(id), lot_number text, expiry_date date,
  quantity_on_hand integer NOT NULL DEFAULT 0 CHECK (quantity_on_hand >= 0),
  quantity_reserved integer NOT NULL DEFAULT 0 CHECK (quantity_reserved >= 0),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.warehouse_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_code text UNIQUE NOT NULL,
  type text NOT NULL CHECK (type IN ('INBOUND','OUTBOUND')),
  status text NOT NULL CONSTRAINT warehouse_orders_status_check
    CHECK (status IN ('DRAFT','PENDING','COMPLETED','CANCELLED')),
  created_by uuid REFERENCES auth.users(id), note text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.warehouse_order_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_id uuid NOT NULL REFERENCES public.warehouse_orders(id),
  product_id uuid NOT NULL REFERENCES public.products(id), location_id uuid REFERENCES public.locations(id),
  expected_quantity integer NOT NULL CHECK (expected_quantity > 0), actual_quantity integer NOT NULL DEFAULT 0,
  lot_number text, expiry_date date, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.your_table (id bigserial PRIMARY KEY, created_at timestamptz NOT NULL DEFAULT now());

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.warehouse_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.warehouse_order_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Allow authenticated read/write on profiles" ON public.profiles
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on products" ON public.products
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on locations" ON public.locations
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
GRANT ALL ON public.profiles, public.products, public.locations, public.inventory_items,
  public.warehouse_orders, public.warehouse_order_items, public.your_table
  TO anon, authenticated, service_role;
CREATE FUNCTION public.confirm_outbound_order(uuid) RETURNS void
  LANGUAGE sql AS $$ SELECT $$;
GRANT EXECUTE ON FUNCTION public.confirm_outbound_order(uuid)
  TO PUBLIC, anon, authenticated, service_role;
