import Link from "next/link";
import { Store, ShoppingBag, ShieldCheck, ArrowRight, Bell, Sparkles } from "lucide-react";

export default function HomePage() {
  return (
    <main className="min-h-screen flex flex-col justify-between p-4 md:p-8 max-w-6xl mx-auto">
      {/* Top Header */}
      <header className="flex items-center justify-between py-4 border-b border-stone-200">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-orange-600 flex items-center justify-center text-white font-bold text-xl shadow-sm">
            OS
          </div>
          <div>
            <h1 className="text-xl font-bold tracking-tight text-stone-900">Order Seedha 2.0</h1>
            <p className="text-xs text-stone-500">Nagpur Kirana Pilot Operations Platform</p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-semibold bg-emerald-100 text-emerald-800 border border-emerald-200">
            <span className="w-2 h-2 rounded-full bg-emerald-500 animate-pulse"></span>
            Phase 1 Active
          </span>
        </div>
      </header>

      {/* Hero Section */}
      <section className="my-12 text-center md:text-left md:flex items-center justify-between gap-8">
        <div className="md:w-3/5 space-y-4">
          <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-orange-50 border border-orange-200 text-orange-700 text-xs font-medium">
            <Sparkles className="w-3.5 h-3.5" />
            Merchant-First Kirana Commerce
          </div>
          <h2 className="text-3xl md:text-5xl font-extrabold text-stone-900 tracking-tight leading-tight">
            Connecting Nagpur Families to Shree Ganesh Kirana
          </h2>
          <p className="text-stone-600 text-base md:text-lg leading-relaxed">
            Eliminating operational friction with audible Hindi voice alerts, 1-tap order acceptance, loose goods weight deductions, and unified counter billing.
          </p>
        </div>
        <div className="md:w-2/5 mt-6 md:mt-0 p-6 bg-white rounded-2xl border border-stone-200 shadow-sm space-y-3">
          <div className="flex items-center gap-2 text-stone-700 font-semibold text-sm">
            <Bell className="w-4 h-4 text-orange-600" />
            Pilot Mission & Goals
          </div>
          <div className="text-xs text-stone-500 space-y-2">
            <div className="flex justify-between py-1 border-b border-stone-100">
              <span>Auto-cancellation baseline:</span>
              <span className="font-semibold text-red-600">38% (Week 6)</span>
            </div>
            <div className="flex justify-between py-1 border-b border-stone-100">
              <span>Target auto-cancellation:</span>
              <span className="font-semibold text-emerald-600">&lt; 10% (Target)</span>
            </div>
            <div className="flex justify-between py-1">
              <span>Ramesh-ji weekly orders:</span>
              <span className="font-semibold text-stone-900">9 &rarr; &ge; 20 orders</span>
            </div>
          </div>
        </div>
      </section>

      {/* Role Access Panels */}
      <section className="grid grid-cols-1 md:grid-cols-3 gap-6 my-6">
        {/* Merchant Card */}
        <div className="bg-white p-6 rounded-2xl border border-stone-200 shadow-sm flex flex-col justify-between hover:border-orange-300 transition-all">
          <div className="space-y-3">
            <div className="w-12 h-12 rounded-xl bg-orange-100 text-orange-700 flex items-center justify-center font-bold">
              <Store className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-bold text-stone-900">Merchant Terminal</h3>
            <p className="text-xs text-stone-500 leading-relaxed">
              Designed for Ramesh-ji at Shree Ganesh Kirana (Dharampeth). Features Hindi voice alerts, 15-minute countdown, order packing, and counter POS billing.
            </p>
          </div>
          <div className="mt-6 pt-4 border-t border-stone-100 flex items-center justify-between">
            <span className="text-xs font-semibold text-stone-400">Ramesh-ji Persona</span>
            <span className="inline-flex items-center text-xs font-bold text-orange-600">
              Ready in Phase 4 <ArrowRight className="w-3.5 h-3.5 ml-1" />
            </span>
          </div>
        </div>

        {/* Customer Card */}
        <div className="bg-white p-6 rounded-2xl border border-stone-200 shadow-sm flex flex-col justify-between hover:border-blue-300 transition-all">
          <div className="space-y-3">
            <div className="w-12 h-12 rounded-xl bg-blue-100 text-blue-700 flex items-center justify-center font-bold">
              <ShoppingBag className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-bold text-stone-900">Customer Storefront</h3>
            <p className="text-xs text-stone-500 leading-relaxed">
              Browse Shree Ganesh Kirana catalogue, choose packaged units or loose weight (kg/g), simulated UPI/COD checkout, and live order status tracker.
            </p>
          </div>
          <div className="mt-6 pt-4 border-t border-stone-100 flex items-center justify-between">
            <span className="text-xs font-semibold text-stone-400">Priya Persona</span>
            <span className="inline-flex items-center text-xs font-bold text-blue-600">
              Ready in Phase 6 <ArrowRight className="w-3.5 h-3.5 ml-1" />
            </span>
          </div>
        </div>

        {/* Admin Card */}
        <div className="bg-white p-6 rounded-2xl border border-stone-200 shadow-sm flex flex-col justify-between hover:border-purple-300 transition-all">
          <div className="space-y-3">
            <div className="w-12 h-12 rounded-xl bg-purple-100 text-purple-700 flex items-center justify-center font-bold">
              <ShieldCheck className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-bold text-stone-900">Admin Governance</h3>
            <p className="text-xs text-stone-500 leading-relaxed">
              Oversee 40 Nagpur pilot shops, inspect auto-cancellation rates, track median acceptance time, and monitor master product catalogue.
            </p>
          </div>
          <div className="mt-6 pt-4 border-t border-stone-100 flex items-center justify-between">
            <span className="text-xs font-semibold text-stone-400">Pilot Lead Persona</span>
            <span className="inline-flex items-center text-xs font-bold text-purple-600">
              Ready in Phase 7 <ArrowRight className="w-3.5 h-3.5 ml-1" />
            </span>
          </div>
        </div>
      </section>

      {/* Footer */}
      <footer className="py-6 border-t border-stone-200 text-center text-xs text-stone-400">
        Order Seedha 2.0 &bull; Nagpur Kirana Pilot Prototype &bull; Next.js 14 &bull; Supabase PostgreSQL &bull; Vercel Deployment
      </footer>
    </main>
  );
}
