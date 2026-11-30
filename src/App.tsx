import React, { useState, useEffect, useCallback, lazy, Suspense } from 'react';
import { Session } from '@supabase/supabase-js';
import { Sidebar, NavTab } from './components/layout/Sidebar';
import { Header } from './components/layout/Header';
import { LoginPage } from './pages/LoginPage';
import { UserPortalPlaceholder } from './pages/UserPortalPlaceholder';

// Lazy-load heavy page components — each becomes its own code-split chunk
const Dashboard = lazy(() => import('./pages/Dashboard').then((m) => ({ default: m.Dashboard })));
const CreateQuotation = lazy(() => import('./pages/CreateQuotation').then((m) => ({ default: m.CreateQuotation })));
const QuotationHistory = lazy(() => import('./pages/QuotationHistory').then((m) => ({ default: m.QuotationHistory })));
const QuotationPreview = lazy(() => import('./pages/QuotationPreview').then((m) => ({ default: m.QuotationPreview })));
const MasterPricing = lazy(() => import('./pages/MasterPricing').then((m) => ({ default: m.MasterPricing })));
const Settings = lazy(() => import('./pages/Settings').then((m) => ({ default: m.Settings })));

const PageLoader: React.FC = () => (
  <div className="flex items-center justify-center h-64">
    <div className="w-8 h-8 border-4 border-brand-900 border-t-transparent rounded-full animate-spin" />
  </div>
);

import { authService, UserProfile } from './services/authService';
import { pricingService } from './services/pricingService';
import { quotationService } from './services/quotationService';
import { settingsService } from './services/settingsService';
import { storageService } from './services/storageService';
import { supabaseService } from './services/supabaseService';

import { MasterPricingCatalog } from './types/pricing';
import { Quotation, QuotationStatus } from './types/quotation';
import { CompanySettings } from './types/settings';

