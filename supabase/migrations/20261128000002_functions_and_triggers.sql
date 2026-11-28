-- =============================================================================
-- ORDER SEEDHA 2.0: MIGRATION 02 - STORED PROCEDURES & RLS POLICIES
-- =============================================================================

-- =============================================================================
-- 1. AUTH TRIGGER & DEMO ACCOUNT AUTO-LINKING
-- =============================================================================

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
    -- Derive full name with fallback
    v_full_name := COALESCE(
        NEW.raw_user_meta_data->>'full_name',
        split_part(NEW.email, '@', 1)
    );

    -- Secure, predictable role assignment for pre-configured pilot demo personas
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
        -- All regular signups default strictly to customer
        v_role := 'customer';
    END IF;

    -- Insert into public.profiles
    INSERT INTO public.profiles (id, email, full_name, phone, role)
    VALUES (NEW.id, NEW.email, v_full_name, NEW.phone, v_role)
    ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        full_name = EXCLUDED.full_name;

    -- Automatically associate Ramesh-ji with Shree Ganesh Kirana in shop_members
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

-- =============================================================================
-- 2. ATOMIC ORDER ACCEPTANCE & RESERVATION
-- =============================================================================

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

    -- Lock order row
    SELECT shop_id, status, auto_cancel_at 
    INTO v_shop_id, v_order_status, v_auto_cancel_at
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    -- Verify merchant membership or admin privilege
    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = v_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized_shop_access');
    END IF;

    -- Idempotent check
    IF v_order_status = 'accepted' THEN
        RETURN jsonb_build_object('success', true, 'order_status', 'accepted', 'already_accepted', true);
    END IF;

    IF v_order_status != 'pending' THEN
        RETURN jsonb_build_object('success', false, 'error', 'invalid_state', 'current_status', v_order_status);
    END IF;

    -- Acceptance-time expiry check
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

    -- Lock inventory rows in strict ascending order (deadlock prevention)
    PERFORM id FROM public.shop_inventory
    WHERE id IN (SELECT shop_inventory_id FROM public.order_items WHERE order_id = p_order_id)
    ORDER BY id ASC
    FOR UPDATE;

    -- Validate stock sufficiency for every item
    FOR v_item IN (
        SELECT oi.shop_inventory_id, oi.normalized_base_quantity, oi.product_name_snapshot,
               si.stock_quantity, si.reserved_quantity
        FROM public.order_items oi
        JOIN public.shop_inventory si ON si.id = oi.shop_inventory_id
        WHERE oi.order_id = p_order_id
    ) LOOP
        v_available := v_item.stock_quantity - v_item.reserved_quantity;

        -- If any item is insufficient: cancel order gracefully, commit, and notify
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

    -- Reserve stock & record immutable ledger movements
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

    -- Transition order to accepted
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

-- =============================================================================
-- 3. ATOMIC ORDER COMPLETION & FINAL INVENTORY DEDUCTION
-- =============================================================================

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

    -- Lock order row
    SELECT shop_id, status 
    INTO v_shop_id, v_order_status
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    -- Verify merchant membership or admin privilege
    IF NOT EXISTS (
        SELECT 1 FROM public.shop_members 
        WHERE shop_id = v_shop_id AND user_id = v_caller_id
    ) AND NOT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = v_caller_id AND role = 'admin'
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'unauthorized_shop_access');
    END IF;

    -- Idempotency check: if already completed, exit cleanly
    IF v_order_status = 'completed' THEN
        RETURN jsonb_build_object('success', true, 'order_status', 'completed', 'already_completed', true);
    END IF;

    -- Only accepted, preparing, or ready orders can be marked completed
    IF v_order_status NOT IN ('accepted', 'preparing', 'ready') THEN
        RETURN jsonb_build_object('success', false, 'error', 'invalid_state', 'current_status', v_order_status);
    END IF;

    -- Lock inventory rows in strict ascending order
    PERFORM id FROM public.shop_inventory
    WHERE id IN (SELECT shop_inventory_id FROM public.order_items WHERE order_id = p_order_id)
    ORDER BY id ASC
    FOR UPDATE;

    -- Deduct physical stock and release reservation atomically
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

    -- Transition order to completed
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

