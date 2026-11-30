-- ============================================================
-- Migration 008: Re-plan 'user' Role as Studio Staff + Creator Tracking
--               + Database-Enforced Pricing & Discount Limits
-- Project: BlueCraft Design Studio
-- Run order: 8 of 9 (Alters existing 001-007 schema cleanly; does not edit 001-007)
-- ============================================================

-- ------------------------------------------------------------
-- 1. Remove Obsolete Client-Portal Policies, Views, Functions & Columns
--    ('user' is now studio staff, not an external client account)
--    Drop policies FIRST so views, helper functions & columns drop cleanly.
-- ------------------------------------------------------------
DROP POLICY IF EXISTS "quotations_user_select_own"           ON public.quotations;
DROP POLICY IF EXISTS "quotation_rooms_user_select_own"      ON public.quotation_rooms;
DROP POLICY IF EXISTS "quotation_items_user_select_own"      ON public.quotation_line_items;
DROP POLICY IF EXISTS "catalog_sub_categories_user_select"   ON public.catalog_sub_categories;
DROP POLICY IF EXISTS "customers_user_select_own"            ON public.customers;
DROP POLICY IF EXISTS "attachments_user_select_own"          ON public.quotation_attachments;
DROP POLICY IF EXISTS "quotation_docs_user_select_own"       ON storage.objects;

DROP TRIGGER IF EXISTS trg_quotations_audit_notify ON public.quotations;
DROP FUNCTION IF EXISTS public.handle_quotation_audit_and_notify();

DROP VIEW IF EXISTS public.customer_quotation_line_items_view;
DROP VIEW IF EXISTS public.customer_quotation_rooms_view;
DROP VIEW IF EXISTS public.customer_quotations_view;

DROP FUNCTION IF EXISTS public.respond_to_quotation(UUID, public.quotation_status, TEXT);
DROP FUNCTION IF EXISTS public.can_user_view_quotation(UUID);

DROP INDEX IF EXISTS public.idx_quotations_user_id;
DROP INDEX IF EXISTS public.idx_customers_user_id;

ALTER TABLE public.quotations DROP COLUMN IF EXISTS user_id;
ALTER TABLE public.customers  DROP COLUMN IF EXISTS user_id;

-- ------------------------------------------------------------
-- 2. Schema Additions: Creator Snapshots, Selling Rates & Discount Cap
-- ------------------------------------------------------------

-- 2a. Creator name snapshot on quotations & customers
ALTER TABLE public.quotations
  ADD COLUMN IF NOT EXISTS created_by_name TEXT NOT NULL DEFAULT '';

ALTER TABLE public.customers
  ADD COLUMN IF NOT EXISTS created_by_name TEXT NOT NULL DEFAULT '';

-- Backfill snapshots from existing profiles if any rows exist
UPDATE public.quotations q
   SET created_by_name = COALESCE(NULLIF(BTRIM(p.full_name), ''), p.email, 'Studio Staff')
  FROM public.profiles p
 WHERE q.created_by = p.id
   AND q.created_by_name = '';

UPDATE public.customers c
   SET created_by_name = COALESCE(NULLIF(BTRIM(p.full_name), ''), p.email, 'Studio Staff')
  FROM public.profiles p
 WHERE c.created_by = p.id
   AND c.created_by_name = '';

-- 2b. Separate internal base cost vs selling rate cleanly
ALTER TABLE public.pricing_config
  ADD COLUMN IF NOT EXISTS default_selling_rate NUMERIC(12, 2) NOT NULL DEFAULT 1800
  CHECK (default_selling_rate >= 0);

ALTER TABLE public.catalog_sub_categories
  ADD COLUMN IF NOT EXISTS base_rate NUMERIC(12, 2)
  CHECK (base_rate IS NULL OR base_rate >= 0);

ALTER TABLE public.quotation_line_items
  ADD COLUMN IF NOT EXISTS selling_rate_per_sqft NUMERIC(12, 2) NOT NULL DEFAULT 0
  CHECK (selling_rate_per_sqft >= 0);

