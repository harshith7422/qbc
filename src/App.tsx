import React, { useState, useEffect, useCallback, useRef, lazy, Suspense } from 'react';
import { AuthChangeEvent, Session } from '@supabase/supabase-js';
import { Sidebar, NavTab } from './components/layout/Sidebar';
import { Header } from './components/layout/Header';
import { LoginPage } from './pages/LoginPage';

// Lazy-load heavy page components — each becomes its own code-split chunk
const Dashboard = lazy(() => import('./pages/Dashboard').then((m) => ({ default: m.Dashboard })));
const CreateQuotation = lazy(() =>
  import('./pages/CreateQuotation').then((m) => ({ default: m.CreateQuotation }))
);
const QuotationHistory = lazy(() =>
  import('./pages/QuotationHistory').then((m) => ({ default: m.QuotationHistory }))
);
const QuotationPreview = lazy(() =>
  import('./pages/QuotationPreview').then((m) => ({ default: m.QuotationPreview }))
);
const MasterPricing = lazy(() =>
  import('./pages/MasterPricing').then((m) => ({ default: m.MasterPricing }))
);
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
import { supabaseService, AdminUserQuotationStat } from './services/supabaseService';

import { MasterPricingCatalog } from './types/pricing';
import { Quotation, QuotationStatus } from './types/quotation';
import { CompanySettings } from './types/settings';

