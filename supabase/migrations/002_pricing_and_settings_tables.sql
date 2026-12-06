-- ============================================================
-- Migration 002: Master Pricing Catalog & Studio Settings Tables
-- Project: BlueCraft Design Studio
-- Run order: 2 of 7
-- Note: Uses normalized tables instead of legacy JSONB blobs
--       (pricing_catalog / settings in supabase_setup.sql).
-- ============================================================

-- 1. Global Pricing Config (replaces MasterPricingCatalog.globalBaseRate)
CREATE TABLE IF NOT EXISTS public.pricing_config (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  config_key        TEXT NOT NULL UNIQUE DEFAULT 'master' CHECK (config_key = 'master'),
  global_base_rate  NUMERIC(12, 2) NOT NULL DEFAULT 1500 CHECK (global_base_rate >= 0),
  currency          TEXT NOT NULL DEFAULT 'INR',
  updated_by        UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Catalog Rooms (e.g. Kitchen, Bedroom, Living Room, Wardrobe, Bathroom)
CREATE TABLE IF NOT EXISTS public.catalog_rooms (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code        TEXT UNIQUE, -- Optional legacy/seed slug e.g. 'room-kitchen'
  name        TEXT NOT NULL UNIQUE,
  is_custom   BOOLEAN NOT NULL DEFAULT false,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Catalog Categories per Room (e.g. Base Cabinet, Wall Cabinet, Countertop)
CREATE TABLE IF NOT EXISTS public.catalog_categories (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id     UUID NOT NULL REFERENCES public.catalog_rooms(id) ON DELETE CASCADE,
  code        TEXT UNIQUE, -- Optional legacy/seed slug e.g. 'cat-k-base'
  name        TEXT NOT NULL,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT uq_catalog_categories_room_name UNIQUE (room_id, name)
);

-- 4. Catalog Sub-Categories / Finishes (e.g. Acrylic, Laminate, PU Finish)
CREATE TABLE IF NOT EXISTS public.catalog_sub_categories (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id   UUID NOT NULL REFERENCES public.catalog_categories(id) ON DELETE CASCADE,
  code          TEXT UNIQUE, -- Optional legacy/seed slug e.g. 'sub-k-base-1'
  name          TEXT NOT NULL,
  pricing_type  public.pricing_type NOT NULL DEFAULT 'fixed',
  rate          NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (rate >= 0),
  description   TEXT,
  is_active     BOOLEAN NOT NULL DEFAULT true,
  sort_order    INTEGER NOT NULL DEFAULT 0,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT uq_catalog_sub_categories_cat_name UNIQUE (category_id, name)
);

-- 5. Company Settings (single studio profile row)
CREATE TABLE IF NOT EXISTS public.company_settings (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  settings_key          TEXT NOT NULL UNIQUE DEFAULT 'company' CHECK (settings_key = 'company'),
  company_name          TEXT NOT NULL DEFAULT 'Blue Craft Design Studio',
  tagline               TEXT NOT NULL DEFAULT '',
  phone                 TEXT NOT NULL DEFAULT '',
  email                 TEXT NOT NULL DEFAULT '',
  website               TEXT NOT NULL DEFAULT '',
  address_line1         TEXT NOT NULL DEFAULT '',
  address_line2         TEXT NOT NULL DEFAULT '',
  city                  TEXT NOT NULL DEFAULT '',
  state                 TEXT NOT NULL DEFAULT '',
  pincode               TEXT NOT NULL DEFAULT '',
  gstin                 TEXT NOT NULL DEFAULT '',
  pan                   TEXT NOT NULL DEFAULT '',
  logo_url              TEXT,
  default_validity_days INTEGER NOT NULL DEFAULT 15 CHECK (default_validity_days > 0),
  default_gst_percent   NUMERIC(5, 2) NOT NULL DEFAULT 18 CHECK (default_gst_percent >= 0 AND default_gst_percent <= 100),
  enable_gst_by_default BOOLEAN NOT NULL DEFAULT false,
  updated_by            UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. Payment Milestones (e.g. 10% Booking Advance, 40% Production Kickoff...)
CREATE TABLE IF NOT EXISTS public.payment_milestones (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_settings_id UUID NOT NULL REFERENCES public.company_settings(id) ON DELETE CASCADE,
  percentage          NUMERIC(5, 2) NOT NULL CHECK (percentage >= 0 AND percentage <= 100),
  stage               TEXT NOT NULL,
  sort_order          INTEGER NOT NULL DEFAULT 0,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. Material Specifications Table (Description / Spec / Brand)
CREATE TABLE IF NOT EXISTS public.material_specifications (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_settings_id UUID NOT NULL REFERENCES public.company_settings(id) ON DELETE CASCADE,
  description         TEXT NOT NULL,
  spec                TEXT NOT NULL DEFAULT '',
  brand               TEXT NOT NULL DEFAULT '',
  sort_order          INTEGER NOT NULL DEFAULT 0,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Terms & Conditions Clauses
CREATE TABLE IF NOT EXISTS public.terms_and_conditions (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_settings_id UUID NOT NULL REFERENCES public.company_settings(id) ON DELETE CASCADE,
  clause_text         TEXT NOT NULL,
  is_active           BOOLEAN NOT NULL DEFAULT true,
  sort_order          INTEGER NOT NULL DEFAULT 0,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. Custom Document Sections (dynamic sections added in Settings)
CREATE TABLE IF NOT EXISTS public.custom_document_sections (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_settings_id UUID NOT NULL REFERENCES public.company_settings(id) ON DELETE CASCADE,
  title               TEXT NOT NULL DEFAULT '',
  sort_order          INTEGER NOT NULL DEFAULT 0,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 10. Points inside each Custom Document Section
CREATE TABLE IF NOT EXISTS public.custom_section_points (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  section_id  UUID NOT NULL REFERENCES public.custom_document_sections(id) ON DELETE CASCADE,
  point_text  TEXT NOT NULL,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
