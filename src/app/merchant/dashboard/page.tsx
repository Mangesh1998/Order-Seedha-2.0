"use client";

import { useEffect, useState, useCallback, useRef } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { playNewOrderAlert } from "@/lib/audio-alert";
import {
  Store,
  Package,
  ShoppingBag,
  Clock,
  CheckCircle2,
  XCircle,
  AlertTriangle,
  RefreshCw,
  Volume2,
  LogOut,
  Plus,
  Minus,
  Sparkles,
  ArrowRight,
  TrendingUp,
  Receipt,
  Scale,
  Box,
  Layers,
  Search,
} from "lucide-react";

const SHREE_GANESH_SHOP_ID = "a0000000-0000-0000-0000-000000000001";

interface OrderItem {
  id: string;
  product_id: string;
  quantity: number;
  unit_price: number;
  total_price: number;
  unit: string;
  product?: {
    name: string;
    marathi_name?: string;
    is_loose: boolean;
    base_unit: string;
  };
}

interface Order {
  id: string;
  customer_id: string;
  status: "pending" | "accepted" | "preparing" | "ready" | "completed" | "cancelled" | "rejected";
  total_amount: number;
  delivery_type: string;
  payment_method: string;
  payment_status: string;
  created_at: string;
  auto_cancel_at: string;
  notes?: string;
  order_items: OrderItem[];
  customer_profile?: {
    full_name: string;
    phone?: string;
  };
}

interface InventoryItem {
  id: string;
  shop_id: string;
  product_id: string;
  price: number;
  stock_quantity: number;
  reserved_quantity: number;
  unit: string;
  is_available: boolean;
  low_stock_threshold: number;
  product: {
    id: string;
    name: string;
    marathi_name?: string;
    category: string;
    is_loose: boolean;
    base_unit: string;
  };
}

