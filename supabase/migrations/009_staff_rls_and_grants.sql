-- ============================================================
-- Migration 009: Staff-Model RLS Policies & Strict Anon/Base-Rate Lockdown
-- Project: BlueCraft Design Studio
-- Run order: 9 of 9
--
-- Structure:
--   SECTION A: Profiles hardening (no self-referencing subqueries)
--   SECTION B: USER (STUDIO STAFF) PERMISSIONS — PROPOSED (single block)
--   SECTION C: Storage & REVOKE anon / public on all views & functions
-- ============================================================

-- ============================================================
-- SECTION A: Profiles Self-Update Policy (no self-referencing subqueries;
--            role & is_active immutability is enforced by trigger
--            trg_profiles_protect_role_status in Migration 008)
-- ============================================================
-- Allow reading own profile even when is_active = false so UI can show
-- "waiting for admin approval"; keep all updates and rest of app locked to active users.
DROP POLICY IF EXISTS "profiles_user_select_own" ON public.profiles;
CREATE POLICY "profiles_user_select_own"
  ON public.profiles FOR SELECT TO authenticated
  USING (id = auth.uid());

DROP POLICY IF EXISTS "profiles_user_update_own" ON public.profiles;
CREATE POLICY "profiles_user_update_own"
  ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid() AND is_active = true)
  WITH CHECK (id = auth.uid() AND is_active = true);

-- Ensure dashboard_stats stays admin-only on direct read (via quotations RLS)
-- while keeping security_invoker = true
CREATE OR REPLACE VIEW public.dashboard_stats
WITH (security_invoker = true) AS
SELECT
  COUNT(*)                                                         AS total_quotations,
  COUNT(*) FILTER (WHERE status = 'draft')                         AS draft_count,
  COUNT(*) FILTER (WHERE status = 'generated')                     AS generated_count,
  COUNT(*) FILTER (WHERE status = 'sent')                          AS sent_count,
  COUNT(*) FILTER (WHERE status = 'accepted')                      AS accepted_count,
  COALESCE(SUM(grand_total) FILTER (WHERE status = 'accepted'), 0) AS accepted_value,
  COUNT(*) FILTER (WHERE status = 'rejected')                      AS rejected_count,
  COALESCE(SUM(grand_total) FILTER (WHERE status = 'rejected'), 0) AS rejected_value,
  COALESCE(SUM(grand_total), 0)                                    AS total_pipeline_value
FROM public.quotations
WHERE public.is_admin();

-- ============================================================
-- SECTION B: USER (STUDIO STAFF) ROLE PERMISSIONS — PROPOSED
-- Edit all staff user permissions in this single block later.
--
-- Guarantees:
--   1. Every policy requires public.is_active_user() (is_active = true).
--   2. Base rates / unit costs / base_price / total_base_price / margins
--      are NEVER exposed:
--      - NO direct SELECT on pricing_config, catalog_sub_categories,
--        quotations, quotation_rooms, or quotation_line_items for 'user'.
--      - Staff reads catalog selling rates ONLY via user_catalog_view.
--      - Staff reads own quotations/rooms/items ONLY via
--        user_quotations_view, user_quotation_rooms_view, and
--        user_quotation_line_items_view (all filtered by created_by = auth.uid()).
--   3. Staff creates/edits own quotations ONLY via save_user_quotation()
--      and update_user_quotation_status() (DB computes prices & totals,
--      locks created_by, enforces max_user_discount_percent, and locks
--      edits once status becomes 'sent'/'accepted'/'rejected').
--   4. Staff CANNOT delete quotations (admin only) and CANNOT view
--      activity_logs or other users' quotations/customers.
-- ============================================================

-- B1. Active Catalog Names (no cost columns): read-only for active staff
DROP POLICY IF EXISTS "catalog_rooms_user_select" ON public.catalog_rooms;
CREATE POLICY "catalog_rooms_user_select"
  ON public.catalog_rooms FOR SELECT TO authenticated
  USING (is_active = true AND public.is_active_user());

DROP POLICY IF EXISTS "catalog_categories_user_select" ON public.catalog_categories;
CREATE POLICY "catalog_categories_user_select"
  ON public.catalog_categories FOR SELECT TO authenticated
  USING (is_active = true AND public.is_active_user());

-- Keep catalog_sub_categories, pricing_config, quotations, quotation_rooms,
-- quotation_line_items, and activity_logs closed to direct SELECT by 'user'
DROP POLICY IF EXISTS "catalog_sub_categories_user_select" ON public.catalog_sub_categories;
DROP POLICY IF EXISTS "quotations_user_select_own" ON public.quotations;
DROP POLICY IF EXISTS "quotation_rooms_user_select_own" ON public.quotation_rooms;
DROP POLICY IF EXISTS "quotation_items_user_select_own" ON public.quotation_line_items;

-- B2. Customers: active staff can SELECT, INSERT, UPDATE only customers they created
DROP POLICY IF EXISTS "customers_user_select_created" ON public.customers;
CREATE POLICY "customers_user_select_created"
  ON public.customers FOR SELECT TO authenticated
  USING (created_by = auth.uid() AND public.is_active_user());