-- Backfill selling_rate_per_sqft on any existing line items
UPDATE public.quotation_line_items
   SET selling_rate_per_sqft = CASE
         WHEN area > 0 AND final_price > 0 THEN ROUND(final_price / area, 2)
         ELSE rate_per_sqft
       END
 WHERE selling_rate_per_sqft = 0;

-- 2c. Admin-configurable discount cap for staff users
ALTER TABLE public.company_settings
  ADD COLUMN IF NOT EXISTS max_user_discount_percent NUMERIC(5, 2) NOT NULL DEFAULT 10
  CHECK (max_user_discount_percent >= 0 AND max_user_discount_percent <= 100);

-- 2d. Indexes for creator filtering & admin monitoring
-- 2e. Sequence for server-generated quotation reference numbers (ignores client referenceNumber)
CREATE SEQUENCE IF NOT EXISTS public.quotation_ref_seq
  START WITH 101
  INCREMENT BY 1;

DO $$
DECLARE
  v_max_seq BIGINT;
BEGIN
  SELECT COALESCE(MAX((regexp_match(reference_number, '(\d+)$'))[1]::bigint), 100)
    INTO v_max_seq
    FROM public.quotations
   WHERE reference_number ~ '(\d+)$';

  IF v_max_seq >= 101 THEN
    PERFORM setval('public.quotation_ref_seq', v_max_seq, true);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_customers_created_by
  ON public.customers (created_by);

CREATE INDEX IF NOT EXISTS idx_quotations_created_by_status_date
  ON public.quotations (created_by, status, created_at DESC);

-- ------------------------------------------------------------
-- 3. Security Helpers (Hardened: SECURITY DEFINER + search_path + is_active)
-- ------------------------------------------------------------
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

CREATE OR REPLACE FUNCTION public.is_active_user()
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
      AND is_active = true
  );
$$;

CREATE OR REPLACE FUNCTION public.is_quotation_creator(p_quotation_id UUID)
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
      AND q.created_by = auth.uid()
  );
$$;

-- ------------------------------------------------------------
-- 4. Auth Sign-Up & Profile Self-Modification Hardening
-- ------------------------------------------------------------

-- 4a. Update handle_new_user: always assign role = 'user' and is_active = false
--     (pending admin approval), ignoring any role/status in signup metadata.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, phone, role, is_active)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''),
    NEW.raw_user_meta_data ->> 'phone',
    'user',
    false
  )
  ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        updated_at = NOW();

  RETURN NEW;
END;
$$;

-- 4b. Trigger to prevent non-admins from changing role or is_active
--     (replaces self-referencing subqueries in RLS WITH CHECK).
CREATE OR REPLACE FUNCTION public.protect_profile_role_and_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    IF NEW.role IS DISTINCT FROM OLD.role OR NEW.is_active IS DISTINCT FROM OLD.is_active THEN
      RAISE EXCEPTION 'Only administrators can change user role or active status';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_protect_role_status ON public.profiles;
CREATE TRIGGER trg_profiles_protect_role_status
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_profile_role_and_status();

-- ------------------------------------------------------------
-- 5. Creator Snapshot, Status/Discount Enforcement, Pricing & Audit Triggers
-- ------------------------------------------------------------

-- 5a. Auto-set created_by = auth.uid() + immutable created_by_name snapshot
CREATE OR REPLACE FUNCTION public.enforce_creator_snapshot()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_full_name TEXT;
  v_email     TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF auth.uid() IS NOT NULL THEN
      NEW.created_by := auth.uid();
      SELECT full_name, email INTO v_full_name, v_email
        FROM public.profiles
       WHERE id = auth.uid();
      NEW.created_by_name := COALESCE(NULLIF(BTRIM(v_full_name), ''), v_email, 'Studio Staff');
    ELSIF NEW.created_by IS NOT NULL AND COALESCE(BTRIM(NEW.created_by_name), '') = '' THEN
      SELECT full_name, email INTO v_full_name, v_email
        FROM public.profiles
       WHERE id = NEW.created_by;
      NEW.created_by_name := COALESCE(NULLIF(BTRIM(v_full_name), ''), v_email, 'Studio Staff');
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    -- Creator cannot be altered after creation
    NEW.created_by := OLD.created_by;
    NEW.created_by_name := OLD.created_by_name;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_customers_creator_snapshot ON public.customers;
