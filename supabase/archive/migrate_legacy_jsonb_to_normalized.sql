-- ============================================================
-- OPTIONAL Legacy Migration Script: JSONB Blobs -> Normalized Tables
-- Only run this if you previously ran supabase/archive/supabase_setup.sql
-- and renamed old tables to:
--   quotations_legacy_jsonb, pricing_catalog_legacy, settings_legacy
-- ============================================================

DO $$
DECLARE
  v_quot        RECORD;
  v_room        JSONB;
  v_item        JSONB;
  v_quot_uuid   UUID;
  v_room_uuid   UUID;
  v_cust_uuid   UUID;
  v_room_idx    INT;
  v_item_idx    INT;
BEGIN
  IF to_regclass('public.quotations_legacy_jsonb') IS NOT NULL THEN
    FOR v_quot IN SELECT id, data, created_at, updated_at FROM public.quotations_legacy_jsonb LOOP
      -- Upsert customer by contact_number + name
      SELECT id INTO v_cust_uuid
        FROM public.customers
       WHERE customer_name = COALESCE(v_quot.data -> 'customer' ->> 'customerName', 'Unknown')
         AND contact_number = COALESCE(v_quot.data -> 'customer' ->> 'contactNumber', '')
       LIMIT 1;

      IF v_cust_uuid IS NULL THEN
        INSERT INTO public.customers (customer_name, contact_number, email, default_project_location)
        VALUES (
          COALESCE(v_quot.data -> 'customer' ->> 'customerName', 'Unknown'),
          COALESCE(v_quot.data -> 'customer' ->> 'contactNumber', ''),
          NULLIF(v_quot.data -> 'customer' ->> 'email', ''),
          v_quot.data -> 'customer' ->> 'projectLocation'
        )
        RETURNING id INTO v_cust_uuid;
      END IF;

      -- Insert quotation header
      INSERT INTO public.quotations (
        legacy_id, reference_number, customer_id,
        customer_name, contact_number, customer_email,
        project_name, project_location, quotation_date,
        status, validity_days, notes,
        discount_percent, tax_percent,
        created_at, updated_at
      )
      VALUES (
        v_quot.id,
        COALESCE(v_quot.data ->> 'referenceNumber', v_quot.id),
        v_cust_uuid,
        COALESCE(v_quot.data -> 'customer' ->> 'customerName', 'Unknown'),
        COALESCE(v_quot.data -> 'customer' ->> 'contactNumber', ''),
        NULLIF(v_quot.data -> 'customer' ->> 'email', ''),
        COALESCE(v_quot.data -> 'customer' ->> 'projectName', ''),
        COALESCE(v_quot.data -> 'customer' ->> 'projectLocation', ''),
        COALESCE((v_quot.data -> 'customer' ->> 'quotationDate')::date, CURRENT_DATE),
        COALESCE((v_quot.data ->> 'status')::public.quotation_status, 'draft'),
        COALESCE((v_quot.data ->> 'validityDays')::int, 15),
        v_quot.data ->> 'notes',
        COALESCE((v_quot.data -> 'summary' ->> 'discountPercent')::numeric, 0),
        COALESCE((v_quot.data -> 'summary' ->> 'taxPercent')::numeric, 0),
        COALESCE(v_quot.created_at, NOW()),
        COALESCE(v_quot.updated_at, NOW())
      )
      ON CONFLICT (reference_number) DO NOTHING
      RETURNING id INTO v_quot_uuid;

      IF v_quot_uuid IS NOT NULL THEN
        v_room_idx := 0;
        FOR v_room IN SELECT * FROM jsonb_array_elements(COALESCE(v_quot.data -> 'rooms', '[]'::jsonb)) LOOP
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
            v_quot_uuid,
            (SELECT id FROM public.catalog_rooms WHERE code = (v_room ->> 'roomId') LIMIT 1),
            v_room ->> 'roomId',
            COALESCE(v_room ->> 'roomName', 'Room'),
            (v_room ->> 'roomArea')::numeric,
            v_room_idx
          )
          RETURNING id INTO v_room_uuid;

          v_item_idx := 0;
          FOR v_item IN SELECT * FROM jsonb_array_elements(COALESCE(v_room -> 'items', '[]'::jsonb)) LOOP
            v_item_idx := v_item_idx + 1;
            INSERT INTO public.quotation_line_items (
              quotation_room_id, quotation_id,
              catalog_category_id, catalog_sub_category_id,
              category_code, category_name,
              sub_category_code, sub_category_name,
              pricing_type, rate_per_sqft, height, width, area,
              base_price, final_price, notes, description, sort_order
            )
            VALUES (
              v_room_uuid,
              v_quot_uuid,
              (SELECT id FROM public.catalog_categories WHERE code = (v_item ->> 'categoryId') LIMIT 1),
              (SELECT id FROM public.catalog_sub_categories WHERE code = (v_item ->> 'subCategoryId') LIMIT 1),
              v_item ->> 'categoryId',
              COALESCE(v_item ->> 'categoryName', ''),
              v_item ->> 'subCategoryId',
              COALESCE(v_item ->> 'subCategoryName', ''),
              COALESCE((v_item ->> 'pricingType')::public.pricing_type, 'fixed'),
              COALESCE((v_item ->> 'ratePerSqFt')::numeric, 0),
              (v_item ->> 'height')::numeric,
              (v_item ->> 'width')::numeric,
              COALESCE((v_item ->> 'area')::numeric, 0),
              COALESCE((v_item ->> 'basePrice')::numeric, 0),
              COALESCE((v_item ->> 'finalPrice')::numeric, 0),
              v_item ->> 'notes',
              v_item ->> 'description',
              v_item_idx
            );
          END LOOP;
        END LOOP;
      END IF;
    END LOOP;
  END IF;
END $$;
