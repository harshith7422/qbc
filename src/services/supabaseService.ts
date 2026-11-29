import { supabase, isSupabaseConfigured } from '../lib/supabase';
import { Quotation } from '../types/quotation';
import { MasterPricingCatalog } from '../types/pricing';
import { CompanySettings } from '../types/settings';

export interface SupabaseSyncStatus {
  connected: boolean;
  message: string;
  tablesReady?: boolean;
}

export const supabaseService = {
  /**
   * Test basic connectivity to Supabase project
   */
  async testConnection(): Promise<SupabaseSyncStatus> {
    if (!isSupabaseConfigured) {
      return { connected: false, message: 'Supabase credentials not configured' };
    }

    try {
      // Test querying quotations table
      const { error } = await supabase.from('quotations').select('id').limit(1);

      if (error) {
        if (error.code === 'PGRST204' || error.message?.includes('does not exist')) {
          return {
            connected: true,
            tablesReady: false,
            message: 'Connected to Supabase, but database tables need to be created.',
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
        message: 'Connected & synchronized with Supabase',
      };
    } catch (e: any) {
      return {
        connected: false,
        message: e?.message || 'Failed to connect to Supabase',
      };
    }
  },

  /* ================= Quotations ================= */

  async fetchQuotations(): Promise<Quotation[] | null> {
    try {
      const { data, error } = await supabase
        .from('quotations')
        .select('*')
        .order('updated_at', { ascending: false });

      if (error || !data) {
        return null;
      }

      // Map rows back to Quotation objects
      return data.map((row) => (row.data ? row.data : row)) as Quotation[];
    } catch (e) {
      console.warn('Supabase: unable to fetch quotations:', e);
      return null;
    }
  },

  async upsertQuotation(quotation: Quotation): Promise<boolean> {
    try {
      const payload = {
        id: quotation.id,
        reference_number: quotation.referenceNumber,
        customer_name: quotation.customer.customerName,
        status: quotation.status,
        grand_total: quotation.summary.grandTotal,
        data: quotation,
        updated_at: new Date().toISOString(),
      };

      const { error } = await supabase.from('quotations').upsert(payload, { onConflict: 'id' });
      if (error) {
        console.warn('Supabase: error saving quotation:', error.message);
        return false;
      }
      return true;
    } catch (e) {
      console.warn('Supabase: network error saving quotation:', e);
      return false;
    }
  },

  async deleteQuotation(id: string): Promise<boolean> {
    try {
      const { error } = await supabase.from('quotations').delete().eq('id', id);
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

  /* ================= Pricing Catalog ================= */

  async fetchPricingCatalog(): Promise<MasterPricingCatalog | null> {
    try {
      const { data, error } = await supabase
        .from('pricing_catalog')
        .select('*')
        .eq('id', 'master')
        .single();

      if (error || !data) {
        return null;
      }

      return (data.data ? data.data : data) as MasterPricingCatalog;
    } catch (e) {
      console.warn('Supabase: unable to fetch pricing catalog:', e);
      return null;
    }
  },

  async savePricingCatalog(catalog: MasterPricingCatalog): Promise<boolean> {
    try {
      const payload = {
        id: 'master',
        data: catalog,
        updated_at: new Date().toISOString(),
      };

      const { error } = await supabase.from('pricing_catalog').upsert(payload, { onConflict: 'id' });
      if (error) {
        console.warn('Supabase: error saving pricing catalog:', error.message);
        return false;
      }
      return true;
    } catch (e) {
      console.warn('Supabase: network error saving catalog:', e);
      return false;
    }
  },

  /* ================= Company Settings ================= */

  async fetchSettings(): Promise<CompanySettings | null> {
    try {
      const { data, error } = await supabase
        .from('settings')
        .select('*')
        .eq('id', 'company')
        .single();

      if (error || !data) {
        return null;
      }

      return (data.data ? data.data : data) as CompanySettings;
    } catch (e) {
      console.warn('Supabase: unable to fetch settings:', e);
      return null;
    }
  },

  async saveSettings(settings: CompanySettings): Promise<boolean> {
    try {
      const payload = {
        id: 'company',
        data: settings,
        updated_at: new Date().toISOString(),
      };

      const { error } = await supabase.from('settings').upsert(payload, { onConflict: 'id' });
      if (error) {
        console.warn('Supabase: error saving settings:', error.message);
        return false;
      }
      return true;
    } catch (e) {
      console.warn('Supabase: network error saving settings:', e);
      return false;
    }
  },
};
