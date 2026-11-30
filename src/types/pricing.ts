export type PricingType = 'fixed' | 'variable';

export interface SubCategoryItem {
  id: string;
  name: string; // e.g. Acrylic, Laminate, PU Finish, Granite / Quartz
  pricingType?: PricingType;
  rate: number; // Selling rate per sq.ft
  baseRate?: number; // Optional internal unit cost per sq.ft (admin only)
  description?: string;
}

export interface CategoryItem {
  id: string;
  name: string; // e.g. Base Cabinet, Wall Cabinet, Countertop
  subCategories: SubCategoryItem[];
}

export interface RoomCatalog {
  id: string;
  name: string; // e.g. Kitchen, Bedroom, Living Room, Bathroom, Wardrobe
  isCustom?: boolean;
  categories: CategoryItem[];
}

export interface MasterPricingCatalog {
  globalBaseRate: number; // e.g. 1500 (internal admin benchmark)
  defaultSellingRate?: number; // fallback selling rate for variable finishes
  rooms: RoomCatalog[];
  lastUpdated: string;
}
