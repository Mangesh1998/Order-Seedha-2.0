"use client";

import { useEffect, useState, useCallback } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import {
  ShoppingBag,
  Store,
  MapPin,
  Search,
  Plus,
  Minus,
  CheckCircle2,
  Clock,
  ArrowRight,
  LogOut,
  Scale,
  Box,
  Truck,
  CreditCard,
  AlertCircle,
  X,
  History,
} from "lucide-react";

interface Shop {
  id: string;
  name: string;
  address: string;
  city: string;
  phone: string;
  is_active: boolean;
}

interface InventoryProduct {
  id: string;
  shop_id: string;
  product_id: string;
  price: number;
  stock_quantity: number;
  reserved_quantity: number;
  unit: string;
  is_available: boolean;
  product: {
    id: string;
    name: string;
    marathi_name?: string;
    category: string;
    is_loose: boolean;
    base_unit: string;
    description?: string;
  };
}

interface CartItem {
  inventory: InventoryProduct;
  quantity: number;
}

interface CustomerOrder {
  id: string;
  created_at: string;
  status: string;
  total_amount: number;
  delivery_type: string;
  payment_method: string;
  order_items: {
    id: string;
    quantity: number;
    unit_price: number;
    total_price: number;
    unit: string;
    product: {
      name: string;
      is_loose: boolean;
    };
  }[];
}