export const App: React.FC = () => {
  // Auth & Role Guard State
  const [authLoading, setAuthLoading] = useState(true);
  const [session, setSession] = useState<Session | null>(null);
  const [profile, setProfile] = useState<UserProfile | null>(null);
  const activeUserIdRef = useRef<string | null>(null);
  const initialAuthResolvedRef = useRef<boolean>(false);
  const lastSyncedProfileKeyRef = useRef<string | null>(null);

  // Navigation State
  const [currentTab, setCurrentTab] = useState<NavTab>('dashboard');

  // Core Data States
  const [catalog, setCatalog] = useState<MasterPricingCatalog>(() => pricingService.getCatalog());
  const [quotations, setQuotations] = useState<Quotation[]>(() => quotationService.getQuotations());
  const [settings, setSettings] = useState<CompanySettings>(() => settingsService.getSettings());
  const [adminUserStats, setAdminUserStats] = useState<AdminUserQuotationStat[]>([]);

  // Active Context States
  const [activeQuotation, setActiveQuotation] = useState<Quotation | null>(null);
  const [editingQuotation, setEditingQuotation] = useState<Quotation | null>(null);

  const loadProfileForSession = useCallback(async (activeSession: Session | null) => {
    const nextUserId = activeSession?.user?.id ?? null;

    if (!nextUserId) {
      activeUserIdRef.current = null;
      lastSyncedProfileKeyRef.current = null;
      setProfile(null);
      setAuthLoading(false);
      initialAuthResolvedRef.current = true;
      return;
    }

    activeUserIdRef.current = nextUserId;
    const userProfile = await authService.fetchProfile(nextUserId);
    setProfile(userProfile);
    if (userProfile && userProfile.role !== 'admin') {
      setCurrentTab((prev) =>
        prev === 'dashboard' || prev === 'pricing' || prev === 'settings' ? 'create' : prev
      );
    }
    setAuthLoading(false);
    initialAuthResolvedRef.current = true;
  }, []);

  // 1. Initialize Auth Session & Listen for Auth Changes
  useEffect(() => {
    let isMounted = true;

    authService.getSession().then((initialSession) => {
      if (!isMounted) return;
      const initialUserId = initialSession?.user?.id ?? null;
      if (initialUserId && initialUserId === activeUserIdRef.current) return;
      setSession(initialSession);
      loadProfileForSession(initialSession);
    });

    const subscription = authService.onAuthStateChange(
      (event: AuthChangeEvent, nextSession: Session | null) => {
        if (!isMounted) return;

        // Never reload profile or remount UI on background token refresh
        if (event === 'TOKEN_REFRESHED') {
          return;
        }

        if (event === 'SIGNED_OUT') {
          activeUserIdRef.current = null;
          lastSyncedProfileKeyRef.current = null;
          setSession(null);
          setProfile(null);
          setActiveQuotation(null);
          setEditingQuotation(null);
          setAuthLoading(false);
          return;
        }

        const nextUserId = nextSession?.user?.id ?? null;

        // Treat repeat SIGNED_IN / INITIAL_SESSION events for the same user (e.g. tab focus) as no-ops
        if (nextUserId && nextUserId === activeUserIdRef.current) {
          return;
        }

        // Only show full-screen loader during initial boot, never on subsequent auth events
        if (!initialAuthResolvedRef.current) {
          setAuthLoading(true);
        }

        setSession(nextSession);
        loadProfileForSession(nextSession);
      }
    );

    return () => {
      isMounted = false;
      subscription.unsubscribe();
    };
  }, [loadProfileForSession]);

  // 2. Sync Supabase Data according to Authenticated Role (primitive deps only)
  const sessionUserId = session?.user?.id ?? null;
  const profileId = profile?.id ?? null;
  const profileRole = profile?.role ?? null;
  const profileIsActive = profile?.is_active ?? false;

  useEffect(() => {
    if (!sessionUserId || !profileId || !profileRole || !profileIsActive) return;

    const syncKey = `${sessionUserId}:${profileId}:${profileRole}:${profileIsActive}`;
    if (lastSyncedProfileKeyRef.current === syncKey) return;
    lastSyncedProfileKeyRef.current = syncKey;

    let isMounted = true;

    const syncAdmin = async () => {
      try {
        const [cloudQuotations, cloudCatalog, cloudSettings, stats] = await Promise.all([
          supabaseService.fetchQuotations(),
          supabaseService.fetchPricingCatalog(),
          supabaseService.fetchSettings(),
          supabaseService.fetchAdminUserStats(),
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
        setAdminUserStats(stats);
      } catch (err) {
        console.warn('Admin Supabase sync check:', err);
      }
    };

    const syncStaffUser = async () => {
      try {
        const [userQuotations, userCatalog, cloudSettings] = await Promise.all([
          supabaseService.fetchUserQuotations(),
          supabaseService.fetchUserCatalog(),
          supabaseService.fetchSettings(),
        ]);

        if (!isMounted) return;

        // Staff users only ever see their own real DB quotations (never mock data)
        const ownQuotes = userQuotations || [];
        setQuotations(ownQuotes);
        storageService.set('QUOTATIONS', ownQuotes);

        if (userCatalog && userCatalog.rooms.length > 0) {
          setCatalog(userCatalog);
          storageService.set('PRICING', userCatalog);
        }
        if (cloudSettings) {
          setSettings(cloudSettings);
          storageService.set('SETTINGS', cloudSettings);
        }
      } catch (err) {
        console.warn('Staff user Supabase sync check:', err);
      }
    };

    if (profileRole === 'admin') {
      syncAdmin();
    } else {
      syncStaffUser();
    }

    return () => {
      isMounted = false;
    };
  }, [sessionUserId, profileId, profileRole, profileIsActive]);

  const handleSignOut = async () => {
    await authService.signOut();
    activeUserIdRef.current = null;
    lastSyncedProfileKeyRef.current = null;
    setSession(null);
    setProfile(null);
    setActiveQuotation(null);
    setEditingQuotation(null);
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
            const nextUserId = s?.user?.id ?? null;
            if (nextUserId && nextUserId === activeUserIdRef.current) return;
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
            <code>public.profiles</code> was not found yet. Ensure migrations{' '}
            <code>001–009</code> have been executed in Supabase.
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
          <h2 className="text-lg font-bold font-serif text-amber-800">
            Account Waiting for Admin Approval
          </h2>
          <p className="text-xs text-slate-600">
            Your account (<strong>{profile.email}</strong>) is pending administrator approval or has been deactivated. Once an admin activates your account in Studio Settings, sign in again to continue.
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

  const isAdmin = profile.role === 'admin';

  // Enforce role-restricted navigation tabs
  const effectiveTab: NavTab =
    !isAdmin && (currentTab === 'dashboard' || currentTab === 'pricing' || currentTab === 'settings')
      ? 'create'
      : currentTab;

  // Sync catalog updates (Admin only)
  const handleUpdateCatalog = (newCatalog: MasterPricingCatalog) => {
    if (!isAdmin) return;
    pricingService.saveCatalog(newCatalog);
    setCatalog(newCatalog);
  };

  const handleResetCatalog = () => {
    if (!isAdmin) return;
    const fresh = pricingService.resetToDefault();
    setCatalog(fresh);
  };

  // Sync quotation updates
  const handleSaveQuotation = (quotation: Quotation) => {
    const creatorLabel =
      quotation.createdByName ||
      profile.full_name?.trim() ||
      profile.email ||
      'Studio Staff';
    const withCreator: Quotation = {
      ...quotation,
      createdBy: quotation.createdBy || profile.id,
      createdByName: creatorLabel,
    };

    const saved = quotationService.saveQuotation(
      withCreator,
      profile.role,
      (authoritative) => {
        setQuotations(quotationService.getQuotations());
        setActiveQuotation((prev) =>
          prev && (prev.id === withCreator.id || prev.id === authoritative.id)
            ? authoritative
            : prev
        );
      }
    );
    setQuotations(quotationService.getQuotations());
    setActiveQuotation(saved);
  };

  const handleUpdateQuotationStatus = (id: string, status: QuotationStatus) => {
    quotationService.updateStatus(id, status, profile.role, (errMsg) => {
      alert(errMsg);
      const refreshPromise =
        profile.role === 'admin'
          ? supabaseService.fetchQuotations()
          : supabaseService.fetchUserQuotations();
      refreshPromise.then((rows) => {
        if (rows) {
          setQuotations(rows);
          storageService.set('QUOTATIONS', rows);
          setActiveQuotation((prev) =>
            prev ? rows.find((r) => r.id === prev.id) || prev : prev
          );
        }
      });
    });
    setQuotations(quotationService.getQuotations());
    setActiveQuotation((prev) => (prev && prev.id === id ? { ...prev, status } : prev));
  };

  const handleDuplicateQuotation = (id: string) => {
    const duplicated = quotationService.duplicateQuotation(id, profile.role);
    if (duplicated) {
      setQuotations(quotationService.getQuotations());
      setEditingQuotation(duplicated);
      setCurrentTab('create');
    }
  };

  const handleDeleteQuotation = (id: string) => {
    if (!isAdmin) return;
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
    if (!isAdmin) return;
    settingsService.saveSettings(newSettings);
    setSettings(newSettings);
  };

  const handleResetAllData = () => {
    if (!isAdmin) return;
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
        currentTab={effectiveTab}
        onSelectTab={(tab) => {
          if (!isAdmin && (tab === 'dashboard' || tab === 'pricing' || tab === 'settings')) return;
          if (tab === 'create' && effectiveTab !== 'create') {
            setEditingQuotation(null);
          }
          setCurrentTab(tab);
        }}
        quotationCount={quotations.length}
        draftCount={draftCount}
        tagline={settings.tagline}
        userRole={profile.role}
        userEmail={profile.email || session.user.email}
        onSignOut={handleSignOut}
      />

      {/* Main Content Area */}
      <div className="flex-1 flex flex-col min-w-0">
        <Header
          currentTab={effectiveTab}
          onNavigate={(tab) => {
            if (!isAdmin && (tab === 'dashboard' || tab === 'pricing' || tab === 'settings')) return;
            if (tab === 'create') setEditingQuotation(null);
            setCurrentTab(tab);
          }}
          globalBaseRate={catalog.globalBaseRate}
          userRole={profile.role}
        />

        <main className="flex-1 p-4 sm:p-6 lg:p-8 overflow-y-auto">
          <Suspense fallback={<PageLoader />}>
            {isAdmin && effectiveTab === 'dashboard' && (
              <Dashboard
                quotations={quotations}
                catalog={catalog}
                userStats={adminUserStats}
                onNavigateCreate={handleNewQuotation}
                onNavigateHistory={() => setCurrentTab('history')}
                onNavigatePricing={() => setCurrentTab('pricing')}
                onViewQuotation={(q) => handlePreviewQuotation(q)}
              />
            )}

            {effectiveTab === 'create' && (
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
                userRole={profile.role}
                maxUserDiscountPercent={settings.maxUserDiscountPercent ?? 10}
                defaultGstPercent={settings.defaultGstPercent ?? 18}
              />
            )}

            {effectiveTab === 'history' && (
              <QuotationHistory
                quotations={quotations}
                userRole={profile.role}
                onViewQuotation={handlePreviewQuotation}
                onEditQuotation={handleEditQuotation}
                onDuplicateQuotation={handleDuplicateQuotation}
                onDeleteQuotation={handleDeleteQuotation}
                onUpdateStatus={handleUpdateQuotationStatus}
                onNewQuotation={handleNewQuotation}
              />
            )}

            {effectiveTab === 'preview' && (activeQuotation || quotations[0]) && (
              <QuotationPreview
                quotation={activeQuotation || quotations[0]}
                settings={settings}
                userRole={profile.role}
                onBackToEdit={() => {
                  if (activeQuotation) {
                    setEditingQuotation(activeQuotation);
                  }
                  setCurrentTab('create');
                }}
                onSaveQuotation={handleSaveQuotation}
                onUpdateStatus={handleUpdateQuotationStatus}
                onGoToHistory={() => setCurrentTab('history')}
              />
            )}

            {isAdmin && effectiveTab === 'pricing' && (
              <MasterPricing
                catalog={catalog}
                onUpdateCatalog={handleUpdateCatalog}
                onResetCatalog={handleResetCatalog}
              />
            )}

            {isAdmin && effectiveTab === 'settings' && (
              <Settings
                settings={settings}
                currentUserId={profile.id}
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