export default function MerchantDashboard() {
  const router = useRouter();
  const supabase = createClient();

  const [activeTab, setActiveTab] = useState<"orders" | "inventory" | "pos">("orders");
  const [orders, setOrders] = useState<Order[]>([]);
  const [inventory, setInventory] = useState<InventoryItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [actionLoading, setActionLoading] = useState<string | null>(null);
  const [statusMessage, setStatusMessage] = useState<{ text: string; type: "success" | "error" } | null>(null);

  // Search & Filter
  const [searchQuery, setSearchQuery] = useState("");
  const [orderFilter, setOrderFilter] = useState<string>("all");

  // Counter POS state
  const [posCart, setPosCart] = useState<{ [inventoryId: string]: number }>({});
  const [posLoading, setPosLoading] = useState(false);

  // Audio & Notification state
  const previousPendingOrderCount = useRef<number>(0);
  const [audioActive, setAudioActive] = useState(false);

  // Helper flash message
  const showToast = (text: string, type: "success" | "error" = "success") => {
    setStatusMessage({ text, type });
    setTimeout(() => setStatusMessage(null), 4000);
  };

  // 1. Fetch Orders with Order Items & Product details
  const fetchOrders = useCallback(async () => {
    try {
      // Trigger database auto-expiry engine first
      await supabase.rpc("auto_cancel_expired_orders" as any);

      const { data, error } = await supabase
        .from("orders")
        .select(`
          id, customer_id, status, total_amount, delivery_type,
          payment_method, payment_status, created_at, auto_cancel_at, notes,
          order_items (
            id, product_id, quantity, unit_price, total_price, unit,
            product:products ( name, marathi_name, is_loose, base_unit )
          )
        `)
        .eq("shop_id", SHREE_GANESH_SHOP_ID)
        .order("created_at", { ascending: false });

      if (error) throw error;
      const fetchedOrders = (data as unknown as Order[]) || [];
      setOrders(fetchedOrders);

      // Check if new pending order arrived
      const currentPending = fetchedOrders.filter((o) => o.status === "pending").length;
      if (currentPending > previousPendingOrderCount.current && previousPendingOrderCount.current !== 0) {
        playNewOrderAlert();
      }
      previousPendingOrderCount.current = currentPending;
    } catch (err: any) {
      console.error("Fetch orders error:", err);
    }
  }, [supabase]);

  // 2. Fetch Inventory
  const fetchInventory = useCallback(async () => {
    try {
      const { data, error } = await supabase
        .from("shop_inventory")
        .select(`
          id, shop_id, product_id, price, stock_quantity, reserved_quantity,
          unit, is_available, low_stock_threshold,
          product:products ( id, name, marathi_name, category, is_loose, base_unit )
        `)
        .eq("shop_id", SHREE_GANESH_SHOP_ID)
        .order("is_available", { ascending: false });

      if (error) throw error;
      setInventory((data as unknown as InventoryItem[]) || []);
    } catch (err: any) {
      console.error("Fetch inventory error:", err);
    }
  }, [supabase]);

  // Initial load & Polling interval for live incoming orders
  useEffect(() => {
    const loadAll = async () => {
      setLoading(true);
      await Promise.all([fetchOrders(), fetchInventory()]);
      setLoading(false);
    };
    loadAll();

    const interval = setInterval(() => {
      fetchOrders();
    }, 8000);

    return () => clearInterval(interval);
  }, [fetchOrders, fetchInventory]);

  // 3. Merchant Order Actions
  const handleAcceptOrder = async (orderId: string) => {
    setActionLoading(orderId);
    try {
      const { error } = await (supabase.rpc as any)("accept_order_and_reserve", {
        p_order_id: orderId,
      });
      if (error) throw error;
      showToast("Order accepted & inventory reserved successfully!", "success");
      await Promise.all([fetchOrders(), fetchInventory()]);
    } catch (err: any) {
      showToast(err.message || "Failed to accept order", "error");
    } finally {
      setActionLoading(null);
    }
  };

  const handleUpdateStatus = async (orderId: string, nextStatus: "preparing" | "ready") => {
    setActionLoading(orderId);
    try {
      const { error } = await (supabase
        .from("orders") as any)
        .update({ status: nextStatus, updated_at: new Date().toISOString() })
        .eq("id", orderId);

      if (error) throw error;

      await (supabase.from("order_status_history") as any).insert({
        order_id: orderId,
        from_status: nextStatus === "preparing" ? "accepted" : "preparing",
        to_status: nextStatus,
        changed_by_role: "merchant",
        notes: `Order moved to ${nextStatus} by Ramesh-ji`,
      });

      showToast(`Order status updated to ${nextStatus}`, "success");
      await fetchOrders();
    } catch (err: any) {
      showToast(err.message || "Failed to update order status", "error");
    } finally {
      setActionLoading(null);
    }
  };

  const handleCompleteOrder = async (orderId: string) => {
    setActionLoading(orderId);
    try {
      const { error } = await (supabase.rpc as any)("complete_order_and_deduct", {
        p_order_id: orderId,
      });
      if (error) throw error;
      showToast("Order completed! Physical stock deducted & recorded in ledger.", "success");
      await Promise.all([fetchOrders(), fetchInventory()]);
    } catch (err: any) {
      showToast(err.message || "Failed to complete order", "error");
    } finally {
      setActionLoading(null);
    }
  };

  const handleCancelOrder = async (orderId: string) => {
    if (!confirm("Are you sure you want to cancel / reject this order?")) return;
    setActionLoading(orderId);
    try {
      const { error } = await (supabase.rpc as any)("cancel_order_and_release", {
        p_order_id: orderId,
        p_reason: "Merchant rejected / out of stock",
      });
      if (error) throw error;
      showToast("Order cancelled & any reserved stock safely released.", "success");
      await Promise.all([fetchOrders(), fetchInventory()]);
    } catch (err: any) {
      showToast(err.message || "Failed to cancel order", "error");
    } finally {
      setActionLoading(null);
    }
  };

  // 4. Inventory Actions
  const handleToggleAvailability = async (item: InventoryItem) => {
    try {
      const { error } = await (supabase
        .from("shop_inventory") as any)
        .update({ is_available: !item.is_available, updated_at: new Date().toISOString() })
        .eq("id", item.id);

      if (error) throw error;
      showToast(`${item.product.name} is now ${!item.is_available ? "In Stock" : "Out of Stock"}`);
      await fetchInventory();
    } catch (err: any) {
      showToast(err.message || "Failed to update availability", "error");
    }
  };

  const handleQuickRestock = async (item: InventoryItem, delta: number) => {
    try {
      const newStock = Number(item.stock_quantity) + delta;
      const { error } = await (supabase
        .from("shop_inventory") as any)
        .update({ stock_quantity: newStock, updated_at: new Date().toISOString() })
        .eq("id", item.id);

      if (error) throw error;

      // Record inward movement in ledger
      await (supabase.from("inventory_movements") as any).insert({
        shop_inventory_id: item.id,
        movement_type: "stock_inward",
        quantity_delta: delta,
        balance_physical_before: item.stock_quantity,
        balance_physical_after: newStock,
        balance_reserved_before: item.reserved_quantity,
        balance_reserved_after: item.reserved_quantity,
        notes: `Quick restock (+${delta} ${item.unit}) by merchant`,
      });

      showToast(`Restocked +${delta} ${item.unit} for ${item.product.name}`);
      await fetchInventory();
    } catch (err: any) {
      showToast(err.message || "Restock failed", "error");
    }
  };

  // 5. Walk-in Counter POS Billing
  const handleExecuteCounterBill = async () => {
    const itemsArray = Object.entries(posCart)
      .filter(([_, qty]) => qty > 0)
      .map(([inventoryId, qty]) => ({
        shop_inventory_id: inventoryId,
        quantity: qty,
      }));

    if (itemsArray.length === 0) {
      showToast("Please add items to counter bill", "error");
      return;
    }

    setPosLoading(true);
    try {
      const { error } = await (supabase.rpc as any)("execute_counter_bill", {
        p_shop_id: SHREE_GANESH_SHOP_ID,
        p_items: itemsArray,
        p_notes: "Walk-in Dharampeth counter customer bill",
      });

      if (error) throw error;
      showToast("Counter bill executed! Stock deducted & ledger updated.", "success");
      setPosCart({});
      await fetchInventory();
    } catch (err: any) {
      showToast(err.message || "Counter billing failed", "error");
    } finally {
      setPosLoading(false);
    }
  };

  const handleLogout = async () => {
    await supabase.auth.signOut();
    router.push("/login");
  };

  // Filter orders
  const filteredOrders = orders.filter((order) => {
    if (orderFilter === "pending") return order.status === "pending";
    if (orderFilter === "active") return ["accepted", "preparing", "ready"].includes(order.status);
    if (orderFilter === "completed") return order.status === "completed";
    if (orderFilter === "cancelled") return ["cancelled", "rejected"].includes(order.status);
    return true;
  });

  return (
    <div className="min-h-screen bg-stone-100 flex flex-col">
      {/* Top Navbar */}
      <header className="bg-amber-700 text-white shadow-md sticky top-0 z-30">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3.5 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-xl bg-amber-800 border border-amber-500/30 flex items-center justify-center font-bold">
              <Store className="w-6 h-6 text-amber-200" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h1 className="text-lg font-extrabold tracking-tight">Shree Ganesh Kirana</h1>
                <span className="text-[10px] font-bold uppercase bg-amber-900/80 text-amber-200 px-2 py-0.5 rounded-full border border-amber-500/40">
                  Dharampeth, Nagpur
                </span>
              </div>
              <p className="text-xs text-amber-200">
                Merchant Operations Terminal • Ramesh Gupta (Owner)
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2.5">
            {/* Audio Alert Test Button */}
            <button
              onClick={() => {
                playNewOrderAlert();
                setAudioActive(true);
                setTimeout(() => setAudioActive(false), 2000);
              }}
              title="Test Hindi Voice & Chime Alert"
              className={`flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-semibold border transition-all ${
                audioActive
                  ? "bg-amber-400 text-stone-900 border-amber-300"
                  : "bg-amber-800/80 text-amber-100 border-amber-600 hover:bg-amber-800"
              }`}
            >
              <Volume2 className="w-4 h-4" />
              <span className="hidden sm:inline">Hindi Alert Test</span>
            </button>

            {/* Manual Refresh */}
            <button
              onClick={async () => {
                setRefreshing(true);
                await Promise.all([fetchOrders(), fetchInventory()]);
                setRefreshing(false);
              }}
              className="p-1.5 rounded-lg bg-amber-800/80 text-amber-100 hover:bg-amber-800 border border-amber-600 transition-colors"
              title="Refresh Data"
            >
              <RefreshCw className={`w-4 h-4 ${refreshing ? "animate-spin" : ""}`} />
            </button>

            {/* Logout */}
            <button
              onClick={handleLogout}
              className="flex items-center gap-1 px-3 py-1.5 rounded-lg bg-stone-900/60 hover:bg-stone-900 text-amber-100 text-xs font-semibold transition-colors border border-amber-600/30"
            >
              <LogOut className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">Exit</span>
            </button>
          </div>
        </div>

        {/* Tab Navigation */}
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 border-t border-amber-600/60 flex gap-6 text-sm">
          <button
            onClick={() => setActiveTab("orders")}
            className={`py-2.5 font-bold border-b-2 flex items-center gap-2 transition-colors ${
              activeTab === "orders"
                ? "border-white text-white"
                : "border-transparent text-amber-200 hover:text-white"
            }`}
          >
            <ShoppingBag className="w-4 h-4" />
            Incoming Orders
            {orders.filter((o) => o.status === "pending").length > 0 && (
              <span className="bg-red-500 text-white text-[11px] font-extrabold px-1.5 py-0.2 rounded-full animate-pulse">
                {orders.filter((o) => o.status === "pending").length}
              </span>
            )}
          </button>

          <button
            onClick={() => setActiveTab("inventory")}
            className={`py-2.5 font-bold border-b-2 flex items-center gap-2 transition-colors ${
              activeTab === "inventory"
                ? "border-white text-white"
                : "border-transparent text-amber-200 hover:text-white"
            }`}
          >
            <Package className="w-4 h-4" />
            Inventory & SKUs ({inventory.length})
          </button>

          <button
            onClick={() => setActiveTab("pos")}
            className={`py-2.5 font-bold border-b-2 flex items-center gap-2 transition-colors ${
              activeTab === "pos"
                ? "border-white text-white"
                : "border-transparent text-amber-200 hover:text-white"
            }`}
          >
            <Receipt className="w-4 h-4" />
            Walk-in Counter POS
          </button>
        </div>
      </header>

      {/* Floating Status Toast */}
      {statusMessage && (
        <div className="fixed bottom-5 right-5 z-50">
          <div
            className={`px-4 py-3 rounded-xl shadow-lg border text-sm font-semibold flex items-center gap-2.5 ${
              statusMessage.type === "success"
                ? "bg-stone-900 text-emerald-400 border-emerald-500"
                : "bg-red-950 text-red-200 border-red-500"
            }`}
          >
            {statusMessage.type === "success" ? (
              <CheckCircle2 className="w-5 h-5 text-emerald-400" />
            ) : (
              <AlertTriangle className="w-5 h-5 text-red-400" />
            )}
            {statusMessage.text}
          </div>
        </div>
      )}

      {/* Main Content Area */}
      <main className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 flex-1 w-full">
        {loading ? (
          <div className="flex flex-col items-center justify-center py-20 text-stone-500">
            <RefreshCw className="w-8 h-8 animate-spin text-amber-600 mb-2" />
            <p className="text-sm font-semibold">Loading Shree Ganesh Kirana terminal...</p>
          </div>
        ) : activeTab === "orders" ? (
          /* ========================================================== */
          /* ORDERS TAB                                                 */
          /* ========================================================== */
          <div className="space-y-6">
            {/* Quick KPI Bar */}
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              <div className="bg-white p-4 rounded-xl border border-stone-200 shadow-sm">
                <span className="text-xs font-semibold text-stone-500">Pending Action</span>
                <p className="text-2xl font-black text-amber-600">
                  {orders.filter((o) => o.status === "pending").length}
                </p>
              </div>
              <div className="bg-white p-4 rounded-xl border border-stone-200 shadow-sm">
                <span className="text-xs font-semibold text-stone-500">Accepted / Preparing</span>
                <p className="text-2xl font-black text-blue-600">
                  {orders.filter((o) => ["accepted", "preparing", "ready"].includes(o.status)).length}
                </p>
              </div>
              <div className="bg-white p-4 rounded-xl border border-stone-200 shadow-sm">
                <span className="text-xs font-semibold text-stone-500">Completed Orders</span>
                <p className="text-2xl font-black text-emerald-600">
                  {orders.filter((o) => o.status === "completed").length}
                </p>
              </div>
              <div className="bg-white p-4 rounded-xl border border-stone-200 shadow-sm">
                <span className="text-xs font-semibold text-stone-500">Cancelled / Expired</span>
                <p className="text-2xl font-black text-stone-600">
                  {orders.filter((o) => ["cancelled", "rejected"].includes(o.status)).length}
                </p>
              </div>
            </div>

            {/* Filter Pills */}
            <div className="flex gap-2 border-b border-stone-200 pb-3 overflow-x-auto text-xs font-semibold">
              {[
                { id: "all", label: `All Orders (${orders.length})` },
                { id: "pending", label: `Pending (${orders.filter((o) => o.status === "pending").length})` },
                { id: "active", label: `In Progress (${orders.filter((o) => ["accepted", "preparing", "ready"].includes(o.status)).length})` },
                { id: "completed", label: `Completed (${orders.filter((o) => o.status === "completed").length})` },
                { id: "cancelled", label: `Cancelled / Expired (${orders.filter((o) => ["cancelled", "rejected"].includes(o.status)).length})` },
              ].map((pill) => (
                <button
                  key={pill.id}
                  onClick={() => setOrderFilter(pill.id)}
                  className={`px-3 py-1.5 rounded-lg whitespace-nowrap transition-colors ${
                    orderFilter === pill.id
                      ? "bg-stone-900 text-white"
                      : "bg-white text-stone-600 border border-stone-200 hover:bg-stone-50"
                  }`}
                >
                  {pill.label}
                </button>
              ))}
            </div>

            {/* Orders Feed */}
            {filteredOrders.length === 0 ? (
              <div className="bg-white rounded-2xl p-12 text-center border border-stone-200 shadow-sm">
                <ShoppingBag className="w-12 h-12 text-stone-300 mx-auto mb-3" />
                <h3 className="text-base font-bold text-stone-800">No orders in this view</h3>
                <p className="text-xs text-stone-500 mt-1">
                  Place an order from the Customer Application to see it arrive here in real time.
                </p>
              </div>
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                {filteredOrders.map((order) => {
                  const isPending = order.status === "pending";
                  const isAccepted = order.status === "accepted";
                  const isPreparing = order.status === "preparing";
                  const isReady = order.status === "ready";
                  const isCompleted = order.status === "completed";
                  const isCancelled = ["cancelled", "rejected"].includes(order.status);

                  return (
                    <div
                      key={order.id}
                      className={`bg-white rounded-2xl p-5 border shadow-sm transition-all flex flex-col justify-between ${
                        isPending
                          ? "border-amber-400 ring-2 ring-amber-400/20 bg-amber-50/20"
                          : "border-stone-200"
                      }`}
                    >
                      {/* Top Order Header */}
                      <div>
                        <div className="flex items-start justify-between mb-3">
                          <div>
                            <div className="flex items-center gap-2">
                              <span className="font-mono text-xs font-black text-stone-900">
                                #{order.id.slice(0, 8)}
                              </span>
                              <span
                                className={`text-[10px] font-black uppercase px-2 py-0.5 rounded-full ${
                                  isPending
                                    ? "bg-amber-100 text-amber-800 border border-amber-300 animate-pulse"
                                    : isAccepted
                                    ? "bg-blue-100 text-blue-800"
                                    : isPreparing
                                    ? "bg-indigo-100 text-indigo-800"
                                    : isReady
                                    ? "bg-purple-100 text-purple-800"
                                    : isCompleted
                                    ? "bg-emerald-100 text-emerald-800"
                                    : "bg-stone-100 text-stone-600"
                                }`}
                              >
                                {order.status}
                              </span>
                            </div>
                            <p className="text-xs text-stone-500 mt-0.5">
                              {new Date(order.created_at).toLocaleTimeString([], {
                                hour: "2-digit",
                                minute: "2-digit",
                              })}
                              {" • "}
                              {order.delivery_type === "pickup" ? "Store Pickup" : "Doorstep Delivery"}
                            </p>
                          </div>

                          <div className="text-right">
                            <span className="text-lg font-black text-stone-900">
                              ₹{Number(order.total_amount).toFixed(2)}
                            </span>
                            <span className="block text-[10px] uppercase font-bold text-stone-400">
                              {order.payment_method}
                            </span>
                          </div>
                        </div>

                        {/* 15-Minute Expiry Countdown notice */}
                        {isPending && order.auto_cancel_at && (
                          <div className="mb-3 px-3 py-1.5 rounded-lg bg-amber-100/70 border border-amber-300 text-amber-900 text-xs flex items-center gap-2 font-medium">
                            <Clock className="w-4 h-4 text-amber-700 flex-shrink-0 animate-spin" />
                            <span>
                              15-Min Auto-Cancellation active. Accept now to hold stock.
                            </span>
                          </div>
                        )}

                        {/* Item Breakdown */}
                        <div className="border-t border-stone-100 pt-3 pb-2 space-y-2">
                          {order.order_items.map((item) => {
                            const isLoose = item.product?.is_loose ?? item.unit === "kg";
                            return (
                              <div key={item.id} className="flex justify-between items-center text-xs">
                                <div className="flex items-center gap-2">
                                  <span
                                    className={`px-1.5 py-0.5 text-[10px] font-bold rounded ${
                                      isLoose
                                        ? "bg-orange-100 text-orange-800"
                                        : "bg-blue-100 text-blue-800"
                                    }`}
                                  >
                                    {isLoose ? "Loose" : "Pack"}
                                  </span>
                                  <span className="font-semibold text-stone-800">
                                    {item.product?.name || "Grocery Item"}
                                  </span>
                                </div>
                                <div className="text-stone-600 font-mono">
                                  {item.quantity} {item.unit} × ₹{item.unit_price} = ₹
                                  {Number(item.total_price).toFixed(2)}
                                </div>
                              </div>
                            );
                          })}
                        </div>
                      </div>

                      {/* Action Bar */}
                      <div className="border-t border-stone-100 pt-3 mt-3 flex items-center justify-between gap-2">
                        {isPending && (
                          <div className="flex w-full gap-2">
                            <button
                              onClick={() => handleAcceptOrder(order.id)}
                              disabled={actionLoading === order.id}
                              className="flex-1 py-2 px-3 bg-amber-600 hover:bg-amber-700 text-white text-xs font-bold rounded-xl shadow-sm transition-colors flex items-center justify-center gap-1.5 disabled:opacity-50"
                            >
                              <CheckCircle2 className="w-4 h-4" />
                              Accept & Reserve
                            </button>
                            <button
                              onClick={() => handleCancelOrder(order.id)}
                              disabled={actionLoading === order.id}
                              className="py-2 px-3 bg-stone-200 hover:bg-stone-300 text-stone-700 text-xs font-bold rounded-xl transition-colors disabled:opacity-50"
                            >
                              Reject
                            </button>
                          </div>
                        )}

                        {isAccepted && (
                          <button
                            onClick={() => handleUpdateStatus(order.id, "preparing")}
                            disabled={actionLoading === order.id}
                            className="w-full py-2 px-3 bg-blue-600 hover:bg-blue-700 text-white text-xs font-bold rounded-xl shadow-sm transition-colors flex items-center justify-center gap-1.5 disabled:opacity-50"
                          >
                            <Package className="w-4 h-4" />
                            Mark Preparing (Packing Items)
                          </button>
                        )}

                        {isPreparing && (
                          <button
                            onClick={() => handleUpdateStatus(order.id, "ready")}
                            disabled={actionLoading === order.id}
                            className="w-full py-2 px-3 bg-purple-600 hover:bg-purple-700 text-white text-xs font-bold rounded-xl shadow-sm transition-colors flex items-center justify-center gap-1.5 disabled:opacity-50"
                          >
                            <Sparkles className="w-4 h-4" />
                            Mark Ready for Customer Handover
                          </button>
                        )}

                        {isReady && (
                          <button
                            onClick={() => handleCompleteOrder(order.id)}
                            disabled={actionLoading === order.id}
                            className="w-full py-2.5 px-3 bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold rounded-xl shadow-sm transition-colors flex items-center justify-center gap-1.5 disabled:opacity-50"
                          >
                            <CheckCircle2 className="w-4 h-4" />
                            Hand Over & Deduct Stock
                          </button>
                        )}

                        {isCompleted && (
                          <span className="text-xs font-bold text-emerald-600 flex items-center gap-1">
                            <CheckCircle2 className="w-4 h-4" /> Completed & Stock Deducted
                          </span>
                        )}

                        {isCancelled && (
                          <span className="text-xs font-bold text-stone-500 flex items-center gap-1">
                            <XCircle className="w-4 h-4" /> Cancelled / Expired
                          </span>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        ) : activeTab === "inventory" ? (
          /* ========================================================== */
          /* INVENTORY TAB                                              */
          /* ========================================================== */
          <div className="space-y-4">
            <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-3 bg-white p-4 rounded-2xl border border-stone-200">
              <div className="relative w-full sm:w-72">
                <Search className="w-4 h-4 text-stone-400 absolute left-3 top-3" />
                <input
                  type="text"
                  placeholder="Search products or category..."
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  className="w-full pl-9 pr-3 py-1.5 text-xs border border-stone-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-amber-500"
                />
              </div>

              <div className="flex items-center gap-2 text-xs font-semibold text-stone-500">
                <span>Total SKUs: {inventory.length}</span>
                <span>•</span>
                <span className="text-emerald-600">
                  In-Stock: {inventory.filter((i) => i.is_available).length}
                </span>
                <span>•</span>
                <span className="text-red-500">
                  Out-of-Stock: {inventory.filter((i) => !i.is_available).length}
                </span>
              </div>
            </div>

            <div className="bg-white rounded-2xl border border-stone-200 overflow-hidden shadow-sm">
              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead className="bg-stone-50 text-stone-600 font-bold border-b border-stone-200">
                    <tr>
                      <th className="py-3 px-4">Product / SKU</th>
                      <th className="py-3 px-4">Type</th>
                      <th className="py-3 px-4">Selling Price</th>
                      <th className="py-3 px-4">Physical Stock</th>
                      <th className="py-3 px-4">Reserved</th>
                      <th className="py-3 px-4">Available for Counter</th>
                      <th className="py-3 px-4">Status Toggle</th>
                      <th className="py-3 px-4 text-right">Quick Restock</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-stone-100">
                    {inventory
                      .filter((item) =>
                        item.product.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
                        item.product.category.toLowerCase().includes(searchQuery.toLowerCase())
                      )
                      .map((item) => {
                        const availableQty = Number(item.stock_quantity) - Number(item.reserved_quantity);
                        const isLoose = item.product.is_loose;

                        return (
                          <tr key={item.id} className="hover:bg-stone-50/60 transition-colors">
                            <td className="py-3 px-4">
                              <p className="font-bold text-stone-900">{item.product.name}</p>
                              {item.product.marathi_name && (
                                <p className="text-[11px] text-stone-400">{item.product.marathi_name}</p>
                              )}
                              <span className="text-[10px] text-stone-500 uppercase font-semibold">
                                {item.product.category}
                              </span>
                            </td>
                            <td className="py-3 px-4">
                              <span
                                className={`px-2 py-0.5 rounded text-[10px] font-black uppercase inline-flex items-center gap-1 ${
                                  isLoose
                                    ? "bg-amber-100 text-amber-800 border border-amber-300"
                                    : "bg-blue-100 text-blue-800 border border-blue-300"
                                }`}
                              >
                                {isLoose ? <Scale className="w-3 h-3" /> : <Box className="w-3 h-3" />}
                                {isLoose ? "Loose (Kg)" : "Packaged"}
                              </span>
                            </td>
                            <td className="py-3 px-4 font-mono font-bold text-stone-800">
                              ₹{Number(item.price).toFixed(2)} / {item.unit}
                            </td>
                            <td className="py-3 px-4 font-mono font-semibold text-stone-700">
                              {Number(item.stock_quantity).toFixed(isLoose ? 3 : 0)} {item.unit}
                            </td>
                            <td className="py-3 px-4 font-mono font-semibold text-amber-600">
                              {Number(item.reserved_quantity).toFixed(isLoose ? 3 : 0)} {item.unit}
                            </td>
                            <td className="py-3 px-4 font-mono font-bold">
                              <span
                                className={
                                  availableQty <= item.low_stock_threshold
                                    ? "text-red-600"
                                    : "text-emerald-700"
                                }
                              >
                                {availableQty.toFixed(isLoose ? 3 : 0)} {item.unit}
                              </span>
                            </td>
                            <td className="py-3 px-4">
                              <button
                                onClick={() => handleToggleAvailability(item)}
                                className={`px-2.5 py-1 rounded-full text-[11px] font-bold transition-all ${
                                  item.is_available
                                    ? "bg-emerald-100 text-emerald-800 hover:bg-emerald-200"
                                    : "bg-red-100 text-red-800 hover:bg-red-200"
                                }`}
                              >
                                {item.is_available ? "In Stock" : "Out of Stock"}
                              </button>
                            </td>
                            <td className="py-3 px-4 text-right">
                              <button
                                onClick={() => handleQuickRestock(item, isLoose ? 10 : 5)}
                                className="px-2 py-1 bg-stone-100 hover:bg-amber-100 hover:text-amber-900 text-stone-700 font-bold rounded-lg border border-stone-200 text-[11px] transition-colors"
                              >
                                +{isLoose ? "10 kg" : "5 packs"}
                              </button>
                            </td>
                          </tr>
                        );
                      })}
                  </tbody>
                </table>
              </div>
            </div>
          </div>
        ) : (
          /* ========================================================== */
          /* WALK-IN COUNTER POS TAB                                    */
          /* ========================================================== */
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            <div className="lg:col-span-2 space-y-4">
              <div className="bg-white p-4 rounded-2xl border border-stone-200 shadow-sm flex items-center justify-between">
                <div>
                  <h3 className="font-extrabold text-stone-900 text-sm">
                    Walk-in Counter Billing POS (Dharampeth Counter)
                  </h3>
                  <p className="text-xs text-stone-500">
                    Sells directly to walk-in customers while strictly protecting online-reserved inventory.
                  </p>
                </div>
                <Receipt className="w-6 h-6 text-amber-600" />
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                {inventory.map((item) => {
                  const availableQty = Number(item.stock_quantity) - Number(item.reserved_quantity);
                  const inCartQty = posCart[item.id] || 0;
                  const isLoose = item.product.is_loose;

                  return (
                    <div
                      key={item.id}
                      className="bg-white p-3.5 rounded-xl border border-stone-200 shadow-sm flex flex-col justify-between"
                    >
                      <div>
                        <div className="flex justify-between items-start">
                          <h4 className="font-bold text-xs text-stone-900">{item.product.name}</h4>
                          <span className="font-mono text-xs font-black text-amber-700">
                            ₹{item.price}
                          </span>
                        </div>
                        <p className="text-[11px] text-stone-500 mt-0.5">
                          Available: {availableQty.toFixed(isLoose ? 2 : 0)} {item.unit}
                        </p>
                      </div>

                      <div className="mt-3 flex items-center justify-between border-t border-stone-100 pt-2">
                        <div className="flex items-center gap-1.5">
                          <button
                            onClick={() => {
                              const step = isLoose ? 0.5 : 1;
                              setPosCart((prev) => ({
                                ...prev,
                                [item.id]: Math.max(0, (prev[item.id] || 0) - step),
                              }));
                            }}
                            className="w-7 h-7 rounded bg-stone-100 hover:bg-stone-200 text-stone-700 font-bold flex items-center justify-center text-xs"
                          >
                            <Minus className="w-3.5 h-3.5" />
                          </button>
                          <span className="font-mono text-xs font-black w-12 text-center">
                            {inCartQty.toFixed(isLoose ? 2 : 0)}
                          </span>
                          <button
                            onClick={() => {
                              const step = isLoose ? 0.5 : 1;
                              if (inCartQty + step <= availableQty) {
                                setPosCart((prev) => ({
                                  ...prev,
                                  [item.id]: (prev[item.id] || 0) + step,
                                }));
                              } else {
                                showToast("Cannot exceed available unreserved stock", "error");
                              }
                            }}
                            className="w-7 h-7 rounded bg-stone-100 hover:bg-stone-200 text-stone-700 font-bold flex items-center justify-center text-xs"
                          >
                            <Plus className="w-3.5 h-3.5" />
                          </button>
                        </div>

                        <span className="text-[11px] font-mono font-bold text-stone-700">
                          ₹{(inCartQty * item.price).toFixed(2)}
                        </span>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>

            {/* POS Receipt / Checkout Pane */}
            <div className="bg-white p-5 rounded-2xl border border-stone-200 shadow-sm flex flex-col justify-between h-fit sticky top-24">
              <div>
                <div className="border-b border-stone-200 pb-3 mb-3">
                  <h3 className="font-black text-stone-900 text-sm">Counter Bill Summary</h3>
                  <p className="text-xs text-stone-500">Shree Ganesh Kirana • Walk-in Sale</p>
                </div>

                <div className="space-y-2 mb-4 max-h-60 overflow-y-auto">
                  {Object.entries(posCart).filter(([_, qty]) => qty > 0).length === 0 ? (
                    <p className="text-xs text-stone-400 text-center py-8">
                      No items selected yet. Tap + to add items to counter bill.
                    </p>
                  ) : (
                    Object.entries(posCart)
                      .filter(([_, qty]) => qty > 0)
                      .map(([invId, qty]) => {
                        const invItem = inventory.find((i) => i.id === invId);
                        if (!invItem) return null;
                        const lineTotal = qty * invItem.price;

                        return (
                          <div key={invId} className="flex justify-between text-xs py-1 border-b border-stone-100">
                            <div>
                              <p className="font-bold text-stone-800">{invItem.product.name}</p>
                              <p className="text-[10px] text-stone-500">
                                {qty} {invItem.unit} × ₹{invItem.price}
                              </p>
                            </div>
                            <span className="font-mono font-bold text-stone-900">
                              ₹{lineTotal.toFixed(2)}
                            </span>
                          </div>
                        );
                      })
                  )}
                </div>
              </div>

              <div>
                <div className="border-t border-stone-200 pt-3 mb-4">
                  <div className="flex justify-between items-center text-sm font-black">
                    <span>Total Cash to Collect:</span>
                    <span className="text-amber-700 text-lg">
                      ₹
                      {Object.entries(posCart)
                        .reduce((sum, [invId, qty]) => {
                          const item = inventory.find((i) => i.id === invId);
                          return sum + (item ? item.price * qty : 0);
                        }, 0)
                        .toFixed(2)}
                    </span>
                  </div>
                </div>

                <button
                  onClick={handleExecuteCounterBill}
                  disabled={
                    posLoading ||
                    Object.entries(posCart).filter(([_, qty]) => qty > 0).length === 0
                  }
                  className="w-full py-3 bg-stone-900 hover:bg-stone-800 text-white text-xs font-bold rounded-xl shadow transition-colors flex items-center justify-center gap-2 disabled:opacity-50"
                >
                  <Receipt className="w-4 h-4 text-amber-400" />
                  {posLoading ? "Recording Bill & Deducting..." : "Complete Counter Cash Sale"}
                </button>
              </div>
            </div>
          </div>
        )}
      </main>
    </div>
  );
}
