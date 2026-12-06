-- ============================================================
-- Migration 006: Row Level Security (RLS) & Storage Policies
-- Project: BlueCraft Design Studio
-- Run order: 6 of 7
--
-- Structure:
--   PART 1: Enable RLS on every table
--   PART 2 (SECTION A): ADMIN ROLE PERMISSIONS (full access)
--   PART 3 (SECTION B): USER ROLE PERMISSIONS (PROPOSED — edit in one place)
--   PART 4: Storage Buckets & Storage Policies
-- ============================================================

-- ============================================================
-- PART 1: Enable RLS on ALL public tables
-- ============================================================
ALTER TABLE public.profiles                   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pricing_config             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_rooms              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_categories         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_sub_categories     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.company_settings           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_milestones         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.material_specifications    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.terms_and_conditions       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_document_sections   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_section_points      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quotations                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quotation_rooms            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quotation_line_items       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quotation_attachments      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activity_logs              ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- SECTION A: ADMIN ROLE PERMISSIONS (Full CRUD across system)
-- ============================================================
DROP POLICY IF EXISTS "profiles_admin_all" ON public.profiles;
CREATE POLICY "profiles_admin_all"
  ON public.profiles FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "pricing_config_admin_all" ON public.pricing_config;
CREATE POLICY "pricing_config_admin_all"
  ON public.pricing_config FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "catalog_rooms_admin_all" ON public.catalog_rooms;
CREATE POLICY "catalog_rooms_admin_all"
  ON public.catalog_rooms FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "catalog_categories_admin_all" ON public.catalog_categories;
CREATE POLICY "catalog_categories_admin_all"
  ON public.catalog_categories FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "catalog_sub_categories_admin_all" ON public.catalog_sub_categories;
CREATE POLICY "catalog_sub_categories_admin_all"
  ON public.catalog_sub_categories FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "company_settings_admin_all" ON public.company_settings;
CREATE POLICY "company_settings_admin_all"
  ON public.company_settings FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "payment_milestones_admin_all" ON public.payment_milestones;
CREATE POLICY "payment_milestones_admin_all"
  ON public.payment_milestones FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "material_specs_admin_all" ON public.material_specifications;
CREATE POLICY "material_specs_admin_all"
  ON public.material_specifications FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "terms_admin_all" ON public.terms_and_conditions;
CREATE POLICY "terms_admin_all"
  ON public.terms_and_conditions FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "custom_sections_admin_all" ON public.custom_document_sections;
CREATE POLICY "custom_sections_admin_all"
  ON public.custom_document_sections FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "custom_section_points_admin_all" ON public.custom_section_points;
CREATE POLICY "custom_section_points_admin_all"
  ON public.custom_section_points FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "customers_admin_all" ON public.customers;
CREATE POLICY "customers_admin_all"
  ON public.customers FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "quotations_admin_all" ON public.quotations;
CREATE POLICY "quotations_admin_all"
  ON public.quotations FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "quotation_rooms_admin_all" ON public.quotation_rooms;
CREATE POLICY "quotation_rooms_admin_all"
  ON public.quotation_rooms FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "quotation_items_admin_all" ON public.quotation_line_items;
CREATE POLICY "quotation_items_admin_all"
  ON public.quotation_line_items FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "attachments_admin_all" ON public.quotation_attachments;
CREATE POLICY "attachments_admin_all"
  ON public.quotation_attachments FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "notifications_admin_all" ON public.notifications;
CREATE POLICY "notifications_admin_all"
  ON public.notifications FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "activity_logs_admin_select" ON public.activity_logs;
CREATE POLICY "activity_logs_admin_select"
  ON public.activity_logs FOR SELECT TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS "activity_logs_admin_insert" ON public.activity_logs;
CREATE POLICY "activity_logs_admin_insert"
  ON public.activity_logs FOR INSERT TO authenticated
  WITH CHECK (public.is_admin());

-- ============================================================
-- SECTION B: USER (CLIENT) ROLE PERMISSIONS — PROPOSED
-- Edit all user-side permissions in this single block later.
--
-- Security guarantees enforced here:
--   1. NO direct SELECT/INSERT/UPDATE/DELETE on public.quotations
--      or public.quotation_line_items for 'user' role.
--      -> Users read proposals ONLY via customer_quotations_view,
--         customer_quotation_rooms_view, and
--         customer_quotation_line_items_view (no base_price/rate_per_sqft).
--   2. NO direct UPDATE on public.quotations for 'user' role.
--      -> Users accept/reject ONLY via public.respond_to_quotation().
--   3. NO SELECT on pricing_config, catalog_sub_categories, or activity_logs.
-- ============================================================

-- B1. Profiles: users can read and update their own profile (except role/is_active)
DROP POLICY IF EXISTS "profiles_user_select_own" ON public.profiles;
CREATE POLICY "profiles_user_select_own"
  ON public.profiles FOR SELECT TO authenticated
  USING (id = auth.uid());

DROP POLICY IF EXISTS "profiles_user_update_own" ON public.profiles;
CREATE POLICY "profiles_user_update_own"
  ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (
    id = auth.uid()
    AND role = (SELECT role FROM public.profiles WHERE id = auth.uid())
    AND is_active = (SELECT is_active FROM public.profiles WHERE id = auth.uid())
  );