export default function CustomerDashboard() {
  const router = useRouter();
  const supabase = createClient();

  const [shops, setShops] = useState<Shop[]>([]);
  const [selectedShopId, setSelectedShopId] = useState<string>("a0000000-0000-0000-0000-000000000001");
  const [inventory, setInventory] = useState<InventoryProduct[]>([]);
  const [loading, setLoading] = useState(true);
  const [cart, setCart] = useState<{ [inventoryId: string]: CartItem }>({});
  const [isCartOpen, setIsCartOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [selectedCategory, setSelectedCategory] = useState<string>("all");

  // User state & checkout
  const [user, setUser] = useState<any>(null);
  const [checkingOut, setCheckingOut] = useState(false);
  const [deliveryType, setDeliveryType] = useState<"pickup" | "delivery">("pickup");
  const [paymentMethod, setPaymentMethod] = useState<"cash" | "upi">("cash");
  const [orderSuccessId, setOrderSuccessId] = useState<string | null>(null);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  // Past Orders Tab
  const [activeView, setActiveView] = useState<"shop" | "orders">("shop");
  const [customerOrders, setCustomerOrders] = useState<CustomerOrder[]>([]);

  // 1. Check Auth
  useEffect(() => {
    const checkUser = async () => {
      const { data } = await supabase.auth.getUser();
      setUser(data.user);
    };
    checkUser();
  }, [supabase]);

  // 2. Fetch Shops
  useEffect(() => {
    const fetchShops = async () => {
      const { data } = await supabase.from("shops").select("*").order("name");
      if (data) setShops(data as Shop[]);
    };
    fetchShops();
  }, [supabase]);

  // 3. Fetch Inventory for selected shop
  const fetchShopInventory = useCallback(async (shopId: string) => {
    setLoading(true);
    try {
      const { data, error } = await supabase
        .from("shop_inventory")
        .select(`
          id, shop_id, product_id, price, stock_quantity, reserved_quantity,
          unit, is_available,
          product:products ( id, name, marathi_name, category, is_loose, base_unit, description )
        `)
        .eq("shop_id", shopId)
        .order("is_available", { ascending: false });

      if (error) throw error;
      setInventory((data as unknown as InventoryProduct[]) || []);
    } catch (err: any) {
      console.error("Fetch shop inventory error:", err);
    } finally {
      setLoading(false);
    }
  }, [supabase]);

  useEffect(() => {
    if (selectedShopId) {
      fetchShopInventory(selectedShopId);
    }
  }, [selectedShopId, fetchShopInventory]);

  // 4. Fetch Customer Orders
  const fetchCustomerOrders = useCallback(async () => {
    if (!user) return;
    try {
      const { data, error } = await supabase
        .from("orders")
        .select(`
          id, created_at, status, total_amount, delivery_type, payment_method,
          order_items (
            id, quantity, unit_price, total_price, unit,
            product:products ( name, is_loose )
          )
        `)
        .eq("customer_id", user.id)
        .order("created_at", { ascending: false });

      if (error) throw error;
      setCustomerOrders((data as unknown as CustomerOrder[]) || []);
    } catch (err: any) {
      console.error("Fetch customer orders error:", err);
    }
  }, [supabase, user]);

  useEffect(() => {
    if (user && activeView === "orders") {
      fetchCustomerOrders();
    }
  }, [user, activeView, fetchCustomerOrders]);

  // Cart operations
  const addToCart = (item: InventoryProduct, amount: number) => {
    setCart((prev) => {
      const current = prev[item.id]?.quantity || 0;
      const newQty = current + amount;
      if (newQty <= 0) {
        const copy = { ...prev };
        delete copy[item.id];
        return copy;
      }
      return {
        ...prev,
        [item.id]: {
          inventory: item,
          quantity: newQty,
        },
      };
    });
  };

  const cartItems = Object.values(cart);
  const cartSubtotal = cartItems.reduce(
    (sum, c) => sum + c.quantity * Number(c.inventory.price),
    0
  );

  // 5. Checkout
  const handlePlaceOrder = async () => {
    if (!user) {
      router.push("/login?redirect=/customer/dashboard");
      return;
    }

    if (cartItems.length === 0) return;

    setCheckingOut(true);
    setErrorMessage(null);

    try {
      const now = new Date();
      const autoCancelAt = new Date(now.getTime() + 15 * 60 * 1000); // 15-minute expiry

      // Insert Order
      const { data: orderData, error: orderError } = await (supabase
        .from("orders") as any)
        .insert({
          shop_id: selectedShopId,
          customer_id: user.id,
          total_amount: cartSubtotal,
          status: "pending",
          delivery_type: deliveryType,
          payment_method: paymentMethod,
          payment_status: "pending",
          auto_cancel_at: autoCancelAt.toISOString(),
          notes: "Placed via Order Seedha Customer App",
        })
        .select()
        .single();

      if (orderError) throw orderError;

      // Insert Order Items
      const orderItemsPayload = cartItems.map((c) => ({
        order_id: orderData.id,
        shop_inventory_id: c.inventory.id,
        product_id: c.inventory.product_id,
        quantity: c.quantity,
        unit_price: c.inventory.price,
        total_price: c.quantity * c.inventory.price,
        unit: c.inventory.unit,
      }));

      const { error: itemsError } = await (supabase
        .from("order_items") as any)
        .insert(orderItemsPayload);

      if (itemsError) throw itemsError;

      // Record initial status history
      await (supabase.from("order_status_history") as any).insert({
        order_id: orderData.id,
        from_status: null,
        to_status: "pending",
        changed_by_role: "customer",
        notes: "Order placed by customer, pending merchant acceptance",
      });

      setOrderSuccessId(orderData.id);
      setCart({});
      setIsCartOpen(false);
      setActiveView("orders");
      await fetchCustomerOrders();
    } catch (err: any) {
      setErrorMessage(err.message || "Failed to place order");
    } finally {
      setCheckingOut(false);
    }
  };

  const handleLogout = async () => {
    await supabase.auth.signOut();
    router.push("/login");
  };

  const categories = ["all", "Staples & Grains", "Packaged Foods", "Dairy & Oils", "Beverages", "Spices"];

  const filteredProducts = inventory.filter((item) => {
    const matchesSearch =
      item.product.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
      item.product.category.toLowerCase().includes(searchQuery.toLowerCase());
    const matchesCat =
      selectedCategory === "all" || item.product.category === selectedCategory;
    return matchesSearch && matchesCat;
  });

  return (
    <div className="min-h-screen bg-stone-50 flex flex-col">
      {/* Top Header */}
      <header className="bg-white border-b border-stone-200 sticky top-0 z-30 shadow-sm">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3.5 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-xl bg-emerald-600 text-white flex items-center justify-center font-bold shadow-md shadow-emerald-600/20">
              <ShoppingBag className="w-6 h-6" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h1 className="text-lg font-black text-stone-900 tracking-tight">
                  Order Seedha <span className="text-emerald-600">Customer</span>
                </h1>
                <span className="text-[10px] font-bold uppercase bg-emerald-50 text-emerald-700 px-2 py-0.5 rounded-full border border-emerald-200">
                  Nagpur Pilot
                </span>
              </div>
              <p className="text-xs text-stone-500">
                Fresh Kirana Groceries Delivered or Ready for Pickup
              </p>
            </div>
          </div>

          <div className="flex items-center gap-3">
            <button
              onClick={() => setActiveView(activeView === "shop" ? "orders" : "shop")}
              className={`flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold border transition-colors ${
                activeView === "orders"
                  ? "bg-emerald-600 text-white border-emerald-600"
                  : "bg-white text-stone-700 border-stone-200 hover:bg-stone-50"
              }`}
            >
              <History className="w-4 h-4" />
              <span>{activeView === "orders" ? "Back to Shop" : "My Orders"}</span>
            </button>

            {/* Cart Button */}
            <button
              onClick={() => setIsCartOpen(true)}
              className="relative p-2 rounded-xl bg-stone-900 text-white hover:bg-stone-800 transition-colors shadow-sm"
            >
              <ShoppingBag className="w-5 h-5 text-amber-400" />
              {cartItems.length > 0 && (
                <span className="absolute -top-1.5 -right-1.5 bg-amber-500 text-stone-950 text-[10px] font-black w-5 h-5 rounded-full flex items-center justify-center border-2 border-white">
                  {cartItems.length}
                </span>
              )}
            </button>

            {/* User Info / Logout */}
            {user ? (
              <button
                onClick={handleLogout}
                className="p-2 rounded-xl bg-stone-100 hover:bg-stone-200 text-stone-600 transition-colors"
                title="Sign Out"
              >
                <LogOut className="w-4 h-4" />
              </button>
            ) : (
              <button
                onClick={() => router.push("/login")}
                className="text-xs font-bold text-emerald-700 hover:underline"
              >
                Sign In
              </button>
            )}
          </div>
        </div>

        {/* Shop Selector Dropdown */}
        <div className="bg-stone-50 border-t border-stone-200 px-4 py-2.5">
          <div className="max-w-7xl mx-auto flex items-center gap-2 text-xs">
            <Store className="w-4 h-4 text-emerald-700 flex-shrink-0" />
            <span className="font-semibold text-stone-600">Select Pilot Shop:</span>
            <select
              value={selectedShopId}
              onChange={(e) => setSelectedShopId(e.target.value)}
              className="bg-white border border-stone-300 rounded-lg px-2.5 py-1 text-xs font-bold text-stone-800 focus:outline-none focus:ring-2 focus:ring-emerald-500"
            >
              {shops.map((shop) => (
                <option key={shop.id} value={shop.id}>
                  {shop.name} ({shop.address}) {shop.id === "a0000000-0000-0000-0000-000000000001" ? "★ Pilot Active" : ""}
                </option>
              ))}
            </select>
          </div>
        </div>
      </header>

      {/* Main View */}
      <main className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 flex-1 w-full">
        {orderSuccessId && (
          <div className="mb-6 p-4 rounded-2xl bg-emerald-50 border border-emerald-200 text-emerald-900 flex items-start justify-between shadow-sm">
            <div className="flex items-start gap-3">
              <CheckCircle2 className="w-6 h-6 text-emerald-600 flex-shrink-0 mt-0.5" />
              <div>
                <p className="font-extrabold text-sm">
                  Order #{orderSuccessId.slice(0, 8)} Placed Successfully!
                </p>
                <p className="text-xs text-emerald-800 mt-1">
                  Sent directly to Shree Ganesh Kirana terminal. Ramesh-ji has 15 minutes to accept and reserve your items.
                </p>
              </div>
            </div>
            <button
              onClick={() => setOrderSuccessId(null)}
              className="text-emerald-700 hover:text-emerald-900"
            >
              <X className="w-4 h-4" />
            </button>
          </div>
        )}

        {activeView === "orders" ? (
          /* ========================================================== */
          /* CUSTOMER ORDERS VIEW                                       */
          /* ========================================================== */
          <div className="space-y-4">
            <div className="flex items-center justify-between">
              <h2 className="text-base font-extrabold text-stone-900">My Recent Orders</h2>
              <button
                onClick={fetchCustomerOrders}
                className="text-xs font-bold text-emerald-700 hover:underline"
              >
                Refresh Status
              </button>
            </div>

            {customerOrders.length === 0 ? (
              <div className="bg-white rounded-2xl p-12 text-center border border-stone-200">
                <ShoppingBag className="w-12 h-12 text-stone-300 mx-auto mb-3" />
                <h3 className="text-sm font-bold text-stone-800">No orders placed yet</h3>
                <p className="text-xs text-stone-500 mt-1">
                  Select items from Shree Ganesh Kirana and place your first grocery order!
                </p>
              </div>
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                {customerOrders.map((ord) => (
                  <div
                    key={ord.id}
                    className="bg-white p-5 rounded-2xl border border-stone-200 shadow-sm flex flex-col justify-between"
                  >
                    <div>
                      <div className="flex justify-between items-start mb-3">
                        <div>
                          <span className="font-mono text-xs font-black text-stone-900">
                            #{ord.id.slice(0, 8)}
                          </span>
                          <p className="text-[11px] text-stone-400">
                            {new Date(ord.created_at).toLocaleString()}
                          </p>
                        </div>
                        <span
                          className={`text-[10px] font-black uppercase px-2 py-0.5 rounded-full ${
                            ord.status === "pending"
                              ? "bg-amber-100 text-amber-800 animate-pulse"
                              : ord.status === "accepted"
                              ? "bg-blue-100 text-blue-800"
                              : ord.status === "preparing"
                              ? "bg-indigo-100 text-indigo-800"
                              : ord.status === "ready"
                              ? "bg-purple-100 text-purple-800"
                              : ord.status === "completed"
                              ? "bg-emerald-100 text-emerald-800"
                              : "bg-stone-100 text-stone-600"
                          }`}
                        >
                          {ord.status}
                        </span>
                      </div>

                      <div className="border-t border-stone-100 pt-2 space-y-1.5 text-xs">
                        {ord.order_items.map((oi) => (
                          <div key={oi.id} className="flex justify-between text-stone-700">
                            <span>
                              {oi.product?.name} ({oi.quantity} {oi.unit})
                            </span>
                            <span className="font-mono font-semibold">
                              ₹{Number(oi.total_price).toFixed(2)}
                            </span>
                          </div>
                        ))}
                      </div>
                    </div>

                    <div className="border-t border-stone-100 pt-3 mt-3 flex justify-between items-center text-xs">
                      <span className="text-stone-500">
                        {ord.delivery_type === "pickup" ? "Store Pickup" : "Doorstep Delivery"} •{" "}
                        {ord.payment_method.toUpperCase()}
                      </span>
                      <span className="font-mono font-black text-stone-900 text-sm">
                        ₹{Number(ord.total_amount).toFixed(2)}
                      </span>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        ) : (
          /* ========================================================== */
          /* STOREFRONT CATALOGUE VIEW                                  */
          /* ========================================================== */
          <div className="space-y-6">
            {/* Search & Categories */}
            <div className="space-y-3">
              <div className="relative">
                <Search className="w-5 h-5 text-stone-400 absolute left-3.5 top-3" />
                <input
                  type="text"
                  placeholder="Search staples, spices, rice, dairy, biscuits..."
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  className="w-full pl-11 pr-4 py-2.5 text-sm bg-white border border-stone-300 rounded-xl shadow-sm focus:outline-none focus:ring-2 focus:ring-emerald-500"
                />
              </div>

              {/* Category Pills */}
              <div className="flex gap-2 overflow-x-auto pb-1 text-xs font-semibold">
                {categories.map((cat) => (
                  <button
                    key={cat}
                    onClick={() => setSelectedCategory(cat)}
                    className={`px-3.5 py-1.5 rounded-full whitespace-nowrap transition-colors ${
                      selectedCategory === cat
                        ? "bg-stone-900 text-white"
                        : "bg-white text-stone-600 border border-stone-200 hover:bg-stone-100"
                    }`}
                  >
                    {cat === "all" ? "All Groceries" : cat}
                  </button>
                ))}
              </div>
            </div>

            {/* Product Grid */}
            {loading ? (
              <div className="text-center py-16 text-stone-400 text-xs font-semibold">
                Loading catalogue items...
              </div>
            ) : filteredProducts.length === 0 ? (
              <div className="text-center py-16 bg-white rounded-2xl border border-stone-200">
                <p className="text-stone-500 text-xs">No matching products found in this store.</p>
              </div>
            ) : (
              <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-4">
                {filteredProducts.map((item) => {
                  const isLoose = item.product.is_loose;
                  const inCartQty = cart[item.id]?.quantity || 0;
                  const isAvailable = item.is_available && item.stock_quantity > 0;

                  return (
                    <div
                      key={item.id}
                      className="bg-white rounded-2xl p-4 border border-stone-200 shadow-sm flex flex-col justify-between hover:shadow-md transition-shadow"
                    >
                      <div>
                        {/* Type Badge */}
                        <div className="flex justify-between items-start mb-2">
                          <span
                            className={`px-2 py-0.5 rounded text-[10px] font-black uppercase inline-flex items-center gap-1 ${
                              isLoose
                                ? "bg-amber-100 text-amber-800 border border-amber-300"
                                : "bg-blue-100 text-blue-800 border border-blue-300"
                            }`}
                          >
                            {isLoose ? <Scale className="w-3 h-3" /> : <Box className="w-3 h-3" />}
                            {isLoose ? "Loose (By Weight)" : "Packaged Pack"}
                          </span>
                          {!isAvailable && (
                            <span className="text-[10px] font-bold text-red-600 bg-red-50 px-2 py-0.5 rounded">
                              Out of Stock
                            </span>
                          )}
                        </div>

                        {/* Product Title & Details */}
                        <h3 className="font-bold text-stone-900 text-sm leading-tight">
                          {item.product.name}
                        </h3>
                        {item.product.marathi_name && (
                          <p className="text-[11px] text-stone-400 mt-0.5">
                            {item.product.marathi_name}
                          </p>
                        )}
                        <span className="text-[10px] text-stone-400 uppercase font-semibold block mt-1">
                          {item.product.category}
                        </span>
                      </div>

                      {/* Pricing & Cart Action */}
                      <div className="mt-4 border-t border-stone-100 pt-3 flex items-center justify-between">
                        <div>
                          <span className="text-base font-black text-stone-900 font-mono">
                            ₹{item.price}
                          </span>
                          <span className="text-[11px] text-stone-500 ml-1">/ {item.unit}</span>
                        </div>

                        {isAvailable ? (
                          inCartQty > 0 ? (
                            <div className="flex items-center gap-1.5 bg-emerald-50 border border-emerald-300 rounded-lg p-0.5">
                              <button
                                onClick={() => addToCart(item, isLoose ? -0.5 : -1)}
                                className="w-6 h-6 rounded bg-emerald-600 text-white font-bold flex items-center justify-center text-xs hover:bg-emerald-700"
                              >
                                <Minus className="w-3.5 h-3.5" />
                              </button>
                              <span className="font-mono text-xs font-bold text-emerald-950 px-1">
                                {isLoose ? inCartQty.toFixed(2) : inCartQty}
                              </span>
                              <button
                                onClick={() => addToCart(item, isLoose ? 0.5 : 1)}
                                className="w-6 h-6 rounded bg-emerald-600 text-white font-bold flex items-center justify-center text-xs hover:bg-emerald-700"
                              >
                                <Plus className="w-3.5 h-3.5" />
                              </button>
                            </div>
                          ) : (
                            <button
                              onClick={() => addToCart(item, isLoose ? 0.5 : 1)}
                              className="px-3 py-1.5 bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold rounded-lg shadow-sm transition-colors flex items-center gap-1"
                            >
                              <Plus className="w-3.5 h-3.5" />
                              Add
                            </button>
                          )
                        ) : (
                          <span className="text-[11px] font-semibold text-stone-400">Unavailable</span>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        )}
      </main>

      {/* Slide-over Cart Drawer */}
      {isCartOpen && (
        <div className="fixed inset-0 z-50 overflow-hidden bg-black/40 backdrop-blur-sm flex justify-end">
          <div className="w-full max-w-md bg-white h-full shadow-2xl flex flex-col justify-between p-6">
            <div>
              <div className="flex items-center justify-between pb-4 border-b border-stone-200">
                <div className="flex items-center gap-2">
                  <ShoppingBag className="w-5 h-5 text-emerald-600" />
                  <h3 className="font-black text-stone-900 text-base">Your Grocery Basket</h3>
                </div>
                <button
                  onClick={() => setIsCartOpen(false)}
                  className="p-1 rounded-lg text-stone-400 hover:text-stone-700 hover:bg-stone-100"
                >
                  <X className="w-5 h-5" />
                </button>
              </div>

              {errorMessage && (
                <div className="mt-3 p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs">
                  {errorMessage}
                </div>
              )}

              {/* Cart Items List */}
              <div className="mt-4 space-y-3 max-h-[45vh] overflow-y-auto pr-1">
                {cartItems.length === 0 ? (
                  <p className="text-center py-12 text-xs text-stone-400">
                    Your cart is currently empty.
                  </p>
                ) : (
                  cartItems.map((c) => {
                    const isLoose = c.inventory.product.is_loose;
                    return (
                      <div
                        key={c.inventory.id}
                        className="flex justify-between items-center py-2 border-b border-stone-100 text-xs"
                      >
                        <div>
                          <p className="font-bold text-stone-900">{c.inventory.product.name}</p>
                          <p className="text-[10px] text-stone-400">
                            {c.quantity} {c.inventory.unit} × ₹{c.inventory.price}
                          </p>
                        </div>
                        <div className="flex items-center gap-2">
                          <span className="font-mono font-bold text-stone-900">
                            ₹{(c.quantity * c.inventory.price).toFixed(2)}
                          </span>
                          <button
                            onClick={() => addToCart(c.inventory, -c.quantity)}
                            className="text-stone-400 hover:text-red-600 text-xs font-bold px-1"
                          >
                            ✕
                          </button>
                        </div>
                      </div>
                    );
                  })
                )}
              </div>
            </div>

            {/* Bottom Checkout Details */}
            {cartItems.length > 0 && (
              <div className="border-t border-stone-200 pt-4 space-y-4">
                {/* Delivery Option */}
                <div>
                  <label className="block text-[11px] font-bold text-stone-600 uppercase mb-1">
                    Fulfillment Mode
                  </label>
                  <div className="grid grid-cols-2 gap-2 text-xs">
                    <button
                      onClick={() => setDeliveryType("pickup")}
                      className={`p-2.5 rounded-xl border text-left font-bold flex items-center gap-2 transition-all ${
                        deliveryType === "pickup"
                          ? "border-emerald-600 bg-emerald-50 text-emerald-900"
                          : "border-stone-200 text-stone-600 hover:bg-stone-50"
                      }`}
                    >
                      <Store className="w-4 h-4" />
                      <div>
                        <span>Store Pickup</span>
                        <span className="block text-[10px] font-normal text-stone-500">
                          Dharampeth Counter
                        </span>
                      </div>
                    </button>

                    <button
                      onClick={() => setDeliveryType("delivery")}
                      className={`p-2.5 rounded-xl border text-left font-bold flex items-center gap-2 transition-all ${
                        deliveryType === "delivery"
                          ? "border-emerald-600 bg-emerald-50 text-emerald-900"
                          : "border-stone-200 text-stone-600 hover:bg-stone-50"
                      }`}
                    >
                      <Truck className="w-4 h-4" />
                      <div>
                        <span>Home Delivery</span>
                        <span className="block text-[10px] font-normal text-stone-500">
                          Pilot Radius (Free)
                        </span>
                      </div>
                    </button>
                  </div>
                </div>

                {/* Payment Option */}
                <div>
                  <label className="block text-[11px] font-bold text-stone-600 uppercase mb-1">
                    Payment Mode
                  </label>
                  <div className="grid grid-cols-2 gap-2 text-xs">
                    <button
                      onClick={() => setPaymentMethod("cash")}
                      className={`p-2 rounded-xl border font-bold text-center ${
                        paymentMethod === "cash"
                          ? "border-emerald-600 bg-emerald-50 text-emerald-900"
                          : "border-stone-200 text-stone-600"
                      }`}
                    >
                      Cash on Counter / Delivery
                    </button>
                    <button
                      onClick={() => setPaymentMethod("upi")}
                      className={`p-2 rounded-xl border font-bold text-center ${
                        paymentMethod === "upi"
                          ? "border-emerald-600 bg-emerald-50 text-emerald-900"
                          : "border-stone-200 text-stone-600"
                      }`}
                    >
                      UPI (Simulated)
                    </button>
                  </div>
                </div>

                {/* Total & Submit */}
                <div className="pt-2 border-t border-stone-200 flex justify-between items-center text-sm font-black">
                  <span>Total Amount:</span>
                  <span className="text-emerald-700 text-lg font-mono">
                    ₹{cartSubtotal.toFixed(2)}
                  </span>
                </div>

                <button
                  onClick={handlePlaceOrder}
                  disabled={checkingOut}
                  className="w-full py-3 bg-stone-900 hover:bg-stone-800 text-white text-xs font-bold rounded-xl shadow-lg transition-colors flex items-center justify-center gap-2 disabled:opacity-50"
                >
                  <CheckCircle2 className="w-4 h-4 text-emerald-400" />
                  {checkingOut ? "Sending Order to Shop..." : "Place Seedha Order (15-Min Hold)"}
                </button>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