DROP POLICY IF EXISTS "customers_user_insert_own" ON public.customers;
CREATE POLICY "customers_user_insert_own"
  ON public.customers FOR INSERT TO authenticated
  WITH CHECK (public.is_active_user());

DROP POLICY IF EXISTS "customers_user_update_created" ON public.customers;
CREATE POLICY "customers_user_update_created"
  ON public.customers FOR UPDATE TO authenticated
  USING (created_by = auth.uid() AND public.is_active_user())
  WITH CHECK (created_by = auth.uid() AND public.is_active_user());

-- B3. Studio Terms, Payment Milestones, Material Specs & Settings: read-only for active staff
DROP POLICY IF EXISTS "company_settings_user_select" ON public.company_settings;
CREATE POLICY "company_settings_user_select"
  ON public.company_settings FOR SELECT TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "payment_milestones_user_select" ON public.payment_milestones;
CREATE POLICY "payment_milestones_user_select"
  ON public.payment_milestones FOR SELECT TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "material_specs_user_select" ON public.material_specifications;
CREATE POLICY "material_specs_user_select"
  ON public.material_specifications FOR SELECT TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "terms_user_select" ON public.terms_and_conditions;
CREATE POLICY "terms_user_select"
  ON public.terms_and_conditions FOR SELECT TO authenticated
  USING (is_active = true AND public.is_active_user());

DROP POLICY IF EXISTS "custom_sections_user_select" ON public.custom_document_sections;
CREATE POLICY "custom_sections_user_select"
  ON public.custom_document_sections FOR SELECT TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "custom_section_points_user_select" ON public.custom_section_points;
CREATE POLICY "custom_section_points_user_select"
  ON public.custom_section_points FOR SELECT TO authenticated
  USING (public.is_active_user());

-- B4. Quotation Attachments: active staff can view attachments on own quotations
DROP POLICY IF EXISTS "attachments_user_select_created" ON public.quotation_attachments;
CREATE POLICY "attachments_user_select_created"
  ON public.quotation_attachments FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND public.is_quotation_creator(quotation_id)
  );

-- B5. Notifications: keep strictly to own notifications for active users
DROP POLICY IF EXISTS "notifications_user_select_own" ON public.notifications;
CREATE POLICY "notifications_user_select_own"
  ON public.notifications FOR SELECT TO authenticated
  USING (user_id = auth.uid() AND public.is_active_user());

DROP POLICY IF EXISTS "notifications_user_update_own" ON public.notifications;
CREATE POLICY "notifications_user_update_own"
  ON public.notifications FOR UPDATE TO authenticated
  USING (user_id = auth.uid() AND public.is_active_user())
  WITH CHECK (user_id = auth.uid() AND public.is_active_user());

-- ============================================================
-- SECTION C: Storage Policies & Strict REVOKE anon on Views / Functions
-- ============================================================
DROP POLICY IF EXISTS "quotation_docs_user_select_created" ON storage.objects;
CREATE POLICY "quotation_docs_user_select_created"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'quotation-documents'
    AND public.is_active_user()
    AND (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
    AND public.is_quotation_creator(((storage.foldername(name))[1])::uuid)
  );

-- Revoke anon & public from EVERY view
REVOKE ALL ON public.user_catalog_view                 FROM anon, public;
REVOKE ALL ON public.user_quotations_view              FROM anon, public;
REVOKE ALL ON public.user_quotation_rooms_view         FROM anon, public;
REVOKE ALL ON public.user_quotation_line_items_view    FROM anon, public;
REVOKE ALL ON public.admin_user_quotation_stats        FROM anon, public;
REVOKE ALL ON public.dashboard_stats                   FROM anon, public;

GRANT SELECT ON public.user_catalog_view               TO authenticated;
GRANT SELECT ON public.user_quotations_view            TO authenticated;
GRANT SELECT ON public.user_quotation_rooms_view       TO authenticated;
GRANT SELECT ON public.user_quotation_line_items_view  TO authenticated;
GRANT SELECT ON public.admin_user_quotation_stats      TO authenticated;
GRANT SELECT ON public.dashboard_stats                 TO authenticated;

-- Revoke anon & public from EVERY function / RPC
REVOKE ALL ON FUNCTION public.is_admin()                                              FROM anon, public;
REVOKE ALL ON FUNCTION public.is_active_user()                                        FROM anon, public;
REVOKE ALL ON FUNCTION public.is_quotation_creator(UUID)                              FROM anon, public;
REVOKE ALL ON FUNCTION public.save_user_quotation(JSONB)                              FROM anon, public;
REVOKE ALL ON FUNCTION public.update_user_quotation_status(UUID, public.quotation_status) FROM anon, public;
REVOKE ALL ON FUNCTION public.recalculate_quotation_totals(UUID)                      FROM anon, public, authenticated;

GRANT EXECUTE ON FUNCTION public.is_admin()                                           TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_active_user()                                     TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_quotation_creator(UUID)                           TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_user_quotation(JSONB)                           TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_user_quotation_status(UUID, public.quotation_status) TO authenticated;
