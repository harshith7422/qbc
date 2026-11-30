-- ============================================================
-- Migration 007: Default Seed Data (Catalog, Settings & Admin Role)
-- Project: BlueCraft Design Studio
-- Run order: 7 of 7
-- Mirrors src/data/mockPricing.ts and src/data/defaultSettings.ts
-- ============================================================

-- 1. Global Pricing Benchmark
INSERT INTO public.pricing_config (config_key, global_base_rate, currency)
VALUES ('master', 1500, 'INR')
ON CONFLICT (config_key) DO NOTHING;

-- 2. Default Master Pricing Catalog (Rooms -> Categories -> Finishes)
DO $$
DECLARE
  v_room_id UUID;
  v_cat_id  UUID;
BEGIN
  -- Kitchen
  INSERT INTO public.catalog_rooms (code, name, is_custom, sort_order)
  VALUES ('room-kitchen', 'Kitchen', false, 1)
  ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_room_id FROM public.catalog_rooms WHERE code = 'room-kitchen';

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-k-base', 'Base Cabinet', 1) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-k-base';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-k-base-1', 'Acrylic', 'fixed', 1950, 'Anti-scratch high-gloss acrylic finish with waterproof BWR ply carcass', 1),
    (v_cat_id, 'sub-k-base-2', 'Laminate', 'fixed', 1400, '1mm premium suede/matte laminate finish with PVC edge banding', 2),
    (v_cat_id, 'sub-k-base-3', 'PU Finish', 'fixed', 2200, 'Seamless polyurethane paint finish in custom RAL shades', 3),
    (v_cat_id, 'sub-k-base-4', 'Membrane', 'fixed', 1650, 'Seamless thermo-foil membrane finish with sculpted grooved edges', 4)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-k-counter', 'Countertop', 2) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-k-counter';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-k-counter-1', 'Granite / Quartz', 'fixed', 2200, 'Selected premium slab rate evaluated per square footage based on benchmark', 1)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-k-wall', 'Wall Cabinet', 3) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-k-wall';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-k-wall-1', 'Acrylic', 'fixed', 1850, 'Top cabinetry with matching high gloss finish and gas-lift stays', 1),
    (v_cat_id, 'sub-k-wall-2', 'Tinted Glass with Profile', 'fixed', 2600, 'Grey/bronze tinted toughened glass in slim anodized aluminum frame', 2),
    (v_cat_id, 'sub-k-wall-3', 'Laminate', 'fixed', 1350, 'Durable matching interior laminate', 3)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-k-tall', 'Tall Unit', 4) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-k-tall';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-k-tall-1', 'Pantry Pull-out', 'fixed', 2400, 'Full extension 6-tier heavy gauge wire basket pantry organizer', 1),
    (v_cat_id, 'sub-k-tall-2', 'Built-in Appliance Carcass', 'fixed', 2100, 'Microwave and oven cavity unit with heat dissipation channels', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-k-loft', 'Loft Cabinet', 5) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-k-loft';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-k-loft-1', 'Laminate Finish', 'fixed', 1200, 'Ceiling touching loft storage with touch-latch hardware', 1),
    (v_cat_id, 'sub-k-loft-2', 'Acrylic Finish', 'fixed', 1600, 'Coordinated acrylic finish for continuous architectural line', 2)
  ON CONFLICT (code) DO NOTHING;

  -- Bedroom
  INSERT INTO public.catalog_rooms (code, name, is_custom, sort_order)
  VALUES ('room-bedroom', 'Bedroom', false, 2) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_room_id FROM public.catalog_rooms WHERE code = 'room-bedroom';

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-b-wardrobe', 'Master Wardrobe', 1) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-b-wardrobe';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-b-w-1', 'Floor-to-Ceiling Acrylic', 'fixed', 2100, 'Seamless 8.5ft hinged wardrobe with premium soft-close', 1),
    (v_cat_id, 'sub-b-w-2', 'Premium Textured Laminate', 'fixed', 1550, 'Fluted / linen-weave matte laminate finish', 2),
    (v_cat_id, 'sub-b-w-3', 'Tinted Glass with Black Profile', 'fixed', 2800, 'Boutique look wardrobe with integrated warm 3000K vertical LED channels', 3),
    (v_cat_id, 'sub-b-w-4', 'PU Lacquer High Gloss', 'fixed', 2400, 'Ultra-luxurious Italian PU lacquer coating', 4)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-b-bed', 'Bed with Storage', 2) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-b-bed';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-b-bed-1', 'Hydraulic Lift King Bed', 'fixed', 1650, 'High-lift gas-spring mechanism with generous dust-free sub-bed storage', 1),
    (v_cat_id, 'sub-b-bed-2', 'Headboard Cushioning & Paneling', 'fixed', 1800, 'Upholstered suede/velvet acoustic padding with brass inlays', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-b-dresser', 'Dresser Unit', 3) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-b-dresser';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-b-dr-1', 'Veneer with Warm Polish', 'fixed', 2300, 'Natural teak/walnut veneer polished with clear matte polyurethane', 1),
    (v_cat_id, 'sub-b-dr-2', 'Fluted Panel with LED Backlight', 'fixed', 1950, 'Modern vertical ribbed wall paneling with full-length vanity mirror', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-b-tv', 'TV Wall Unit', 4) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-b-tv';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-b-tv-1', 'Floating Console with Drawer', 'fixed', 1750, 'Sleek concealed wire routing console', 1),
    (v_cat_id, 'sub-b-tv-2', 'Feature Wall Cladding', 'fixed', 1850, 'Custom wall accents and acoustic fabric / marble finish', 2)
  ON CONFLICT (code) DO NOTHING;

  -- Living Room
  INSERT INTO public.catalog_rooms (code, name, is_custom, sort_order)
  VALUES ('room-living', 'Living Room', false, 3) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_room_id FROM public.catalog_rooms WHERE code = 'room-living';

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-l-tv', 'TV Console & Feature Wall', 1) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-l-tv';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-l-tv-1', 'Italian Fluted Panel Wall', 'fixed', 2350, 'Charcoal/oak fluted back paneling with warm cove lighting', 1),
    (v_cat_id, 'sub-l-tv-2', 'Floating Storage Console', 'fixed', 1800, 'Mitred edge drawers with quartz stone top', 2),
    (v_cat_id, 'sub-l-tv-3', 'Stone / Quartz Cladding Backdrop', 'variable', 0, 'Seamless large format bookmatched porcelain/stone slab', 3)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-l-foyer', 'Foyer & Shoe Unit', 2) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-l-foyer';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-l-f-1', 'Bench with Sitter & Shoe Rack', 'fixed', 1600, 'Cushioned seating ledge with lower ventilated pull-outs', 1),
    (v_cat_id, 'sub-l-f-2', 'Full Height Storage with Mirror', 'fixed', 1750, 'Entryway key drop ledge and tall shoe organizer', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-l-partition', 'Room Partition / Divider', 3) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-l-partition';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-l-p-1', 'Metal Profile with Fluted Glass', 'fixed', 2900, 'Floor to ceiling slim aluminum partition in champagne gold', 1),
    (v_cat_id, 'sub-l-p-2', 'Wooden Rafters Screen', 'fixed', 1900, 'Solid hardwood rafters spaced at regular geometric intervals', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-l-ceiling', 'False Ceiling', 4) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-l-ceiling';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-l-c-1', 'Gypsum Board with Cove Light', 'fixed', 180, 'Saint-Gobain gypsum channel grid with Philips LED cove channel', 1),
    (v_cat_id, 'sub-l-c-2', 'Perimeter Wooden Ceiling Inset', 'fixed', 420, 'Warm wooden veneer border with recessed magnetic track lights', 2)
  ON CONFLICT (code) DO NOTHING;

  -- Wardrobe
  INSERT INTO public.catalog_rooms (code, name, is_custom, sort_order)
  VALUES ('room-wardrobe', 'Wardrobe', false, 4) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_room_id FROM public.catalog_rooms WHERE code = 'room-wardrobe';

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-w-sliding', 'Sliding Wardrobe', 1) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-w-sliding';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-w-s-1', 'Lacquered Glass with Soft-close', 'fixed', 2650, 'Premium top-hung sliding mechanism with zero bottom floor track', 1),
    (v_cat_id, 'sub-w-s-2', 'Anti-scratch Laminate', 'fixed', 1600, 'Heavy-duty smooth glide 2-door / 3-door slider system', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-w-walkin', 'Walk-in Closet', 2) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-w-walkin';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-w-w-1', 'Open Shelf Profile System', 'fixed', 2400, 'European floor-to-ceiling aluminum stanchion system with modular boxes', 1),
    (v_cat_id, 'sub-w-w-2', 'Wooden Carcass with Sensor Lights', 'fixed', 2100, 'Internal jewelry organizers, valet trays, and sensor LED rods', 2)
  ON CONFLICT (code) DO NOTHING;

  -- Bathroom
  INSERT INTO public.catalog_rooms (code, name, is_custom, sort_order)
  VALUES ('room-bathroom', 'Bathroom', false, 5) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_room_id FROM public.catalog_rooms WHERE code = 'room-bathroom';

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-bath-vanity', 'Vanity Cabinet', 1) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-bath-vanity';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-bath-v-1', 'Marine Ply with Acrylic Finish', 'fixed', 2100, '100% waterproof 710-grade boiling waterproof ply with acrylic', 1),
    (v_cat_id, 'sub-bath-v-2', 'Water-resistant Laminate', 'fixed', 1600, 'High pressure laminate with polyurethane sealed edges', 2)
  ON CONFLICT (code) DO NOTHING;

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-bath-mirror', 'Mirror Cabinet', 2) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-bath-mirror';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-bath-m-1', 'Medicine Cabinet with Touch LED', 'fixed', 1850, 'Concealed shelving with defogger mirror and perimeter backlight', 1)
  ON CONFLICT (code) DO NOTHING;

  -- Custom Room
  INSERT INTO public.catalog_rooms (code, name, is_custom, sort_order)
  VALUES ('room-custom', 'Custom Room', true, 6) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_room_id FROM public.catalog_rooms WHERE code = 'room-custom';

  INSERT INTO public.catalog_categories (room_id, code, name, sort_order)
  VALUES (v_room_id, 'cat-c-storage', 'Custom Storage & Millwork', 1) ON CONFLICT (code) DO NOTHING;
  SELECT id INTO v_cat_id FROM public.catalog_categories WHERE code = 'cat-c-storage';
  INSERT INTO public.catalog_sub_categories (category_id, code, name, pricing_type, rate, description, sort_order) VALUES
    (v_cat_id, 'sub-c-1', 'Standard Modular Unit', 'fixed', 1500, 'Custom sized storage configured to site specifications', 1),
    (v_cat_id, 'sub-c-2', 'Architectural Feature Work', 'fixed', 1600, 'Specialized bespoke carpentry using high-grade plywood', 2)
  ON CONFLICT (code) DO NOTHING;
END $$;

-- 3. Default Company Settings, Payment Milestones, Material Specs & Terms
DO $$
DECLARE
  v_settings_id UUID;
BEGIN
  INSERT INTO public.company_settings (
    settings_key, company_name, tagline, phone, email, website,
    address_line1, address_line2, city, state, pincode,
    gstin, pan, default_validity_days, default_gst_percent, enable_gst_by_default
  )
  VALUES (
    'company',
    'Blue Craft Design Studio',
    'Interior Design & Turnkey Solutions',
    '+91 98869 33999',
    'projects@bluecraftdesignstudio.com',
    'www.bluecraftdesignstudio.com',
    'Club Circle, 754/1, 19th Main, 22nd Cross Rd',
    'Sector 2, HSR Layout',
    'Bengaluru',
    'Karnataka',
    '560102',
    '29AABCB1234D1Z8',
    'AABCB1234D',
    15,
    18,
    false
  )
  ON CONFLICT (settings_key) DO NOTHING;

  SELECT id INTO v_settings_id FROM public.company_settings WHERE settings_key = 'company';

  IF NOT EXISTS (SELECT 1 FROM public.payment_milestones WHERE company_settings_id = v_settings_id) THEN
    INSERT INTO public.payment_milestones (company_settings_id, percentage, stage, sort_order) VALUES
      (v_settings_id, 10, 'Booking Advance & 3D Design Approval', 1),
      (v_settings_id, 40, 'Production Kickoff & Factory Sourcing', 2),
      (v_settings_id, 40, 'Dispatch of Modular Units to Site', 3),
      (v_settings_id, 10, 'Final Handover & Deep Clean Inspection', 4);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.material_specifications WHERE company_settings_id = v_settings_id) THEN
    INSERT INTO public.material_specifications (company_settings_id, description, spec, brand, sort_order) VALUES
      (v_settings_id, 'BWP Plywood', 'BWP 710 grade,Calibrated Zero Emission,16 MM Calibrated ply', 'Century Club Prime', 1),
      (v_settings_id, 'MR Plywood', 'MR 303 grade,Calibrated Zero Emission,16MM Calibrated ply', 'Calibrated', 2),
      (v_settings_id, 'HDHMR''s', 'HDHMR for all shutters', 'Green Pannel', 3),
      (v_settings_id, 'Handles in Kitchen', 'G / Golla Profile for Base and Loft', 'Ebco', 4),
      (v_settings_id, 'Handles in Wardrobe''s', '12''inch Handles for Wardrobe shutters, Knobs / PTO for Loft', 'Ebco', 5),
      (v_settings_id, 'Kitchen Hardwares', E'- Soft Close Hinges\n- Telescopic Channels for Drawers', 'Ebco', 6),
      (v_settings_id, 'Wardrobe Hardware''s', E'- Soft Close Hinges\n- Telescopic Channels for Drawers .', 'Ebco', 7),
      (v_settings_id, 'Wardrobe & Drawer Locks', '-', 'Ebco/ Europha', 8),
      (v_settings_id, 'Inner Laminate', 'Standard white laminate finish', '-', 9);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.terms_and_conditions WHERE company_settings_id = v_settings_id) THEN
    INSERT INTO public.terms_and_conditions (company_settings_id, clause_text, sort_order) VALUES
      (v_settings_id, 'Quotation is valid for 15 days from the date of issuance.', 1),
      (v_settings_id, 'Civil modifications, structural changes, plumbing, and major electrical rerouting will be billed per actual site conditions.', 2),
      (v_settings_id, 'Material supply and production will commence strictly upon clearance of the initial advance payment.', 3),
      (v_settings_id, 'Standard execution timeline is 45 working days from finalized 3D shop drawings approval.', 4),
      (v_settings_id, 'All hardware used is certified premium grade (Hettich / Hafele / Blum or equivalent as approved).', 5),
      (v_settings_id, 'Any custom modifications requested post design freeze will incur additional cost and timeline revisions.', 6);
  END IF;
END $$;

-- 4. Bootstrap First Admin User (Run after creating your admin user in Supabase Auth)
--    Replace 'admin@bluecraftdesignstudio.com' with your real admin email:
--
-- UPDATE public.profiles
--    SET role = 'admin', full_name = 'Studio Admin'
--  WHERE email = 'admin@bluecraftdesignstudio.com';