CREATE TRIGGER trg_customers_creator_snapshot
  BEFORE INSERT OR UPDATE ON public.customers
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_creator_snapshot();

DROP TRIGGER IF EXISTS trg_quotations_creator_snapshot ON public.quotations;
CREATE TRIGGER trg_quotations_creator_snapshot
  BEFORE INSERT OR UPDATE ON public.quotations
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_creator_snapshot();

-- 5b. Quotation business rules trigger (discount cap, proposed user workflow, summary lock)
CREATE OR REPLACE FUNCTION public.enforce_quotation_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_max_discount NUMERIC(5, 2);
  v_default_gst  NUMERIC(5, 2);
  v_is_recalc    BOOLEAN;
BEGIN
  v_is_recalc := (current_setting('app.internal_recalc', true) = 'on');

  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    IF NOT public.is_active_user() THEN
      RAISE EXCEPTION 'Inactive user account cannot create or edit quotations';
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
      -- PROPOSED rule: staff can create quotations only as 'draft', 'generated', or 'sent'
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
      -- PROPOSED rule: once sent/accepted/rejected, staff users cannot edit or change status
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

DROP TRIGGER IF EXISTS trg_quotations_rules ON public.quotations;
CREATE TRIGGER trg_quotations_rules
  BEFORE INSERT OR UPDATE ON public.quotations
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_quotation_rules();

-- 5c. Line-item pricing trigger: calculates area, base_price (from pricing_config),
--     and selling_rate_per_sqft / final_price (cannot be faked by staff users)
CREATE OR REPLACE FUNCTION public.enforce_line_item_pricing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_global_base_rate    NUMERIC(12, 2) := 1500;
  v_default_sell_rate   NUMERIC(12, 2) := 1800;
  v_sub_id              UUID := NULL;
  v_sub_category_id     UUID := NULL;
  v_sub_name            TEXT := NULL;
  v_sub_pricing_type    public.pricing_type := NULL;
  v_sub_rate            NUMERIC(12, 2) := NULL;
  v_sub_base_rate       NUMERIC(12, 2) := NULL;
  v_sub_description     TEXT := NULL;
  v_cat_name            TEXT := NULL;
  v_cost_rate           NUMERIC(12, 2);
  v_sell_rate           NUMERIC(12, 2);
  v_q_status            public.quotation_status;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    SELECT status INTO v_q_status FROM public.quotations WHERE id = NEW.quotation_id;
    IF v_q_status IN ('sent', 'accepted', 'rejected') THEN
      RAISE EXCEPTION 'Cannot modify line items on a locked (%) quotation', v_q_status;
    END IF;
  END IF;

  SELECT global_base_rate, default_selling_rate
    INTO v_global_base_rate, v_default_sell_rate
    FROM public.pricing_config
   WHERE config_key = 'master'
   LIMIT 1;

  v_global_base_rate  := COALESCE(v_global_base_rate, 1500);
  v_default_sell_rate := COALESCE(v_default_sell_rate, 1800);

  IF NEW.height IS NOT NULL AND NEW.width IS NOT NULL THEN
    NEW.area := ROUND((NEW.height * NEW.width)::numeric, 2);
  ELSE
    NEW.area := GREATEST(0, COALESCE(NEW.area, 0));
  END IF;

  IF NEW.catalog_sub_category_id IS NOT NULL THEN
    SELECT s.id, s.category_id, s.name, s.pricing_type, s.rate, s.base_rate, s.description
      INTO v_sub_id, v_sub_category_id, v_sub_name, v_sub_pricing_type, v_sub_rate, v_sub_base_rate, v_sub_description
      FROM public.catalog_sub_categories s
     WHERE s.id = NEW.catalog_sub_category_id
       AND s.is_active = true;
  END IF;

  IF v_sub_id IS NOT NULL THEN
    SELECT name INTO v_cat_name FROM public.catalog_categories WHERE id = v_sub_category_id;
    NEW.catalog_category_id := v_sub_category_id;
    NEW.category_name       := COALESCE(v_cat_name, NEW.category_name);
    NEW.sub_category_name   := v_sub_name;
    NEW.pricing_type        := v_sub_pricing_type;
    NEW.description         := COALESCE(NULLIF(BTRIM(NEW.description), ''), v_sub_description);

    v_cost_rate := COALESCE(v_sub_base_rate, v_global_base_rate);
    v_sell_rate := CASE
                     WHEN v_sub_pricing_type = 'variable' AND COALESCE(v_sub_rate, 0) = 0
                       THEN v_default_sell_rate
                     ELSE COALESCE(v_sub_rate, 0)
                   END;
  ELSE
    IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
      RAISE EXCEPTION 'Staff users must select a valid catalog material finish';
    END IF;
    -- Admin legacy / non-catalog item path
    v_cost_rate := COALESCE(NULLIF(NEW.rate_per_sqft, 0), v_global_base_rate);
    v_sell_rate := COALESCE(NULLIF(NEW.selling_rate_per_sqft, 0), NEW.rate_per_sqft, 0);
  END IF;

  -- Internal base cost (always computed by DB from pricing_config / base_rate)
  NEW.rate_per_sqft := v_cost_rate;
  NEW.base_price    := ROUND(v_cost_rate * NEW.area);

  -- Selling rate & final quoted price
  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    -- Staff users cannot inject custom/fake unit prices or line totals
    NEW.selling_rate_per_sqft := v_sell_rate;
    NEW.final_price           := ROUND(v_sell_rate * NEW.area);
  ELSE
    -- Admins can accept catalog selling price or manually override final_price
    IF COALESCE(NEW.selling_rate_per_sqft, 0) = 0 THEN
      NEW.selling_rate_per_sqft := v_sell_rate;
    END IF;
    IF NEW.final_price IS NULL THEN
      NEW.final_price := ROUND(NEW.selling_rate_per_sqft * NEW.area);
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_quotation_line_items_pricing ON public.quotation_line_items;
CREATE TRIGGER trg_quotation_line_items_pricing
  BEFORE INSERT OR UPDATE ON public.quotation_line_items
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_line_item_pricing();

