-- =============================================================================
-- ORDER SEEDHA 2.0: MIGRATION 03 - SYNTHETIC NAGPUR PILOT SEED DATA
-- =============================================================================

-- 1. PILOT SHOPS IN NAGPUR
INSERT INTO public.shops (id, name, owner_name, address, phone, is_active, is_accepting_orders)
VALUES
    ('a0000000-0000-0000-0000-000000000001', 'Shree Ganesh Kirana', 'Ramesh-ji', 'Shop No. 4, Main Road, Dharampeth, Nagpur - 440010', '+91 99999 00001', true, true),
    ('a0000000-0000-0000-0000-000000000002', 'Nagpur Kirana Super Center', 'Vinod Patel', 'Station Road, Sitabuldi, Nagpur - 440012', '+91 99999 00002', true, true),
    ('a0000000-0000-0000-0000-000000000003', 'Mahal Daily Provisions', 'Suresh Sharma', 'Gandhi Chowk, Mahal, Nagpur - 440032', '+91 99999 00003', true, false)
ON CONFLICT (id) DO NOTHING;

-- 2. MASTER PRODUCT CATALOGUE (Packaged & Loose SKUs)
INSERT INTO public.products (id, name, category, product_type, base_unit, description, image_url)
VALUES
    -- Loose Commodities (Sold by kg, ordered in fractional grams/kg)
    ('b0000000-0000-0000-0000-000000000001', 'Toor Dal (Premium Unpolished)', 'Dals & Pulses', 'loose', 'kg', 'High-protein farm fresh toor dal', '/images/products/toor_dal.png'),
    ('b0000000-0000-0000-0000-000000000002', 'Moong Dal (Yellow Split)', 'Dals & Pulses', 'loose', 'kg', 'Easy-to-digest yellow split lentils', '/images/products/moong_dal.png'),
    ('b0000000-0000-0000-0000-000000000003', 'Chana Dal', 'Dals & Pulses', 'loose', 'kg', 'Clean polished Bengal gram dal', '/images/products/chana_dal.png'),
    ('b0000000-0000-0000-0000-000000000004', 'Kolam Raw Rice (Wada Kolam)', 'Rice & Grains', 'loose', 'kg', 'Traditional Maharashtrian everyday scented rice', '/images/products/kolam_rice.png'),
    ('b0000000-0000-0000-0000-000000000005', 'Basmati Rice (Long Grain)', 'Rice & Grains', 'loose', 'kg', 'Aromatic long grain feast rice', '/images/products/basmati_rice.png'),
    ('b0000000-0000-0000-0000-000000000006', 'White Crystal Sugar (M-30)', 'Staples & Sugar', 'loose', 'kg', 'Refined sulphur-free crystal sugar', '/images/products/sugar.png'),
    ('b0000000-0000-0000-0000-000000000007', 'Thick Poha (Flattened Rice)', 'Staples & Breakfast', 'loose', 'kg', 'Nagpur style thick poha for breakfast', '/images/products/poha.png'),
    ('b0000000-0000-0000-0000-000000000008', 'Besan (Gram Flour)', 'Flours & Atta', 'loose', 'kg', 'Finely milled 100% pure chana besan', '/images/products/besan.png'),

    -- Packaged Consumer Goods (Sold in discrete piece / pack counts)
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

-- 3. INITIAL INVENTORY FOR SHREE GANESH KIRANA (Ramesh-ji)
INSERT INTO public.shop_inventory (id, shop_id, product_id, price, stock_quantity, reserved_quantity, base_unit, low_stock_threshold, is_available)
VALUES
    -- Loose Goods (Stock in kg)
    ('c0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 165.00, 45.000, 0.000, 'kg', 10.000, true), -- Toor Dal
    ('c0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 120.00, 30.000, 0.000, 'kg', 5.000, true),  -- Moong Dal
    ('c0000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000003', 95.00,  35.000, 0.000, 'kg', 5.000, true),  -- Chana Dal
    ('c0000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000004', 62.00,  85.000, 0.000, 'kg', 20.000, true), -- Kolam Rice
    ('c0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000005', 140.00, 40.000, 0.000, 'kg', 10.000, true), -- Basmati Rice
    ('c0000000-0000-0000-0000-000000000006', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000006', 44.00,  120.000, 0.000, 'kg', 25.000, true),-- Sugar
    ('c0000000-0000-0000-0000-000000000007', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000007', 52.00,  50.000, 0.000, 'kg', 10.000, true), -- Poha
    ('c0000000-0000-0000-0000-000000000008', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000008', 90.00,  25.000, 0.000, 'kg', 5.000, true),  -- Besan

    -- Packaged Goods (Stock in count/packs)
    ('c0000000-0000-0000-0000-000000000010', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000010', 245.00, 18.000, 0.000, 'pack', 5.000, true),  -- Aashirvaad Atta 5kg
    ('c0000000-0000-0000-0000-000000000011', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000011', 145.00, 24.000, 0.000, 'pack', 6.000, true),  -- Fortune Oil 1L
    ('c0000000-0000-0000-0000-000000000012', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000012', 640.00, 10.000, 0.000, 'pack', 3.000, true),  -- Amul Ghee 1L
    ('c0000000-0000-0000-0000-000000000013', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000013', 28.00,  50.000, 0.000, 'pack', 10.000, true), -- Tata Salt 1kg
    ('c0000000-0000-0000-0000-000000000014', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000014', 68.00,  30.000, 0.000, 'pack', 5.000, true),  -- Everest Haldi
    ('c0000000-0000-0000-0000-000000000015', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000015', 85.00,  30.000, 0.000, 'pack', 5.000, true),  -- Everest Tikhalal
    ('c0000000-0000-0000-0000-000000000016', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000016', 56.00,  40.000, 0.000, 'pack', 10.000, true), -- Maggi 4-pack
    ('c0000000-0000-0000-0000-000000000017', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000017', 120.00, 25.000, 0.000, 'pack', 5.000, true),  -- Parle-G 1kg
    ('c0000000-0000-0000-0000-000000000018', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000018', 290.00, 15.000, 0.000, 'pack', 4.000, true),  -- Tata Tea 500g
    ('c0000000-0000-0000-0000-000000000019', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000019', 140.00, 20.000, 0.000, 'pack', 5.000, true),  -- Surf Excel 1kg
    ('c0000000-0000-0000-0000-000000000020', 'a0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000020', 160.00, 22.000, 0.000, 'pack', 5.000, true)   -- Dettol Soap 3pk
ON CONFLICT (id) DO NOTHING;

-- 4. BASELINE AUDIT TRAIL FOR INITIAL INVENTORY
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
