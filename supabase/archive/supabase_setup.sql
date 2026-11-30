-- ============================================================
-- BlueCraft Studio - Supabase Database Schema
-- Project ID: <your-supabase-project-id>
--
-- Instructions:
-- 1. Go to your Supabase Dashboard: https://supabase.com/dashboard/project/<your-supabase-project-id>
-- 2. Open the "SQL Editor" from the left sidebar
-- 3. Paste this script and click "Run"
-- ============================================================

-- 1. Quotations Table
CREATE TABLE IF NOT EXISTS public.quotations (
  id TEXT PRIMARY KEY,
  reference_number TEXT,
  customer_name TEXT,
  status TEXT,
  grand_total NUMERIC,
  data JSONB NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Master Pricing Catalog Table
CREATE TABLE IF NOT EXISTS public.pricing_catalog (
  id TEXT PRIMARY KEY DEFAULT 'master',
  data JSONB NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Company Settings Table
CREATE TABLE IF NOT EXISTS public.settings (
  id TEXT PRIMARY KEY DEFAULT 'company',
  data JSONB NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Enable Row Level Security (RLS) on all tables
ALTER TABLE public.quotations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pricing_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;

-- Allow read & write access for the application web client
DROP POLICY IF EXISTS "Allow all for quotations" ON public.quotations;
CREATE POLICY "Allow all for quotations" 
  ON public.quotations 
  FOR ALL 
  TO anon, authenticated 
  USING (true) 
  WITH CHECK (true);

DROP POLICY IF EXISTS "Allow all for pricing_catalog" ON public.pricing_catalog;
CREATE POLICY "Allow all for pricing_catalog" 
  ON public.pricing_catalog 
  FOR ALL 
  TO anon, authenticated 
  USING (true) 
  WITH CHECK (true);

DROP POLICY IF EXISTS "Allow all for settings" ON public.settings;
CREATE POLICY "Allow all for settings" 
  ON public.settings 
  FOR ALL 
  TO anon, authenticated 
  USING (true) 
  WITH CHECK (true);
