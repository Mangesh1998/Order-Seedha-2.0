-- =============================================================================
-- ORDER SEEDHA 2.0: MIGRATION 01 - CORE DATABASE SCHEMA
-- =============================================================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. PROFILES (Extends Supabase auth.users)
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL UNIQUE,
    full_name TEXT NOT NULL,
    phone TEXT,
    role TEXT NOT NULL DEFAULT 'customer' CHECK (role IN ('customer', 'merchant', 'admin')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- Trigger to prevent role escalation by non-service_role callers
CREATE OR REPLACE FUNCTION public.prevent_role_escalation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role AND current_setting('request.jwt.claim.role', true) != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: Role modification is restricted to platform administrators.';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_prevent_role_escalation
BEFORE UPDATE OF role ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.prevent_role_escalation();

-- 2. SHOPS (Nagpur pilot kirana stores)
CREATE TABLE public.shops (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    owner_name TEXT NOT NULL,
    address TEXT NOT NULL,
    phone TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    is_accepting_orders BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 3. SHOP MEMBERS (Staff and merchant associations)
CREATE TABLE public.shop_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'owner' CHECK (role IN ('owner', 'staff')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE(shop_id, user_id)
);

-- 4. PRODUCTS (Master catalogue SKUs)
CREATE TABLE public.products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    product_type TEXT NOT NULL CHECK (product_type IN ('packaged', 'loose')),
    base_unit TEXT NOT NULL CHECK (base_unit IN ('piece', 'pack', 'kg', 'g', 'liter')),
    description TEXT,
    image_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 5. SHOP INVENTORY (Per-store stock & pricing)
CREATE TABLE public.shop_inventory (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    price NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    stock_quantity NUMERIC(10,3) NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
    reserved_quantity NUMERIC(10,3) NOT NULL DEFAULT 0 CHECK (reserved_quantity >= 0),
    base_unit TEXT NOT NULL,
    low_stock_threshold NUMERIC(10,3) NOT NULL DEFAULT 5,
    is_available BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CONSTRAINT chk_available_stock_non_negative CHECK ((stock_quantity - reserved_quantity) >= 0),
    UNIQUE(shop_id, product_id)
);

-- 6. ORDERS
CREATE TABLE public.orders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE RESTRICT,
    customer_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (
        status IN ('pending', 'accepted', 'preparing', 'ready', 'completed', 'cancelled')
    ),
    subtotal NUMERIC(10,2) NOT NULL CHECK (subtotal >= 0),
    delivery_fee NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
    total_amount NUMERIC(10,2) NOT NULL CHECK (total_amount >= 0),
    payment_method TEXT NOT NULL CHECK (payment_method IN ('upi', 'card', 'cod')),
    simulated_payment_status TEXT NOT NULL DEFAULT 'simulated_pending' CHECK (
        simulated_payment_status IN ('simulated_pending', 'simulated_success', 'simulated_failed')
    ),
    collection_status TEXT NOT NULL DEFAULT 'uncollected' CHECK (
        collection_status IN ('uncollected', 'collected_at_counter', 'collected_cod')
    ),
    cancellation_reason TEXT,
    auto_cancel_at TIMESTAMPTZ NOT NULL DEFAULT (timezone('utc'::text, now()) + INTERVAL '15 minutes'),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 7. ORDER ITEMS
CREATE TABLE public.order_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    shop_inventory_id UUID NOT NULL REFERENCES public.shop_inventory(id) ON DELETE RESTRICT,
    product_name_snapshot TEXT NOT NULL,
    unit_chosen TEXT NOT NULL,
    quantity NUMERIC(10,3) NOT NULL CHECK (quantity > 0),
    normalized_base_quantity NUMERIC(10,3) NOT NULL CHECK (normalized_base_quantity > 0),
    unit_price NUMERIC(10,2) NOT NULL CHECK (unit_price >= 0),
    total_price NUMERIC(10,2) NOT NULL CHECK (total_price >= 0)
);

-- 8. ORDER STATUS EVENTS (Immutable audit trail)
CREATE TABLE public.order_status_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    from_status TEXT NOT NULL,
    to_status TEXT NOT NULL,
    changed_by UUID REFERENCES public.profiles(id),
    notes_or_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 9. INVENTORY MOVEMENTS (Immutable stock audit ledger)
CREATE TABLE public.inventory_movements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_inventory_id UUID NOT NULL REFERENCES public.shop_inventory(id) ON DELETE RESTRICT,
    order_id UUID REFERENCES public.orders(id) ON DELETE SET NULL,
    billing_reference TEXT,
    actor_id UUID REFERENCES public.profiles(id),
    actor_type TEXT NOT NULL DEFAULT 'user' CHECK (actor_type IN ('user', 'system')),
    movement_type TEXT NOT NULL CHECK (
        movement_type IN (
            'order_reservation',
            'order_release',
            'order_fulfillment',
            'counter_sale',
            'stock_inward',
            'manual_correction',
            'damage_spoilage'
        )
    ),
    quantity_change NUMERIC(10,3) NOT NULL DEFAULT 0,
    reserved_change NUMERIC(10,3) NOT NULL DEFAULT 0,
    physical_stock_before NUMERIC(10,3) NOT NULL,
    physical_stock_after NUMERIC(10,3) NOT NULL,
    reserved_stock_before NUMERIC(10,3) NOT NULL,
    reserved_stock_after NUMERIC(10,3) NOT NULL,
    reason TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CONSTRAINT chk_inventory_actor_integrity CHECK (
        (actor_type = 'user' AND actor_id IS NOT NULL) OR
        (actor_type = 'system')
    )
);

-- 10. SYSTEM SETTINGS & AUDIT
CREATE TABLE public.system_settings (
    key TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

INSERT INTO public.system_settings (key, value)
VALUES ('demo_reset_lock', '{"last_reset_at": "1970-01-01T00:00:00Z"}'::jsonb)
ON CONFLICT (key) DO NOTHING;

-- 11. HIGH-PERFORMANCE FOREIGN KEY & EXPIRY INDEXES
CREATE INDEX IF NOT EXISTS idx_orders_shop_status ON public.orders(shop_id, status);
CREATE INDEX IF NOT EXISTS idx_orders_customer ON public.orders(customer_id);
CREATE INDEX IF NOT EXISTS idx_orders_pending_expiry ON public.orders(auto_cancel_at) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_order_items_order ON public.order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_inventory ON public.order_items(shop_inventory_id);
CREATE INDEX IF NOT EXISTS idx_inventory_movements_inventory ON public.inventory_movements(shop_inventory_id);
CREATE INDEX IF NOT EXISTS idx_shop_inventory_shop ON public.shop_inventory(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_members_user ON public.shop_members(user_id);
