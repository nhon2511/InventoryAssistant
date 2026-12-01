-- OWNER REVIEW REQUIRED: new scope discovered during real API testing.
-- Do not apply automatically under approval of 001.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
CREATE TABLE public.order_admin_override_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.warehouse_orders(id) ON DELETE RESTRICT,
  actor_id uuid NOT NULL,
  action text NOT NULL CHECK (action='COMPLETE'),
  reason text NOT NULL CHECK (length(btrim(reason)) > 0),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX order_admin_override_audit_order_idx
  ON public.order_admin_override_audit(order_id,created_at DESC);
ALTER TABLE public.order_admin_override_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.order_admin_override_audit FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
