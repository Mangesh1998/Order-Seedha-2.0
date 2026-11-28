-- =============================================================================
-- ORDER SEEDHA 2.0: MIGRATION 02 - STORED PROCEDURES & RLS POLICIES
-- =============================================================================

-- 1. ATOMIC ORDER ACCEPTANCE & RESERVATION (With Safe Conditional Rejection)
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
    -- 1. Identify and authenticate caller
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthenticated');
    END IF;

    -- 2. Lock order row
    SELECT shop_id, status, auto_cancel_at 
    INTO v_shop_id, v_order_status, v_auto_cancel_at
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    -- 3. Verify shop membership or admin privilege
    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = v_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized_shop_access');
    END IF;

    -- 4. Check if order is pending
    IF v_order_status != 'pending' THEN
        RETURN jsonb_build_object('success', false, 'error', 'invalid_state', 'current_status', v_order_status);
    END IF;

    -- 5. Check if 15-minute window has expired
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

    -- 6. Lock inventory rows in ascending order to prevent deadlocks
    PERFORM id FROM public.shop_inventory
    WHERE id IN (SELECT shop_inventory_id FROM public.order_items WHERE order_id = p_order_id)
    ORDER BY id ASC
    FOR UPDATE;

    -- 7. Validate stock sufficiency for every item
    FOR v_item IN (
        SELECT oi.shop_inventory_id, oi.normalized_base_quantity, oi.product_name_snapshot,
               si.stock_quantity, si.reserved_quantity
        FROM public.order_items oi
        JOIN public.shop_inventory si ON si.id = oi.shop_inventory_id
        WHERE oi.order_id = p_order_id
    ) LOOP
        v_available := v_item.stock_quantity - v_item.reserved_quantity;

        -- If any item is insufficient: cancel gracefully, commit, and return structured rejection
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

    -- 8. Reserve stock & record movement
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

    -- 9. Transition order to accepted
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

-- 2. AUTOMATED 15-MINUTE EXPIRY (Scheduled System Worker)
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

-- 3. RECONCILE AND FETCH ORDERS (Authorized Reader)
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

    -- Verify shop membership or admin
    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = p_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RAISE EXCEPTION 'Access Denied: You cannot view orders for this shop.';
    END IF;

    -- First run auto-cancel routine
    PERFORM public.auto_cancel_expired_orders();

    -- Return shop's orders
    RETURN QUERY
    SELECT * FROM public.orders
    WHERE shop_id = p_shop_id
    ORDER BY created_at DESC;
END;
$$;

-- 4. COUNTER POS BILLING (Atomic Walk-in Deduction)
CREATE OR REPLACE FUNCTION public.execute_counter_bill(
    p_shop_id UUID,
    p_items JSONB, -- Array of objects: [{inventory_id, quantity}]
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

    -- Check shop authorization
    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members WHERE shop_id = p_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized');
    END IF;

    -- Validate all items first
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

    -- Deduct physical stock and log movements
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

-- Revoke and Grant Function Permissions
REVOKE ALL ON FUNCTION public.accept_order_and_reserve(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_order_and_reserve(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.reconcile_and_fetch_orders(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reconcile_and_fetch_orders(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.execute_counter_bill(UUID, JSONB, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.execute_counter_bill(UUID, JSONB, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.auto_cancel_expired_orders() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.auto_cancel_expired_orders() TO service_role;

-- =============================================================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- =============================================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_status_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_movements ENABLE ROW LEVEL SECURITY;

-- Profiles: Authenticated users can read self; admin can read all
CREATE POLICY "profiles_read_own" ON public.profiles FOR SELECT TO authenticated
USING (id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated
USING (id = auth.uid());

-- Shops: Public can view active shops; admins can manage
CREATE POLICY "shops_public_read" ON public.shops FOR SELECT TO public
USING (is_active = true);

CREATE POLICY "shops_admin_all" ON public.shops FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Shop Members: Visible to members of the shop or admin
CREATE POLICY "shop_members_read" ON public.shop_members FOR SELECT TO authenticated
USING (user_id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Products: Master catalogue is readable by everyone
CREATE POLICY "products_public_read" ON public.products FOR SELECT TO public
USING (true);

-- Shop Inventory: Readable by public; updates via shop members/admin
CREATE POLICY "inventory_public_read" ON public.shop_inventory FOR SELECT TO public
USING (is_available = true OR EXISTS (
    SELECT 1 FROM public.shop_members WHERE shop_id = public.shop_inventory.shop_id AND user_id = auth.uid()
));

-- Orders: Customer can read own; Merchant can read own shop orders; Admin can read all
CREATE POLICY "orders_select_policy" ON public.orders FOR SELECT TO authenticated
USING (
    customer_id = auth.uid() OR
    EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
);

CREATE POLICY "orders_insert_customer" ON public.orders FOR INSERT TO authenticated
WITH CHECK (customer_id = auth.uid());

-- Order Items: Matches order visibility
CREATE POLICY "order_items_select_policy" ON public.order_items FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_items.order_id AND (
        customer_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);

-- Audit Ledgers: Read-only for authorized actors; direct INSERT/UPDATE blocked
CREATE POLICY "order_status_events_read" ON public.order_status_events FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_status_events.order_id AND (
        customer_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);

CREATE POLICY "inventory_movements_read" ON public.inventory_movements FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.shop_inventory WHERE id = public.inventory_movements.shop_inventory_id AND (
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.shop_inventory.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);
