"use client";

import { useEffect, useState, useCallback } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import {
  ShieldCheck,
  Store,
  ShoppingBag,
  CheckCircle2,
  XCircle,
  Clock,
  RefreshCw,
  LogOut,
  AlertTriangle,
  TrendingUp,
  Building2,
  Users,
} from "lucide-react";

interface AdminStats {
  totalShops: number;
  totalOrders: number;
  completedOrders: number;
  cancelledOrders: number;
  pendingOrders: number;
  totalGMV: number;
}

interface ShopPerformance {
  id: string;
  name: string;
  address: string;
  is_active: boolean;
  orderCount: number;
  completedCount: number;
  gmv: number;
}

export default function AdminDashboard() {
  const router = useRouter();
  const supabase = createClient();

  const [stats, setStats] = useState<AdminStats>({
    totalShops: 0,
    totalOrders: 0,
    completedOrders: 0,
    cancelledOrders: 0,
    pendingOrders: 0,
    totalGMV: 0,
  });

  const [shops, setShops] = useState<ShopPerformance[]>([]);
  const [recentOrders, setRecentOrders] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [runningCron, setRunningCron] = useState(false);
  const [cronResult, setCronResult] = useState<string | null>(null);

  const fetchAdminData = useCallback(async () => {
    setLoading(true);
    try {
      // 1. Fetch Shops
      const { data: shopsData } = await supabase.from("shops").select("*");
      const shopList = (shopsData as any[]) || [];

      // 2. Fetch Orders
      const { data: ordersData } = await supabase
        .from("orders")
        .select("id, shop_id, status, total_amount, created_at, delivery_type, payment_method")
        .order("created_at", { ascending: false });

      const allOrders = (ordersData as any[]) || [];

      const completed = allOrders.filter((o) => o.status === "completed");
      const cancelled = allOrders.filter((o) => ["cancelled", "rejected"].includes(o.status));
      const pending = allOrders.filter((o) => o.status === "pending");
      const gmv = completed.reduce((sum, o) => sum + Number(o.total_amount), 0);

      setStats({
        totalShops: shopList.length,
        totalOrders: allOrders.length,
        completedOrders: completed.length,
        cancelledOrders: cancelled.length,
        pendingOrders: pending.length,
        totalGMV: gmv,
      });

      // Shop-wise performance
      const shopPerf = shopList.map((shop) => {
        const sOrders = allOrders.filter((o) => o.shop_id === shop.id);
        const sCompleted = sOrders.filter((o) => o.status === "completed");
        const sGmv = sCompleted.reduce((sum, o) => sum + Number(o.total_amount), 0);
        return {
          id: shop.id,
          name: shop.name,
          address: shop.address,
          is_active: shop.is_active,
          orderCount: sOrders.length,
          completedCount: sCompleted.length,
          gmv: sGmv,
        };
      });
      setShops(shopPerf);

      setRecentOrders(allOrders.slice(0, 10));
    } catch (err: any) {
      console.error("Admin fetch error:", err);
    } finally {
      setLoading(false);
    }
  }, [supabase]);

  useEffect(() => {
    fetchAdminData();
  }, [fetchAdminData]);

  // Run 15-minute Auto-expiry cron engine manually
  const handleTriggerAutoExpiry = async () => {
    setRunningCron(true);
    setCronResult(null);
    try {
      const { data, error } = await supabase.rpc("auto_cancel_expired_orders" as any);
      if (error) throw error;
      const count = data || 0;
      setCronResult(`Auto-expiry check executed! ${count} expired orders reconciled.`);
      await fetchAdminData();
    } catch (err: any) {
      setCronResult(`Error executing expiry engine: ${err.message}`);
    } finally {
      setRunningCron(false);
    }
  };

  const handleLogout = async () => {
    await supabase.auth.signOut();
    router.push("/login");
  };

  return (
    <div className="min-h-screen bg-stone-100 flex flex-col">
      {/* Top Navbar */}
      <header className="bg-stone-900 text-white shadow-md sticky top-0 z-30">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3.5 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-xl bg-blue-600 flex items-center justify-center font-bold shadow-md shadow-blue-500/20">
              <ShieldCheck className="w-6 h-6 text-white" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h1 className="text-lg font-black tracking-tight">Nagpur Pilot Governance</h1>
                <span className="text-[10px] font-bold uppercase bg-blue-900 text-blue-200 px-2 py-0.5 rounded-full border border-blue-500/40">
                  Cluster Ops
                </span>
              </div>
              <p className="text-xs text-stone-400">Order Seedha 2.0 • Admin Command Center</p>
            </div>
          </div>

          <div className="flex items-center gap-2.5">
            <button
              onClick={handleTriggerAutoExpiry}
              disabled={runningCron}
              className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-blue-700 hover:bg-blue-600 text-white text-xs font-bold transition-colors disabled:opacity-50"
            >
              <Clock className={`w-3.5 h-3.5 ${runningCron ? "animate-spin" : ""}`} />
              <span>{runningCron ? "Checking Expiries..." : "Run 15-Min Expiry Engine"}</span>
            </button>

            <button
              onClick={fetchAdminData}
              className="p-1.5 rounded-lg bg-stone-800 text-stone-300 hover:text-white transition-colors"
              title="Refresh Stats"
            >
              <RefreshCw className={`w-4 h-4 ${loading ? "animate-spin" : ""}`} />
            </button>

            <button
              onClick={handleLogout}
              className="p-1.5 rounded-lg bg-stone-800 text-stone-300 hover:text-white transition-colors"
              title="Sign Out"
            >
              <LogOut className="w-4 h-4" />
            </button>
          </div>
        </div>
      </header>

      {/* Main Content */}
      <main className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 flex-1 w-full space-y-6">
        {cronResult && (
          <div className="p-4 rounded-xl bg-blue-50 border border-blue-200 text-blue-900 text-xs font-semibold flex items-center justify-between">
            <span>{cronResult}</span>
            <button onClick={() => setCronResult(null)} className="text-blue-600 hover:underline">
              Dismiss
            </button>
          </div>
        )}

        {/* Macro KPI Cards */}
        <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
          <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm">
            <span className="text-[11px] font-bold text-stone-500 uppercase">Pilot Shops</span>
            <p className="text-2xl font-black text-stone-900 mt-1">{stats.totalShops}</p>
          </div>

          <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm">
            <span className="text-[11px] font-bold text-stone-500 uppercase">Total Orders</span>
            <p className="text-2xl font-black text-blue-600 mt-1">{stats.totalOrders}</p>
          </div>

          <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm">
            <span className="text-[11px] font-bold text-stone-500 uppercase">Pending Action</span>
            <p className="text-2xl font-black text-amber-600 mt-1">{stats.pendingOrders}</p>
          </div>

          <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm">
            <span className="text-[11px] font-bold text-stone-500 uppercase">Completed</span>
            <p className="text-2xl font-black text-emerald-600 mt-1">{stats.completedOrders}</p>
          </div>

          <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm">
            <span className="text-[11px] font-bold text-stone-500 uppercase">Cancelled / Expired</span>
            <p className="text-2xl font-black text-stone-500 mt-1">{stats.cancelledOrders}</p>
          </div>

          <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm">
            <span className="text-[11px] font-bold text-stone-500 uppercase">Gross GMV</span>
            <p className="text-2xl font-black text-stone-900 mt-1 font-mono">
              ₹{stats.totalGMV.toFixed(0)}
            </p>
          </div>
        </div>

        {/* Shop Performance Table */}
        <div className="bg-white rounded-2xl border border-stone-200 shadow-sm overflow-hidden">
          <div className="p-4 border-b border-stone-200 flex justify-between items-center">
            <h3 className="font-extrabold text-stone-900 text-sm flex items-center gap-2">
              <Store className="w-4 h-4 text-blue-600" />
              Pilot Shop Performance Breakdown
            </h3>
            <span className="text-xs text-stone-500">3 Verified Nagpur Pilot Locations</span>
          </div>

          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead className="bg-stone-50 text-stone-600 font-bold border-b border-stone-200">
                <tr>
                  <th className="py-3 px-4">Shop Name</th>
                  <th className="py-3 px-4">Cluster Location</th>
                  <th className="py-3 px-4">Status</th>
                  <th className="py-3 px-4">Total Orders</th>
                  <th className="py-3 px-4">Completed</th>
                  <th className="py-3 px-4 text-right">GMV Generated</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-stone-100">
                {shops.map((s) => (
                  <tr key={s.id} className="hover:bg-stone-50 transition-colors">
                    <td className="py-3 px-4 font-bold text-stone-900">
                      {s.name}
                      {s.id === "a0000000-0000-0000-0000-000000000001" && (
                        <span className="ml-2 text-[10px] font-black bg-amber-100 text-amber-800 px-1.5 py-0.2 rounded">
                          Pilot Active
                        </span>
                      )}
                    </td>
                    <td className="py-3 px-4 text-stone-600">{s.address}</td>
                    <td className="py-3 px-4">
                      <span className="px-2 py-0.5 rounded text-[10px] font-bold bg-emerald-100 text-emerald-800">
                        Active
                      </span>
                    </td>
                    <td className="py-3 px-4 font-mono font-bold text-stone-800">{s.orderCount}</td>
                    <td className="py-3 px-4 font-mono font-bold text-emerald-700">{s.completedCount}</td>
                    <td className="py-3 px-4 font-mono font-bold text-right text-stone-900">
                      ₹{s.gmv.toFixed(2)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        {/* Recent Orders Audit Feed */}
        <div className="bg-white rounded-2xl border border-stone-200 shadow-sm p-4">
          <h3 className="font-extrabold text-stone-900 text-sm mb-3">
            Recent Cluster Orders Stream
          </h3>
          {recentOrders.length === 0 ? (
            <p className="text-xs text-stone-400 py-6 text-center">No orders recorded yet.</p>
          ) : (
            <div className="divide-y divide-stone-100 text-xs">
              {recentOrders.map((o) => (
                <div key={o.id} className="py-2.5 flex justify-between items-center">
                  <div className="flex items-center gap-3">
                    <span className="font-mono font-bold text-stone-900">#{o.id.slice(0, 8)}</span>
                    <span className="text-stone-400">
                      {new Date(o.created_at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
                    </span>
                    <span className="text-stone-600 font-medium">
                      {o.delivery_type === "pickup" ? "Store Pickup" : "Delivery"} • {o.payment_method.toUpperCase()}
                    </span>
                  </div>
                  <div className="flex items-center gap-3">
                    <span className="font-mono font-black text-stone-900">
                      ₹{Number(o.total_amount).toFixed(2)}
                    </span>
                    <span
                      className={`text-[10px] font-black uppercase px-2 py-0.5 rounded-full ${
                        o.status === "pending"
                          ? "bg-amber-100 text-amber-800"
                          : o.status === "completed"
                          ? "bg-emerald-100 text-emerald-800"
                          : ["cancelled", "rejected"].includes(o.status)
                          ? "bg-stone-100 text-stone-600"
                          : "bg-blue-100 text-blue-800"
                      }`}
                    >
                      {o.status}
                    </span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </main>
    </div>
  );
}