-- 5d. Update recalculate_quotation_totals with GUC guard for summary recalculation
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

  PERFORM set_config('app.internal_recalc', 'on', true);
  UPDATE public.quotations
     SET total_rooms       = v_total_rooms,
         total_items       = v_total_items,
         total_base_price  = v_total_base_price,
         total_final_price = v_total_final_price,
         discount_amount   = v_discount_amt,
         tax_amount        = v_tax_amt,
         grand_total       = v_grand_total
   WHERE id = p_quotation_id;
  PERFORM set_config('app.internal_recalc', 'off', true);
END;
$$;

-- Also trigger recalculation when discount_percent or tax_percent changes on quotations
CREATE OR REPLACE FUNCTION public.trg_quotations_recalc_on_pct_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF current_setting('app.internal_recalc', true) IS DISTINCT FROM 'on'
     AND (OLD.discount_percent IS DISTINCT FROM NEW.discount_percent
          OR OLD.tax_percent IS DISTINCT FROM NEW.tax_percent) THEN
    PERFORM public.recalculate_quotation_totals(NEW.id);
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_quotations_pct_recalc ON public.quotations;
CREATE TRIGGER trg_quotations_pct_recalc
  AFTER UPDATE OF discount_percent, tax_percent ON public.quotations
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_quotations_recalc_on_pct_change();

-- 5e. Replace quotation audit trigger (logs create, update, status_change; drops client notifications)
DROP TRIGGER IF EXISTS trg_quotations_audit_notify ON public.quotations;
DROP FUNCTION IF EXISTS public.handle_quotation_audit_and_notify();

