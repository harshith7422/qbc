-- ============================================================
-- Migration 011: Restrict Staff Quotation Status Transitions
-- Project: BlueCraft Design Studio
-- Run order: 11 (Run after 008, 009, and 010)
-- Purpose:
--   * Keep all checks from 010 (active user, own quotation only,
--     status-only update, activity_logs audit trail, admin bypass).
--   * Restrict non-admin status transitions strictly to:
--       draft     -> generated, sent
--       generated -> draft, sent
--       sent      -> accepted, rejected
--       accepted  -> (no change; admin only)
--       rejected  -> (no change; admin only)
--   * Prevents staff from reverting 'sent' -> 'draft' to edit locked
--     quotations or jumping 'draft' -> 'accepted'.
-- ============================================================

-- 1. Enforce transition rules inside enforce_quotation_rules() as well
--    (defense-in-depth alongside update_user_quotation_status()).
CREATE OR REPLACE FUNCTION public.enforce_quotation_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_max_discount     NUMERIC(5, 2);
  v_default_gst      NUMERIC(5, 2);
  v_is_recalc        BOOLEAN;
  v_is_status_update BOOLEAN;
BEGIN
  v_is_recalc        := (current_setting('app.internal_recalc', true) = 'on');
  v_is_status_update := (current_setting('app.internal_status_update', true) = 'on');

  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    IF NOT public.is_active_user() THEN
      RAISE EXCEPTION 'Inactive user account cannot create or edit quotations';
    END IF;

    IF TG_OP = 'UPDATE' AND NOT v_is_recalc AND v_is_status_update THEN
      -- Validate allowed non-admin status transitions
      IF OLD.status IS DISTINCT FROM NEW.status THEN
        IF OLD.status IN ('accepted', 'rejected') THEN
          RAISE EXCEPTION 'Quotation status % is final and can only be changed by an admin', OLD.status;
        ELSIF OLD.status = 'draft' AND NEW.status NOT IN ('generated', 'sent') THEN
          RAISE EXCEPTION 'Invalid status transition for staff: % -> %', OLD.status, NEW.status;
        ELSIF OLD.status = 'generated' AND NEW.status NOT IN ('draft', 'sent') THEN
          RAISE EXCEPTION 'Invalid status transition for staff: % -> %', OLD.status, NEW.status;
        ELSIF OLD.status = 'sent' AND NEW.status NOT IN ('accepted', 'rejected') THEN
          RAISE EXCEPTION 'Invalid status transition for staff: % -> %', OLD.status, NEW.status;
        END IF;
      END IF;

      -- Status-only RPC: preserve all non-status fields so only status can change
      NEW.legacy_id            := OLD.legacy_id;
      NEW.reference_number     := OLD.reference_number;
      NEW.customer_id          := OLD.customer_id;
      NEW.customer_name        := OLD.customer_name;
      NEW.contact_number       := OLD.contact_number;
      NEW.customer_email       := OLD.customer_email;
      NEW.project_name         := OLD.project_name;
      NEW.project_location     := OLD.project_location;
      NEW.quotation_date       := OLD.quotation_date;
      NEW.validity_days        := OLD.validity_days;
      NEW.notes                := OLD.notes;
      NEW.terms_and_conditions := OLD.terms_and_conditions;
      NEW.discount_percent     := OLD.discount_percent;
      NEW.tax_percent          := OLD.tax_percent;
      NEW.total_rooms          := OLD.total_rooms;
      NEW.total_items          := OLD.total_items;
      NEW.total_base_price     := OLD.total_base_price;
      NEW.total_final_price    := OLD.total_final_price;
      NEW.discount_amount      := OLD.discount_amount;
      NEW.tax_amount           := OLD.tax_amount;
      NEW.grand_total          := OLD.grand_total;
      RETURN NEW;
    END IF;

    -- Validate discount cap and allowed GST rate from company_settings
    SELECT max_user_discount_percent, default_gst_percent
      INTO v_max_discount, v_default_gst
      FROM public.company_settings
     WHERE settings_key = 'company'
     LIMIT 1;

    IF COALESCE(NEW.discount_percent, 0) < 0 OR COALESCE(NEW.discount_percent, 0) > COALESCE(v_max_discount, 10) THEN
      RAISE EXCEPTION 'Discount % exceeds the maximum of %',
        COALESCE(NEW.discount_percent, 0)::text || '%',
        COALESCE(v_max_discount, 10)::text || '%';
    END IF;

    IF COALESCE(NEW.tax_percent, 0) NOT IN (0, COALESCE(v_default_gst, 18)) THEN
      RAISE EXCEPTION 'Staff users can only set GST to 0%% or the studio rate (%)',
        COALESCE(v_default_gst, 18)::text || '%';
    END IF;

    IF TG_OP = 'INSERT' THEN
      -- Staff create quotations in 'draft', 'generated', or 'sent'
      IF NEW.status NOT IN ('draft', 'generated', 'sent') THEN
        RAISE EXCEPTION 'Staff users cannot create quotations directly in status %', NEW.status;
      END IF;
      -- Totals must be computed by DB from line items
      NEW.total_rooms := 0;
      NEW.total_items := 0;
      NEW.total_base_price := 0;
      NEW.total_final_price := 0;
      NEW.discount_amount := 0;
      NEW.tax_amount := 0;
      NEW.grand_total := 0;
    ELSIF TG_OP = 'UPDATE' AND NOT v_is_recalc THEN
      -- Content edits remain locked once sent/accepted/rejected
      IF OLD.status IN ('sent', 'accepted', 'rejected') THEN
        RAISE EXCEPTION 'Quotation is locked once status is %; contact an admin to modify', OLD.status;
      END IF;
      IF NEW.status NOT IN ('draft', 'generated', 'sent') THEN
        RAISE EXCEPTION 'Staff users can only set status to draft, generated, or sent';
      END IF;
      -- Prevent direct tampering with summary totals
      NEW.total_rooms := OLD.total_rooms;
      NEW.total_items := OLD.total_items;
      NEW.total_base_price := OLD.total_base_price;
      NEW.total_final_price := OLD.total_final_price;
      NEW.discount_amount := OLD.discount_amount;
      NEW.tax_amount := OLD.tax_amount;
      NEW.grand_total := OLD.grand_total;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

