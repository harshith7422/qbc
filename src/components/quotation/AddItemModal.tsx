import React, { useState, useEffect } from 'react';
import { RoomCatalog, CategoryItem, SubCategoryItem } from '../../types/pricing';
import { QuotationLineItem } from '../../types/quotation';
import { X, Plus, Calculator, Info, Sparkles } from 'lucide-react';
import { formatINR } from '../../utils/formatCurrency';
import { calculateBasePrice, generateId } from '../../utils/calculations';

interface AddItemModalProps {
  isOpen: boolean;
  onClose: () => void;
  roomCatalog: RoomCatalog | undefined;
  roomArea?: number;
  globalBaseRate: number;
  userRole?: 'admin' | 'user';
  onAddItem: (item: QuotationLineItem) => void;
}

export const AddItemModal: React.FC<AddItemModalProps> = ({
  isOpen,
  onClose,
  roomCatalog,
  roomArea,
  globalBaseRate,
  userRole = 'admin',
  onAddItem,
}) => {
  const categories = roomCatalog?.categories || [];

  const [selectedCatId, setSelectedCatId] = useState<string>('');
  const [selectedSubId, setSelectedSubId] = useState<string>('');
  const [height, setHeight] = useState<number | undefined>(6);
  const [width, setWidth] = useState<number | undefined>(5);
  const [itemArea, setItemArea] = useState<number>(30);
  const [finalPrice, setFinalPrice] = useState<number>(0);
  const [isFinalPriceManuallyChanged, setIsFinalPriceManuallyChanged] = useState<boolean>(false);
  const [notes, setNotes] = useState<string>('');

  // Set initial selected category & subcategory when modal opens or roomCatalog changes
  useEffect(() => {
    if (categories.length > 0) {
      const firstCat = categories[0];
      setSelectedCatId(firstCat.id);
      if (firstCat.subCategories.length > 0) {
        setSelectedSubId(firstCat.subCategories[0].id);
      }
    }
    if (isOpen) {
      setHeight(6);
      setWidth(5);
      setItemArea(30);
      setIsFinalPriceManuallyChanged(false);
    }
  }, [isOpen, roomCatalog]);

  const handleHeightChange = (newH: number | undefined) => {
    setHeight(newH);
    if (newH !== undefined && width !== undefined && newH > 0 && width > 0) {
      setItemArea(Math.round(newH * width * 100) / 100);
      setIsFinalPriceManuallyChanged(false);
    }
  };

  const handleWidthChange = (newW: number | undefined) => {
    setWidth(newW);
    if (height !== undefined && newW !== undefined && height > 0 && newW > 0) {
      setItemArea(Math.round(height * newW * 100) / 100);
      setIsFinalPriceManuallyChanged(false);
    }
  };

  const handleAreaChange = (newArea: number) => {
    setItemArea(newArea);
    setIsFinalPriceManuallyChanged(false);
  };

  const currentCategory: CategoryItem | undefined = categories.find((c) => c.id === selectedCatId);
  const currentSubCategory: SubCategoryItem | undefined = currentCategory?.subCategories.find(
    (s) => s.id === selectedSubId
  );

  // When category changes, reset subcategory
  const handleCategoryChange = (catId: string) => {
    setSelectedCatId(catId);
    const cat = categories.find((c) => c.id === catId);
    if (cat && cat.subCategories.length > 0) {
      setSelectedSubId(cat.subCategories[0].id);
    } else {
      setSelectedSubId('');
    }
    setIsFinalPriceManuallyChanged(false);
  };

  // Selling rate from catalog & internal base rate (admin only)
  const effectiveSellingRate = currentSubCategory?.rate || 0;
  const effectiveBaseRate =
    userRole === 'admin'
      ? (currentSubCategory?.baseRate ?? (globalBaseRate || effectiveSellingRate))
      : 0;

  const calculatedBasePrice =
    userRole === 'admin' ? calculateBasePrice(effectiveBaseRate, itemArea) : 0;
  const calculatedSellingPrice = calculateBasePrice(effectiveSellingRate, itemArea);

  // Auto-sync final price if not manually overridden (or always for staff user)
  useEffect(() => {
    if (userRole !== 'admin' || !isFinalPriceManuallyChanged) {
      setFinalPrice(calculatedSellingPrice);
    }
  }, [calculatedSellingPrice, isFinalPriceManuallyChanged, userRole]);

  if (!isOpen || !roomCatalog) return null;

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!currentCategory || !currentSubCategory) {
      alert('Please select a category and finish.');
      return;
    }

    const newItem: QuotationLineItem = {
      id: generateId('item'),
      categoryId: currentCategory.id,
      categoryName: currentCategory.name,
      subCategoryId: currentSubCategory.id,
      subCategoryName: currentSubCategory.name,
      pricingType: currentSubCategory.pricingType || 'fixed',
      ratePerSqFt: effectiveBaseRate,
      sellingRatePerSqFt: effectiveSellingRate,
      height: height,
      width: width,
      area: itemArea,
      basePrice: calculatedBasePrice,
      finalPrice:
        userRole === 'admin'
          ? Number(finalPrice) || calculatedSellingPrice
          : calculatedSellingPrice,
      notes: notes.trim() || currentSubCategory.description || undefined,
      description: currentSubCategory.description || notes.trim() || undefined,
    };

    onAddItem(newItem);
    setNotes('');
    onClose();
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/50 backdrop-blur-sm animate-fadeIn">
      <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-modal border border-stone-border">
        {/* Header */}
        <div className="flex items-center justify-between pb-4 border-b border-stone-border/80">
          <div>
            <div className="flex items-center gap-2">
              <Sparkles className="w-4 h-4 text-accent-gold" />
              <h3 className="text-lg font-bold font-serif text-brand-950">
                Add Material to {roomCatalog.name}
              </h3>
            </div>
            <p className="text-xs text-slate-500 mt-0.5">
              Select category & finish from active pricing catalog.
            </p>
          </div>
          <button
            onClick={onClose}
            className="p-2 rounded-lg text-slate-400 hover:text-slate-600 hover:bg-stone-100 transition"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="mt-5 space-y-4">
          {/* Category Dropdown */}
          <div>
            <label className="block text-xs font-bold text-slate-700 uppercase tracking-wide mb-1.5">
              Select Category
            </label>
            <select
              value={selectedCatId}
              onChange={(e) => handleCategoryChange(e.target.value)}
              className="w-full px-3.5 py-2.5 rounded-xl border border-stone-border bg-stone-warm/50 text-sm font-semibold text-brand-950 focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-900/20 focus:border-brand-900"
            >
              {categories.map((c) => (
                <option key={c.id} value={c.id}>
                  {c.name}
                </option>
              ))}
            </select>
          </div>

          {/* Subcategory / Finish Dropdown */}
          <div>
            <label className="block text-xs font-bold text-slate-700 uppercase tracking-wide mb-1.5">
              Subcategory / Finish
            </label>
            <select
              value={selectedSubId}
              onChange={(e) => {
                setSelectedSubId(e.target.value);
                setIsFinalPriceManuallyChanged(false);
              }}
              className="w-full px-3.5 py-2.5 rounded-xl border border-stone-border bg-stone-warm/50 text-sm font-semibold text-brand-950 focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-900/20 focus:border-brand-900"
            >
              {currentCategory?.subCategories.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name} (₹{s.rate}/sq.ft)
                </option>
              ))}
            </select>
            {currentSubCategory?.description && (
              <p className="text-[11px] text-slate-500 mt-1 italic">
                {currentSubCategory.description}
              </p>
            )}
          </div>

          {/* Dimensions (H × W Ratio) & Applicable Area Row */}
          <div className="p-3.5 rounded-xl bg-stone-50 border border-stone-200 space-y-3">
            <div>
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wide mb-1.5">
                Dimensions (Height × Width Ratio)
              </label>
              <div className="grid grid-cols-2 gap-2.5">
                <div>
                  <div className="flex items-center justify-between text-[11px] text-slate-500 mb-1">
                    <span className="font-semibold">Height (H)</span>
                    <span className="text-slate-400 text-[10px]">ft</span>
                  </div>
                  <input
                    type="number"
                    min="0.1"
                    step="0.5"
                    placeholder="e.g. 6"
                    value={height ?? ''}
                    onChange={(e) => handleHeightChange(e.target.value === '' ? undefined : Number(e.target.value))}
                    className="w-full px-3 py-1.5 rounded-lg border border-stone-border bg-white text-sm font-bold font-mono text-brand-950 focus:outline-none focus:ring-1 focus:ring-brand-900"
                  />
                </div>
                <div>
                  <div className="flex items-center justify-between text-[11px] text-slate-500 mb-1">
                    <span className="font-semibold">Width (W)</span>
                    <span className="text-slate-400 text-[10px]">ft</span>
                  </div>
                  <input
                    type="number"
                    min="0.1"
                    step="0.5"
                    placeholder="e.g. 5"
                    value={width ?? ''}
                    onChange={(e) => handleWidthChange(e.target.value === '' ? undefined : Number(e.target.value))}
                    className="w-full px-3 py-1.5 rounded-lg border border-stone-border bg-white text-sm font-bold font-mono text-brand-950 focus:outline-none focus:ring-1 focus:ring-brand-900"
                  />
                </div>
              </div>
            </div>

            <div className="grid grid-cols-2 gap-3 pt-2.5 border-t border-stone-200">
              <div>
                <label className="block text-xs font-bold text-slate-700 uppercase tracking-wide mb-1">
                  Total Area (Sq.Ft)
                </label>
                <div className="relative">
                  <input
                    type="number"
                    min="0.1"
                    step="0.5"
                    value={itemArea}
                    onChange={(e) => handleAreaChange(Math.max(0.1, Number(e.target.value)))}
                    className="w-full pl-3 pr-11 py-1.5 rounded-lg border border-stone-border bg-white text-sm font-bold font-mono text-brand-950 focus:outline-none focus:ring-1 focus:ring-brand-900"
                  />
                  <span className="absolute right-2.5 top-1/2 -translate-y-1/2 text-[11px] text-slate-400 font-medium">
                    sq.ft
                  </span>
                </div>
                {height && width ? (
                  <span className="text-[10px] text-emerald-700 font-medium block mt-1">
                    {height} ft × {width} ft = {Math.round(height * width * 100) / 100} sq.ft
                  </span>
                ) : (
                  <span className="text-[10px] text-slate-400 block mt-1">
                    Calculated from H × W (or type directly)
                  </span>
                )}
              </div>

              {userRole === 'admin' ? (
                <div>
                  <label className="block text-xs font-bold text-slate-500 uppercase tracking-wide mb-1 flex items-center gap-1">
                    <Calculator className="w-3 h-3 text-accent-gold" />
                    Base Price (Internal)
                  </label>
                  <div className="px-3 py-1.5 rounded-lg bg-stone-200/60 font-mono font-bold text-slate-700 text-sm">
                    {formatINR(calculatedBasePrice)}
                  </div>
                  <span className="text-[10px] text-slate-500 block mt-1">
                    {formatINR(effectiveBaseRate)} × {itemArea} sq.ft
                  </span>
                </div>
              ) : (
                <div>
                  <label className="block text-xs font-bold text-slate-500 uppercase tracking-wide mb-1 flex items-center gap-1">
                    <Calculator className="w-3 h-3 text-accent-gold" />
                    Selling Rate
                  </label>
                  <div className="px-3 py-1.5 rounded-lg bg-stone-200/60 font-mono font-bold text-slate-700 text-sm">
                    {formatINR(effectiveSellingRate)}/sq.ft
                  </div>
                  <span className="text-[10px] text-slate-500 block mt-1">
                    {formatINR(effectiveSellingRate)} × {itemArea} sq.ft
                  </span>
                </div>
              )}
            </div>
          </div>

          {/* Column 4: Final Quoted Price */}
          <div>
            <div className="flex items-center justify-between mb-1.5">
              <label className="text-xs font-bold text-brand-950 uppercase tracking-wide">
                Final Quoted Price (₹) <span className="text-rose-500">*</span>
              </label>
              <span className="text-[11px] text-emerald-700 font-medium">
                {userRole === 'admin' ? 'Customer Facing Amount' : 'Auto-Calculated from Catalog'}
              </span>
            </div>
            <div className="relative">
              <span className="absolute left-3.5 top-1/2 -translate-y-1/2 text-slate-500 font-bold text-sm">
                ₹
              </span>
              <input
                type="number"
                min="0"
                step="500"
                value={finalPrice}
                readOnly={userRole !== 'admin'}
                onChange={(e) => {
                  if (userRole !== 'admin') return;
                  setFinalPrice(Number(e.target.value));
                  setIsFinalPriceManuallyChanged(true);
                }}
                required
                className={`w-full pl-8 pr-3.5 py-2.5 rounded-xl border border-brand-800 text-base font-bold font-mono text-brand-950 focus:outline-none ${
                  userRole === 'admin'
                    ? 'bg-amber-50/40 focus:bg-white focus:ring-2 focus:ring-brand-900'
                    : 'bg-stone-100 cursor-not-allowed'
                }`}
              />
            </div>
            <p className="text-[11px] text-slate-500 mt-1 flex items-center gap-1.5">
              <Info className="w-3.5 h-3.5 text-accent-gold shrink-0" />
              <span>
                {userRole === 'admin'
                  ? `Catalog selling price: ₹${calculatedSellingPrice.toLocaleString('en-IN')}. Adjust for custom labour, hardware, or markup.`
                  : 'Calculated automatically from active studio catalog rates.'}
              </span>
            </p>
          </div>

          {/* Item Notes */}
          <div>
            <label className="block text-xs font-bold text-slate-700 uppercase tracking-wide mb-1.5">
              Item Notes / Hardware Specs <span className="text-slate-400 font-normal">(Optional)</span>
            </label>
            <input
              type="text"
              placeholder="e.g. Hettich soft-close hinges, bevelled profile handle"
              value={notes}
              onChange={(e) => setNotes(e.target.value)}
              className="w-full px-3.5 py-2 rounded-xl border border-stone-border bg-stone-warm/50 text-xs font-normal text-slate-800 focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-900/20 focus:border-brand-900"
            />
          </div>

          {/* Action buttons */}
          <div className="pt-4 border-t border-stone-border/80 flex items-center justify-end gap-3">
            <button
              type="button"
              onClick={onClose}
              className="px-4 py-2.5 rounded-xl text-xs font-semibold text-slate-600 hover:bg-stone-100 transition"
            >
              Cancel
            </button>
            <button
              type="submit"
              className="flex items-center gap-2 px-5 py-2.5 rounded-xl bg-brand-900 hover:bg-brand-800 text-white text-xs font-semibold shadow-sm transition"
            >
              <Plus className="w-4 h-4 text-accent-gold" />
              <span>Add to Room Quote</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
};
