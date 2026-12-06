-- ============================================================
-- Migration 005: Functions, Triggers, Views & RPCs
-- Project: BlueCraft Design Studio
-- Run order: 5 of 7
-- ============================================================

-- 1. Helper: Check if current authenticated user is an active Admin
--    SECURITY DEFINER prevents recursive RLS lookups on public.profiles.
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND role = 'admin'
      AND is_active = true
  );
$$;

-- 1b. Helper: Check if authenticated user owns a non-draft quotation
--     Used by quotation_rooms / attachments / storage RLS so base
--     public.quotations can stay closed to direct SELECT by 'user'.
CREATE OR REPLACE FUNCTION public.can_user_view_quotation(p_quotation_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.quotations q
    WHERE q.id = p_quotation_id
      AND q.user_id = auth.uid()
      AND q.status <> 'draft'
  );
$$;

-- 2. Trigger function: Auto-update updated_at timestamp
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

-- Apply updated_at trigger to all mutable tables
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'profiles',
    'pricing_config',
    'catalog_rooms',
    'catalog_categories',
    'catalog_sub_categories',
    'company_settings',
    'payment_milestones',
    'material_specifications',
    'terms_and_conditions',
    'custom_document_sections',
    'custom_section_points',
    'customers',
    'quotations',
    'quotation_rooms',
    'quotation_line_items',
    'quotation_attachments',
    'notifications'
  ]
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%I_updated_at ON public.%I;', tbl, tbl);
    EXECUTE format(
      'CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();',
      tbl, tbl
    );
  END LOOP;
END $$;

-- 3. Trigger function: Auto-create profile on auth.users signup
--    Always assigns default role = 'user' (prevents client-side role escalation).
--    Also links any existing customer/quotation records matching the verified email.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, phone, role)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''),
    NEW.raw_user_meta_data ->> 'phone',
    'user'
  )
  ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        updated_at = NOW();

  -- Link pre-existing customer & quotation records created by admin for this email
  IF NEW.email IS NOT NULL THEN
    UPDATE public.customers
       SET user_id = NEW.id
     WHERE LOWER(email) = LOWER(NEW.email)
       AND user_id IS NULL;

    UPDATE public.quotations
       SET user_id = NEW.id
     WHERE LOWER(customer_email) = LOWER(NEW.email)
       AND user_id IS NULL;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- 4. Quotation Totals Recalculation (matches src/utils/calculations.ts)