CREATE OR REPLACE FUNCTION public.handle_quotation_activity_log()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role public.user_role;
BEGIN
  -- Skip duplicate log from internal total recalculation
  IF current_setting('app.internal_recalc', true) = 'on' THEN
    RETURN NEW;
  END IF;

  SELECT role INTO v_actor_role FROM public.profiles WHERE id = auth.uid();

  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_logs (actor_id, actor_role, entity_type, entity_id, action, metadata)
    VALUES (
      auth.uid(),
      v_actor_role,
      'quotation',
      NEW.id,
      'created',
      jsonb_build_object(
        'reference_number', NEW.reference_number,
        'status', NEW.status,
        'created_by_name', NEW.created_by_name
      )
    );
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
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
    ELSE
      INSERT INTO public.activity_logs (actor_id, actor_role, entity_type, entity_id, action, metadata)
      VALUES (
        auth.uid(),
        v_actor_role,
        'quotation',
        NEW.id,
        'updated',
        jsonb_build_object(
          'reference_number', NEW.reference_number,
          'status', NEW.status
        )
      );
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    INSERT INTO public.activity_logs (actor_id, actor_role, entity_type, entity_id, action, metadata)
    VALUES (
      auth.uid(),
      v_actor_role,
      'quotation',
      OLD.id,
      'deleted',
      jsonb_build_object(
        'reference_number', OLD.reference_number,
        'status', OLD.status,
        'created_by_name', OLD.created_by_name
      )
    );
    RETURN OLD;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_quotations_activity_log ON public.quotations;
CREATE TRIGGER trg_quotations_activity_log
  AFTER INSERT OR UPDATE OR DELETE ON public.quotations
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_quotation_activity_log();

-- ------------------------------------------------------------
-- 6. Staff-Safe Views & Admin Monitoring Views
--    Every user view checks public.is_active_user() and filters
--    by created_by = auth.uid(), strictly omitting base rates,
--    base prices, total_base_price, and margins.
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW public.user_catalog_view AS
SELECT
  r.id                                                    AS room_id,
  r.name                                                  AS room_name,
  r.is_custom,
  r.sort_order                                            AS room_sort_order,
  c.id                                                    AS category_id,
  c.name                                                  AS category_name,
  c.sort_order                                            AS category_sort_order,
  s.id                                                    AS sub_category_id,
  s.name                                                  AS sub_category_name,
  s.pricing_type,
  CASE
    WHEN s.pricing_type = 'variable' AND COALESCE(s.rate, 0) = 0
      THEN pc.default_selling_rate
    ELSE s.rate
  END                                                     AS selling_rate,
  s.description,
  s.sort_order                                            AS sub_sort_order
FROM public.catalog_rooms r
JOIN public.catalog_categories c     ON c.room_id = r.id AND c.is_active = true
JOIN public.catalog_sub_categories s ON s.category_id = c.id AND s.is_active = true
CROSS JOIN (
  SELECT default_selling_rate
    FROM public.pricing_config
   WHERE config_key = 'master'
   LIMIT 1
) pc
WHERE r.is_active = true
  AND (public.is_active_user() OR public.is_admin());

CREATE OR REPLACE VIEW public.user_quotations_view AS
SELECT
  id,
  reference_number,
  customer_id,
  created_by,
  created_by_name,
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
  created_at,
  updated_at
FROM public.quotations
WHERE public.is_active_user()
  AND (created_by = auth.uid() OR public.is_admin());

CREATE OR REPLACE VIEW public.user_quotation_rooms_view AS
SELECT
  qr.id,
  qr.quotation_id,
  qr.catalog_room_id,
  qr.room_name,
  qr.room_area,
  qr.sort_order,
  qr.created_at,
  qr.updated_at
FROM public.quotation_rooms qr
JOIN public.quotations q ON q.id = qr.quotation_id
WHERE public.is_active_user()
  AND (q.created_by = auth.uid() OR public.is_admin());

CREATE OR REPLACE VIEW public.user_quotation_line_items_view AS
SELECT
  qli.id,
  qli.quotation_room_id,
  qli.quotation_id,
  qli.catalog_category_id,
  qli.catalog_sub_category_id,
  qli.category_name,
  qli.sub_category_name,
  qli.pricing_type,
  qli.selling_rate_per_sqft,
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
WHERE public.is_active_user()
  AND (q.created_by = auth.uid() OR public.is_admin());

