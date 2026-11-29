-- G3.7 review-only baseline generated from verified schema-only artifact.
-- Contains application-owned public objects except unresolved public.your_table.
-- Supabase-managed schemas/extensions are platform prerequisites, not recreated.
-- The legacy RPC is faithfully represented here and disabled by the next delta.
BEGIN;
DO $g37$
BEGIN
  IF to_regclass('public.products') IS NOT NULL
     OR to_regclass('public.locations') IS NOT NULL
     OR to_regclass('public.inventory_items') IS NOT NULL
     OR to_regclass('public.profiles') IS NOT NULL
     OR to_regclass('public.warehouse_orders') IS NOT NULL
     OR to_regclass('public.warehouse_order_items') IS NOT NULL THEN
    RAISE EXCEPTION 'Application baseline target is not empty; compare and adopt instead';
  END IF;
END
$g37$;

--
-- PostgreSQL database dump
--


-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: confirm_outbound_order(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.confirm_outbound_order(p_order_id uuid) RETURNS void
    LANGUAGE plpgsql
    AS $$
DECLARE
    item RECORD;
BEGIN
    -- Cập nhật trạng thái đơn hàng sang COMPLETED
    UPDATE public.warehouse_orders
    SET status = 'COMPLETED', updated_at = NOW()
    WHERE id = p_order_id AND type = 'OUTBOUND';

    -- Trừ tồn kho tương ứng từ warehouse_order_items
    FOR item IN
        SELECT product_id, location_id, actual_quantity
        FROM public.warehouse_order_items
        WHERE order_id = p_order_id
    LOOP
        UPDATE public.inventory_items
        SET quantity_on_hand = GREATEST(0, quantity_on_hand - item.actual_quantity),
            updated_at = NOW()
        WHERE product_id = item.product_id
          AND (location_id = item.location_id OR item.location_id IS NULL);
    END LOOP;
END;
$$;


--
-- Name: update_updated_at_column(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_updated_at_column() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: inventory_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inventory_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    product_id uuid NOT NULL,
    location_id uuid NOT NULL,
    lot_number text,
    expiry_date date,
    quantity_on_hand integer DEFAULT 0 NOT NULL,
    quantity_reserved integer DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT inventory_items_quantity_on_hand_check CHECK ((quantity_on_hand >= 0)),
    CONSTRAINT inventory_items_quantity_reserved_check CHECK ((quantity_reserved >= 0))
);


--
-- Name: locations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.locations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    zone_code text NOT NULL,
    aisle_code text NOT NULL,
    rack_code text NOT NULL,
    bin_code text NOT NULL,
    location_barcode text NOT NULL,
    max_capacity_kg numeric(10,2),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    sku text NOT NULL,
    barcode text NOT NULL,
    name text NOT NULL,
    description text,
    unit text DEFAULT 'Pcs'::text NOT NULL,
    min_safety_stock integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    full_name text NOT NULL,
    role text DEFAULT 'STAFF'::text NOT NULL,
    phone_number text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT profiles_role_check CHECK ((role = ANY (ARRAY['ADMIN'::text, 'MANAGER'::text, 'STAFF'::text])))
);


--
-- Name: warehouse_order_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.warehouse_order_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    product_id uuid NOT NULL,
    expected_quantity integer NOT NULL,
    actual_quantity integer DEFAULT 0 NOT NULL,
    location_id uuid,
    lot_number text,
    expiry_date date,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT warehouse_order_items_actual_quantity_check CHECK ((actual_quantity >= 0)),
    CONSTRAINT warehouse_order_items_expected_quantity_check CHECK ((expected_quantity > 0))
);


--
-- Name: warehouse_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.warehouse_orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_code text NOT NULL,
    type text NOT NULL,
    status text DEFAULT 'DRAFT'::text NOT NULL,
    created_by uuid,
    note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT warehouse_orders_status_check CHECK ((status = ANY (ARRAY['DRAFT'::text, 'PENDING'::text, 'COMPLETED'::text, 'CANCELLED'::text]))),
    CONSTRAINT warehouse_orders_type_check CHECK ((type = ANY (ARRAY['INBOUND'::text, 'OUTBOUND'::text])))
);


--
-- Name: inventory_items inventory_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_items
    ADD CONSTRAINT inventory_items_pkey PRIMARY KEY (id);


--
-- Name: inventory_items inventory_items_product_id_location_id_lot_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_items
    ADD CONSTRAINT inventory_items_product_id_location_id_lot_number_key UNIQUE (product_id, location_id, lot_number);


--
-- Name: locations locations_location_barcode_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.locations
    ADD CONSTRAINT locations_location_barcode_key UNIQUE (location_barcode);


--
-- Name: locations locations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.locations
    ADD CONSTRAINT locations_pkey PRIMARY KEY (id);


--
-- Name: products products_barcode_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_barcode_key UNIQUE (barcode);


--
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);