export const App: React.FC = () => {
  // Auth & Role Guard State
  const [authLoading, setAuthLoading] = useState(true);
  const [session, setSession] = useState<Session | null>(null);
  const [profile, setProfile] = useState<UserProfile | null>(null);

  // Navigation State
  const [currentTab, setCurrentTab] = useState<NavTab>('dashboard');

  // Core Data States (local cache hydrated from Supabase when admin logs in)
  const [catalog, setCatalog] = useState<MasterPricingCatalog>(() => pricingService.getCatalog());
  const [quotations, setQuotations] = useState<Quotation[]>(() => quotationService.getQuotations());
  const [settings, setSettings] = useState<CompanySettings>(() => settingsService.getSettings());

  // Active Context States
  const [activeQuotation, setActiveQuotation] = useState<Quotation | null>(null);
  const [editingQuotation, setEditingQuotation] = useState<Quotation | null>(null);

  const loadProfileForSession = useCallback(async (activeSession: Session | null) => {
    if (!activeSession?.user) {
      setProfile(null);
      setAuthLoading(false);
      return;
    }

    const userProfile = await authService.fetchProfile(activeSession.user.id);
    setProfile(userProfile);
    setAuthLoading(false);
  }, []);

  // 1. Initialize Auth Session & Listen for Auth Changes
  useEffect(() => {
    let isMounted = true;

    authService.getSession().then((initialSession) => {
      if (!isMounted) return;
      setSession(initialSession);
      loadProfileForSession(initialSession);
    });

    const subscription = authService.onAuthStateChange((nextSession) => {
      if (!isMounted) return;
      setSession(nextSession);
      if (nextSession?.user) {
        setAuthLoading(true);
        loadProfileForSession(nextSession);
      } else {
        setProfile(null);
        setAuthLoading(false);
      }
    });

    return () => {
      isMounted = false;
      subscription.unsubscribe();
    };
  }, [loadProfileForSession]);

  // 2. Sync Normalized Supabase Tables when Authenticated Admin is Active
  useEffect(() => {
    if (!session || profile?.role !== 'admin' || !profile.is_active) return;

    let isMounted = true;
    const syncFromCloud = async () => {
      try {
        const [cloudQuotations, cloudCatalog, cloudSettings] = await Promise.all([
          supabaseService.fetchQuotations(),
          supabaseService.fetchPricingCatalog(),
          supabaseService.fetchSettings(),
        ]);

        if (!isMounted) return;

        if (cloudQuotations && cloudQuotations.length > 0) {
          setQuotations(cloudQuotations);
          storageService.set('QUOTATIONS', cloudQuotations);
        }
        if (cloudCatalog && cloudCatalog.rooms && cloudCatalog.rooms.length > 0) {
          setCatalog(cloudCatalog);
          storageService.set('PRICING', cloudCatalog);
        }
        if (cloudSettings) {
          setSettings(cloudSettings);
          storageService.set('SETTINGS', cloudSettings);
        }
      } catch (err) {
        console.warn('Initial Supabase sync check:', err);
      }
    };

    syncFromCloud();

    return () => {
      isMounted = false;
    };
  }, [session, profile?.role, profile?.is_active]);

  const handleSignOut = async () => {
    await authService.signOut();
    setSession(null);
    setProfile(null);
  };

  // Auth Route Guards
  if (authLoading) {
    return (
      <div className="min-h-screen bg-stone-warm flex items-center justify-center">
        <PageLoader />
      </div>
    );
  }

  if (!session) {
    return (
      <LoginPage
        onLoginSuccess={() => {
          authService.getSession().then((s) => {
            setSession(s);
            loadProfileForSession(s);
          });
        }}
      />
    );
  }

  if (!profile) {
    return (
      <div className="min-h-screen bg-stone-warm flex items-center justify-center p-4">
        <div className="bg-white rounded-2xl border border-stone-border p-6 max-w-md w-full text-center space-y-4 shadow-card">
          <h2 className="text-lg font-bold font-serif text-brand-950">Profile Not Ready</h2>
          <p className="text-xs text-slate-600">
            Signed in as <strong>{session.user.email}</strong>, but your row in{' '}
            <code>public.profiles</code> was not found yet. Ensure migrations <code>001–007</code>{' '}
            have been executed in Supabase.
          </p>
          <div className="flex items-center justify-center gap-3">
            <button
              onClick={() => loadProfileForSession(session)}
              className="px-4 py-2 rounded-xl bg-brand-900 text-white text-xs font-semibold"
            >
              Retry
            </button>
            <button
              onClick={handleSignOut}
              className="px-4 py-2 rounded-xl border border-stone-border text-xs font-semibold text-slate-700"
            >
              Sign Out
            </button>
          </div>
        </div>
      </div>
    );
  }

  if (!profile.is_active) {
    return (
      <div className="min-h-screen bg-stone-warm flex items-center justify-center p-4">
        <div className="bg-white rounded-2xl border border-stone-border p-6 max-w-md w-full text-center space-y-4 shadow-card">
          <h2 className="text-lg font-bold font-serif text-rose-700">Account Inactive</h2>
          <p className="text-xs text-slate-600">
            Your account ({profile.email}) is currently disabled. Contact a BlueCraft administrator.
          </p>
          <button
            onClick={handleSignOut}
            className="px-4 py-2 rounded-xl bg-brand-900 text-white text-xs font-semibold"
          >
            Sign Out
          </button>
        </div>
      </div>
    );
  }

  // User Role -> Limited Client Portal Placeholder
  if (profile.role !== 'admin') {
    return <UserPortalPlaceholder profile={profile} onSignOut={handleSignOut} />;
  }

  // Admin Role -> Full Admin App Handlers
  const handleUpdateCatalog = (newCatalog: MasterPricingCatalog) => {
    pricingService.saveCatalog(newCatalog);
    setCatalog(newCatalog);
  };

  const handleResetCatalog = () => {
    const fresh = pricingService.resetToDefault();
    setCatalog(fresh);
  };

  const handleSaveQuotation = (quotation: Quotation) => {
    const saved = quotationService.saveQuotation(quotation);
    setQuotations(quotationService.getQuotations());
    setActiveQuotation(saved);
  };

  const handleUpdateQuotationStatus = (id: string, status: QuotationStatus) => {
    quotationService.updateStatus(id, status);
    setQuotations(quotationService.getQuotations());
  };

  const handleDuplicateQuotation = (id: string) => {
    const duplicated = quotationService.duplicateQuotation(id);
    if (duplicated) {
      setQuotations(quotationService.getQuotations());
      setEditingQuotation(duplicated);
      setCurrentTab('create');
    }
  };

  const handleDeleteQuotation = (id: string) => {
    quotationService.deleteQuotation(id);
    setQuotations(quotationService.getQuotations());
  };

  const handlePreviewQuotation = (quotation: Quotation) => {
    setActiveQuotation(quotation);
    setCurrentTab('preview');
  };

  const handleEditQuotation = (quotation: Quotation) => {
    setEditingQuotation(quotation);
    setCurrentTab('create');
  };

  const handleNewQuotation = () => {
    setEditingQuotation(null);
    setCurrentTab('create');
  };

  const handleSaveSettings = (newSettings: CompanySettings) => {
    settingsService.saveSettings(newSettings);
    setSettings(newSettings);
  };

  const handleResetAllData = () => {
    storageService.clearAll();
    setCatalog(pricingService.getCatalog());
    setQuotations(quotationService.getQuotations());
    setSettings(settingsService.getSettings());
    setEditingQuotation(null);
    setActiveQuotation(null);
    setCurrentTab('dashboard');
    alert('All data reset to studio defaults.');
  };

  const draftCount = quotations.filter((q) => q.status === 'draft').length;

  return (
    <div className="flex min-h-screen bg-stone-warm">
      {/* Sidebar Navigation */}
      <Sidebar
        currentTab={currentTab}
        onSelectTab={(tab) => {
          if (tab === 'create' && currentTab !== 'create') {
            setEditingQuotation(null);
          }
          setCurrentTab(tab);
        }}
        quotationCount={quotations.length}
        draftCount={draftCount}
        tagline={settings.tagline}
        userEmail={profile.email || session.user.email}
        onSignOut={handleSignOut}
      />

      {/* Main Content Area */}
      <div className="flex-1 flex flex-col min-w-0">
        <Header
          currentTab={currentTab}
          onNavigate={(tab) => {
            if (tab === 'create') setEditingQuotation(null);
            setCurrentTab(tab);
          }}
          globalBaseRate={catalog.globalBaseRate}
        />

        <main className="flex-1 p-4 sm:p-6 lg:p-8 overflow-y-auto">
          <Suspense fallback={<PageLoader />}>
            {currentTab === 'dashboard' && (
              <Dashboard
                quotations={quotations}
                catalog={catalog}
                onNavigateCreate={handleNewQuotation}
                onNavigateHistory={() => setCurrentTab('history')}
                onNavigatePricing={() => setCurrentTab('pricing')}
                onViewQuotation={(q) => handlePreviewQuotation(q)}
              />
            )}

            {currentTab === 'create' && (
              <CreateQuotation
                catalog={catalog}
                onSaveQuotation={handleSaveQuotation}
                onPreviewQuotation={handlePreviewQuotation}
                editingQuotation={editingQuotation}
                onCancelEdit={() => {
                  setEditingQuotation(null);
                  setCurrentTab('history');
                }}
                existingQuotationsCount={quotations.length}
              />
            )}

            {currentTab === 'history' && (
              <QuotationHistory
                quotations={quotations}
                onViewQuotation={handlePreviewQuotation}
                onEditQuotation={handleEditQuotation}
                onDuplicateQuotation={handleDuplicateQuotation}
                onDeleteQuotation={handleDeleteQuotation}
                onUpdateStatus={handleUpdateQuotationStatus}
                onNewQuotation={handleNewQuotation}
              />
            )}

            {currentTab === 'preview' && (
              <QuotationPreview
                quotation={activeQuotation || quotations[0]}
                settings={settings}
                onBackToEdit={() => {
                  if (activeQuotation) {
                    setEditingQuotation(activeQuotation);
                  }
                  setCurrentTab('create');
                }}
                onSaveQuotation={handleSaveQuotation}
                onGoToHistory={() => setCurrentTab('history')}
              />
            )}

            {currentTab === 'pricing' && (
              <MasterPricing
                catalog={catalog}
                onUpdateCatalog={handleUpdateCatalog}
                onResetCatalog={handleResetCatalog}
              />
            )}

            {currentTab === 'settings' && (
              <Settings
                settings={settings}
                onSaveSettings={handleSaveSettings}
                onResetSettings={() => setSettings(settingsService.resetToDefault())}
                onResetAllData={handleResetAllData}
              />
            )}
          </Suspense>
        </main>
      </div>
    </div>
  );
};