-- Admin Monitoring View: quotations, totals, margin, and status breakdown per user
CREATE OR REPLACE VIEW public.admin_user_quotation_stats AS
SELECT
  p.id                                                                        AS user_id,
  p.full_name,
  p.email,
  p.role,
  p.is_active,
  COUNT(q.id)                                                                 AS total_quotations,
  COUNT(q.id) FILTER (WHERE q.status = 'draft')                               AS draft_count,
  COUNT(q.id) FILTER (WHERE q.status = 'generated')                           AS generated_count,
  COUNT(q.id) FILTER (WHERE q.status = 'sent')                                AS sent_count,
  COUNT(q.id) FILTER (WHERE q.status = 'accepted')                            AS accepted_count,
  COUNT(q.id) FILTER (WHERE q.status = 'rejected')                            AS rejected_count,
  COALESCE(SUM(q.grand_total), 0)                                             AS total_quoted_value,
  COALESCE(SUM(q.grand_total) FILTER (WHERE q.status = 'accepted'), 0)        AS accepted_value,
  COALESCE(SUM(q.total_base_price), 0)                                        AS total_base_cost,
  COALESCE(SUM(q.total_final_price - q.total_base_price), 0)                  AS total_margin,
  MAX(q.created_at)                                                           AS last_quotation_at
FROM public.profiles p
LEFT JOIN public.quotations q ON q.created_by = p.id
WHERE public.is_admin()
GROUP BY p.id, p.full_name, p.email, p.role, p.is_active;

-- ------------------------------------------------------------
-- 7. Staff Quotation Save & Status RPCs (Database-Authoritative Pricing)
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.save_user_quotation(p_payload JSONB)
RETURNS public.user_quotations_view
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id          UUID := auth.uid();
  v_quot_id          UUID;
  v_existing_quot    public.quotations%ROWTYPE;
  v_customer_id      UUID;
  v_customer_name    TEXT;
  v_contact_number   TEXT;
  v_customer_email   TEXT;
  v_project_name     TEXT;
  v_project_location TEXT;
  v_quotation_date   DATE;
  v_validity_days    INTEGER;
  v_discount_pct     NUMERIC(5, 2);
  v_tax_pct          NUMERIC(5, 2);
  v_max_discount     NUMERIC(5, 2);
  v_default_gst      NUMERIC(5, 2);
  v_apply_gst        BOOLEAN;
  v_ref_number       TEXT;
  v_room             JSONB;
  v_item             JSONB;
  v_room_id          UUID;
  v_room_idx         INTEGER := 0;
  v_item_idx         INTEGER := 0;
  v_result           public.user_quotations_view%ROWTYPE;
