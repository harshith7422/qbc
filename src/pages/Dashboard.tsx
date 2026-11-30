import React from 'react';
import { Quotation } from '../types/quotation';
import { MasterPricingCatalog } from '../types/pricing';
import { AdminUserQuotationStat } from '../services/supabaseService';
import { formatINR } from '../utils/formatCurrency';
import { 
  FileText, 
  FileClock, 
  FileCheck2, 
  IndianRupee, 
  PlusCircle, 
  ArrowUpRight, 
  Layers, 
  Sliders, 
  Clock, 
  Building, 
  User, 
  CheckCircle2, 
  XCircle,
  ChevronRight,
  TrendingUp,
  Sparkles,
  Users
} from 'lucide-react';

interface DashboardProps {
  quotations: Quotation[];
  catalog: MasterPricingCatalog;
  userStats?: AdminUserQuotationStat[];
  onNavigateCreate: () => void;
  onNavigateHistory: () => void;
  onNavigatePricing: () => void;
  onViewQuotation: (q: Quotation) => void;
}

export const Dashboard: React.FC<DashboardProps> = ({
  quotations,
  catalog,
  userStats = [],
  onNavigateCreate,
  onNavigateHistory,
  onNavigatePricing,
  onViewQuotation,
}) => {
  // Metrics
  const totalQuotations = quotations.length;
  const draftQuotations = quotations.filter((q) => q.status === 'draft').length;
  const acceptedQuotations = quotations.filter((q) => q.status === 'accepted');
  const rejectedQuotations = quotations.filter((q) => q.status === 'rejected');

  const acceptedCount = acceptedQuotations.length;
  const acceptedValue = acceptedQuotations.reduce((acc, q) => acc + q.summary.grandTotal, 0);

  const rejectedCount = rejectedQuotations.length;
  const rejectedValue = rejectedQuotations.reduce((acc, q) => acc + q.summary.grandTotal, 0);

  // Recent 4 Quotations
  const recentQuotations = [...quotations]
    .sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime())
    .slice(0, 4);

  // Unique customers / projects
  const recentCustomers = quotations.slice(0, 4).map((q) => ({
    name: q.customer.customerName,
    project: q.customer.projectName,
    location: q.customer.projectLocation,
    date: q.customer.quotationDate,
    ref: q.referenceNumber,
    value: q.summary.grandTotal,
    status: q.status,
  }));

  const metrics = [
    {
      label: 'Total Quotations',
      value: totalQuotations,
      subtext: 'All lifetime proposals',
      icon: FileText,
      iconColor: 'text-brand-900',
      iconBg: 'bg-brand-50',
    },
    {
      label: 'Draft Quotations',
      value: draftQuotations,
      subtext: 'Under site evaluation',
      icon: FileClock,
      iconColor: 'text-amber-800',
      iconBg: 'bg-amber-50',
    },
    {
      label: 'Accepted Proposals',
      value: acceptedCount,
      subtext: acceptedCount > 0 ? `${formatINR(acceptedValue)} closed value` : 'Approved & signed by client',
      icon: CheckCircle2,
      iconColor: 'text-emerald-700',
      iconBg: 'bg-emerald-50',
    },
    {
      label: 'Rejected Proposals',
      value: rejectedCount,
      subtext: rejectedCount > 0 ? `${formatINR(rejectedValue)} declined value` : 'Declined or cancelled',
      icon: XCircle,
      iconColor: 'text-rose-700',
      iconBg: 'bg-rose-50',
    },
  ];

  return (
    <div className="space-y-6 max-w-6xl mx-auto pb-16">
      {/* Studio Welcome & Quick Action Banner */}
      <div className="p-6 rounded-2xl bg-gradient-to-r from-brand-950 via-brand-900 to-brand-800 text-white shadow-card flex flex-col sm:flex-row sm:items-center justify-between gap-6">
        <div>
          <div className="flex items-center gap-2">
            <span className="w-2 h-2 rounded-full bg-emerald-400" />
            <span className="text-xs font-semibold text-slate-300 uppercase tracking-wider">
              Blue Craft Studio Desk
            </span>
          </div>
          <h2 className="text-2xl font-bold font-serif tracking-tight mt-1">
            Interior Quotation Engine
          </h2>
          <p className="text-xs text-slate-300 mt-1 max-w-xl leading-relaxed">
            Configure room scopes, calculate base material pricing, adjust custom markups, and produce verified 3-column customer proposals.
          </p>
        </div>

        <button
          onClick={onNavigateCreate}
          className="flex items-center gap-2 px-5 py-3 rounded-xl bg-accent-gold hover:bg-accent-goldLight text-brand-950 text-xs font-bold shadow-md transition self-start sm:self-auto shrink-0"
        >
          <PlusCircle className="w-4 h-4" />
          <span>Create New Quotation</span>
        </button>
      </div>

      {/* Primary Summary Metric Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        {metrics.map((m, idx) => {
          const Icon = m.icon;
          return (
            <div
              key={idx}
              className="bg-white rounded-2xl border border-stone-border/80 p-5 shadow-card hover:border-brand-900/40 transition-colors"
            >
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold uppercase tracking-wider text-slate-500">
                  {m.label}
                </span>
                <div className={`w-9 h-9 rounded-xl flex items-center justify-center ${m.iconBg} ${m.iconColor}`}>
                  <Icon className="w-4 h-4" />
                </div>
              </div>

              <div className="text-2xl font-bold font-serif text-brand-950 mt-3 tracking-tight">
                {m.value}
              </div>
              <div className="text-[11px] text-slate-400 mt-1">{m.subtext}</div>
            </div>
          );
        })}
      </div>

      {/* Two Column Grid: Recent Quotations & Active Pricing / Customers */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Left 2 Cols: Recent Quotations Table */}
        <div className="lg:col-span-2 bg-white rounded-2xl border border-stone-border/80 p-5 shadow-card flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between pb-4 border-b border-stone-border/70 mb-4">
              <div className="flex items-center gap-2">
                <FileText className="w-4 h-4 text-accent-gold" />
                <h3 className="text-base font-bold font-serif text-brand-950">
                  Recent Quotations
                </h3>
              </div>
              <button
                onClick={onNavigateHistory}
                className="text-xs text-brand-900 hover:text-brand-700 font-semibold flex items-center gap-1 group"
              >
                <span>View all history</span>
                <ChevronRight className="w-3.5 h-3.5 group-hover:translate-x-0.5 transition-transform" />
              </button>
            </div>

            <div className="divide-y divide-stone-100">
              {recentQuotations.map((q) => (
                <div
                  key={q.id}
                  onClick={() => onViewQuotation(q)}
                  className="py-3.5 flex items-center justify-between hover:bg-stone-50/80 px-2 rounded-xl transition cursor-pointer group"
                >
                  <div className="flex items-center gap-3">
                    <div className="w-8 h-8 rounded-lg bg-stone-100 text-brand-950 flex items-center justify-center font-mono font-bold text-xs group-hover:bg-brand-900 group-hover:text-accent-gold transition-colors">
                      {q.rooms.length}R
                    </div>
                    <div>
                      <div className="text-xs font-bold text-slate-900 group-hover:text-brand-900 transition-colors">
                        {q.customer.customerName}
                      </div>
                      <div className="text-[11px] text-slate-500 flex items-center gap-1.5 mt-0.5">
                        <span className="font-mono text-slate-600">{q.referenceNumber}</span>
                        <span>•</span>
                        <span>{q.customer.projectName}</span>
                      </div>
                    </div>
                  </div>

                  <div className="text-right">
                    <div className="font-mono font-bold text-sm text-brand-950">
                      {formatINR(q.summary.grandTotal)}
                    </div>
                    <span
                      className={`inline-block text-[10px] font-semibold uppercase px-2 py-0.5 rounded-full mt-0.5 ${
                        q.status === 'accepted'
                          ? 'bg-emerald-50 text-emerald-700'
                          : q.status === 'sent'
                          ? 'bg-blue-50 text-blue-700'
                          : q.status === 'draft'
                          ? 'bg-amber-50 text-amber-700'
                          : 'bg-indigo-50 text-indigo-700'
                      }`}
                    >
                      {q.status}
                    </span>
                  </div>
                </div>
              ))}
            </div>
          </div>

          <div className="pt-4 border-t border-stone-100 flex items-center justify-between text-xs text-slate-500">
            <span>Click any quotation row to inspect customer preview</span>
            <button
              onClick={onNavigateCreate}
              className="font-semibold text-brand-900 hover:underline"
            >
              Create another
            </button>
          </div>
        </div>

        {/* Right Col: Active Pricing Catalog Overview & Master Benchmark */}
        <div className="space-y-6">
          {/* Master Pricing Benchmark Card */}
          <div className="bg-white rounded-2xl border border-stone-border/80 p-5 shadow-card">
            <div className="flex items-center justify-between pb-3 border-b border-stone-border/70 mb-3">
              <div className="flex items-center gap-2">
                <Sliders className="w-4 h-4 text-accent-gold" />
                <h3 className="text-sm font-bold font-serif text-brand-950">
                  Master Pricing Catalog
                </h3>
              </div>
              <button
                onClick={onNavigatePricing}
                className="text-xs text-brand-900 font-semibold hover:underline"
              >
                Configure
              </button>
            </div>

            <div className="p-3.5 rounded-xl bg-stone-warm/80 border border-stone-border/60">
              <div className="text-[10px] font-bold uppercase tracking-wider text-slate-500">
                Global Base Sq.Ft Benchmark
              </div>
              <div className="text-xl font-bold font-mono text-brand-950 mt-1">
                {formatINR(catalog.globalBaseRate)}
                <span className="text-xs text-slate-500 font-normal"> /sq.ft</span>
              </div>
              <p className="text-[11px] text-slate-500 mt-1">
                Applies to materials marked as Variable (stone, countertop, custom millwork).
              </p>
            </div>

            <div className="mt-4 space-y-2">
              <div className="text-[11px] font-bold uppercase tracking-wide text-slate-500">
                Available Room Scopes ({catalog.rooms.length}):
              </div>
              <div className="flex flex-wrap gap-1.5">
                {catalog.rooms.map((r) => (
                  <span
                    key={r.id}
                    className="text-xs px-2.5 py-1 rounded-lg bg-stone-100 text-slate-700 font-medium"
                  >
                    {r.name}
                  </span>
                ))}
              </div>
            </div>
          </div>

          {/* Quick Studio Info Card */}
          <div className="bg-stone-50 rounded-2xl border border-stone-border/80 p-5 text-xs text-slate-600">
            <div className="flex items-center gap-2 font-bold text-brand-950 mb-2">
              <Sparkles className="w-4 h-4 text-accent-gold" />
              <span>Studio Data Policy</span>
            </div>
            <p className="leading-relaxed">
              Base calculation prices and unit margins are visible only to Admins and are hidden from staff users and customer PDF exports.
            </p>
          </div>
        </div>
      </div>

      {/* Admin Monitoring: Quotations & Totals per User */}
      {userStats.length > 0 && (
        <div className="bg-white rounded-2xl border border-stone-border/80 p-5 shadow-card space-y-4">
          <div className="flex items-center justify-between pb-3 border-b border-stone-border/70">
            <div className="flex items-center gap-2">
              <Users className="w-4 h-4 text-accent-gold" />
              <h3 className="text-base font-bold font-serif text-brand-950">
                Team Quotation Monitoring
              </h3>
            </div>
            <span className="text-[11px] text-slate-400">
              Quotations, statuses, totals &amp; internal margin per user
            </span>
          </div>

          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs border-collapse">
              <thead>
                <tr className="bg-stone-100/75 border-b border-stone-border text-slate-600 font-semibold uppercase text-[10px] tracking-wider">
                  <th className="py-2.5 px-3">Member</th>
                  <th className="py-2.5 px-3 text-center">Total</th>
                  <th className="py-2.5 px-3 text-center">Draft</th>
                  <th className="py-2.5 px-3 text-center">Gen</th>
                  <th className="py-2.5 px-3 text-center">Sent</th>
                  <th className="py-2.5 px-3 text-center">Accepted</th>
                  <th className="py-2.5 px-3 text-center">Rejected</th>
                  <th className="py-2.5 px-3 text-right">Quoted Value</th>
                  <th className="py-2.5 px-3 text-right">Est. Margin</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-stone-100">
                {userStats.map((u) => (
                  <tr key={u.user_id} className="hover:bg-stone-50/60">
                    <td className="py-2.5 px-3">
                      <div className="font-bold text-brand-950 flex items-center gap-1.5">
                        <span>{u.full_name || u.email || 'User'}</span>
                        <span className="text-[9px] uppercase px-1.5 py-0.5 rounded bg-stone-100 text-slate-600">
                          {u.role}
                        </span>
                        {!u.is_active && (
                          <span className="text-[9px] uppercase px-1.5 py-0.5 rounded bg-rose-50 text-rose-700">
                            inactive
                          </span>
                        )}
                      </div>
                      <div className="text-[10px] text-slate-400">{u.email}</div>
                    </td>
                    <td className="py-2.5 px-3 text-center font-mono font-bold">{u.total_quotations}</td>
                    <td className="py-2.5 px-3 text-center font-mono text-amber-700">{u.draft_count}</td>
                    <td className="py-2.5 px-3 text-center font-mono text-indigo-700">{u.generated_count}</td>
                    <td className="py-2.5 px-3 text-center font-mono text-blue-700">{u.sent_count}</td>
                    <td className="py-2.5 px-3 text-center font-mono text-emerald-700">{u.accepted_count}</td>
                    <td className="py-2.5 px-3 text-center font-mono text-rose-700">{u.rejected_count}</td>
                    <td className="py-2.5 px-3 text-right font-mono font-bold text-brand-950">
                      {formatINR(u.total_quoted_value)}
                    </td>
                    <td className="py-2.5 px-3 text-right font-mono font-semibold text-emerald-700">
                      {formatINR(u.total_margin)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </div>
  );
};
