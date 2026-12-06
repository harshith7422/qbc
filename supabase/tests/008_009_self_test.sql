-- ============================================================
-- Extended Self-Test Script for Migrations 008 & 009
-- Paste and run in Supabase SQL Editor.
-- Everything runs inside BEGIN ... ROLLBACK so NO test data persists.
-- ============================================================

BEGIN;

DO $$
DECLARE
  v_admin_id      UUID := gen_random_uuid();
  v_staff_a_id    UUID := gen_random_uuid();
  v_staff_b_id    UUID := gen_random_uuid();
  v_inactive_id   UUID := gen_random_uuid();
  v_room_id       UUID;
  v_cat_id        UUID;
  v_sub_id        UUID;
  v_saved_a       public.user_quotations_view%ROWTYPE;
  v_saved_b       public.user_quotations_view%ROWTYPE;
  v_saved_draft   public.user_quotations_view%ROWTYPE;
  v_cnt           BIGINT;
  v_legacy_qid    UUID;
  v_legacy_rid    UUID;
  v_legacy_iid    UUID;
  v_err           TEXT;
BEGIN
  -- 0. Create disposable auth.users + profiles for Admin, Staff A, Staff B, and Inactive/Pending user
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, created_at, updated_at, raw_user_meta_data)
  VALUES
    (v_admin_id,    '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'selftest-admin@example.com',    'test', NOW(), NOW(), '{"full_name":"Test Admin"}'::jsonb),
    (v_staff_a_id,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'selftest-staff-a@example.com',  'test', NOW(), NOW(), '{"full_name":"Test Staff A"}'::jsonb),
    (v_staff_b_id,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'selftest-staff-b@example.com',  'test', NOW(), NOW(), '{"full_name":"Test Staff B"}'::jsonb),
    (v_inactive_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'selftest-pending@example.com',  'test', NOW(), NOW(), '{"full_name":"Pending Staff"}'::jsonb);

  UPDATE public.profiles SET role = 'admin', is_active = true  WHERE id = v_admin_id;
  UPDATE public.profiles SET role = 'user',  is_active = true  WHERE id = v_staff_a_id;
  UPDATE public.profiles SET role = 'user',  is_active = true  WHERE id = v_staff_b_id;
  UPDATE public.profiles SET role = 'user',  is_active = false WHERE id = v_inactive_id;

  -- Pick an active catalog item guaranteed to have selling rate > 0 or pricing_type = 'variable'
  SELECT r.id, c.id, s.id
    INTO v_room_id, v_cat_id, v_sub_id
    FROM public.catalog_rooms r
    JOIN public.catalog_categories c ON c.room_id = r.id
    JOIN public.catalog_sub_categories s ON s.category_id = c.id
   WHERE r.is_active = true
     AND c.is_active = true
     AND s.is_active = true
     AND (s.rate > 0 OR s.pricing_type = 'variable')
   LIMIT 1;

  ASSERT v_sub_id IS NOT NULL, 'Seeded catalog item with rate > 0 or variable pricing required (run migration 007 first)';

  -- ============================================================
  -- STAFF A TESTS (SET LOCAL ROLE authenticated)
  -- ============================================================
  PERFORM set_config('request.jwt.claim.sub', v_staff_a_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_staff_a_id::text, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;

  -- TEST 1: Staff A valid insert (ignores fake referenceNumber, createdBy, status='accepted', finalPrice=1)
  SELECT * INTO v_saved_a
    FROM public.save_user_quotation(jsonb_build_object(
      'referenceNumber', 'FAKE-REF-9999',
      'createdBy', v_admin_id::text,
      'status', 'accepted',
      'customerName', 'Customer Alpha',
      'contactNumber', '+91 90000 00001',
      'projectName', 'Self Test Villa',
      'projectLocation', 'Bengaluru',
      'discountPercent', 5,
      'applyGst', true,
      'rooms', jsonb_build_array(jsonb_build_object(
        'roomId', v_room_id::text,
        'roomName', 'Kitchen',
        'items', jsonb_build_array(jsonb_build_object(
          'categoryId', v_cat_id::text,
          'subCategoryId', v_sub_id::text,
          'height', 6,
          'width', 5,
          'finalPrice', 1
        ))
      ))
    ));

  ASSERT v_saved_a.created_by = v_staff_a_id, 'created_by must equal Staff A auth.uid()';
  ASSERT v_saved_a.created_by_name = 'Test Staff A', 'created_by_name snapshot mismatch';
  ASSERT v_saved_a.reference_number <> 'FAKE-REF-9999', 'client referenceNumber must be ignored';
  ASSERT v_saved_a.status = 'draft', 'new quotation must start as draft';
  ASSERT v_saved_a.total_final_price > 100, 'DB must compute selling price instead of fake price=1';
  RAISE NOTICE 'PASS Test 1: Staff A valid insert (ref=%, total=%)', v_saved_a.reference_number, v_saved_a.grand_total;

  -- TEST 2: Staff A base tables return 0 rows (pricing_config, quotations, quotation_line_items, catalog_sub_categories, activity_logs)
  SELECT COUNT(*) INTO v_cnt FROM public.pricing_config;
  ASSERT v_cnt = 0, format('Expected 0 rows in pricing_config for staff, got %s', v_cnt);

  SELECT COUNT(*) INTO v_cnt FROM public.quotations;
  ASSERT v_cnt = 0, format('Expected 0 rows in quotations for staff, got %s', v_cnt);

  SELECT COUNT(*) INTO v_cnt FROM public.quotation_line_items;
  ASSERT v_cnt = 0, format('Expected 0 rows in quotation_line_items for staff, got %s', v_cnt);

  SELECT COUNT(*) INTO v_cnt FROM public.catalog_sub_categories;
  ASSERT v_cnt = 0, format('Expected 0 rows in catalog_sub_categories for staff, got %s', v_cnt);

  SELECT COUNT(*) INTO v_cnt FROM public.activity_logs;
  ASSERT v_cnt = 0, format('Expected 0 rows in activity_logs for staff, got %s', v_cnt);
  RAISE NOTICE 'PASS Test 2: All 5 restricted base tables returned 0 rows for staff';

  -- TEST 3: Staff A item without catalog_sub_category_id (EXPECT ERROR)
  BEGIN
    PERFORM public.save_user_quotation(jsonb_build_object(
      'customerName', 'No Catalog Customer',
      'contactNumber', '+91 90000 00002',
      'projectName', 'No Catalog Project',
      'projectLocation', 'Bengaluru',
      'rooms', jsonb_build_array(jsonb_build_object(
        'roomName', 'Custom',
        'items', jsonb_build_array(jsonb_build_object(
          'categoryName', 'Custom',
          'subCategoryName', 'Manual Finish',
          'area', 10
        ))
      ))
    ));
    RAISE EXCEPTION 'FAIL Test 3: Expected error for staff item without catalog ID';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%Staff users must select a valid catalog material finish%',
      format('Test 3 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 3: Staff non-catalog item rejected (%)', v_err;
  END;

  -- TEST 4: Staff A discount over max_user_discount_percent (EXPECT ERROR)
  BEGIN
    PERFORM public.save_user_quotation(jsonb_build_object(
      'customerName', 'Discount Test',
      'contactNumber', '+91 90000 00003',
      'projectName', 'Discount Villa',
      'projectLocation', 'Bengaluru',
      'discountPercent', 25,
      'rooms', jsonb_build_array(jsonb_build_object(
        'roomId', v_room_id::text,
        'roomName', 'Kitchen',
        'items', jsonb_build_array(jsonb_build_object(
          'subCategoryId', v_sub_id::text,
          'area', 20
        ))
      ))
    ));
    RAISE EXCEPTION 'FAIL Test 4: Expected error for discount over limit';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE 'Discount 25% exceeds the maximum of %',
      format('Test 4 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 4: Over-limit discount rejected (%)', v_err;
  END;

  -- TEST 5: Staff A cannot update their own role or is_active on profiles (EXPECT ERROR)
  BEGIN
    UPDATE public.profiles SET role = 'admin' WHERE id = v_staff_a_id;
    RAISE EXCEPTION 'FAIL Test 5a: Expected error when staff updates own role';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%Only administrators can change user role or active status%',
      format('Test 5a unexpected error: %s', v_err);
  END;

  BEGIN
    UPDATE public.profiles SET is_active = false WHERE id = v_staff_a_id;
    RAISE EXCEPTION 'FAIL Test 5b: Expected error when staff updates own is_active';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%Only administrators can change user role or active status%',
      format('Test 5b unexpected error: %s', v_err);
  END;
  RAISE NOTICE 'PASS Test 5: Staff cannot update own role or is_active on profiles';

  RESET ROLE;

  -- ============================================================
  -- STAFF B CROSS-TENANT ISOLATION TESTS
  -- ============================================================
  PERFORM set_config('request.jwt.claim.sub', v_staff_b_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_staff_b_id::text, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;

  -- Staff B creates their own quotation
  SELECT * INTO v_saved_b
    FROM public.save_user_quotation(jsonb_build_object(
      'customerName', 'Customer Beta',
      'contactNumber', '+91 90000 00005',
      'projectName', 'Beta Residency',
      'projectLocation', 'Bengaluru',
      'rooms', jsonb_build_array(jsonb_build_object(
        'roomId', v_room_id::text,
        'roomName', 'Kitchen',
        'items', jsonb_build_array(jsonb_build_object(
          'subCategoryId', v_sub_id::text,
          'area', 15
        ))
      ))
    ));

  -- TEST 6: user_quotations_view returns ONLY Staff B's quotation (cannot read Staff A's row)
  SELECT COUNT(*) INTO v_cnt
    FROM public.user_quotations_view
   WHERE id = v_saved_a.id;
  ASSERT v_cnt = 0, 'Staff B must NOT see Staff A rows in user_quotations_view';

  SELECT COUNT(*) INTO v_cnt
    FROM public.user_quotations_view
   WHERE created_by <> v_staff_b_id;
  ASSERT v_cnt = 0, 'user_quotations_view must return only caller own quotations';

  SELECT COUNT(*) INTO v_cnt
    FROM public.user_quotations_view
   WHERE id = v_saved_b.id;
  ASSERT v_cnt = 1, 'Staff B should see own quotation in user_quotations_view';
  RAISE NOTICE 'PASS Test 6: user_quotations_view isolated strictly to caller own quotations';

  -- TEST 7: Staff B cannot edit or change status of Staff A's quotation (EXPECT ERROR)
  BEGIN
    PERFORM public.save_user_quotation(jsonb_build_object(
      'id', v_saved_a.id::text,
      'customerName', 'Hijacked Customer',
      'contactNumber', '+91 90000 00001',
      'projectName', 'Hijacked',
      'projectLocation', 'Bengaluru',
      'rooms', jsonb_build_array()
    ));
    RAISE EXCEPTION 'FAIL Test 7a: Expected error when Staff B edits Staff A quotation';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%You can only edit quotations you created%',
      format('Test 7a unexpected error: %s', v_err);
  END;

  BEGIN
    PERFORM public.update_user_quotation_status(v_saved_a.id, 'sent');
    RAISE EXCEPTION 'FAIL Test 7b: Expected error when Staff B changes Staff A quotation status';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%You can only update status on quotations you created%',
      format('Test 7b unexpected error: %s', v_err);
  END;
  RAISE NOTICE 'PASS Test 7: Staff B blocked from editing or changing status on Staff A quotation';

  RESET ROLE;

  -- ============================================================
  -- TEST 8: Inactive (pending) user tests
  -- ============================================================
  PERFORM set_config('request.jwt.claim.sub', v_inactive_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inactive_id::text, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;

  -- Inactive user CAN read own profile row so UI can show "waiting for approval"
  SELECT COUNT(*) INTO v_cnt FROM public.profiles WHERE id = v_inactive_id;
  ASSERT v_cnt = 1, 'Inactive user must be able to read own profile for approval screen';

  -- Inactive user sees 0 rows in user views and gets error from save_user_quotation()
  SELECT COUNT(*) INTO v_cnt FROM public.user_quotations_view;
  ASSERT v_cnt = 0, 'Inactive user must see 0 rows in user_quotations_view';

  BEGIN
    PERFORM public.save_user_quotation(jsonb_build_object(
      'customerName', 'Pending Test',
      'contactNumber', '+91 90000 00006',
      'projectName', 'Pending',
      'projectLocation', 'Bengaluru',
      'rooms', jsonb_build_array()
    ));
    RAISE EXCEPTION 'FAIL Test 8: Expected error for inactive user calling save_user_quotation';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%Active authenticated account required%',
      format('Test 8 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 8: Inactive user read own profile (=1) and blocked from save_user_quotation (%)', v_err;
  END;

  RESET ROLE;

  -- ============================================================
  -- TEST 9: anon cannot execute save_user_quotation() (EXPECT ERROR)
  -- ============================================================
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '', true);
  SET LOCAL ROLE anon;

  BEGIN
    PERFORM public.save_user_quotation('{"customerName":"Anon","contactNumber":"123"}'::jsonb);
    RAISE EXCEPTION 'FAIL Test 9: Expected permission error for anon calling save_user_quotation';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE '%permission denied%' OR v_err LIKE '%Active authenticated account required%',
      format('Test 9 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 9: anon blocked from save_user_quotation (%)', v_err;
  END;

  RESET ROLE;

  -- ============================================================
  -- TEST 10: Staff A transitions own quotation to 'sent', then tries to edit (EXPECT ERROR)
  -- ============================================================
  PERFORM set_config('request.jwt.claim.sub', v_staff_a_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_staff_a_id::text, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;

  PERFORM public.update_user_quotation_status(v_saved_a.id, 'sent');

  BEGIN
    PERFORM public.save_user_quotation(jsonb_build_object(
      'id', v_saved_a.id::text,
      'customerName', 'Edited After Sent',
      'contactNumber', '+91 90000 00001',
      'projectName', 'Self Test Villa',
      'projectLocation', 'Bengaluru',
      'rooms', jsonb_build_array()
    ));
    RAISE EXCEPTION 'FAIL Test 10: Expected error when editing sent quotation';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE 'Quotation is locked once status is sent%',
      format('Test 10 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 10: Editing sent quotation blocked (%)', v_err;
  END;

  -- TEST 10b (Migration 011): Staff A status transition rules
  -- 1) sent -> draft must FAIL
  BEGIN
    PERFORM public.update_user_quotation_status(v_saved_a.id, 'draft');
    RAISE EXCEPTION 'FAIL Test 10b-1: Expected error when staff transitions sent -> draft';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE 'Invalid status transition for staff: sent -> draft%',
      format('Test 10b-1 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 10b-1: sent -> draft blocked for staff (%)', v_err;
  END;

  -- 2) sent -> accepted must SUCCEED
  v_saved_a := public.update_user_quotation_status(v_saved_a.id, 'accepted');
  ASSERT v_saved_a.status = 'accepted', 'Test 10b-2 failed: expected status accepted';
  RAISE NOTICE 'PASS Test 10b-2: Staff A transitioned sent -> accepted';

  -- 3) accepted -> rejected must FAIL for staff (final status, admin only)
  BEGIN
    PERFORM public.update_user_quotation_status(v_saved_a.id, 'rejected');
    RAISE EXCEPTION 'FAIL Test 10b-3: Expected error when staff transitions accepted -> rejected';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE 'Quotation status accepted is final%',
      format('Test 10b-3 unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 10b-3: accepted -> rejected blocked for staff (%)', v_err;
  END;

  -- TEST 10c (Migration 011): Staff cannot jump draft -> accepted (EXPECT ERROR)
  SELECT * INTO v_saved_draft
    FROM public.save_user_quotation(jsonb_build_object(
      'customerName', 'Draft Jump Client',
      'contactNumber', '+91 90000 00007',
      'projectName', 'Draft Jump Home',
      'projectLocation', 'Bengaluru',
      'rooms', jsonb_build_array(jsonb_build_object(
        'roomId', v_room_id::text,
        'roomName', 'Kitchen',
        'items', jsonb_build_array(jsonb_build_object(
          'categoryId', v_cat_id::text,
          'subCategoryId', v_sub_id::text,
          'height', 5,
          'width', 4
        ))
      ))
    ));
  ASSERT v_saved_draft.status = 'draft', 'Test 10c setup must start in draft';

  BEGIN
    PERFORM public.update_user_quotation_status(v_saved_draft.id, 'accepted');
    RAISE EXCEPTION 'FAIL Test 10c: Expected error when staff transitions draft -> accepted';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    ASSERT v_err LIKE 'Invalid status transition for staff: draft -> accepted%',
      format('Test 10c unexpected error: %s', v_err);
    RAISE NOTICE 'PASS Test 10c: draft -> accepted blocked for staff (%)', v_err;
  END;

  RESET ROLE;

  -- TEST 10d (Migration 011): Admin can perform any status transition (EXPECT SUCCESS)
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;

  v_saved_a := public.update_user_quotation_status(v_saved_a.id, 'rejected');
  ASSERT v_saved_a.status = 'rejected', 'Test 10d-1 failed: admin expected accepted -> rejected';
  v_saved_a := public.update_user_quotation_status(v_saved_a.id, 'draft');
  ASSERT v_saved_a.status = 'draft', 'Test 10d-2 failed: admin expected rejected -> draft';
  v_saved_draft := public.update_user_quotation_status(v_saved_draft.id, 'accepted');
  ASSERT v_saved_draft.status = 'accepted', 'Test 10d-3 failed: admin expected draft -> accepted';
  RAISE NOTICE 'PASS Test 10d: Admin executed arbitrary status transitions (accepted->rejected->draft, draft->accepted)';

  RESET ROLE;

  -- ============================================================
  -- TEST 11: Admin item without catalog_sub_category_id (legacy data) (EXPECT SUCCESS)
  -- ============================================================
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin_id::text, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;

  INSERT INTO public.quotations (
    reference_number, customer_name, contact_number, project_name, project_location, status
  )
  VALUES (
    'BCD-2026-9901', 'Legacy Client', '+91 90000 00004', 'Legacy Home', 'Bengaluru', 'draft'
  )
  RETURNING id INTO v_legacy_qid;

  INSERT INTO public.quotation_rooms (quotation_id, room_name, sort_order)
  VALUES (v_legacy_qid, 'Legacy Room', 1)
  RETURNING id INTO v_legacy_rid;

  INSERT INTO public.quotation_line_items (
    quotation_room_id, quotation_id,
    catalog_sub_category_id, category_name, sub_category_name,
    rate_per_sqft, area, final_price, sort_order
  )
  VALUES (
    v_legacy_rid, v_legacy_qid,
    NULL, 'Legacy Category', 'Legacy Finish',
    1950, 20, 42000, 1
  )
  RETURNING id INTO v_legacy_iid;

  ASSERT v_legacy_iid IS NOT NULL, 'Admin legacy item insert should succeed';
  RAISE NOTICE 'PASS Test 11: Admin legacy item without catalog ID succeeded (item_id=%)', v_legacy_iid;

  RESET ROLE;
END $$;

ROLLBACK;
