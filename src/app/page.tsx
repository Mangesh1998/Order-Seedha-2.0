import Link from "next/link";
import { Store, ShoppingBag, ShieldCheck, ArrowRight, Bell, Sparkles, KeyRound } from "lucide-react";

export default function HomePage() {
  return (
    <main className="min-h-screen flex flex-col justify-between p-4 md:p-8 max-w-6xl mx-auto">
      {/* Top Header */}
      <header className="flex items-center justify-between py-4 border-b border-stone-200">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-amber-600 flex items-center justify-center text-white font-bold text-xl shadow-sm">
            OS
          </div>
          <div>
            <h1 className="text-xl font-bold tracking-tight text-stone-900">Order Seedha 2.0</h1>
            <p className="text-xs text-stone-500">Nagpur Kirana Pilot Operations Platform</p>
          </div>
        </div>
        <div className="flex items-center gap-3">
          <Link
            href="/login"
            className="flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl text-xs font-bold bg-amber-600 hover:bg-amber-700 text-white shadow-sm transition-colors"
          >
            <KeyRound className="w-3.5 h-3.5" />
            1-Click Demo Login
          </Link>
        </div>
      </header>

      {/* Hero Section */}
      <section className="my-10 text-center md:text-left md:flex items-center justify-between gap-8">
        <div className="md:w-3/5 space-y-4">
          <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-amber-50 border border-amber-200 text-amber-800 text-xs font-semibold">
            <Sparkles className="w-3.5 h-3.5 text-amber-600" />
            Nagpur Kirana Pilot MVP • Live End-to-End
          </div>
          <h2 className="text-3xl md:text-5xl font-extrabold text-stone-900 tracking-tight leading-tight">
            Digital Grocery Ordering for Shree Ganesh Kirana
          </h2>
          <p className="text-stone-600 text-base md:text-lg leading-relaxed">
            Eliminating operational friction with audible Hindi voice alerts, 1-tap stock reservations, loose commodities weight deductions, and unified walk-in counter billing.
          </p>
        </div>

        <div className="md:w-2/5 mt-6 md:mt-0 p-6 bg-white rounded-2xl border border-stone-200 shadow-sm space-y-3">
          <div className="flex items-center gap-2 text-stone-700 font-bold text-sm">
            <Bell className="w-4 h-4 text-amber-600" />
            Nagpur Pilot Core Metrics
          </div>
          <div className="text-xs text-stone-500 space-y-2">
            <div className="flex justify-between py-1 border-b border-stone-100">
              <span>Baseline Auto-Cancellation:</span>
              <span className="font-semibold text-red-600">38% (Week 6)</span>
            </div>
            <div className="flex justify-between py-1 border-b border-stone-100">
              <span>Expiry Window:</span>
              <span className="font-semibold text-amber-600">15-Minute Auto-Release</span>
            </div>
            <div className="flex justify-between py-1 border-b border-stone-100">
              <span>Pilot Target Cancellation:</span>
              <span className="font-semibold text-emerald-600">&lt; 10% (Target)</span>
            </div>
            <div className="flex justify-between py-1">
              <span>Ramesh-ji Weekly Orders:</span>
              <span className="font-semibold text-stone-900">9 &rarr; &ge; 20 orders</span>
            </div>
          </div>
        </div>
      </section>

      {/* Role Access Panels */}
      <section className="grid grid-cols-1 md:grid-cols-3 gap-6 my-6">
        {/* Merchant Card */}
        <Link
          href="/merchant/dashboard"
          className="bg-white p-6 rounded-2xl border-2 border-stone-200 shadow-sm flex flex-col justify-between hover:border-amber-600 hover:bg-amber-50/20 transition-all group"
        >
          <div className="space-y-3">
            <div className="w-12 h-12 rounded-xl bg-amber-100 text-amber-800 flex items-center justify-center font-bold">
              <Store className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-bold text-stone-900 group-hover:text-amber-700">
              Merchant Operations
            </h3>
            <p className="text-xs text-stone-500 leading-relaxed">
              For Ramesh-ji at Shree Ganesh Kirana (Dharampeth). Live order inbox with Hindi voice alerts, 1-tap stock reservations, inventory toggles, and walk-in counter POS billing.
            </p>
          </div>
          <div className="mt-6 pt-4 border-t border-stone-100 flex items-center justify-between">
            <span className="text-xs font-semibold text-stone-400">Ramesh-ji Persona</span>
            <span className="inline-flex items-center text-xs font-bold text-amber-600 group-hover:translate-x-1 transition-transform">
              Launch Terminal <ArrowRight className="w-3.5 h-3.5 ml-1" />
            </span>
          </div>
        </Link>

        {/* Customer Card */}
        <Link
          href="/customer/dashboard"
          className="bg-white p-6 rounded-2xl border-2 border-stone-200 shadow-sm flex flex-col justify-between hover:border-emerald-600 hover:bg-emerald-50/20 transition-all group"
        >
          <div className="space-y-3">
            <div className="w-12 h-12 rounded-xl bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold">
              <ShoppingBag className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-bold text-stone-900 group-hover:text-emerald-700">
              Customer Storefront
            </h3>
            <p className="text-xs text-stone-500 leading-relaxed">
              Browse 3 pilot shops, select packaged goods or loose commodities (fractional weights), shopping cart, simulated checkout, and real-time order tracking.
            </p>
          </div>
          <div className="mt-6 pt-4 border-t border-stone-100 flex items-center justify-between">
            <span className="text-xs font-semibold text-stone-400">Priya Sharma Persona</span>
            <span className="inline-flex items-center text-xs font-bold text-emerald-600 group-hover:translate-x-1 transition-transform">
              Shop Now <ArrowRight className="w-3.5 h-3.5 ml-1" />
            </span>
          </div>
        </Link>

        {/* Admin Card */}
        <Link
          href="/admin/dashboard"
          className="bg-white p-6 rounded-2xl border-2 border-stone-200 shadow-sm flex flex-col justify-between hover:border-blue-600 hover:bg-blue-50/20 transition-all group"
        >
          <div className="space-y-3">
            <div className="w-12 h-12 rounded-xl bg-blue-100 text-blue-800 flex items-center justify-center font-bold">
              <ShieldCheck className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-bold text-stone-900 group-hover:text-blue-700">
              Admin Governance
            </h3>
            <p className="text-xs text-stone-500 leading-relaxed">
              Nagpur pilot governance command center. Monitor shop-wise performance, total orders, GMV, and trigger the 15-minute auto-expiry reconciliation engine.
            </p>
          </div>
          <div className="mt-6 pt-4 border-t border-stone-100 flex items-center justify-between">
            <span className="text-xs font-semibold text-stone-400">Pilot Lead Persona</span>
            <span className="inline-flex items-center text-xs font-bold text-blue-600 group-hover:translate-x-1 transition-transform">
              Open Dashboard <ArrowRight className="w-3.5 h-3.5 ml-1" />
            </span>
          </div>
        </Link>
      </section>

      {/* Footer */}
      <footer className="py-6 border-t border-stone-200 text-center text-xs text-stone-400 flex flex-col sm:flex-row justify-between items-center gap-2">
        <span>Order Seedha 2.0 &bull; Nagpur Kirana Pilot Prototype</span>
        <span>Next.js 14 &bull; Supabase PostgreSQL &bull; Dharampeth Pilot</span>
      </footer>
    </main>
  );
}