-- =============================================================================
-- 4. ATOMIC ORDER CANCELLATION & RESERVATION RELEASE
-- =============================================================================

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

    -- Lock order row
    SELECT shop_id, customer_id, status 
    INTO v_shop_id, v_customer_id, v_order_status
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF v_order_status IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'order_not_found');
    END IF;

    -- Authorization validation
    IF v_customer_id = v_caller_id THEN
        -- Customers can cancel ONLY if order is still pending
        IF v_order_status != 'pending' THEN
            RETURN jsonb_build_object('success', false, 'error', 'customer_cannot_cancel_accepted_order');
        END IF;
    ELSE
        -- Otherwise caller must be shop merchant or admin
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

    -- Idempotency check
    IF v_order_status = 'cancelled' THEN
        RETURN jsonb_build_object('success', true, 'order_status', 'cancelled', 'already_cancelled', true);
    END IF;

    IF v_order_status = 'completed' THEN
        RETURN jsonb_build_object('success', false, 'error', 'cannot_cancel_completed_order');
    END IF;

    -- If order had reserved stock (accepted, preparing, ready): release reservations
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

    -- Transition order to cancelled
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

-- =============================================================================
-- 5. AUTOMATED 15-MINUTE EXPIRY (Scheduled Background Worker)
-- =============================================================================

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

-- =============================================================================
-- 6. RECONCILE AND FETCH ORDERS (Authorized Reader)
-- =============================================================================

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

    -- Run auto-cancellation routine first
    PERFORM public.auto_cancel_expired_orders();

    RETURN QUERY
    SELECT * FROM public.orders
    WHERE shop_id = p_shop_id
    ORDER BY created_at DESC;
END;
$$;

-- =============================================================================
-- 7. COUNTER POS BILLING (Atomic Walk-in Deduction)
-- =============================================================================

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

-- =============================================================================
-- 8. GRANULAR ROW LEVEL SECURITY (RLS) POLICIES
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
ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

-- Profiles: Authenticated users can read self; admin can read all
CREATE POLICY "profiles_read_own" ON public.profiles FOR SELECT TO authenticated
USING (id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated
USING (id = auth.uid());

-- Shops: Public can view active shops; shop owners can toggle open/closed; admin can manage
CREATE POLICY "shops_public_read" ON public.shops FOR SELECT TO public
USING (is_active = true);

CREATE POLICY "shops_merchant_update" ON public.shops FOR UPDATE TO authenticated
USING (EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.shops.id AND user_id = auth.uid()));

CREATE POLICY "shops_admin_all" ON public.shops FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Shop Members: Visible to members of the shop or admin
CREATE POLICY "shop_members_read" ON public.shop_members FOR SELECT TO authenticated
USING (user_id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

CREATE POLICY "shop_members_admin_manage" ON public.shop_members FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Products: Master catalogue is readable by everyone; admin manages
CREATE POLICY "products_public_read" ON public.products FOR SELECT TO public
USING (true);

CREATE POLICY "products_admin_manage" ON public.products FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Shop Inventory: Readable by public; availability toggleable by merchant
CREATE POLICY "inventory_public_read" ON public.shop_inventory FOR SELECT TO public
USING (is_available = true OR EXISTS (
    SELECT 1 FROM public.shop_members WHERE shop_id = public.shop_inventory.shop_id AND user_id = auth.uid()
));

CREATE POLICY "inventory_merchant_update" ON public.shop_inventory FOR UPDATE TO authenticated
USING (EXISTS (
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
WITH CHECK (customer_id = auth.uid() AND status = 'pending');

CREATE POLICY "orders_merchant_status_update" ON public.orders FOR UPDATE TO authenticated
USING (EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()))
WITH CHECK (status IN ('accepted', 'preparing', 'ready'));

-- Order Items: Matches order visibility and allows insertion by customer
CREATE POLICY "order_items_select_policy" ON public.order_items FOR SELECT TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_items.order_id AND (
        customer_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.shop_members WHERE shop_id = public.orders.shop_id AND user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
    ))
);

CREATE POLICY "order_items_insert_customer" ON public.order_items FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (SELECT 1 FROM public.orders WHERE id = public.order_items.order_id AND customer_id = auth.uid())
);

-- Audit Ledgers: Read-only for authorized actors; direct client mutations blocked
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

-- System Settings: Admin read/manage only
CREATE POLICY "system_settings_admin" ON public.system_settings FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));
