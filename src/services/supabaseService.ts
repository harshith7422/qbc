import { supabase, isSupabaseConfigured } from '../lib/supabase';
import { Quotation, QuotationLineItem, QuotationRoom, QuotationStatus } from '../types/quotation';
import { CategoryItem, MasterPricingCatalog, RoomCatalog, SubCategoryItem } from '../types/pricing';
import { CompanySettings } from '../types/settings';
import { Database } from '../types/database';

export type CustomerSafeQuotation = Database['public']['Views']['customer_quotations_view']['Row'];

export interface SupabaseSyncStatus {
  connected: boolean;
  message: string;
  tablesReady?: boolean;
}

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function isUuid(value?: string | null): boolean {
  return Boolean(value && UUID_REGEX.test(value));
}

function createUuid(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID();
  }
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0;
    const v = c === 'x' ? r : (r & 0x3) | 0x8;
    return v.toString(16);
  });
}

function deterministicUuid(seed: string): string {
  if (isUuid(seed)) return seed;
  // Deterministic FNV-1a derived UUID-like string for legacy local IDs so repeated syncs stay idempotent
  let h1 = 0x811c9dc5;
  let h2 = 0x811c9dc5;
  let h3 = 0x811c9dc5;
  let h4 = 0x811c9dc5;
  for (let i = 0; i < seed.length; i++) {
    const ch = seed.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 0x01000193) >>> 0;
    h2 = Math.imul(h2 ^ (ch + i), 0x01000193) >>> 0;
    h3 = Math.imul(h3 ^ (ch * 31), 0x01000193) >>> 0;
    h4 = Math.imul(h4 ^ (ch + 97), 0x01000193) >>> 0;
  }
  const hex =
    h1.toString(16).padStart(8, '0') +
    h2.toString(16).padStart(8, '0') +
    h3.toString(16).padStart(8, '0') +
    h4.toString(16).padStart(8, '0');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-4${hex.slice(13, 16)}-a${hex.slice(17, 20)}-${hex.slice(20, 32)}`;
}

async function resolveCustomerAndUser(quotation: Quotation): Promise<{
  customerId: string | null;
  userId: string | null;
}> {
  if (!supabase) return { customerId: null, userId: null };

  let linkedUserId: string | null = null;
  const email = quotation.customer.email?.trim();

  if (email) {
    const { data: profileRow } = await supabase
      .from('profiles')
      .select('id')
      .ilike('email', email)
      .maybeSingle();
    if (profileRow) linkedUserId = profileRow.id;
  }

  // Look up existing customer by contact + name, or by email
  let existingCustomerId: string | null = null;
  const { data: byContact } = await supabase
    .from('customers')
    .select('id, user_id')
    .eq('contact_number', quotation.customer.contactNumber)
    .ilike('customer_name', quotation.customer.customerName)
    .limit(1)
    .maybeSingle();

  if (byContact) {
    existingCustomerId = byContact.id;
    linkedUserId = linkedUserId || byContact.user_id;
  }

  const customerPayload = {
    customer_name: quotation.customer.customerName,
    contact_number: quotation.customer.contactNumber,
    email: email || null,
    default_project_location: quotation.customer.projectLocation || null,
    user_id: linkedUserId,
  };

  if (existingCustomerId) {
    await supabase.from('customers').update(customerPayload).eq('id', existingCustomerId);
    return { customerId: existingCustomerId, userId: linkedUserId };
  }

  const { data: created, error } = await supabase
    .from('customers')
    .insert(customerPayload)
    .select('id')
    .single();

  if (error || !created) {
    console.warn('Supabase customer upsert warning:', error?.message);
    return { customerId: null, userId: linkedUserId };
  }

  return { customerId: created.id, userId: linkedUserId };
}

export const supabaseService = {
  async testConnection(): Promise<SupabaseSyncStatus> {
    if (!isSupabaseConfigured || !supabase) {
      return {
        connected: false,
        message: 'Supabase environment variables (VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY) not configured.',
      };
    }

    try {
      const { error } = await supabase.from('company_settings').select('id').limit(1);

      if (error) {
        if (error.code === 'PGRST205' || error.code === 'PGRST204' || error.message?.includes('does not exist')) {
          return {
            connected: true,
            tablesReady: false,
            message: 'Connected to Supabase, but normalized migrations (001–007) need to be run in SQL Editor.',
          };
        }
        return {
          connected: false,
          tablesReady: false,
          message: error.message,
        };
      }

      return {
        connected: true,
        tablesReady: true,
        message: 'Connected & synchronized with normalized Supabase tables',
      };
    } catch (e: any) {
      return {
        connected: false,
        message: e?.message || 'Failed to connect to Supabase',
      };
    }
  },

  /* ================= User Portal (Customer-Safe Views) ================= */

  async fetchCustomerSafeQuotations(): Promise<CustomerSafeQuotation[]> {
    if (!supabase) return [];
    const { data, error } = await supabase
      .from('customer_quotations_view')
      .select('*')
      .order('created_at', { ascending: false });

    if (error || !data) {
      console.warn('Unable to fetch customer quotations:', error?.message);
      return [];
    }
    return data;
  },

  async respondToQuotation(
    quotationId: string,
    decision: 'accepted' | 'rejected',
    note?: string
  ): Promise<boolean> {
    if (!supabase) return false;
    const { error } = await supabase.rpc('respond_to_quotation', {
      p_quotation_id: quotationId,
      p_decision: decision,
      p_note: note ?? null,
    });
    if (error) {
      console.warn('respond_to_quotation error:', error.message);
      return false;
    }
    return true;
  },

  /* ================= Admin: Quotations ================= */

  async fetchQuotations(): Promise<Quotation[] | null> {
    if (!supabase) return null;
    try {
      const { data, error } = await supabase
        .from('quotations')
        .select('*, quotation_rooms(*, quotation_line_items(*))')
        .order('updated_at', { ascending: false });

      if (error || !data) {
        if (error) console.warn('Supabase fetchQuotations error:', error.message);
        return null;
      }

      return data.map((row: any): Quotation => {
        const sortedRooms = [...(row.quotation_rooms || [])].sort(
          (a, b) => (a.sort_order ?? 0) - (b.sort_order ?? 0)
        );

        const rooms: QuotationRoom[] = sortedRooms.map((r: any) => {
          const sortedItems = [...(r.quotation_line_items || [])].sort(
            (a, b) => (a.sort_order ?? 0) - (b.sort_order ?? 0)
          );

          const items: QuotationLineItem[] = sortedItems.map((it: any) => ({
            id: it.id,
            categoryId: it.catalog_category_id || it.category_code || '',
            categoryName: it.category_name,
            subCategoryId: it.catalog_sub_category_id || it.sub_category_code || '',
            subCategoryName: it.sub_category_name,
            pricingType: it.pricing_type || 'fixed',
            ratePerSqFt: Number(it.rate_per_sqft) || 0,
            height: it.height !== null && it.height !== undefined ? Number(it.height) : undefined,
            width: it.width !== null && it.width !== undefined ? Number(it.width) : undefined,
            area: Number(it.area) || 0,
            basePrice: Number(it.base_price) || 0,
            finalPrice: Number(it.final_price) || 0,
            notes: it.notes || undefined,
            description: it.description || undefined,
          }));

          return {
            id: r.id,
            roomId: r.catalog_room_id || r.room_code || '',
            roomName: r.room_name,
            roomArea: r.room_area !== null && r.room_area !== undefined ? Number(r.room_area) : undefined,
            items,
          };
        });

        return {
          id: row.id,
          referenceNumber: row.reference_number,
          customer: {
            customerName: row.customer_name,
            contactNumber: row.contact_number,
            email: row.customer_email || '',
            projectName: row.project_name,
            projectLocation: row.project_location,
            quotationDate: row.quotation_date,
            referenceNumber: row.reference_number,
          },
          rooms,
          summary: {
            totalRooms: Number(row.total_rooms) || rooms.length,
            totalItems: Number(row.total_items) || rooms.reduce((s, r) => s + r.items.length, 0),
            totalBasePrice: Number(row.total_base_price) || 0,
            totalFinalPrice: Number(row.total_final_price) || 0,
            discountPercent: Number(row.discount_percent) || 0,
            discountAmount: Number(row.discount_amount) || 0,
            taxPercent: Number(row.tax_percent) || 0,
            taxAmount: Number(row.tax_amount) || 0,
            grandTotal: Number(row.grand_total) || 0,
          },
          status: row.status as QuotationStatus,
          notes: row.notes || undefined,
          termsAndConditions: row.terms_and_conditions || undefined,
          validityDays: Number(row.validity_days) || 15,
          createdAt: row.created_at,
          updatedAt: row.updated_at,
        };
      });
    } catch (e) {
      console.warn('Supabase: unable to fetch quotations:', e);
      return null;
    }
  },

  async upsertQuotation(quotation: Quotation): Promise<boolean> {
    if (!supabase) return false;
    try {
      // Resolve UUID for quotation (supports legacy string IDs cleanly)
      let quotationUuid = isUuid(quotation.id) ? quotation.id : null;
      if (!quotationUuid) {
        const { data: existing } = await supabase
          .from('quotations')
          .select('id')
          .or(`legacy_id.eq.${quotation.id},reference_number.eq.${quotation.referenceNumber}`)
          .limit(1)
          .maybeSingle();
        quotationUuid = existing?.id || deterministicUuid(quotation.id || quotation.referenceNumber);
      }

      const [{ customerId, userId }, { data: catRooms }, { data: catCats }, { data: catSubs }] =
        await Promise.all([
          resolveCustomerAndUser(quotation),
          supabase.from('catalog_rooms').select('id, code, name'),
          supabase.from('catalog_categories').select('id, code, name'),
          supabase.from('catalog_sub_categories').select('id, code, name'),
        ]);

      const roomLookup = new Map<string, string>();
      (catRooms || []).forEach((r) => {
        roomLookup.set(r.id, r.id);
        if (r.code) roomLookup.set(r.code, r.id);
      });

      const catLookup = new Map<string, string>();
      (catCats || []).forEach((c) => {
        catLookup.set(c.id, c.id);
        if (c.code) catLookup.set(c.code, c.id);
      });

      const subLookup = new Map<string, string>();
      (catSubs || []).forEach((s) => {
        subLookup.set(s.id, s.id);
        if (s.code) subLookup.set(s.code, s.id);
      });

      const { error: qErr } = await supabase.from('quotations').upsert(
        {
          id: quotationUuid,
          legacy_id: isUuid(quotation.id) ? null : quotation.id,
          reference_number: quotation.referenceNumber,
          customer_id: customerId,
          user_id: userId,
          customer_name: quotation.customer.customerName,
          contact_number: quotation.customer.contactNumber,
          customer_email: quotation.customer.email || null,
          project_name: quotation.customer.projectName,
          project_location: quotation.customer.projectLocation,
          quotation_date: quotation.customer.quotationDate || new Date().toISOString().split('T')[0],
          status: quotation.status,
          validity_days: quotation.validityDays || 15,
          notes: quotation.notes || null,
          terms_and_conditions: quotation.termsAndConditions || null,
          total_rooms: quotation.summary.totalRooms,
          total_items: quotation.summary.totalItems,
          total_base_price: quotation.summary.totalBasePrice,
          total_final_price: quotation.summary.totalFinalPrice,
          discount_percent: quotation.summary.discountPercent || 0,
          discount_amount: quotation.summary.discountAmount || 0,
          tax_percent: quotation.summary.taxPercent || 0,
          tax_amount: quotation.summary.taxAmount || 0,
          grand_total: quotation.summary.grandTotal,
        },
        { onConflict: 'id' }
      );

      if (qErr) {
        console.warn('Supabase quotation header upsert error:', qErr.message);
        return false;
      }

      // Replace rooms & line items cleanly inside quotation (cascade removes old line items)
      const roomRows: Database['public']['Tables']['quotation_rooms']['Insert'][] = [];
      const itemRows: Database['public']['Tables']['quotation_line_items']['Insert'][] = [];

      quotation.rooms.forEach((room, rIdx) => {
        const roomUuid = isUuid(room.id)
          ? room.id
          : deterministicUuid(`${quotationUuid}:${room.id}`);

        roomRows.push({
          id: roomUuid,
          quotation_id: quotationUuid!,
          catalog_room_id: roomLookup.get(room.roomId) || null,
          room_code: isUuid(room.roomId) ? null : room.roomId,
          room_name: room.roomName,
          room_area: room.roomArea ?? null,
          sort_order: rIdx + 1,
        });

        room.items.forEach((item, iIdx) => {
          const itemUuid = isUuid(item.id)
            ? item.id
            : deterministicUuid(`${roomUuid}:${item.id}`);

          itemRows.push({
            id: itemUuid,
            quotation_room_id: roomUuid,
            quotation_id: quotationUuid!,
            catalog_category_id: catLookup.get(item.categoryId) || null,
            catalog_sub_category_id: subLookup.get(item.subCategoryId) || null,
            category_code: isUuid(item.categoryId) ? null : item.categoryId,
            category_name: item.categoryName,
            sub_category_code: isUuid(item.subCategoryId) ? null : item.subCategoryId,
            sub_category_name: item.subCategoryName,
            pricing_type: item.pricingType || 'fixed',
            rate_per_sqft: Number(item.ratePerSqFt) || 0,
            height: item.height ?? null,
            width: item.width ?? null,
            area: Number(item.area) || 0,
            base_price: Number(item.basePrice) || 0,
            final_price: Number(item.finalPrice) || 0,
            notes: item.notes || null,
            description: item.description || null,
            sort_order: iIdx + 1,
          });
        });
      });

      // Delete rooms removed from UI (CASCADE deletes their line items)
      const keepRoomIds = roomRows.map((r) => r.id!);
      const { data: existingRooms } = await supabase
        .from('quotation_rooms')
        .select('id')
        .eq('quotation_id', quotationUuid);

      const roomsToDelete = (existingRooms || [])
        .map((r) => r.id)
        .filter((id) => !keepRoomIds.includes(id));

      if (roomsToDelete.length > 0) {
        await supabase.from('quotation_rooms').delete().in('id', roomsToDelete);
      }

      if (roomRows.length > 0) {
        const { error: rErr } = await supabase
          .from('quotation_rooms')
          .upsert(roomRows, { onConflict: 'id' });
        if (rErr) {
          console.warn('Supabase quotation rooms error:', rErr.message);
          return false;
        }
      }

      // Delete removed line items
      const keepItemIds = itemRows.map((it) => it.id!);
      const { data: existingItems } = await supabase
        .from('quotation_line_items')
        .select('id')
        .eq('quotation_id', quotationUuid);

      const itemsToDelete = (existingItems || [])
        .map((it) => it.id)
        .filter((id) => !keepItemIds.includes(id));

      if (itemsToDelete.length > 0) {
        await supabase.from('quotation_line_items').delete().in('id', itemsToDelete);
      }

      if (itemRows.length > 0) {
        const { error: itErr } = await supabase
          .from('quotation_line_items')
          .upsert(itemRows, { onConflict: 'id' });
        if (itErr) {
          console.warn('Supabase quotation items error:', itErr.message);
          return false;
        }
      }

      return true;
    } catch (e) {
      console.warn('Supabase: network error saving quotation:', e);
      return false;
    }
  },

  async updateQuotationStatus(id: string, status: QuotationStatus): Promise<boolean> {
    if (!supabase) return false;
    try {
      const query = isUuid(id)
        ? supabase.from('quotations').update({ status }).eq('id', id)
        : supabase.from('quotations').update({ status }).eq('legacy_id', id);

      const { error } = await query;
      if (error) {
        console.warn('Supabase updateQuotationStatus error:', error.message);
        return false;
      }
      return true;
    } catch (e) {
      console.warn('Supabase network error updating status:', e);
      return false;
    }
  },

  async deleteQuotation(id: string): Promise<boolean> {
    if (!supabase) return false;
    try {
      const targetId = isUuid(id) ? id : deterministicUuid(id);
      const { error } = await supabase
        .from('quotations')
        .delete()
        .or(`id.eq.${targetId},legacy_id.eq.${id}`);

      if (error) {
        console.warn('Supabase: error deleting quotation:', error.message);
        return false;
      }
      return true;
    } catch (e) {
      console.warn('Supabase: network error deleting quotation:', e);
      return false;
    }
  },

  /* ================= Admin: Master Pricing Catalog ================= */

  async fetchPricingCatalog(): Promise<MasterPricingCatalog | null> {
    if (!supabase) return null;
    try {
      const [configRes, roomsRes, catsRes, subsRes] = await Promise.all([
        supabase.from('pricing_config').select('*').eq('config_key', 'master').maybeSingle(),
        supabase.from('catalog_rooms').select('*').eq('is_active', true).order('sort_order').order('name'),
        supabase.from('catalog_categories').select('*').eq('is_active', true).order('sort_order').order('name'),
        supabase.from('catalog_sub_categories').select('*').eq('is_active', true).order('sort_order').order('name'),
      ]);

      if (roomsRes.error || !roomsRes.data || roomsRes.data.length === 0) {
        return null;
      }

      const subsByCat = new Map<string, SubCategoryItem[]>();
      (subsRes.data || []).forEach((s) => {
        const list = subsByCat.get(s.category_id) || [];
        list.push({
          id: s.id,
          name: s.name,
          pricingType: s.pricing_type,
          rate: Number(s.rate) || 0,
          description: s.description || undefined,
        });
        subsByCat.set(s.category_id, list);
      });

      const catsByRoom = new Map<string, CategoryItem[]>();
      (catsRes.data || []).forEach((c) => {
        const list = catsByRoom.get(c.room_id) || [];
        list.push({
          id: c.id,
          name: c.name,
          subCategories: subsByCat.get(c.id) || [],
        });
        catsByRoom.set(c.room_id, list);
      });

      const rooms: RoomCatalog[] = roomsRes.data.map((r) => ({
        id: r.id,
        name: r.name,
        isCustom: r.is_custom,
        categories: catsByRoom.get(r.id) || [],
      }));

      return {
        globalBaseRate: Number(configRes.data?.global_base_rate ?? 1500),
        rooms,
        lastUpdated: configRes.data?.updated_at || new Date().toISOString(),
      };
    } catch (e) {
      console.warn('Supabase: unable to fetch pricing catalog:', e);
      return null;
    }
  },

  async savePricingCatalog(catalog: MasterPricingCatalog): Promise<boolean> {
    if (!supabase) return false;
    try {
      const { error: cfgErr } = await supabase.from('pricing_config').upsert(
        {
          config_key: 'master',
          global_base_rate: Number(catalog.globalBaseRate) || 0,
          currency: 'INR',
        },
        { onConflict: 'config_key' }
      );
      if (cfgErr) {
        console.warn('Supabase pricing_config upsert error:', cfgErr.message);
        return false;
      }

      const [existingRoomsRes, existingCatsRes, existingSubsRes] = await Promise.all([
        supabase.from('catalog_rooms').select('id, code, name'),
        supabase.from('catalog_categories').select('id, code, room_id, name'),
        supabase.from('catalog_sub_categories').select('id, code, category_id, name'),
      ]);

      const roomByCode = new Map<string, string>();
      const roomByName = new Map<string, string>();
      (existingRoomsRes.data || []).forEach((r) => {
        if (r.code) roomByCode.set(r.code, r.id);
        roomByName.set(r.name.toLowerCase(), r.id);
      });

      const catByCode = new Map<string, string>();
      const catByRoomAndName = new Map<string, string>();
      (existingCatsRes.data || []).forEach((c) => {
        if (c.code) catByCode.set(c.code, c.id);
        catByRoomAndName.set(`${c.room_id}:${c.name.toLowerCase()}`, c.id);
      });

      const subByCode = new Map<string, string>();
      const subByCatAndName = new Map<string, string>();
      (existingSubsRes.data || []).forEach((s) => {
        if (s.code) subByCode.set(s.code, s.id);
        subByCatAndName.set(`${s.category_id}:${s.name.toLowerCase()}`, s.id);
      });

      const roomRows: Database['public']['Tables']['catalog_rooms']['Insert'][] = [];
      const catRows: Database['public']['Tables']['catalog_categories']['Insert'][] = [];
      const subRows: Database['public']['Tables']['catalog_sub_categories']['Insert'][] = [];

      catalog.rooms.forEach((room, rIdx) => {
        const roomUuid = isUuid(room.id)
          ? room.id
          : roomByCode.get(room.id) || roomByName.get(room.name.toLowerCase()) || createUuid();

        roomRows.push({
          id: roomUuid,
          code: isUuid(room.id) ? undefined : room.id,
          name: room.name,
          is_custom: Boolean(room.isCustom),
          is_active: true,
          sort_order: rIdx + 1,
        });

        room.categories.forEach((cat, cIdx) => {
          const catUuid = isUuid(cat.id)
            ? cat.id
            : catByCode.get(cat.id) ||
              catByRoomAndName.get(`${roomUuid}:${cat.name.toLowerCase()}`) ||
              createUuid();

          catRows.push({
            id: catUuid,
            room_id: roomUuid,
            code: isUuid(cat.id) ? undefined : cat.id,
            name: cat.name,
            is_active: true,
            sort_order: cIdx + 1,
          });

          cat.subCategories.forEach((sub, sIdx) => {
            const subUuid = isUuid(sub.id)
              ? sub.id
              : subByCode.get(sub.id) ||
                subByCatAndName.get(`${catUuid}:${sub.name.toLowerCase()}`) ||
                createUuid();

            subRows.push({
              id: subUuid,
              category_id: catUuid,
              code: isUuid(sub.id) ? undefined : sub.id,
              name: sub.name,
              pricing_type: sub.pricingType || 'fixed',
              rate: Number(sub.rate) || 0,
              description: sub.description || null,
              is_active: true,
              sort_order: sIdx + 1,
            });
          });
        });
      });

      // Upsert hierarchy top-down
      if (roomRows.length > 0) {
        const { error } = await supabase.from('catalog_rooms').upsert(roomRows, { onConflict: 'id' });
        if (error) {
          console.warn('Supabase catalog_rooms upsert error:', error.message);
          return false;
        }
      }
      if (catRows.length > 0) {
        const { error } = await supabase.from('catalog_categories').upsert(catRows, { onConflict: 'id' });
        if (error) {
          console.warn('Supabase catalog_categories upsert error:', error.message);
          return false;
        }
      }
      if (subRows.length > 0) {
        const { error } = await supabase.from('catalog_sub_categories').upsert(subRows, { onConflict: 'id' });
        if (error) {
          console.warn('Supabase catalog_sub_categories upsert error:', error.message);
          return false;
        }
      }

      // Prune deleted items bottom-up
      const keepSubIds = new Set(subRows.map((s) => s.id));
      const subsToDelete = (existingSubsRes.data || [])
        .map((s) => s.id)
        .filter((id) => !keepSubIds.has(id));
      if (subsToDelete.length > 0) {
        await supabase.from('catalog_sub_categories').delete().in('id', subsToDelete);
      }

      const keepCatIds = new Set(catRows.map((c) => c.id));
      const catsToDelete = (existingCatsRes.data || [])
        .map((c) => c.id)
        .filter((id) => !keepCatIds.has(id));
      if (catsToDelete.length > 0) {
        await supabase.from('catalog_categories').delete().in('id', catsToDelete);
      }

      const keepRoomIds = new Set(roomRows.map((r) => r.id));
      const roomsToDelete = (existingRoomsRes.data || [])
        .map((r) => r.id)
        .filter((id) => !keepRoomIds.has(id));
      if (roomsToDelete.length > 0) {
        await supabase.from('catalog_rooms').delete().in('id', roomsToDelete);
      }

      return true;
    } catch (e) {
      console.warn('Supabase: network error saving catalog:', e);
      return false;
    }
  },

  /* ================= Admin: Company Settings ================= */

  async fetchSettings(): Promise<CompanySettings | null> {
    if (!supabase) return null;
    try {
      const { data: cs, error } = await supabase
        .from('company_settings')
        .select('*')
        .eq('settings_key', 'company')
        .maybeSingle();

      if (error || !cs) return null;

      const [milestonesRes, specsRes, termsRes, sectionsRes, pointsRes] = await Promise.all([
        supabase
          .from('payment_milestones')
          .select('*')
          .eq('company_settings_id', cs.id)
          .order('sort_order'),
        supabase
          .from('material_specifications')
          .select('*')
          .eq('company_settings_id', cs.id)
          .order('sort_order'),
        supabase
          .from('terms_and_conditions')
          .select('*')
          .eq('company_settings_id', cs.id)
          .eq('is_active', true)
          .order('sort_order'),
        supabase
          .from('custom_document_sections')
          .select('*')
          .eq('company_settings_id', cs.id)
          .order('sort_order'),
        supabase.from('custom_section_points').select('*').order('sort_order'),
      ]);

      const pointsBySection = new Map<string, string[]>();
      (pointsRes.data || []).forEach((pt) => {
        const arr = pointsBySection.get(pt.section_id) || [];
        arr.push(pt.point_text);
        pointsBySection.set(pt.section_id, arr);
      });

      return {
        companyName: cs.company_name,
        tagline: cs.tagline,
        phone: cs.phone,
        email: cs.email,
        website: cs.website,
        addressLine1: cs.address_line1,
        addressLine2: cs.address_line2,
        city: cs.city,
        state: cs.state,
        pincode: cs.pincode,
        gstin: cs.gstin,
        pan: cs.pan,
        defaultValidityDays: cs.default_validity_days,
        defaultGstPercent: Number(cs.default_gst_percent),
        enableGstByDefault: cs.enable_gst_by_default,
        paymentMilestones: (milestonesRes.data || []).map((m) => ({
          percentage: Number(m.percentage),
          stage: m.stage,
        })),
        materialSpecifications: (specsRes.data || []).map((ms) => ({
          description: ms.description,
          spec: ms.spec,
          brand: ms.brand,
        })),
        termsAndConditions: (termsRes.data || []).map((t) => t.clause_text),
        sections: (sectionsRes.data || []).map((sec) => ({
          title: sec.title,
          points: pointsBySection.get(sec.id) || [],
        })),
      };
    } catch (e) {
      console.warn('Supabase: unable to fetch settings:', e);
      return null;
    }
  },

  async saveSettings(settings: CompanySettings): Promise<boolean> {
    if (!supabase) return false;
    try {
      const { data: cs, error } = await supabase
        .from('company_settings')
        .upsert(
          {
            settings_key: 'company',
            company_name: settings.companyName,
            tagline: settings.tagline,
            phone: settings.phone,
            email: settings.email,
            website: settings.website,
            address_line1: settings.addressLine1,
            address_line2: settings.addressLine2,
            city: settings.city,
            state: settings.state,
            pincode: settings.pincode,
            gstin: settings.gstin,
            pan: settings.pan,
            default_validity_days: Number(settings.defaultValidityDays) || 15,
            default_gst_percent: Number(settings.defaultGstPercent) || 18,
            enable_gst_by_default: Boolean(settings.enableGstByDefault),
          },
          { onConflict: 'settings_key' }
        )
        .select('id')
        .single();

      if (error || !cs) {
        console.warn('Supabase: error saving company_settings:', error?.message);
        return false;
      }

      // Replace child settings tables cleanly
      await Promise.all([
        supabase.from('payment_milestones').delete().eq('company_settings_id', cs.id),
        supabase.from('material_specifications').delete().eq('company_settings_id', cs.id),
        supabase.from('terms_and_conditions').delete().eq('company_settings_id', cs.id),
        supabase.from('custom_document_sections').delete().eq('company_settings_id', cs.id),
      ]);

      if (settings.paymentMilestones.length > 0) {
        await supabase.from('payment_milestones').insert(
          settings.paymentMilestones.map((m, idx) => ({
            company_settings_id: cs.id,
            percentage: Number(m.percentage) || 0,
            stage: m.stage,
            sort_order: idx + 1,
          }))
        );
      }

      if (settings.materialSpecifications.length > 0) {
        await supabase.from('material_specifications').insert(
          settings.materialSpecifications.map((row, idx) => ({
            company_settings_id: cs.id,
            description: row.description,
            spec: row.spec,
            brand: row.brand,
            sort_order: idx + 1,
          }))
        );
      }

      if (settings.termsAndConditions.length > 0) {
        await supabase.from('terms_and_conditions').insert(
          settings.termsAndConditions.map((clause, idx) => ({
            company_settings_id: cs.id,
            clause_text: clause,
            sort_order: idx + 1,
          }))
        );
      }

      if (settings.sections && settings.sections.length > 0) {
        for (let sIdx = 0; sIdx < settings.sections.length; sIdx++) {
          const sec = settings.sections[sIdx];
          const { data: createdSec } = await supabase
            .from('custom_document_sections')
            .insert({
              company_settings_id: cs.id,
              title: sec.title,
              sort_order: sIdx + 1,
            })
            .select('id')
            .single();

          if (createdSec && sec.points.length > 0) {
            await supabase.from('custom_section_points').insert(
              sec.points.map((pt, pIdx) => ({
                section_id: createdSec.id,
                point_text: pt,
                sort_order: pIdx + 1,
              }))
            );
          }
        }
      }

      return true;
    } catch (e) {
      console.warn('Supabase: network error saving settings:', e);
      return false;
    }
  },
};