-- B2. Active Catalog Names (no rates): read-only rooms & categories
DROP POLICY IF EXISTS "catalog_rooms_user_select" ON public.catalog_rooms;
CREATE POLICY "catalog_rooms_user_select"
  ON public.catalog_rooms FOR SELECT TO authenticated
  USING (is_active = true);

DROP POLICY IF EXISTS "catalog_categories_user_select" ON public.catalog_categories;
CREATE POLICY "catalog_categories_user_select"
  ON public.catalog_categories FOR SELECT TO authenticated
  USING (is_active = true);

-- B3. Studio Letterhead, Milestones, Material Specs, Terms & Sections: read-only
DROP POLICY IF EXISTS "company_settings_user_select" ON public.company_settings;
CREATE POLICY "company_settings_user_select"
  ON public.company_settings FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS "payment_milestones_user_select" ON public.payment_milestones;
CREATE POLICY "payment_milestones_user_select"
  ON public.payment_milestones FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS "material_specs_user_select" ON public.material_specifications;
CREATE POLICY "material_specs_user_select"
  ON public.material_specifications FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS "terms_user_select" ON public.terms_and_conditions;
CREATE POLICY "terms_user_select"
  ON public.terms_and_conditions FOR SELECT TO authenticated
  USING (is_active = true);

DROP POLICY IF EXISTS "custom_sections_user_select" ON public.custom_document_sections;
CREATE POLICY "custom_sections_user_select"
  ON public.custom_document_sections FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS "custom_section_points_user_select" ON public.custom_section_points;
CREATE POLICY "custom_section_points_user_select"
  ON public.custom_section_points FOR SELECT TO authenticated
  USING (true);

-- B4. Customers: read own linked customer record only
DROP POLICY IF EXISTS "customers_user_select_own" ON public.customers;
CREATE POLICY "customers_user_select_own"
  ON public.customers FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- B5. Quotations & Line Items: DROP any direct user SELECT policies so
--     internal base_price / rate_per_sqft / total_base_price can NEVER be queried directly.
DROP POLICY IF EXISTS "quotations_user_select_own" ON public.quotations;
DROP POLICY IF EXISTS "quotation_items_user_select_own" ON public.quotation_line_items;
DROP POLICY IF EXISTS "quotation_rooms_user_select_own" ON public.quotation_rooms;

-- B6. Attachments: read own visible attachments for non-draft quotations
DROP POLICY IF EXISTS "attachments_user_select_own" ON public.quotation_attachments;
CREATE POLICY "attachments_user_select_own"
  ON public.quotation_attachments FOR SELECT TO authenticated
  USING (
    visible_to_user = true
    AND public.can_user_view_quotation(quotation_id)
  );

-- B7. Notifications: read and mark own notifications as read
DROP POLICY IF EXISTS "notifications_user_select_own" ON public.notifications;
CREATE POLICY "notifications_user_select_own"
  ON public.notifications FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "notifications_user_update_own" ON public.notifications;
CREATE POLICY "notifications_user_update_own"
  ON public.notifications FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- B8. Customer-Safe Views & Accept/Reject RPC Grants
REVOKE ALL ON public.customer_quotations_view FROM anon, public;
REVOKE ALL ON public.customer_quotation_rooms_view FROM anon, public;
REVOKE ALL ON public.customer_quotation_line_items_view FROM anon, public;
REVOKE ALL ON public.dashboard_stats FROM anon, public;

GRANT SELECT ON public.customer_quotations_view TO authenticated;
GRANT SELECT ON public.customer_quotation_rooms_view TO authenticated;
GRANT SELECT ON public.customer_quotation_line_items_view TO authenticated;
GRANT SELECT ON public.dashboard_stats TO authenticated;
GRANT EXECUTE ON FUNCTION public.respond_to_quotation(UUID, public.quotation_status, TEXT) TO authenticated;

-- ============================================================
-- PART 4: Supabase Storage Buckets & Policies
-- ============================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  (
    'quotation-documents',
    'quotation-documents',
    false,
    20971520, -- 20 MB
    ARRAY['application/pdf', 'image/png', 'image/jpeg', 'image/webp']
  ),
  (
    'studio-assets',
    'studio-assets',
    true,
    5242880, -- 5 MB
    ARRAY['image/png', 'image/jpeg', 'image/svg+xml', 'image/webp']
  )
ON CONFLICT (id) DO NOTHING;

-- Admin storage policies
DROP POLICY IF EXISTS "quotation_docs_admin_all" ON storage.objects;
CREATE POLICY "quotation_docs_admin_all"
  ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'quotation-documents' AND public.is_admin())
  WITH CHECK (bucket_id = 'quotation-documents' AND public.is_admin());

DROP POLICY IF EXISTS "studio_assets_admin_write" ON storage.objects;
CREATE POLICY "studio_assets_admin_write"
  ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'studio-assets' AND public.is_admin())
  WITH CHECK (bucket_id = 'studio-assets' AND public.is_admin());

-- User & public storage policies
DROP POLICY IF EXISTS "quotation_docs_user_select_own" ON storage.objects;
CREATE POLICY "quotation_docs_user_select_own"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'quotation-documents'
    AND (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
    AND public.can_user_view_quotation(((storage.foldername(name))[1])::uuid)
  );

DROP POLICY IF EXISTS "studio_assets_public_read" ON storage.objects;
CREATE POLICY "studio_assets_public_read"
  ON storage.objects FOR SELECT TO public
  USING (bucket_id = 'studio-assets');
