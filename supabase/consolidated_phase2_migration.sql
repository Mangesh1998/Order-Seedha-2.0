-- =============================================================================
-- ORDER SEEDHA 2.0: COMPLETE PHASE 2 CONSOLIDATED DATABASE SETUP
-- Apply this file in the Supabase SQL Editor:
-- https://supabase.com/dashboard/project/zliiadjihvxzoupygsrw/sql/new
-- =============================================================================

-- =============================================================================
-- PART 1: CORE RELATIONAL SCHEMA & CONSTRAINTS
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. PROFILES (Extends Supabase auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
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

DROP TRIGGER IF EXISTS trg_prevent_role_escalation ON public.profiles;
CREATE TRIGGER trg_prevent_role_escalation
BEFORE UPDATE OF role ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.prevent_role_escalation();

-- 2. SHOPS (Nagpur pilot kirana stores)
CREATE TABLE IF NOT EXISTS public.shops (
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
CREATE TABLE IF NOT EXISTS public.shop_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'owner' CHECK (role IN ('owner', 'staff')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE(shop_id, user_id)
);

-- 4. PRODUCTS (Master catalogue SKUs)
CREATE TABLE IF NOT EXISTS public.products (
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
CREATE TABLE IF NOT EXISTS public.shop_inventory (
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
CREATE TABLE IF NOT EXISTS public.orders (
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
CREATE TABLE IF NOT EXISTS public.order_items (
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
CREATE TABLE IF NOT EXISTS public.order_status_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    from_status TEXT NOT NULL,
    to_status TEXT NOT NULL,
    changed_by UUID REFERENCES public.profiles(id),
    notes_or_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 9. INVENTORY MOVEMENTS (Immutable stock audit ledger)
CREATE TABLE IF NOT EXISTS public.inventory_movements (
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

-- 10. SYSTEM SETTINGS
CREATE TABLE IF NOT EXISTS public.system_settings (
    key TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

INSERT INTO public.system_settings (key, value)
VALUES ('demo_reset_lock', '{"last_reset_at": "1970-01-01T00:00:00Z"}'::jsonb)
ON CONFLICT (key) DO NOTHING;

-- Performance Indexes
CREATE INDEX IF NOT EXISTS idx_orders_shop_status ON public.orders(shop_id, status);
CREATE INDEX IF NOT EXISTS idx_orders_customer ON public.orders(customer_id);
CREATE INDEX IF NOT EXISTS idx_orders_pending_expiry ON public.orders(auto_cancel_at) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_order_items_order ON public.order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_inventory ON public.order_items(shop_inventory_id);
CREATE INDEX IF NOT EXISTS idx_inventory_movements_inventory ON public.inventory_movements(shop_inventory_id);
CREATE INDEX IF NOT EXISTS idx_shop_inventory_shop ON public.shop_inventory(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_members_user ON public.shop_members(user_id);

-- =============================================================================
-- PART 2: PROCEDURES, TRIGGERS & ROW LEVEL SECURITY
-- =============================================================================

-- Auth Signup Trigger
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_role TEXT := 'customer';
    v_full_name TEXT;
    v_shree_ganesh_id UUID := 'a0000000-0000-0000-0000-000000000001';
BEGIN
    v_full_name := COALESCE(
        NEW.raw_user_meta_data->>'full_name',
        split_part(NEW.email, '@', 1)
    );

    IF NEW.email = 'merchant.ramesh@orderseedha.local' THEN
        v_role := 'merchant';
        v_full_name := 'Ramesh-ji (Shree Ganesh Kirana)';
    ELSIF NEW.email = 'admin.lead@orderseedha.local' THEN
        v_role := 'admin';
        v_full_name := 'Pilot Lead (Nagpur Admin)';
    ELSIF NEW.email = 'customer.priya@orderseedha.local' THEN
        v_role := 'customer';
        v_full_name := 'Priya Sharma (Dharampeth)';
    ELSE
        v_role := 'customer';
    END IF;

    INSERT INTO public.profiles (id, email, full_name, phone, role)
    VALUES (NEW.id, NEW.email, v_full_name, NEW.phone, v_role)
    ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        full_name = EXCLUDED.full_name;

    IF NEW.email = 'merchant.ramesh@orderseedha.local' THEN
        INSERT INTO public.shop_members (shop_id, user_id, role)
        VALUES (v_shree_ganesh_id, NEW.id, 'owner')
        ON CONFLICT (shop_id, user_id) DO NOTHING;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Atomic Order Acceptance
CREATE OR REPLACE FUNCTION public.accept_order_and_reserve(p_order_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop_id UUID;
    v_order_status TEXT;
    v_auto_cancel_at TIMESTAMPTZ;
    v_item RECORD;
    v_available NUMERIC;
    v_insufficient_item TEXT;
BEGIN
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthenticated');
    END IF;

    SELECT shop_id, status, auto_cancel_at 
    INTO v_shop_id, v_order_status, v_auto_cancel_at
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = v_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized_shop_access');
    END IF;

    IF v_order_status = 'accepted' THEN
        RETURN jsonb_build_object('success', true, 'order_status', 'accepted', 'already_accepted', true);
    END IF;

    IF v_order_status != 'pending' THEN
        RETURN jsonb_build_object('success', false, 'error', 'invalid_state', 'current_status', v_order_status);
    END IF;

    IF v_auto_cancel_at <= timezone('utc'::text, now()) THEN
        UPDATE public.orders
        SET status = 'cancelled',
            cancellation_reason = 'Auto-cancelled: Expired after 15 minutes unaccepted',
            updated_at = timezone('utc'::text, now())
        WHERE id = p_order_id;

        INSERT INTO public.order_status_events (
            order_id, from_status, to_status, changed_by, notes_or_reason
        ) VALUES (
            p_order_id, 'pending', 'cancelled', v_caller_id,
            'Order expired upon acceptance attempt (15-min window passed)'
        );

        RETURN jsonb_build_object('success', false, 'error', 'order_expired', 'order_status', 'cancelled');
    END IF;

    PERFORM id FROM public.shop_inventory
    WHERE id IN (SELECT shop_inventory_id FROM public.order_items WHERE order_id = p_order_id)
    ORDER BY id ASC
    FOR UPDATE;

    FOR v_item IN (
        SELECT oi.shop_inventory_id, oi.normalized_base_quantity, oi.product_name_snapshot,
               si.stock_quantity, si.reserved_quantity
        FROM public.order_items oi
        JOIN public.shop_inventory si ON si.id = oi.shop_inventory_id
        WHERE oi.order_id = p_order_id
    ) LOOP
        v_available := v_item.stock_quantity - v_item.reserved_quantity;

        IF v_available < v_item.normalized_base_quantity THEN
            v_insufficient_item := v_item.product_name_snapshot;

            UPDATE public.orders
            SET status = 'cancelled',
                cancellation_reason = 'Out of Stock: ' || v_insufficient_item,
                updated_at = timezone('utc'::text, now())
            WHERE id = p_order_id;

            INSERT INTO public.order_status_events (
                order_id, from_status, to_status, changed_by, notes_or_reason
            ) VALUES (
                p_order_id, 'pending', 'cancelled', v_caller_id,
                'Order auto-cancelled during acceptance: Insufficient stock for ' || v_insufficient_item
            );

            RETURN jsonb_build_object(
                'success', false,
                'error', 'insufficient_stock',
                'item_name', v_insufficient_item,
                'order_status', 'cancelled'
            );
        END IF;
    END LOOP;

    FOR v_item IN (
        SELECT oi.shop_inventory_id, oi.normalized_base_quantity,
               si.stock_quantity, si.reserved_quantity
        FROM public.order_items oi
        JOIN public.shop_inventory si ON si.id = oi.shop_inventory_id
        WHERE oi.order_id = p_order_id
    ) LOOP
        UPDATE public.shop_inventory
        SET reserved_quantity = reserved_quantity + v_item.normalized_base_quantity,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_item.shop_inventory_id;

        INSERT INTO public.inventory_movements (
            shop_inventory_id, order_id, actor_id, actor_type, movement_type,
            quantity_change, reserved_change,
            physical_stock_before, physical_stock_after,
            reserved_stock_before, reserved_stock_after,
            reason
        ) VALUES (
            v_item.shop_inventory_id, p_order_id, v_caller_id, 'user', 'order_reservation',
            0, v_item.normalized_base_quantity,
            v_item.stock_quantity, v_item.stock_quantity,
            v_item.reserved_quantity, v_item.reserved_quantity + v_item.normalized_base_quantity,
            'Stock reserved for accepted order'
        );
    END LOOP;

    UPDATE public.orders
    SET status = 'accepted', updated_at = timezone('utc'::text, now())
    WHERE id = p_order_id;

    INSERT INTO public.order_status_events (
        order_id, from_status, to_status, changed_by, notes_or_reason
    ) VALUES (
        p_order_id, 'pending', 'accepted', v_caller_id,
        'Order accepted by shop merchant; stock reserved'
    );

    RETURN jsonb_build_object('success', true, 'order_status', 'accepted');
END;
$$;

-- Atomic Order Completion
CREATE OR REPLACE FUNCTION public.complete_order_and_deduct(p_order_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop_id UUID;
    v_order_status TEXT;
    v_item RECORD;
BEGIN
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthenticated');
    END IF;

    SELECT shop_id, status 
    INTO v_shop_id, v_order_status
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = v_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized_shop_access');
    END IF;

    IF v_order_status = 'completed' THEN
        RETURN jsonb_build_object('success', true, 'order_status', 'completed', 'already_completed', true);
    END IF;

    IF v_order_status NOT IN ('accepted', 'preparing', 'ready') THEN
        RETURN jsonb_build_object('success', false, 'error', 'invalid_state', 'current_status', v_order_status);
    END IF;

    PERFORM id FROM public.shop_inventory
    WHERE id IN (SELECT shop_inventory_id FROM public.order_items WHERE order_id = p_order_id)
    ORDER BY id ASC
    FOR UPDATE;

    FOR v_item IN (
        SELECT oi.shop_inventory_id, oi.normalized_base_quantity,
               si.stock_quantity, si.reserved_quantity
        FROM public.order_items oi
        JOIN public.shop_inventory si ON si.id = oi.shop_inventory_id
        WHERE oi.order_id = p_order_id
    ) LOOP
        UPDATE public.shop_inventory
        SET stock_quantity = stock_quantity - v_item.normalized_base_quantity,
            reserved_quantity = reserved_quantity - v_item.normalized_base_quantity,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_item.shop_inventory_id;

        INSERT INTO public.inventory_movements (
            shop_inventory_id, order_id, actor_id, actor_type, movement_type,
            quantity_change, reserved_change,
            physical_stock_before, physical_stock_after,
            reserved_stock_before, reserved_stock_after,
            reason
        ) VALUES (
            v_item.shop_inventory_id, p_order_id, v_caller_id, 'user', 'order_fulfillment',
            -v_item.normalized_base_quantity, -v_item.normalized_base_quantity,
            v_item.stock_quantity, v_item.stock_quantity - v_item.normalized_base_quantity,
            v_item.reserved_quantity, v_item.reserved_quantity - v_item.normalized_base_quantity,
            'Order completed and fulfilled; physical stock deducted'
        );
    END LOOP;

    UPDATE public.orders
    SET status = 'completed',
        collection_status = 'collected_at_counter',
        updated_at = timezone('utc'::text, now())
    WHERE id = p_order_id;

    INSERT INTO public.order_status_events (
        order_id, from_status, to_status, changed_by, notes_or_reason
    ) VALUES (
        p_order_id, v_order_status, 'completed', v_caller_id,
        'Order handed over/collected; stock finalized'
    );

    RETURN jsonb_build_object('success', true, 'order_status', 'completed');
END;
$$;

-- Atomic Order Cancellation
CREATE OR REPLACE FUNCTION public.cancel_order_and_release(p_order_id UUID, p_reason TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop_id UUID;
    v_customer_id UUID;
    v_order_status TEXT;
    v_item RECORD;
BEGIN
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthenticated');
    END IF;

    SELECT shop_id, customer_id, status 
    INTO v_shop_id, v_customer_id, v_order_status
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    IF v_customer_id = v_caller_id THEN
        IF v_order_status != 'pending' THEN
            RETURN jsonb_build_object('success', false, 'error', 'customer_cannot_cancel_accepted_order');
        END IF;
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM public.shop_members 
            WHERE shop_id = v_shop_id AND user_id = v_caller_id
        ) AND NOT EXISTS (
            SELECT 1 FROM public.profiles 
            WHERE id = v_caller_id AND role = 'admin'
        ) THEN
            RETURN jsonb_build_object('success', false, 'error', 'unauthorized');
        END IF;
    END IF;

    IF v_order_status = 'cancelled' THEN
        RETURN jsonb_build_object('success', true, 'order_status', 'cancelled', 'already_cancelled', true);
    END IF;

    IF v_order_status = 'completed' THEN
        RETURN jsonb_build_object('success', false, 'error', 'cannot_cancel_completed_order');
    END IF;

    IF v_order_status IN ('accepted', 'preparing', 'ready') THEN
        PERFORM id FROM public.shop_inventory
        WHERE id IN (SELECT shop_inventory_id FROM public.order_items WHERE order_id = p_order_id)
        ORDER BY id ASC
        FOR UPDATE;

        FOR v_item IN (
            SELECT oi.shop_inventory_id, oi.normalized_base_quantity,
                   si.stock_quantity, si.reserved_quantity
            FROM public.order_items oi
            JOIN public.shop_inventory si ON si.id = oi.shop_inventory_id
            WHERE oi.order_id = p_order_id
        ) LOOP
            UPDATE public.shop_inventory
            SET reserved_quantity = reserved_quantity - v_item.normalized_base_quantity,
                updated_at = timezone('utc'::text, now())
            WHERE id = v_item.shop_inventory_id;

            INSERT INTO public.inventory_movements (
                shop_inventory_id, order_id, actor_id, actor_type, movement_type,
                quantity_change, reserved_change,
                physical_stock_before, physical_stock_after,
                reserved_stock_before, reserved_stock_after,
                reason
            ) VALUES (
                v_item.shop_inventory_id, p_order_id, v_caller_id, 'user', 'order_release',
                0, -v_item.normalized_base_quantity,
                v_item.stock_quantity, v_item.stock_quantity,
                v_item.reserved_quantity, v_item.reserved_quantity - v_item.normalized_base_quantity,
                'Order cancelled: ' || COALESCE(p_reason, 'No reason provided')
            );
        END LOOP;
    END IF;

    UPDATE public.orders
    SET status = 'cancelled',
        cancellation_reason = COALESCE(p_reason, 'Cancelled by user'),
        updated_at = timezone('utc'::text, now())
    WHERE id = p_order_id;

    INSERT INTO public.order_status_events (
        order_id, from_status, to_status, changed_by, notes_or_reason
    ) VALUES (
        p_order_id, v_order_status, 'cancelled', v_caller_id,
        COALESCE(p_reason, 'Cancelled by authorized user')
    );

    RETURN jsonb_build_object('success', true, 'order_status', 'cancelled');
END;
$$;

-- Automated 15-Minute Expiry
CREATE OR REPLACE FUNCTION public.auto_cancel_expired_orders()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order RECORD;
    v_count INTEGER := 0;
BEGIN
    FOR v_order IN (
        SELECT id FROM public.orders
        WHERE status = 'pending' 
          AND auto_cancel_at <= timezone('utc'::text, now())
        FOR UPDATE SKIP LOCKED
    ) LOOP
        UPDATE public.orders
        SET status = 'cancelled',
            cancellation_reason = 'Auto-cancelled: Expired unaccepted after 15 minutes',
            updated_at = timezone('utc'::text, now())
        WHERE id = v_order.id;

        INSERT INTO public.order_status_events (
            order_id, from_status, to_status, changed_by, notes_or_reason
        ) VALUES (
            v_order.id, 'pending', 'cancelled', NULL,
            'Auto-expired by background system process (15-min limit exceeded)'
        );

        v_count := v_count + 1;
    END LOOP;

    RETURN v_count;
END;
$$;

-- Reconcile and Fetch Orders
CREATE OR REPLACE FUNCTION public.reconcile_and_fetch_orders(p_shop_id UUID)
RETURNS SETOF public.orders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
BEGIN
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Unauthenticated';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = p_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RAISE EXCEPTION 'Access Denied: You cannot view orders for this shop.';
    END IF;

    PERFORM public.auto_cancel_expired_orders();

    RETURN QUERY
    SELECT * FROM public.orders
    WHERE shop_id = p_shop_id
    ORDER BY created_at DESC;
END;
$$;

-- Counter POS Billing
CREATE OR REPLACE FUNCTION public.execute_counter_bill(
    p_shop_id UUID,
    p_items JSONB,
    p_billing_ref TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_elem JSONB;
    v_inv_id UUID;
    v_qty NUMERIC;
    v_current_stock NUMERIC;
    v_reserved NUMERIC;
    v_available NUMERIC;
BEGIN
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthenticated');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members WHERE shop_id = p_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized');
    END IF;

    FOR v_elem IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_inv_id := (v_elem->>'inventory_id')::UUID;
        v_qty := (v_elem->>'quantity')::NUMERIC;

        SELECT stock_quantity, reserved_quantity 
        INTO v_current_stock, v_reserved
        FROM public.shop_inventory
        WHERE id = v_inv_id AND shop_id = p_shop_id
        FOR UPDATE;

        v_available := v_current_stock - v_reserved;
        IF v_available < v_qty THEN
            RETURN jsonb_build_object(
                'success', false, 
                'error', 'insufficient_available_stock',
                'inventory_id', v_inv_id,
                'available', v_available
            );
        END IF;
    END LOOP;

    FOR v_elem IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_inv_id := (v_elem->>'inventory_id')::UUID;
        v_qty := (v_elem->>'quantity')::NUMERIC;

        SELECT stock_quantity, reserved_quantity 
        INTO v_current_stock, v_reserved
        FROM public.shop_inventory WHERE id = v_inv_id;

        UPDATE public.shop_inventory
        SET stock_quantity = stock_quantity - v_qty,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_inv_id;

        INSERT INTO public.inventory_movements (
            shop_inventory_id, billing_reference, actor_id, actor_type, movement_type,
            quantity_change, reserved_change,
            physical_stock_before, physical_stock_after,
            reserved_stock_before, reserved_stock_after,
            reason
        ) VALUES (
            v_inv_id, p_billing_ref, v_caller_id, 'user', 'counter_sale',
            -v_qty, 0,
            v_current_stock, v_current_stock - v_qty,
            v_reserved, v_reserved,
            'Walk-in counter billing POS deduction'
        );
    END LOOP;

    RETURN jsonb_build_object('success', true, 'billing_reference', p_billing_ref);
END;
$$;

-- Function Execution Privileges
REVOKE ALL ON FUNCTION public.accept_order_and_reserve(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_order_and_reserve(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_order_and_deduct(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.complete_order_and_deduct(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.cancel_order_and_release(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cancel_order_and_release(UUID, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.reconcile_and_fetch_orders(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reconcile_and_fetch_orders(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.execute_counter_bill(UUID, JSONB, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.execute_counter_bill(UUID, JSONB, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.auto_cancel_expired_orders() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.auto_cancel_expired_orders() TO service_role;

-- Row Level Security (RLS) Enablement
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_status_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

-- Profiles Policies
DROP POLICY IF EXISTS "profiles_read_own" ON public.profiles;
CREATE POLICY "profiles_read_own" ON public.profiles FOR SELECT TO authenticated
USING (id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated
USING (id = auth.uid());

-- Shops Policies
DROP POLICY IF EXISTS "shops_public_read" ON public.shops;
CREATE POLICY "shops_public_read" ON public.shops FOR SELECT TO public
USING (is_active = true);

DROP POLICY IF EXISTS "shops_merchant_update" ON public.shops;
CREATE POLICY "shops_merchant_update" ON public.shops FOR UPDATE TO authenticated
USING (EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.shops.id AND user_id = auth.uid()));

DROP POLICY IF EXISTS "shops_admin_all" ON public.shops;
CREATE POLICY "shops_admin_all" ON public.shops FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Shop Members Policies
DROP POLICY IF EXISTS "shop_members_read" ON public.shop_members;
CREATE POLICY "shop_members_read" ON public.shop_members FOR SELECT TO authenticated
USING (user_id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "shop_members_admin_manage" ON public.shop_members;
CREATE POLICY "shop_members_admin_manage" ON public.shop_members FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Products Policies
DROP POLICY IF EXISTS "products_public_read" ON public.products;
CREATE POLICY "products_public_read" ON public.products FOR SELECT TO public
USING (true);

DROP POLICY IF EXISTS "products_admin_manage" ON public.products;
CREATE POLICY "products_admin_manage" ON public.products FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Shop Inventory Policies
DROP POLICY IF EXISTS "inventory_public_read" ON public.shop_inventory;
CREATE POLICY "inventory_public_read" ON public.shop_inventory FOR SELECT TO public
USING (is_available = true OR EXISTS (
    SELECT 1 FROM public.shop_members WHERE shop_id = public.shop_inventory.shop_id AND user_id = auth.uid()
));

DROP POLICY IF EXISTS "inventory_merchant_update" ON public.shop_inventory;
CREATE POLICY "inventory_merchant_update" ON public.shop_inventory FOR UPDATE TO authenticated
USING (EXISTS (
    SELECT 1 FROM public.shop_members WHERE shop_id = public.shop_inventory.shop_id AND user_id = auth.uid()
));

-- Orders Policies
DROP POLICY IF EXISTS "orders_select_policy" ON public.orders;
CREATE POLICY "orders_select_policy" ON public.orders FOR SELECT TO authenticated
USING (
    customer_id = auth.uid() OR
    EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
);

DROP POLICY IF EXISTS "orders_insert_customer" ON public.orders;
CREATE POLICY "orders_insert_customer" ON public.orders FOR INSERT TO authenticated
WITH CHECK (customer_id = auth.uid() AND status = 'pending');

DROP POLICY IF EXISTS "orders_merchant_status_update" ON public.orders;
CREATE POLICY "orders_merchant_status_update" ON public.orders FOR UPDATE TO authenticated
USING (EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()))
WITH CHECK (status IN ('accepted', 'preparing', 'ready'));

-- Order Items Policies
DROP POLICY IF EXISTS "order_items_select_policy" ON public.order_items;
CREATE POLICY "order_items_select_policy" ON public.order_items FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_items.order_id AND (
        customer_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);

DROP POLICY IF EXISTS "order_items_insert_customer" ON public.order_items;
CREATE POLICY "order_items_insert_customer" ON public.order_items FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_items.order_id AND customer_id = auth.uid())
);

-- Audit Ledgers Policies
DROP POLICY IF EXISTS "order_status_events_read" ON public.order_status_events;
CREATE POLICY "order_status_events_read" ON public.order_status_events FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_status_events.order_id AND (
        customer_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);

DROP POLICY IF EXISTS "inventory_movements_read" ON public.inventory_movements;
CREATE POLICY "inventory_movements_read" ON public.inventory_movements FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.shop_inventory WHERE id = public.inventory_movements.shop_inventory_id AND (
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.shop_inventory.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);

-- System Settings Policy
DROP POLICY IF EXISTS "system_settings_admin" ON public.system_settings;
CREATE POLICY "system_settings_admin" ON public.system_settings FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- =============================================================================
-- PART 3: SYNTHETIC NAGPUR PILOT SEED DATA
-- =============================================================================

-- Pilot Shops in Nagpur
INSERT INTO public.shops (id, name, owner_name, address, phone, is_active, is_accepting_orders)
VALUES
    ('a0000000-0000-0000-0000-000000000001', 'Shree Ganesh Kirana', 'Ramesh-ji', 'Shop No. 4, Main Road, Dharampeth, Nagpur - 440010', '+91 99999 00001', true, true),
    ('a0000000-0000-0000-0000-000000000002', 'Nagpur Kirana Super Center', 'Vinod Patel', 'Station Road, Sitabuldi, Nagpur - 440012', '+91 99999 00002', true, true),
    ('a0000000-0000-0000-0000-000000000003', 'Mahal Daily Provisions', 'Suresh Sharma', 'Gandhi Chowk, Mahal, Nagpur - 440032', '+91 99999 00003', true, false)
ON CONFLICT (id) DO NOTHING;

-- Master Product Catalogue
INSERT INTO public.products (id, name, category, product_type, base_unit, description, image_url)
VALUES
    ('b0000000-0000-0000-0000-000000000001', 'Toor Dal (Premium Unpolished)', 'Dals & Pulses', 'loose', 'kg', 'High-protein farm fresh toor dal', '/images/products/toor_dal.png'),
    ('b0000000-0000-0000-0000-000000000002', 'Moong Dal (Yellow Split)', 'Dals & Pulses', 'loose', 'kg', 'Easy-to-digest yellow split lentils', '/images/products/moong_dal.png'),
    ('b0000000-0000-0000-0000-000000000003', 'Chana Dal', 'Dals & Pulses', 'loose', 'kg', 'Clean polished Bengal gram dal', '/images/products/chana_dal.png'),
    ('b0000000-0000-0000-0000-000000000004', 'Kolam Raw Rice (Wada Kolam)', 'Rice & Grains', 'loose', 'kg', 'Traditional Maharashtrian everyday scented rice', '/images/products/kolam_rice.png'),
    ('b0000000-0000-0000-0000-000000000005', 'Basmati Rice (Long Grain)', 'Rice & Grains', 'loose', 'kg', 'Aromatic long grain feast rice', '/images/products/basmati_rice.png'),
    ('b0000000-0000-0000-0000-000000000006', 'White Crystal Sugar (M-30)', 'Staples & Sugar', 'loose', 'kg', 'Refined sulphur-free crystal sugar', '/images/products/sugar.png'),
    ('b0000000-0000-0000-0000-000000000007', 'Thick Poha (Flattened Rice)', 'Staples & Breakfast', 'loose', 'kg', 'Nagpur style thick poha for breakfast', '/images/products/poha.png'),
    ('b0000000-0000-0000-0000-000000000008', 'Besan (Gram Flour)', 'Flours & Atta', 'loose', 'kg', 'Finely milled 100% pure chana besan', '/images/products/besan.png'),
    ('b0000000-0000-0000-0000-000000000010', 'Aashirvaad Shudh Chakki Atta (5kg)', 'Flours & Atta', 'packaged', 'pack', '100% whole wheat atta with natural dietary fibers', '/images/products/aashirvaad_atta.png'),
    ('b0000000-0000-0000-0000-000000000011', 'Fortune Sunlite Sunflower Oil (1L Pouch)', 'Oils & Ghee', 'packaged', 'pack', 'Light and healthy refined sunflower oil', '/images/products/fortune_oil.png'),
    ('b0000000-0000-0000-0000-000000000012', 'Amul Pure Ghee (1L Ceka Pack)', 'Oils & Ghee', 'packaged', 'pack', 'Traditional pure cow & buffalo ghee', '/images/products/amul_ghee.png'),
    ('b0000000-0000-0000-0000-000000000013', 'Tata Salt Vacuum Evaporated (1kg)', 'Staples & Spices', 'packaged', 'pack', 'Desh ka namak with required iodine', '/images/products/tata_salt.png'),
    ('b0000000-0000-0000-0000-000000000014', 'Everest Turmeric Powder (200g)', 'Staples & Spices', 'packaged', 'pack', 'Rich golden yellow pure haldi powder', '/images/products/everest_haldi.png'),
    ('b0000000-0000-0000-0000-000000000015', 'Everest Tikhalal Chilli Powder (200g)', 'Staples & Spices', 'packaged', 'pack', 'Fiery hot Maharashtrian red chilli powder', '/images/products/everest_tikhalal.png'),
    ('b0000000-0000-0000-0000-000000000016', 'Maggi 2-Minute Masala Noodles (Pack of 4)', 'Snacks & Packaged Food', 'packaged', 'pack', 'Classic masala instant noodles', '/images/products/maggi_4pack.png'),
    ('b0000000-0000-0000-0000-000000000017', 'Parle-G Gold Glucose Biscuits (1kg)', 'Snacks & Bakery', 'packaged', 'pack', 'Classic chai biscuit family pack', '/images/products/parleg.png'),
    ('b0000000-0000-0000-0000-000000000018', 'Tata Tea Premium (500g)', 'Beverages', 'packaged', 'pack', 'Desh ki chai with badi patti & choti patti', '/images/products/tata_tea.png'),
    ('b0000000-0000-0000-0000-000000000019', 'Surf Excel Easy Wash Detergent Powder (1kg)', 'Cleaning & Household', 'packaged', 'pack', 'Tough stain removal washing powder', '/images/products/surf_excel.png'),
    ('b0000000-0000-0000-0000-000000000020', 'Dettol Original Soap (125g Pack of 3)', 'Personal Care', 'packaged', 'pack', 'Antiseptic germ protection bathing bar', '/images/products/dettol_soap.png')
ON CONFLICT (id) DO NOTHING;

-- Initial Inventory for Shree Ganesh Kirana
INSERT INTO public.shop_inventory (id, shop_id, product_id, price, stock_quantity, reserved_quantity, base_unit, low_stock_threshold, is_available)
VALUES
    ('c0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 165.00, 45.000, 0.000, 'kg', 10.000, true),
    ('c0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 120.00, 30.000, 0.000, 'kg', 5.000, true),
    ('c0000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000003', 95.00,  35.000, 0.000, 'kg', 5.000, true),
    ('c0000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000004', 62.00,  85.000, 0.000, 'kg', 20.000, true),
    ('c0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000005', 140.00, 40.000, 0.000, 'kg', 10.000, true),
    ('c0000000-0000-0000-0000-000000000006', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000006', 44.00,  120.000, 0.000, 'kg', 25.000, true),
    ('c0000000-0000-0000-0000-000000000007', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000007', 52.00,  50.000, 0.000, 'kg', 10.000, true),
    ('c0000000-0000-0000-0000-000000000008', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000008', 90.00,  25.000, 0.000, 'kg', 5.000, true),
    ('c0000000-0000-0000-0000-000000000010', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000010', 245.00, 18.000, 0.000, 'pack', 5.000, true),
    ('c0000000-0000-0000-0000-000000000011', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000011', 145.00, 24.000, 0.000, 'pack', 6.000, true),
    ('c0000000-0000-0000-0000-000000000012', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000012', 640.00, 10.000, 0.000, 'pack', 3.000, true),
    ('c0000000-0000-0000-0000-000000000013', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000013', 28.00,  50.000, 0.000, 'pack', 10.000, true),
    ('c0000000-0000-0000-0000-000000000014', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000014', 68.00,  30.000, 0.000, 'pack', 5.000, true),
    ('c0000000-0000-0000-0000-000000000015', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000015', 85.00,  30.000, 0.000, 'pack', 5.000, true),
    ('c0000000-0000-0000-0000-000000000016', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000016', 56.00,  40.000, 0.000, 'pack', 10.000, true),
    ('c0000000-0000-0000-0000-000000000017', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000017', 120.00, 25.000, 0.000, 'pack', 5.000, true),
    ('c0000000-0000-0000-0000-000000000018', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000018', 290.00, 15.000, 0.000, 'pack', 4.000, true),
    ('c0000000-0000-0000-0000-000000000019', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000019', 140.00, 20.000, 0.000, 'pack', 5.000, true),
    ('c0000000-0000-0000-0000-000000000020', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000020', 160.00, 22.000, 0.000, 'pack', 5.000, true)
ON CONFLICT (id) DO NOTHING;

-- Baseline Audit Movements
INSERT INTO public.inventory_movements (
    shop_inventory_id, actor_type, actor_id, movement_type,
    quantity_change, reserved_change,
    physical_stock_before, physical_stock_after,
    reserved_stock_before, reserved_stock_after,
    reason
)
SELECT 
    si.id, 'system', NULL, 'stock_inward',
    si.stock_quantity, 0,
    0, si.stock_quantity,
    0, 0,
    'Initial Nagpur pilot stock baseline for Shree Ganesh Kirana'
FROM public.shop_inventory si
WHERE si.shop_id = 'a0000000-0000-0000-0000-000000000001'
  AND NOT EXISTS (
      SELECT 1 FROM public.inventory_movements im 
      WHERE im.shop_inventory_id = si.id AND im.movement_type = 'stock_inward'
  );