CREATE OR REPLACE FUNCTION public.recalculate_quotation_totals(p_quotation_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_total_rooms        INTEGER := 0;
  v_total_items        INTEGER := 0;
  v_total_base_price   NUMERIC(14, 2) := 0;
  v_total_final_price  NUMERIC(14, 2) := 0;
  v_discount_pct       NUMERIC(5, 2) := 0;
  v_tax_pct            NUMERIC(5, 2) := 0;
  v_discount_amt       NUMERIC(14, 2) := 0;
  v_after_discount     NUMERIC(14, 2) := 0;
  v_tax_amt            NUMERIC(14, 2) := 0;
  v_grand_total        NUMERIC(14, 2) := 0;
BEGIN
  SELECT COUNT(*) INTO v_total_rooms
    FROM public.quotation_rooms
   WHERE quotation_id = p_quotation_id;

  SELECT
    COUNT(*),
    COALESCE(SUM(base_price), 0),
    COALESCE(SUM(final_price), 0)
  INTO v_total_items, v_total_base_price, v_total_final_price
  FROM public.quotation_line_items
  WHERE quotation_id = p_quotation_id;

  SELECT discount_percent, tax_percent
    INTO v_discount_pct, v_tax_pct
    FROM public.quotations
   WHERE id = p_quotation_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  v_discount_amt := CASE WHEN COALESCE(v_discount_pct, 0) > 0
                         THEN ROUND((v_total_final_price * v_discount_pct) / 100.0)
                         ELSE 0 END;
  v_after_discount := GREATEST(0, v_total_final_price - v_discount_amt);
  v_tax_amt := CASE WHEN COALESCE(v_tax_pct, 0) > 0
                    THEN ROUND((v_after_discount * v_tax_pct) / 100.0)
                    ELSE 0 END;
  v_grand_total := ROUND(v_after_discount + v_tax_amt);

  UPDATE public.quotations
     SET total_rooms       = v_total_rooms,
         total_items       = v_total_items,
         total_base_price  = v_total_base_price,
         total_final_price = v_total_final_price,
         discount_amount   = v_discount_amt,
         tax_amount        = v_tax_amt,
         grand_total       = v_grand_total
   WHERE id = p_quotation_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_sync_quotation_totals()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_quot_id UUID;
BEGIN
  v_quot_id := COALESCE(NEW.quotation_id, OLD.quotation_id);
  IF v_quot_id IS NOT NULL THEN
    PERFORM public.recalculate_quotation_totals(v_quot_id);
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_quotation_rooms_sync_totals ON public.quotation_rooms;
CREATE TRIGGER trg_quotation_rooms_sync_totals
  AFTER INSERT OR DELETE ON public.quotation_rooms
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_sync_quotation_totals();

DROP TRIGGER IF EXISTS trg_quotation_items_sync_totals ON public.quotation_line_items;
CREATE TRIGGER trg_quotation_items_sync_totals
  AFTER INSERT OR UPDATE OR DELETE ON public.quotation_line_items
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_sync_quotation_totals();

-- 5. Audit Log & Notification Trigger for Quotation Status Transitions
CREATE OR REPLACE FUNCTION public.handle_quotation_audit_and_notify()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role public.user_role;
BEGIN
  SELECT role INTO v_actor_role FROM public.profiles WHERE id = auth.uid();

  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_logs (actor_id, actor_role, entity_type, entity_id, action, metadata)
    VALUES (
      auth.uid(),
      v_actor_role,
      'quotation',
      NEW.id,
      'created',
      jsonb_build_object('reference_number', NEW.reference_number, 'status', NEW.status)
    );
  ELSIF TG_OP = 'UPDATE' AND OLD.status IS DISTINCT FROM NEW.status THEN
    INSERT INTO public.activity_logs (actor_id, actor_role, entity_type, entity_id, action, metadata)
    VALUES (
      auth.uid(),
      v_actor_role,
      'quotation',
      NEW.id,
      'status_changed',
      jsonb_build_object(
        'reference_number', NEW.reference_number,
        'from_status', OLD.status,
        'to_status', NEW.status
      )
    );

    -- Notify customer when quotation is sent
    IF NEW.status = 'sent' AND NEW.user_id IS NOT NULL THEN
      INSERT INTO public.notifications (user_id, quotation_id, title, message, type)
      VALUES (
        NEW.user_id,
        NEW.id,
        'New Interior Quotation Ready',
        format('Proposal %s for %s is ready for your review.', NEW.reference_number, NEW.project_name),
        'quotation_sent'
      );
    END IF;

    -- Notify all active admins when customer accepts or rejects
    IF NEW.status IN ('accepted', 'rejected') THEN
      INSERT INTO public.notifications (user_id, quotation_id, title, message, type)
      SELECT
        p.id,
        NEW.id,
        format('Quotation %s %s', NEW.reference_number, INITCAP(NEW.status::text)),
        format('%s %s proposal %s (%s).', NEW.customer_name, NEW.status::text, NEW.reference_number, NEW.project_name),
        CASE WHEN NEW.status = 'accepted' THEN 'quotation_accepted'::public.notification_type
             ELSE 'quotation_rejected'::public.notification_type END
      FROM public.profiles p
      WHERE p.role = 'admin' AND p.is_active = true;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_quotations_audit_notify ON public.quotations;
CREATE TRIGGER trg_quotations_audit_notify
  AFTER INSERT OR UPDATE ON public.quotations
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_quotation_audit_and_notify();

-- 6. RPC: Future User Portal Safe Accept / Reject Action
--    Prevents giving users raw UPDATE access on quotation pricing columns.
CREATE OR REPLACE FUNCTION public.respond_to_quotation(
  p_quotation_id UUID,
  p_decision     public.quotation_status,
  p_note         TEXT DEFAULT NULL
)
RETURNS public.quotations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_row public.quotations;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_decision NOT IN ('accepted', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be accepted or rejected';
  END IF;

  UPDATE public.quotations
     SET status = p_decision,
         client_responded_at = NOW(),
         client_response_note = p_note
   WHERE id = p_quotation_id
     AND (user_id = auth.uid() OR public.is_admin())
     AND status IN ('generated', 'sent')
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Quotation not found, not owned by user, or not open for response';
  END IF;

  RETURN v_row;
END;
$$;

-- 7. Views for Dashboard & Customer-Safe Quotation Display
--    dashboard_stats uses security_invoker so RLS applies automatically.
CREATE OR REPLACE VIEW public.dashboard_stats
WITH (security_invoker = true) AS
SELECT
  COUNT(*)                                                              AS total_quotations,
  COUNT(*) FILTER (WHERE status = 'draft')                              AS draft_count,
  COUNT(*) FILTER (WHERE status = 'generated')                          AS generated_count,
  COUNT(*) FILTER (WHERE status = 'sent')                               AS sent_count,
  COUNT(*) FILTER (WHERE status = 'accepted')                           AS accepted_count,
  COALESCE(SUM(grand_total) FILTER (WHERE status = 'accepted'), 0)      AS accepted_value,
  COUNT(*) FILTER (WHERE status = 'rejected')                           AS rejected_count,
  COALESCE(SUM(grand_total) FILTER (WHERE status = 'rejected'), 0)      AS rejected_value,
  COALESCE(SUM(grand_total), 0)                                         AS total_pipeline_value
FROM public.quotations;

-- Customer-Safe Views (Database-enforced column security):
-- Runs with view-owner privileges (NO security_invoker) while enforcing
-- row ownership inside WHERE, so 'user' role can NEVER query internal
-- cost/margin columns (total_base_price, rate_per_sqft, base_price)
-- directly from public.quotations or public.quotation_line_items.
CREATE OR REPLACE VIEW public.customer_quotations_view AS
SELECT
  id,
  reference_number,
  customer_id,
  user_id,
  customer_name,
  contact_number,
  customer_email,
  project_name,
  project_location,
  quotation_date,
  status,
  validity_days,
  notes,
  terms_and_conditions,
  total_rooms,
  total_items,
  total_final_price,
  discount_percent,
  discount_amount,
  tax_percent,
  tax_amount,
  grand_total,
  client_responded_at,
  client_response_note,
  created_at,
  updated_at
FROM public.quotations
WHERE status <> 'draft'
  AND (user_id = auth.uid() OR public.is_admin());

CREATE OR REPLACE VIEW public.customer_quotation_rooms_view AS
SELECT
  qr.id,
  qr.quotation_id,
  qr.room_name,
  qr.room_area,
  qr.sort_order,
  qr.created_at,
  qr.updated_at
FROM public.quotation_rooms qr
JOIN public.quotations q ON q.id = qr.quotation_id
WHERE q.status <> 'draft'
  AND (q.user_id = auth.uid() OR public.is_admin());

CREATE OR REPLACE VIEW public.customer_quotation_line_items_view AS
SELECT
  qli.id,
  qli.quotation_room_id,
  qli.quotation_id,
  qli.category_name,
  qli.sub_category_name,
  qli.height,
  qli.width,
  qli.area,
  qli.final_price,
  qli.notes,
  qli.description,
  qli.sort_order,
  qli.created_at,
  qli.updated_at
FROM public.quotation_line_items qli
JOIN public.quotations q ON q.id = qli.quotation_id
WHERE q.status <> 'draft'
  AND (q.user_id = auth.uid() OR public.is_admin());