--
-- Name: products products_sku_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_sku_key UNIQUE (sku);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: warehouse_order_items warehouse_order_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_order_items
    ADD CONSTRAINT warehouse_order_items_pkey PRIMARY KEY (id);


--
-- Name: warehouse_orders warehouse_orders_order_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_orders
    ADD CONSTRAINT warehouse_orders_order_code_key UNIQUE (order_code);


--
-- Name: warehouse_orders warehouse_orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_orders
    ADD CONSTRAINT warehouse_orders_pkey PRIMARY KEY (id);


--
-- Name: inventory_items update_inventory_items_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_inventory_items_updated_at BEFORE UPDATE ON public.inventory_items FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: products update_products_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_products_updated_at BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: profiles update_profiles_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: warehouse_orders update_warehouse_orders_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_warehouse_orders_updated_at BEFORE UPDATE ON public.warehouse_orders FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: inventory_items inventory_items_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_items
    ADD CONSTRAINT inventory_items_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.locations(id) ON DELETE CASCADE;


--
-- Name: inventory_items inventory_items_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_items
    ADD CONSTRAINT inventory_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: warehouse_order_items warehouse_order_items_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_order_items
    ADD CONSTRAINT warehouse_order_items_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.locations(id) ON DELETE SET NULL;


--
-- Name: warehouse_order_items warehouse_order_items_order_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_order_items
    ADD CONSTRAINT warehouse_order_items_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.warehouse_orders(id) ON DELETE CASCADE;


--
-- Name: warehouse_order_items warehouse_order_items_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_order_items
    ADD CONSTRAINT warehouse_order_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE RESTRICT;


--
-- Name: warehouse_orders warehouse_orders_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouse_orders
    ADD CONSTRAINT warehouse_orders_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;


--
-- Name: inventory_items Allow authenticated read/write on inventory_items; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items TO authenticated USING (true) WITH CHECK (true);


--
-- Name: locations Allow authenticated read/write on locations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated read/write on locations" ON public.locations TO authenticated USING (true) WITH CHECK (true);


--
-- Name: products Allow authenticated read/write on products; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated read/write on products" ON public.products TO authenticated USING (true) WITH CHECK (true);


--
-- Name: profiles Allow authenticated read/write on profiles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated read/write on profiles" ON public.profiles TO authenticated USING (true) WITH CHECK (true);


--
-- Name: warehouse_order_items Allow authenticated read/write on warehouse_order_items; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items TO authenticated USING (true) WITH CHECK (true);


--
-- Name: warehouse_orders Allow authenticated read/write on warehouse_orders; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders TO authenticated USING (true) WITH CHECK (true);


--
-- Name: inventory_items; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.inventory_items ENABLE ROW LEVEL SECURITY;

--
-- Name: locations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.locations ENABLE ROW LEVEL SECURITY;

--
-- Name: products; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: warehouse_order_items; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.warehouse_order_items ENABLE ROW LEVEL SECURITY;

--
-- Name: warehouse_orders; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.warehouse_orders ENABLE ROW LEVEL SECURITY;

--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

REVOKE USAGE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO postgres;
GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;


--
-- Name: FUNCTION confirm_outbound_order(p_order_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.confirm_outbound_order(p_order_id uuid) TO anon;
GRANT ALL ON FUNCTION public.confirm_outbound_order(p_order_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.confirm_outbound_order(p_order_id uuid) TO service_role;


--
-- Name: FUNCTION update_updated_at_column(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.update_updated_at_column() TO anon;
GRANT ALL ON FUNCTION public.update_updated_at_column() TO authenticated;
GRANT ALL ON FUNCTION public.update_updated_at_column() TO service_role;


--
-- Name: TABLE inventory_items; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.inventory_items TO anon;
GRANT ALL ON TABLE public.inventory_items TO authenticated;
GRANT ALL ON TABLE public.inventory_items TO service_role;


--
-- Name: TABLE locations; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.locations TO anon;
GRANT ALL ON TABLE public.locations TO authenticated;
GRANT ALL ON TABLE public.locations TO service_role;


--
-- Name: TABLE products; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.products TO anon;
GRANT ALL ON TABLE public.products TO authenticated;
GRANT ALL ON TABLE public.products TO service_role;


--
-- Name: TABLE profiles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.profiles TO anon;
GRANT ALL ON TABLE public.profiles TO authenticated;
GRANT ALL ON TABLE public.profiles TO service_role;


--
-- Name: TABLE warehouse_order_items; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.warehouse_order_items TO anon;
GRANT ALL ON TABLE public.warehouse_order_items TO authenticated;
GRANT ALL ON TABLE public.warehouse_order_items TO service_role;


--
-- Name: TABLE warehouse_orders; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.warehouse_orders TO anon;
GRANT ALL ON TABLE public.warehouse_orders TO authenticated;
GRANT ALL ON TABLE public.warehouse_orders TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- PostgreSQL database dump complete
--



COMMIT;