BEGIN
  IF v_user_id IS NULL OR NOT public.is_active_user() THEN
    RAISE EXCEPTION 'Active authenticated account required';
  END IF;

  v_customer_name    := NULLIF(BTRIM(p_payload ->> 'customerName'), '');
  v_contact_number   := NULLIF(BTRIM(p_payload ->> 'contactNumber'), '');
  v_customer_email   := NULLIF(BTRIM(p_payload ->> 'email'), '');
  v_project_name     := COALESCE(NULLIF(BTRIM(p_payload ->> 'projectName'), ''), 'Interior Project');
  v_project_location := COALESCE(NULLIF(BTRIM(p_payload ->> 'projectLocation'), ''), 'Bengaluru');
  v_quotation_date   := COALESCE(NULLIF(p_payload ->> 'quotationDate', '')::date, CURRENT_DATE);
  v_validity_days    := COALESCE((p_payload ->> 'validityDays')::integer, 15);
  v_discount_pct     := GREATEST(0, COALESCE((p_payload ->> 'discountPercent')::numeric, 0));

  IF v_customer_name IS NULL OR v_contact_number IS NULL THEN
    RAISE EXCEPTION 'Customer name and contact number are required';
  END IF;

  SELECT max_user_discount_percent, default_gst_percent
    INTO v_max_discount, v_default_gst
    FROM public.company_settings
   WHERE settings_key = 'company'
   LIMIT 1;

  v_max_discount := COALESCE(v_max_discount, 10);
  v_default_gst  := COALESCE(v_default_gst, 18);

  -- Server-authoritative rules:
  --   * Completely ignores any created_by, status, price, or total keys sent in p_payload.
  --   * New quotations always start as 'draft'; existing quotations keep their current status
  --     (status changes go strictly through update_user_quotation_status()).
  --   * Non-admins cannot exceed max_user_discount_percent and can only toggle GST (0 vs default_gst_percent).
  IF NOT public.is_admin() THEN
    IF v_discount_pct > v_max_discount THEN
      RAISE EXCEPTION 'Discount % exceeds the maximum of %',
        v_discount_pct::text || '%',
        v_max_discount::text || '%';
    END IF;

    v_apply_gst := COALESCE((p_payload ->> 'applyGst')::boolean, COALESCE((p_payload ->> 'taxPercent')::numeric, 0) > 0);
    v_tax_pct   := CASE WHEN v_apply_gst THEN v_default_gst ELSE 0 END;
  ELSE
    v_tax_pct := GREATEST(0, LEAST(100, COALESCE((p_payload ->> 'taxPercent')::numeric, 0)));
  END IF;

  -- Resolve or create customer owned by creator
  SELECT id INTO v_customer_id
    FROM public.customers
   WHERE created_by = v_user_id
     AND contact_number = v_contact_number
     AND LOWER(customer_name) = LOWER(v_customer_name)
   LIMIT 1;

  IF v_customer_id IS NULL THEN
    INSERT INTO public.customers (
      customer_name, contact_number, email, default_project_location
    )
    VALUES (
      v_customer_name, v_contact_number, v_customer_email, v_project_location
    )
    RETURNING id INTO v_customer_id;
  ELSE
    UPDATE public.customers
       SET email = COALESCE(v_customer_email, email),
           default_project_location = v_project_location
     WHERE id = v_customer_id;
  END IF;

  -- Check if updating existing quotation
  IF NULLIF(p_payload ->> 'id', '') IS NOT NULL
     AND (p_payload ->> 'id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    SELECT * INTO v_existing_quot
      FROM public.quotations
     WHERE id = (p_payload ->> 'id')::uuid;
  END IF;

  IF v_existing_quot.id IS NOT NULL THEN
    IF NOT public.is_admin() THEN
      IF v_existing_quot.created_by IS DISTINCT FROM v_user_id THEN
        RAISE EXCEPTION 'You can only edit quotations you created';
      END IF;
      IF v_existing_quot.status IN ('sent', 'accepted', 'rejected') THEN
        RAISE EXCEPTION 'Quotation is locked once status is %', v_existing_quot.status;
      END IF;
    END IF;

    v_quot_id := v_existing_quot.id;
    UPDATE public.quotations
       SET customer_id      = v_customer_id,
           customer_name    = v_customer_name,
           contact_number   = v_contact_number,
           customer_email   = v_customer_email,
           project_name     = v_project_name,
           project_location = v_project_location,
           quotation_date   = v_quotation_date,
           validity_days    = v_validity_days,
           notes            = NULLIF(p_payload ->> 'notes', ''),
           discount_percent = v_discount_pct,
           tax_percent      = v_tax_pct
     WHERE id = v_quot_id;

    -- Replace rooms & items cleanly
    DELETE FROM public.quotation_rooms WHERE quotation_id = v_quot_id;
  ELSE
    -- Generate unique reference number strictly from sequence (ignores client referenceNumber)
    LOOP
      v_ref_number := 'BCD-' || EXTRACT(YEAR FROM CURRENT_DATE)::text || '-' || LPAD(nextval('public.quotation_ref_seq')::text, 4, '0');
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.quotations WHERE reference_number = v_ref_number);
    END LOOP;

    INSERT INTO public.quotations (
      legacy_id,
      reference_number,
      customer_id,
      customer_name,
      contact_number,
      customer_email,
      project_name,
      project_location,
      quotation_date,
      status,
      validity_days,
      notes,
      discount_percent,
      tax_percent
    )
    VALUES (
      NULLIF(p_payload ->> 'legacyId', ''),
      v_ref_number,
      v_customer_id,
      v_customer_name,
      v_contact_number,
      v_customer_email,
      v_project_name,
      v_project_location,
      v_quotation_date,
      'draft'::public.quotation_status,
      v_validity_days,
      NULLIF(p_payload ->> 'notes', ''),
      v_discount_pct,
      v_tax_pct
    )
    RETURNING id INTO v_quot_id;
  END IF;

  -- Insert rooms & line items (pricing trigger computes authoritative rates & base_price)
  FOR v_room IN SELECT * FROM jsonb_array_elements(COALESCE(p_payload -> 'rooms', '[]'::jsonb)) LOOP
    v_room_idx := v_room_idx + 1;
    INSERT INTO public.quotation_rooms (
      quotation_id,
      catalog_room_id,
      room_code,
      room_name,
      room_area,
      sort_order
    )
    VALUES (
      v_quot_id,
      CASE
        WHEN (v_room ->> 'roomId') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
          THEN (v_room ->> 'roomId')::uuid
        ELSE (SELECT id FROM public.catalog_rooms WHERE code = (v_room ->> 'roomId') LIMIT 1)
      END,
      CASE
        WHEN (v_room ->> 'roomId') ~* '^[0-9a-f-]{36}$' THEN NULL
        ELSE v_room ->> 'roomId'
      END,
      COALESCE(NULLIF(BTRIM(v_room ->> 'roomName'), ''), 'Room ' || v_room_idx),
      NULLIF(v_room ->> 'roomArea', '')::numeric,
      v_room_idx
    )
    RETURNING id INTO v_room_id;

    v_item_idx := 0;
    FOR v_item IN SELECT * FROM jsonb_array_elements(COALESCE(v_room -> 'items', '[]'::jsonb)) LOOP
      v_item_idx := v_item_idx + 1;
      INSERT INTO public.quotation_line_items (
        quotation_room_id,
        quotation_id,
        catalog_category_id,
        catalog_sub_category_id,
        category_name,
        sub_category_name,
        height,
        width,
        area,
        final_price,
        notes,
        description,
        sort_order
      )
      VALUES (
        v_room_id,
        v_quot_id,
        CASE
          WHEN (v_item ->> 'categoryId') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            THEN (v_item ->> 'categoryId')::uuid
          ELSE (SELECT id FROM public.catalog_categories WHERE code = (v_item ->> 'categoryId') LIMIT 1)
        END,
        CASE
          WHEN (v_item ->> 'subCategoryId') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            THEN (v_item ->> 'subCategoryId')::uuid
          ELSE (SELECT id FROM public.catalog_sub_categories WHERE code = (v_item ->> 'subCategoryId') LIMIT 1)
        END,
        COALESCE(v_item ->> 'categoryName', ''),
        COALESCE(v_item ->> 'subCategoryName', ''),
        NULLIF(v_item ->> 'height', '')::numeric,
        NULLIF(v_item ->> 'width', '')::numeric,
        COALESCE(NULLIF(v_item ->> 'area', '')::numeric, 0),
        NULL, -- Ignore any price sent by client; trigger computes selling & base price from DB catalog
        NULLIF(v_item ->> 'notes', ''),
        NULLIF(v_item ->> 'description', ''),
        v_item_idx
      );
    END LOOP;
  END LOOP;

  PERFORM public.recalculate_quotation_totals(v_quot_id);

  SELECT * INTO v_result FROM public.user_quotations_view WHERE id = v_quot_id;
  RETURN v_result;
END;
$$;

-- Staff status transition RPC (PROPOSED: draft <-> generated -> sent)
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

  SELECT * INTO v_existing FROM public.quotations WHERE id = p_quotation_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Quotation not found';
  END IF;

  IF NOT public.is_admin() THEN
    IF v_existing.created_by IS DISTINCT FROM auth.uid() THEN
      RAISE EXCEPTION 'You can only update status on quotations you created';
    END IF;
    IF v_existing.status IN ('sent', 'accepted', 'rejected') THEN
      RAISE EXCEPTION 'Cannot change status once quotation is %', v_existing.status;
    END IF;
    IF p_status NOT IN ('draft', 'generated', 'sent') THEN
      RAISE EXCEPTION 'Staff users may only set status to draft, generated, or sent';
    END IF;
  END IF;

  UPDATE public.quotations
     SET status = p_status
   WHERE id = p_quotation_id;

  SELECT * INTO v_result FROM public.user_quotations_view WHERE id = p_quotation_id;
  RETURN v_result;
END;
$$;
