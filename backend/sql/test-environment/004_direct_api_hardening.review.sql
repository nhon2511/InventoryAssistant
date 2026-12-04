-- REVIEW REQUIRED: new local-test security delta, not part of bootstrap 001-003.
-- Never apply to production under test-environment approval.
-- NestJS remains the business write authority. JWT clients cannot bypass it.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';

CREATE FUNCTION public.wms_is_inventory_manager() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
  SELECT EXISTS (SELECT 1 FROM public.trusted_user_roles
    WHERE user_id=auth.uid() AND role IN ('ADMIN','MANAGER'))
$$;
REVOKE ALL ON FUNCTION public.wms_is_inventory_manager() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.wms_is_inventory_manager() TO authenticated;

DROP POLICY "Allow authenticated read/write on profiles" ON public.profiles;
DROP POLICY "Allow authenticated read/write on products" ON public.products;
DROP POLICY "Allow authenticated read/write on locations" ON public.locations;
DROP POLICY "Allow authenticated read/write on inventory_items" ON public.inventory_items;
DROP POLICY "Allow authenticated read/write on warehouse_orders" ON public.warehouse_orders;
DROP POLICY "Allow authenticated read/write on warehouse_order_items" ON public.warehouse_order_items;

REVOKE ALL ON public.profiles,public.products,public.locations,public.inventory_items,
  public.warehouse_orders,public.warehouse_order_items FROM anon,authenticated;
GRANT SELECT ON public.profiles,public.products,public.locations,public.inventory_items,
  public.warehouse_orders,public.warehouse_order_items TO authenticated;
GRANT UPDATE(full_name,phone_number) ON public.profiles TO authenticated;

CREATE POLICY wms_profile_self_read ON public.profiles FOR SELECT TO authenticated
  USING (id=auth.uid());
CREATE POLICY wms_profile_self_update ON public.profiles FOR UPDATE TO authenticated
  USING (id=auth.uid()) WITH CHECK (id=auth.uid());
CREATE POLICY wms_products_read ON public.products FOR SELECT TO authenticated USING (true);
CREATE POLICY wms_locations_read ON public.locations FOR SELECT TO authenticated USING (true);
CREATE POLICY wms_stock_read ON public.inventory_items FOR SELECT TO authenticated USING (true);
CREATE POLICY wms_orders_scoped_read ON public.warehouse_orders FOR SELECT TO authenticated
  USING (created_by=auth.uid() OR public.wms_is_inventory_manager());
CREATE POLICY wms_order_items_scoped_read ON public.warehouse_order_items FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.warehouse_orders o WHERE o.id=order_id));

REVOKE ALL ON FUNCTION public.confirm_outbound_order(uuid) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
