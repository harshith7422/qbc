-- ============================================================
-- Migration 004: Indexes for Foreign Keys, Search, Filtering & Sorting
-- Project: BlueCraft Design Studio
-- Run order: 4 of 7
-- ============================================================

-- Optional trigram extension for fast ILIKE '%search%' in QuotationHistory
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- Profiles
CREATE INDEX IF NOT EXISTS idx_profiles_role
  ON public.profiles (role);
CREATE INDEX IF NOT EXISTS idx_profiles_email
  ON public.profiles (email);

-- Catalog hierarchy (FK & ordering)
CREATE INDEX IF NOT EXISTS idx_catalog_rooms_sort
  ON public.catalog_rooms (is_active, sort_order, name);

CREATE INDEX IF NOT EXISTS idx_catalog_categories_room_id
  ON public.catalog_categories (room_id, sort_order);

CREATE INDEX IF NOT EXISTS idx_catalog_sub_categories_category_id
  ON public.catalog_sub_categories (category_id, sort_order);

-- Settings sub-tables (FK & ordering)
CREATE INDEX IF NOT EXISTS idx_payment_milestones_settings_id
  ON public.payment_milestones (company_settings_id, sort_order);

CREATE INDEX IF NOT EXISTS idx_material_specs_settings_id
  ON public.material_specifications (company_settings_id, sort_order);

CREATE INDEX IF NOT EXISTS idx_terms_settings_id
  ON public.terms_and_conditions (company_settings_id, is_active, sort_order);

CREATE INDEX IF NOT EXISTS idx_custom_sections_settings_id
  ON public.custom_document_sections (company_settings_id, sort_order);

CREATE INDEX IF NOT EXISTS idx_custom_section_points_section_id
  ON public.custom_section_points (section_id, sort_order);

-- Customers
CREATE INDEX IF NOT EXISTS idx_customers_user_id
  ON public.customers (user_id);
CREATE INDEX IF NOT EXISTS idx_customers_contact_number
  ON public.customers (contact_number);
CREATE INDEX IF NOT EXISTS idx_customers_email
  ON public.customers (email);
CREATE INDEX IF NOT EXISTS idx_customers_name_trgm
  ON public.customers USING gin (customer_name gin_trgm_ops);

-- Quotations (FKs, Dashboard metrics, QuotationHistory filter & sort)
CREATE INDEX IF NOT EXISTS idx_quotations_customer_id
  ON public.quotations (customer_id);
CREATE INDEX IF NOT EXISTS idx_quotations_user_id
  ON public.quotations (user_id);
CREATE INDEX IF NOT EXISTS idx_quotations_created_by
  ON public.quotations (created_by);
CREATE INDEX IF NOT EXISTS idx_quotations_status_created_at
  ON public.quotations (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quotations_created_at_desc
  ON public.quotations (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quotations_updated_at_desc
  ON public.quotations (updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_quotations_grand_total
  ON public.quotations (grand_total DESC);

-- Search indexes matching QuotationHistory search fields
CREATE INDEX IF NOT EXISTS idx_quotations_ref_trgm
  ON public.quotations USING gin (reference_number gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_quotations_customer_name_trgm
  ON public.quotations USING gin (customer_name gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_quotations_project_name_trgm
  ON public.quotations USING gin (project_name gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_quotations_project_location_trgm
  ON public.quotations USING gin (project_location gin_trgm_ops);

-- Quotation rooms & line items
CREATE INDEX IF NOT EXISTS idx_quotation_rooms_quotation_id
  ON public.quotation_rooms (quotation_id, sort_order);
CREATE INDEX IF NOT EXISTS idx_quotation_rooms_catalog_room_id
  ON public.quotation_rooms (catalog_room_id);

CREATE INDEX IF NOT EXISTS idx_quotation_items_room_id
  ON public.quotation_line_items (quotation_room_id, sort_order);
CREATE INDEX IF NOT EXISTS idx_quotation_items_quotation_id
  ON public.quotation_line_items (quotation_id);
CREATE INDEX IF NOT EXISTS idx_quotation_items_catalog_cat_id
  ON public.quotation_line_items (catalog_category_id);
CREATE INDEX IF NOT EXISTS idx_quotation_items_catalog_sub_id
  ON public.quotation_line_items (catalog_sub_category_id);

-- Attachments, notifications, activity logs
CREATE INDEX IF NOT EXISTS idx_quotation_attachments_quotation_id
  ON public.quotation_attachments (quotation_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
  ON public.notifications (user_id, is_read, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_quotation_id
  ON public.notifications (quotation_id);

CREATE INDEX IF NOT EXISTS idx_activity_logs_entity
  ON public.activity_logs (entity_type, entity_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_activity_logs_actor
  ON public.activity_logs (actor_id, created_at DESC);
