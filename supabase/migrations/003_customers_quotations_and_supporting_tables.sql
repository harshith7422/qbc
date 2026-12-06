-- ============================================================
-- Migration 003: Customers, Quotations & Supporting Tables
-- Project: BlueCraft Design Studio
-- Run order: 3 of 7
--
-- IMPORTANT:
--   If you previously executed the legacy `supabase_setup.sql`
--   JSONB table `public.quotations`, rename it first so no data
--   is lost and UUID foreign keys work:
--     ALTER TABLE public.quotations RENAME TO quotations_legacy_jsonb;
-- ============================================================

-- 1. Customers Directory (extracted from CustomerDetails for reuse & user-portal linking)
CREATE TABLE IF NOT EXISTS public.customers (
  id                       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id                  UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  customer_name            TEXT NOT NULL,
  contact_number           TEXT NOT NULL,
  email                    TEXT,
  default_project_location TEXT,
  notes                    TEXT,
  created_by               UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Quotations Header & Financial Summary
CREATE TABLE IF NOT EXISTS public.quotations (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  legacy_id             TEXT UNIQUE, -- Optional legacy ID e.g. 'quot-001'
  reference_number      TEXT NOT NULL UNIQUE,
  customer_id           UUID REFERENCES public.customers(id) ON DELETE RESTRICT,
  user_id               UUID REFERENCES public.profiles(id) ON DELETE SET NULL, -- Future User Portal owner
  created_by            UUID REFERENCES public.profiles(id) ON DELETE SET NULL, -- Admin creator

  -- Snapshot of CustomerDetails at quotation time
  customer_name         TEXT NOT NULL,
  contact_number        TEXT NOT NULL,
  customer_email        TEXT,
  project_name          TEXT NOT NULL,
  project_location      TEXT NOT NULL,
  quotation_date        DATE NOT NULL DEFAULT CURRENT_DATE,

  -- Proposal lifecycle & terms
  status                public.quotation_status NOT NULL DEFAULT 'draft',
  validity_days         INTEGER NOT NULL DEFAULT 15 CHECK (validity_days > 0),
  notes                 TEXT,
  terms_and_conditions  TEXT[],

  -- QuotationSummary metrics
  -- Note: total_base_price is strictly INTERNAL ADMIN REFERENCE
  total_rooms           INTEGER NOT NULL DEFAULT 0 CHECK (total_rooms >= 0),
  total_items           INTEGER NOT NULL DEFAULT 0 CHECK (total_items >= 0),
  total_base_price      NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (total_base_price >= 0),
  total_final_price     NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (total_final_price >= 0),
  discount_percent      NUMERIC(5, 2) NOT NULL DEFAULT 0 CHECK (discount_percent >= 0 AND discount_percent <= 100),
  discount_amount       NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  tax_percent           NUMERIC(5, 2) NOT NULL DEFAULT 0 CHECK (tax_percent >= 0 AND tax_percent <= 100),
  tax_amount            NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
  grand_total           NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (grand_total >= 0),

  -- Future client acceptance tracking
  client_responded_at   TIMESTAMPTZ,
  client_response_note  TEXT,

  created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Quotation Rooms (e.g. Kitchen, Master Bedroom, Living Room)
CREATE TABLE IF NOT EXISTS public.quotation_rooms (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  quotation_id     UUID NOT NULL REFERENCES public.quotations(id) ON DELETE CASCADE,
  catalog_room_id  UUID REFERENCES public.catalog_rooms(id) ON DELETE SET NULL,
  room_code        TEXT, -- Compatibility with QuotationRoom.roomId e.g. 'room-kitchen'
  room_name        TEXT NOT NULL,
  room_area        NUMERIC(10, 2) CHECK (room_area IS NULL OR room_area >= 0),
  sort_order       INTEGER NOT NULL DEFAULT 0,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. Quotation Line Items (with rate/cost snapshot + H x W dimensions)
CREATE TABLE IF NOT EXISTS public.quotation_line_items (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  quotation_room_id       UUID NOT NULL REFERENCES public.quotation_rooms(id) ON DELETE CASCADE,
  quotation_id            UUID NOT NULL REFERENCES public.quotations(id) ON DELETE CASCADE,
  catalog_category_id     UUID REFERENCES public.catalog_categories(id) ON DELETE SET NULL,
  catalog_sub_category_id UUID REFERENCES public.catalog_sub_categories(id) ON DELETE SET NULL,

  -- Snapshots preserved even if master catalog is edited/deleted later
  category_code           TEXT,
  category_name           TEXT NOT NULL,
  sub_category_code       TEXT,
  sub_category_name       TEXT NOT NULL,
  pricing_type            public.pricing_type NOT NULL DEFAULT 'fixed',

  -- Internal cost calculation fields (Admin only)
  rate_per_sqft           NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (rate_per_sqft >= 0),
  height                  NUMERIC(10, 2) CHECK (height IS NULL OR height > 0),
  width                   NUMERIC(10, 2) CHECK (width IS NULL OR width > 0),
  area                    NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (area >= 0),
  base_price              NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (base_price >= 0),

  -- Customer-facing quoted amount & specs
  final_price             NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (final_price >= 0),
  notes                   TEXT,
  description             TEXT,
  sort_order              INTEGER NOT NULL DEFAULT 0,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. File & Media Attachments (PDF exports, signed contracts, floor plans, 3D renders)
CREATE TABLE IF NOT EXISTS public.quotation_attachments (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  quotation_id     UUID NOT NULL REFERENCES public.quotations(id) ON DELETE CASCADE,
  uploaded_by      UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  bucket_id        TEXT NOT NULL DEFAULT 'quotation-documents',
  file_path        TEXT NOT NULL,
  file_name        TEXT NOT NULL,
  mime_type        TEXT,
  file_size_bytes  BIGINT CHECK (file_size_bytes IS NULL OR file_size_bytes >= 0),
  attachment_type  public.attachment_type NOT NULL DEFAULT 'document',
  visible_to_user  BOOLEAN NOT NULL DEFAULT true,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT uq_quotation_attachments_path UNIQUE (bucket_id, file_path)
);

-- 6. User & Admin Notifications (for future user portal & status alerts)
CREATE TABLE IF NOT EXISTS public.notifications (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  quotation_id  UUID REFERENCES public.quotations(id) ON DELETE CASCADE,
  title         TEXT NOT NULL,
  message       TEXT NOT NULL,
  type          public.notification_type NOT NULL DEFAULT 'info',
  is_read       BOOLEAN NOT NULL DEFAULT false,
  read_at       TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. Audit / Activity Logs
CREATE TABLE IF NOT EXISTS public.activity_logs (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id     UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_role   public.user_role,
  entity_type  TEXT NOT NULL,
  entity_id    UUID,
  action       TEXT NOT NULL,
  metadata     JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
