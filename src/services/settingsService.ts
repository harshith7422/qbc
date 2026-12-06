import { CompanySettings } from '../types/settings';
import { DEFAULT_SETTINGS } from '../data/defaultSettings';
import { storageService } from './storageService';
import { supabaseService } from './supabaseService';

export const settingsService = {
  getSettings(): CompanySettings {
    const stored = storageService.get<CompanySettings | null>('SETTINGS', null);
    if (!stored) {
      return DEFAULT_SETTINGS;
    }
    return {
      ...DEFAULT_SETTINGS,
      ...stored,
      paymentMilestones: (stored.paymentMilestones && stored.paymentMilestones.length > 0)
        ? stored.paymentMilestones
        : DEFAULT_SETTINGS.paymentMilestones,
      materialSpecifications: (stored.materialSpecifications && stored.materialSpecifications.length > 0)
        ? stored.materialSpecifications
        : DEFAULT_SETTINGS.materialSpecifications,
      sections: stored.sections ?? DEFAULT_SETTINGS.sections,
    };
  },

  saveSettings(settings: CompanySettings): void {
    storageService.set('SETTINGS', settings);
    // Background cloud sync to Supabase
    supabaseService.saveSettings(settings).catch(() => {});
  },

  resetToDefault(): CompanySettings {
    storageService.set('SETTINGS', DEFAULT_SETTINGS);
    supabaseService.saveSettings(DEFAULT_SETTINGS).catch(() => {});
    return DEFAULT_SETTINGS;
  }
};