-- 2. Restrict update_user_quotation_status() for non-admins to allowed
--    state transitions while keeping admin unrestricted.
CREATE OR REPLACE FUNCTION public.update_user_quotation_status(
  p_quotation_id UUID,
  p_status       public.quotation_status
)
RETURNS public.user_quotations_view
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_existing public.quotations%ROWTYPE;
  v_result   public.user_quotations_view%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_active_user() THEN
    RAISE EXCEPTION 'Active authenticated account required';
  END IF;

  IF p_quotation_id IS NULL THEN
    RAISE EXCEPTION 'Quotation ID is required';
  END IF;

  IF p_status IS NULL THEN
    RAISE EXCEPTION 'Status is required';
  END IF;

  SELECT * INTO v_existing FROM public.quotations WHERE id = p_quotation_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Quotation not found';
  END IF;

  IF NOT public.is_admin() THEN
    IF v_existing.created_by IS DISTINCT FROM auth.uid() THEN
      RAISE EXCEPTION 'You can only update status on quotations you created';
    END IF;

    IF v_existing.status IS DISTINCT FROM p_status THEN
      IF v_existing.status IN ('accepted', 'rejected') THEN
        RAISE EXCEPTION 'Quotation status % is final and can only be changed by an admin', v_existing.status;
      ELSIF v_existing.status = 'draft' AND p_status NOT IN ('generated', 'sent') THEN
        RAISE EXCEPTION 'Invalid status transition for staff: % -> %', v_existing.status, p_status;
      ELSIF v_existing.status = 'generated' AND p_status NOT IN ('draft', 'sent') THEN
        RAISE EXCEPTION 'Invalid status transition for staff: % -> %', v_existing.status, p_status;
      ELSIF v_existing.status = 'sent' AND p_status NOT IN ('accepted', 'rejected') THEN
        RAISE EXCEPTION 'Invalid status transition for staff: % -> %', v_existing.status, p_status;
      END IF;
    END IF;
  END IF;

  IF v_existing.status IS DISTINCT FROM p_status THEN
    PERFORM set_config('app.internal_status_update', 'on', true);
    BEGIN
      UPDATE public.quotations
         SET status = p_status
       WHERE id = p_quotation_id;
    EXCEPTION WHEN OTHERS THEN
      PERFORM set_config('app.internal_status_update', 'off', true);
      RAISE;
    END;
    PERFORM set_config('app.internal_status_update', 'off', true);
  END IF;

  SELECT * INTO v_result FROM public.user_quotations_view WHERE id = p_quotation_id;
  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.update_user_quotation_status(UUID, public.quotation_status) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.update_user_quotation_status(UUID, public.quotation_status) TO authenticated;
