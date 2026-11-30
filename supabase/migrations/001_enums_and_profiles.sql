-- ============================================================
-- Migration 001: Extensions, Enums, and User Profiles (RBAC)
-- Project: BlueCraft Design Studio
-- Run order: 1 of 7
-- ============================================================

-- Ensure UUID generation is available
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. Application Enums (idempotent creation)
DO $$ BEGIN
  CREATE TYPE public.user_role AS ENUM ('admin', 'user');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE public.quotation_status AS ENUM (
    'draft',
    'generated',
    'sent',
    'accepted',
    'rejected'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE public.pricing_type AS ENUM ('fixed', 'variable');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE public.attachment_type AS ENUM (
    'proposal_pdf',
    'signed_contract',
    'floor_plan',
    'design_render',
    'document'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE public.notification_type AS ENUM (
    'info',
    'quotation_sent',
    'quotation_accepted',
    'quotation_rejected',
    'system'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 2. User Profiles & Roles (1:1 with auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id          UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email       TEXT UNIQUE,
  full_name   TEXT NOT NULL DEFAULT '',
  phone       TEXT,
  avatar_url  TEXT,
  role        public.user_role NOT NULL DEFAULT 'user',
  is_active   BOOLEAN NOT NULL DEFAULT true,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE public.profiles IS
  'Application user profiles and RBAC roles (admin vs user), linked 1:1 to auth.users.';
