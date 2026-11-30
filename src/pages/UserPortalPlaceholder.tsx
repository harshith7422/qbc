import React, { useEffect, useState } from 'react';
import { Logo } from '../components/common/Logo';
import { UserProfile } from '../services/authService';
import { supabaseService, CustomerSafeQuotation } from '../services/supabaseService';
import { formatINR } from '../utils/formatCurrency';
import { LogOut, FileText, CheckCircle2, XCircle, Clock, Building, MapPin } from 'lucide-react';

interface UserPortalPlaceholderProps {
  profile: UserProfile;
  onSignOut: () => void;
}

export const UserPortalPlaceholder: React.FC<UserPortalPlaceholderProps> = ({
  profile,
  onSignOut,
}) => {
  const [quotations, setQuotations] = useState<CustomerSafeQuotation[]>([]);
  const [loading, setLoading] = useState(true);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  const loadQuotations = async () => {
    setLoading(true);
    const data = await supabaseService.fetchCustomerSafeQuotations();
    setQuotations(data);
    setLoading(false);
  };

  useEffect(() => {
    loadQuotations();
  }, []);

  const handleDecision = async (id: string, decision: 'accepted' | 'rejected') => {
    setBusyId(id);
    setFeedback(null);
    const ok = await supabaseService.respondToQuotation(id, decision);
    if (ok) {
      setFeedback(`Proposal marked as ${decision}.`);
      await loadQuotations();
    } else {
      setFeedback('Unable to update proposal status. Please try again.');
    }
    setBusyId(null);
  };

  return (
    <div className="min-h-screen bg-stone-warm flex flex-col">
      <header className="bg-white border-b border-stone-border/80 px-6 py-4 flex items-center justify-between">
        <Logo size="sm" variant="dark" tagline="Client Proposal Portal" />
        <div className="flex items-center gap-4">
          <div className="text-right">
            <div className="text-xs font-bold text-brand-950">
              {profile.full_name || profile.email}
            </div>
            <div className="text-[10px] uppercase tracking-wider text-slate-500">
              Client Account
            </div>
          </div>
          <button
            onClick={onSignOut}
            className="flex items-center gap-1.5 px-3 py-2 rounded-xl border border-stone-border bg-stone-50 hover:bg-stone-100 text-xs font-semibold text-slate-700 transition"
          >
            <LogOut className="w-3.5 h-3.5" />
            <span>Sign Out</span>
          </button>
        </div>
      </header>

      <main className="flex-1 max-w-4xl w-full mx-auto p-6 space-y-6">
        <div className="p-5 rounded-2xl bg-gradient-to-r from-brand-950 via-brand-900 to-brand-800 text-white shadow-card">
          <div className="text-[10px] font-bold uppercase tracking-widest text-accent-gold">
            Client Portal Preview
          </div>
          <h1 className="text-xl font-bold font-serif mt-1">
            Your Interior Proposals
          </h1>
          <p className="text-xs text-slate-300 mt-1">
            Review quotations shared with your account and confirm or decline open proposals.
          </p>
        </div>

        {feedback && (
          <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-800 font-medium">
            {feedback}
          </div>
        )}

        {loading ? (
          <div className="bg-white rounded-2xl border border-stone-border p-10 text-center text-xs text-slate-500">
            Loading your quotations...
          </div>
        ) : quotations.length === 0 ? (
          <div className="bg-white rounded-2xl border border-stone-border p-10 text-center space-y-2">
            <FileText className="w-8 h-8 text-slate-300 mx-auto" />
            <div className="text-sm font-bold text-brand-950">No proposals shared yet</div>
            <p className="text-xs text-slate-500 max-w-md mx-auto">
              Once BlueCraft Design Studio sends a quotation to <strong>{profile.email}</strong>, it will appear here automatically.
            </p>
          </div>
        ) : (
          <div className="space-y-4">
            {quotations.map((q) => (
              <div
                key={q.id}
                className="bg-white rounded-2xl border border-stone-border/80 p-5 shadow-card flex flex-col sm:flex-row sm:items-center justify-between gap-4"
              >
                <div className="space-y-1">
                  <div className="flex items-center gap-2">
                    <span className="font-mono text-xs font-bold text-brand-950">
                      {q.reference_number}
                    </span>
                    <span className="px-2 py-0.5 rounded-full text-[10px] font-bold uppercase bg-stone-100 text-slate-700">
                      {q.status}
                    </span>
                  </div>
                  <div className="text-sm font-bold text-slate-900 flex items-center gap-1.5">
                    <Building className="w-3.5 h-3.5 text-accent-gold" />
                    <span>{q.project_name}</span>
                  </div>
                  <div className="text-xs text-slate-500 flex items-center gap-3 flex-wrap">
                    <span className="flex items-center gap-1">
                      <MapPin className="w-3 h-3" />
                      {q.project_location}
                    </span>
                    <span className="flex items-center gap-1">
                      <Clock className="w-3 h-3" />
                      {q.total_rooms} rooms • {q.total_items} items
                    </span>
                  </div>
                </div>

                <div className="flex flex-col sm:items-end gap-2">
                  <div className="font-mono font-bold text-lg text-brand-950">
                    {formatINR(q.grand_total)}
                  </div>

                  {(q.status === 'sent' || q.status === 'generated') && (
                    <div className="flex items-center gap-2">
                      <button
                        disabled={busyId === q.id}
                        onClick={() => handleDecision(q.id, 'accepted')}
                        className="flex items-center gap-1 px-3 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-700 disabled:opacity-50 text-white text-xs font-semibold transition"
                      >
                        <CheckCircle2 className="w-3.5 h-3.5" />
                        <span>Accept</span>
                      </button>
                      <button
                        disabled={busyId === q.id}
                        onClick={() => handleDecision(q.id, 'rejected')}
                        className="flex items-center gap-1 px-3 py-1.5 rounded-lg bg-rose-50 hover:bg-rose-100 border border-rose-200 disabled:opacity-50 text-rose-700 text-xs font-semibold transition"
                      >
                        <XCircle className="w-3.5 h-3.5" />
                        <span>Decline</span>
                      </button>
                    </div>
                  )}
                </div>
              </div>
            ))}
          </div>
        )}
      </main>
    </div>
  );
};
