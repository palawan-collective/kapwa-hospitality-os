-- ============================================================================
-- KAPWA DEMO SEED — complete mock data for the entire site
-- ============================================================================
-- A fictional resort ("KAPWA Demo Resort"), staff, guests, bookings, menu,
-- orders, requests, housekeeping, tours, payroll — everything the screens
-- and the today/engine endpoints read, so the whole demo lights up.
--
-- HOW TO RUN
--   1. Apply all migrations first (including
--      20261226120000_add_order_source.sql — this seed stamps orders.source).
--   2. Paste this whole file into Supabase Dashboard → SQL Editor → Run,
--      OR:  psql "$DATABASE_URL" -f supabase/seed.demo.sql
--   3. Then run the PIN/AI script (sets demo staff PINs + agent settings):
--        npm run seed:demo
--   4. Demo logins are listed in docs/DEMO.md.
--
-- PROPERTIES
--   * Safe to re-run: every insert is ON CONFLICT (id) DO NOTHING.
--   * Dates are relative to CURRENT_DATE, so "arriving today", the kitchen
--     boards, housekeeping, and payroll look alive on any day you load it.
--   * Staff password_hash is left blank here on purpose — scripts/seed-demo.mjs
--     writes PBKDF2 hashes in the exact format employee-auth verifies.
--   * All names/numbers are fictional demo data. Do not run on production.
-- ============================================================================

BEGIN;

-- ── 1. Resort identity + global settings ────────────────────────────────────

INSERT INTO public.resort_profile (id, resort_name, tagline, address, phone, email, contact_name, contact_number, website_url, facebook_url, instagram_url, tiktok_url, google_map_url, google_map_embed, logo_url, logo_size) VALUES
  ('10000000-0000-4000-8000-000000000001', 'KAPWA Demo Resort', 'Demo resort — sample data only', 'Sitio Riverside, Brgy. Poblacion, San Vicente, Palawan', '0917 123 4567', 'hello@kapwa-demo.example', 'Demo Manager', '0917 123 4567', '', '', '', '', '', '', NULL, NULL)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.settings (id, bot_enabled, bot_provider, bot_base_url, bot_model, bot_temperature, bot_max_tokens, openrouter_api_key, openrouter_model, hermes_sub_provider, kitchen_whatsapp_number, breakfast_start_time, breakfast_end_time) VALUES
  ('11000000-0000-4000-8000-000000000001', true, 'openrouter', 'http://127.0.0.1:11434', 'openrouter/free', 0.2, 700, NULL, 'openrouter/free', '', '', '06:30', '10:00')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.billing_config (id, receipt_header, receipt_footer, enable_service_charge, service_charge_name, service_charge_rate, enable_tax, tax_name, tax_rate, enable_city_tax, city_tax_name, city_tax_rate, show_itemized_taxes, show_staff_on_receipt, show_payment_on_receipt, show_room_on_receipt, default_payment_method, allow_room_charging, require_deposit, require_signature_above, notify_charges_above) VALUES
  ('12000000-0000-4000-8000-000000000001', 'KAPWA Demo Resort', 'Thank you for staying with us!', true, 'Service Charge', 10, false, 'VAT', 12, false, 'City Tax', 0, true, true, true, true, 'Cash', true, false, 5000, 1000)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.invoice_settings (id, tin_number, business_hours, thank_you_message, footer_text, service_charge_pct, show_service_charge, show_payment_method) VALUES
  ('13000000-0000-4000-8000-000000000001', '010-000-000-000', 'Front desk: 24 hours · Restaurant: 7:00 AM – 10:00 PM', 'Salamat! See you again soon.', 'Demo invoice — sample data only', 10, true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_settings (id, payday_type, payday_days_interval, payday_day_of_week, eom_bonus_amount) VALUES
  ('14000000-0000-4000-8000-000000000001', 'semi-monthly', 15, 5, 1000)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.guest_payment_settings (id, stripe_enabled, stripe_link, stripe_instructions, gcash_enabled, gcash_account_name, gcash_number, gcash_qr_image, qrph_enabled, qrph_account_name, qrph_number, qrph_qr_image, payment_instructions, require_admin_verification) VALUES
  ('15000000-0000-4000-8000-000000000001', false, '', '', true, 'KAPWA DEMO RESORT', '0917 123 4567', '', false, '', '', '', 'Please review your bill, then pay by GCash and upload your proof of payment. Reception verifies before check-out. (Demo instructions)', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payment_methods (id, name, requires_approval, is_active, sort_order) VALUES
  ('16000000-0000-4000-8000-000000000001', 'Cash', false, true, 1),
  ('16000000-0000-4000-8000-000000000002', 'GCash', true, true, 2),
  ('16000000-0000-4000-8000-000000000003', 'Card', false, true, 3),
  ('16000000-0000-4000-8000-000000000004', 'Maya', true, true, 4),
  ('16000000-0000-4000-8000-000000000005', 'Charge to Room', false, true, 5)
ON CONFLICT (id) DO NOTHING;

-- ── 2. Rooms: types, guest-facing units, ops units (same UUIDs) ────────────

INSERT INTO public.room_types (id, name, base_rate) VALUES
  ('a1000000-0000-4000-8000-000000000001', 'Garden Room', 3500),
  ('a1000000-0000-4000-8000-000000000002', 'Villa', 4500),
  ('a1000000-0000-4000-8000-000000000003', 'Beachfront Suite', 6500)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.units (id, unit_name, room_type_id, status, active) VALUES
  ('a0000000-0000-4000-8000-000000000001', 'Villa Amihan',   'a1000000-0000-4000-8000-000000000002', 'occupied',  true),
  ('a0000000-0000-4000-8000-000000000002', 'Villa Habagat',  'a1000000-0000-4000-8000-000000000002', 'reserved',  true),
  ('a0000000-0000-4000-8000-000000000003', 'Garden Room 1',  'a1000000-0000-4000-8000-000000000001', 'occupied',  true),
  ('a0000000-0000-4000-8000-000000000004', 'Garden Room 2',  'a1000000-0000-4000-8000-000000000001', 'occupied',  true),
  ('a0000000-0000-4000-8000-000000000005', 'Beachfront Suite', 'a1000000-0000-4000-8000-000000000003', 'available', true),
  ('a0000000-0000-4000-8000-000000000006', 'Family Loft',    'a1000000-0000-4000-8000-000000000002', 'cleaning',  true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.resort_ops_units (id, name, type, base_price, capacity) VALUES
  ('a0000000-0000-4000-8000-000000000001', 'Villa Amihan',   'Villa',          4500, 2),
  ('a0000000-0000-4000-8000-000000000002', 'Villa Habagat',  'Villa',          4500, 2),
  ('a0000000-0000-4000-8000-000000000003', 'Garden Room 1',  'Garden Room',    3500, 2),
  ('a0000000-0000-4000-8000-000000000004', 'Garden Room 2',  'Garden Room',    3500, 2),
  ('a0000000-0000-4000-8000-000000000005', 'Beachfront Suite', 'Beachfront Suite', 6500, 3),
  ('a0000000-0000-4000-8000-000000000006', 'Family Loft',    'Villa',          4800, 4)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.resort_tables (id, table_name, active) VALUES
  ('e1000000-0000-4000-8000-000000000001', 'Table 1', true),
  ('e1000000-0000-4000-8000-000000000002', 'Table 2', true),
  ('e1000000-0000-4000-8000-000000000003', 'Table 3', true),
  ('e1000000-0000-4000-8000-000000000004', 'Table 4', true),
  ('e1000000-0000-4000-8000-000000000005', 'Table 5', true),
  ('e1000000-0000-4000-8000-000000000006', 'Table 6', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_types (id, type_key, label, input_mode, source_table, placeholder, sort_order, active) VALUES
  ('e0000000-0000-4000-8000-000000000001', 'Room',    'Room Delivery', 'select', 'units',         'Select room',   1, true),
  ('e0000000-0000-4000-8000-000000000002', 'DineIn',  'Dine-In',       'select', 'resort_tables', 'Select table',  2, true),
  ('e0000000-0000-4000-8000-000000000003', 'WalkIn',  'Walk-In',       'text',   NULL,              'Guest name / counter', 3, true),
  ('e0000000-0000-4000-8000-000000000004', 'Takeout', 'Takeout',       'text',   NULL,              'Name for pickup',      4, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.request_categories (id, name, icon, sort_order, active) VALUES
  ('17000000-0000-4000-8000-000000000001', 'Housekeeping',        '🧹', 1, true),
  ('17000000-0000-4000-8000-000000000002', 'Towels & Amenities',  '🛁', 2, true),
  ('17000000-0000-4000-8000-000000000003', 'Maintenance',         '🔧', 3, true),
  ('17000000-0000-4000-8000-000000000004', 'Transport',           '🚐', 4, true),
  ('17000000-0000-4000-8000-000000000005', 'Rentals',             '🛵', 5, true),
  ('17000000-0000-4000-8000-000000000006', 'Food & Drink',        '🍽️', 6, true)
ON CONFLICT (id) DO NOTHING;

-- ── 3. Staff (PINs are set by scripts/seed-demo.mjs) ────────────────────────

INSERT INTO public.employees (id, name, display_name, phone, whatsapp_number, messenger_link, preferred_contact_method, active, rate_type, daily_rate, hourly_rate, monthly_rate, password_hash) VALUES
  ('b0000000-0000-4000-8000-000000000001', 'Ana Admin',    'Ana Admin',    '0917 100 0001', '639171000001', '', 'whatsapp', true, 'monthly', 0, 0, 25000, ''),
  ('b0000000-0000-4000-8000-000000000002', 'Marco Reyes',  'Marco Reyes',  '0917 100 0002', '639171000002', '', 'whatsapp', true, 'daily',   650, 82, 0, ''),
  ('b0000000-0000-4000-8000-000000000003', 'Leo Cruz',     'Leo Cruz',     '0917 100 0003', '639171000003', '', 'whatsapp', true, 'daily',   600, 75, 0, ''),
  ('b0000000-0000-4000-8000-000000000004', 'Nico Ramos',   'Nico Ramos',   '0917 100 0004', '639171000004', '', 'whatsapp', true, 'daily',   600, 75, 0, ''),
  ('b0000000-0000-4000-8000-000000000005', 'Carla Diaz',   'Carla Diaz',   '0917 100 0005', '639171000005', '', 'whatsapp', true, 'daily',   550, 69, 0, ''),
  ('b0000000-0000-4000-8000-000000000006', 'Rosa Lim',     'Rosa Lim',     '0917 100 0006', '639171000006', '', 'whatsapp', true, 'daily',   550, 69, 0, ''),
  ('b0000000-0000-4000-8000-000000000007', 'Ben Torres',   'Ben Torres',   '0917 100 0007', '639171000007', '', 'whatsapp', true, 'daily',   600, 75, 0, ''),
  ('b0000000-0000-4000-8000-000000000008', 'Joy Aquino',   'Joy Aquino',   '0917 100 0008', '639171000008', '', 'whatsapp', true, 'daily',   550, 69, 0, ''),
  ('b0000000-0000-4000-8000-000000000009', 'Paolo Vega',   'Paolo Vega',   '0917 100 0009', '639171000009', '', 'whatsapp', true, 'daily',   600, 75, 0, '')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.employee_permissions (id, employee_id, permission) VALUES
  ('b1000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'admin'),
  ('b1000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000002', 'reception:edit'),
  ('b1000000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000002', 'orders:edit'),
  ('b1000000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000002', 'cashier:view'),
  ('b1000000-0000-4000-8000-000000000005', 'b0000000-0000-4000-8000-000000000003', 'kitchen:edit'),
  ('b1000000-0000-4000-8000-000000000006', 'b0000000-0000-4000-8000-000000000003', 'inventory:view'),
  ('b1000000-0000-4000-8000-000000000007', 'b0000000-0000-4000-8000-000000000004', 'bar:edit'),
  ('b1000000-0000-4000-8000-000000000008', 'b0000000-0000-4000-8000-000000000004', 'inventory:view'),
  ('b1000000-0000-4000-8000-000000000009', 'b0000000-0000-4000-8000-000000000005', 'waitstaff:edit'),
  ('b1000000-0000-4000-8000-000000000010', 'b0000000-0000-4000-8000-000000000005', 'orders:edit'),
  ('b1000000-0000-4000-8000-000000000011', 'b0000000-0000-4000-8000-000000000006', 'housekeeping:edit'),
  ('b1000000-0000-4000-8000-000000000012', 'b0000000-0000-4000-8000-000000000006', 'rooms:view'),
  ('b1000000-0000-4000-8000-000000000013', 'b0000000-0000-4000-8000-000000000007', 'tasks:edit'),
  ('b1000000-0000-4000-8000-000000000014', 'b0000000-0000-4000-8000-000000000007', 'rooms:view'),
  ('b1000000-0000-4000-8000-000000000015', 'b0000000-0000-4000-8000-000000000007', 'inventory:view'),
  ('b1000000-0000-4000-8000-000000000016', 'b0000000-0000-4000-8000-000000000008', 'cashier:edit'),
  ('b1000000-0000-4000-8000-000000000017', 'b0000000-0000-4000-8000-000000000008', 'orders:view'),
  ('b1000000-0000-4000-8000-000000000018', 'b0000000-0000-4000-8000-000000000009', 'experiences:edit'),
  ('b1000000-0000-4000-8000-000000000019', 'b0000000-0000-4000-8000-000000000009', 'reception:view')
ON CONFLICT (id) DO NOTHING;

-- ── 4. Menu, ingredients, recipes, inventory ────────────────────────────────

INSERT INTO public.menu_categories (id, name, department, sort_order, active) VALUES
  ('d0000000-0000-4000-8000-000000000001', 'Breakfast', 'kitchen', 1, true),
  ('d0000000-0000-4000-8000-000000000002', 'Mains',     'kitchen', 2, true),
  ('d0000000-0000-4000-8000-000000000003', 'Seafood',   'kitchen', 3, true),
  ('d0000000-0000-4000-8000-000000000004', 'Bar & Drinks', 'bar',  4, true),
  ('d0000000-0000-4000-8000-000000000005', 'Desserts',  'kitchen', 5, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.ingredients (id, name, unit, current_stock, low_stock_threshold, cost_per_unit, department) VALUES
  ('d2000000-0000-4000-8000-000000000001', 'Pork (kasim)',    'kg',   18,   5,  320, 'kitchen'),
  ('d2000000-0000-4000-8000-000000000002', 'Rice',            'kg',   60,   15, 55,  'kitchen'),
  ('d2000000-0000-4000-8000-000000000003', 'Eggs',            'pc',   90,   24, 9,   'kitchen'),
  ('d2000000-0000-4000-8000-000000000004', 'Fresh fish',      'kg',   7,    4,  420, 'kitchen'),
  ('d2000000-0000-4000-8000-000000000005', 'Calamansi',       'kg',   3,    5,  120, 'bar'),
  ('d2000000-0000-4000-8000-000000000006', 'Rum',             'bot',  12,   3,  450, 'bar'),
  ('d2000000-0000-4000-8000-000000000007', 'Coconut juice',   'lit',  14,   4,  60,  'bar'),
  ('d2000000-0000-4000-8000-000000000008', 'Mango',           'kg',   10,   4,  180, 'kitchen')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.menu_items (id, name, category, price, department, description, available, featured, food_cost, sort_order) VALUES
  ('d1000000-0000-4000-8000-000000000001', 'Silog Breakfast',        'Breakfast',    250, 'kitchen', 'Garlic rice, egg, tocino or bangus', true,  true,  95,  1),
  ('d1000000-0000-4000-8000-000000000002', 'Pancakes with Mango',    'Breakfast',    220, 'kitchen', 'Buttermilk pancakes, local mango',   true,  false, 70,  2),
  ('d1000000-0000-4000-8000-000000000003', 'Sinigang na Baboy',      'Mains',        650, 'kitchen', 'Pork sinigang in calamansi broth',   true,  true,  260, 1),
  ('d1000000-0000-4000-8000-000000000004', 'Chicken Inasal',         'Mains',        480, 'kitchen', 'Char-grilled chicken, annatto oil',  true,  false, 190, 2),
  ('d1000000-0000-4000-8000-000000000005', 'Adobong Pusit',          'Seafood',      520, 'kitchen', 'Squid in coconut adobo sauce',       true,  false, 210, 1),
  ('d1000000-0000-4000-8000-000000000006', 'Grilled Lapu-Lapu',      'Seafood',      890, 'kitchen', 'Whole grilled grouper, calamansi',   true,  true,  380, 2),
  ('d1000000-0000-4000-8000-000000000007', 'Kinilaw na Isda',        'Seafood',      450, 'kitchen', 'Fresh fish ceviche, coconut milk',   false, false, 175, 3),
  ('d1000000-0000-4000-8000-000000000008', 'Calamansi Juice',        'Bar & Drinks', 180, 'bar',     'Fresh calamansi, muscovado sugar',   true,  false, 45,  1),
  ('d1000000-0000-4000-8000-000000000009', 'Buko Juice',             'Bar & Drinks', 150, 'bar',     'Fresh young coconut',                true,  false, 40,  2),
  ('d1000000-0000-4000-8000-000000000010', 'Mojito Island',          'Bar & Drinks', 350, 'bar',     'Rum, calamansi, mint, soda',         true,  true,  120, 3),
  ('d1000000-0000-4000-8000-000000000011', 'Mango Shake',            'Bar & Drinks', 200, 'bar',     'Alphonso mango, milk or coconut',    true,  false, 65,  4),
  ('d1000000-0000-4000-8000-000000000012', 'Halo-Halo Special',      'Desserts',     180, 'kitchen', 'Shaved ice, ube, leche flan',        true,  false, 60,  1),
  ('d1000000-0000-4000-8000-000000000013', 'Turon with Langka',      'Desserts',     120, 'kitchen', 'Caramelized banana jackfruit rolls', true,  false, 35,  2),
  ('d1000000-0000-4000-8000-000000000014', 'Extra Garlic Rice',      'Mains',        60,  'kitchen', 'Add-on cup',                         true,  false, 18,  9)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.recipe_ingredients (id, menu_item_id, ingredient_id, quantity) VALUES
  ('d3000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-000000000002', 0.4),
  ('d3000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-000000000003', 2),
  ('d3000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000003', 'd2000000-0000-4000-8000-000000000001', 0.5),
  ('d3000000-0000-4000-8000-000000000004', 'd1000000-0000-4000-8000-000000000006', 'd2000000-0000-4000-8000-000000000004', 0.8),
  ('d3000000-0000-4000-8000-000000000005', 'd1000000-0000-4000-8000-000000000008', 'd2000000-0000-4000-8000-000000000005', 0.15),
  ('d3000000-0000-4000-8000-000000000006', 'd1000000-0000-4000-8000-000000000010', 'd2000000-0000-4000-8000-000000000006', 0.08),
  ('d3000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000010', 'd2000000-0000-4000-8000-000000000005', 0.1),
  ('d3000000-0000-4000-8000-000000000008', 'd1000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000008', 0.2)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.inventory (id, item_name, category, quantity, unit, min_stock) VALUES
  ('18000000-0000-4000-8000-000000000001', 'Bath towels (white)', 'Linen', 84, 'pc', 30),
  ('18000000-0000-4000-8000-000000000002', 'Bed sheets (queen)', 'Linen', 40, 'pc', 16),
  ('18000000-0000-4000-8000-000000000003', 'Shampoo bottles', 'Amenities', 120, 'pc', 40),
  ('18000000-0000-4000-8000-000000000004', 'Toilet paper rolls', 'Amenities', 36, 'pc', 24),
  ('18000000-0000-4000-8000-000000000005', 'Coffee sachets', 'Pantry', 200, 'pc', 60),
  ('18000000-0000-4000-8000-000000000006', 'Life vests', 'Equipment', 8, 'pc', 10)
ON CONFLICT (id) DO NOTHING;

-- ── 5. Guests + bookings (portal demo: Villa Amihan / Dela Cruz) ───────────

INSERT INTO public.resort_ops_guests (id, full_name, email, phone) VALUES
  ('c0000000-0000-4000-8000-000000000001', 'Maria Dela Cruz',  'maria.dela.cruz@example.com',  '0917 200 0001'),
  ('c0000000-0000-4000-8000-000000000002', 'Juan Santos',      'juan.santos@example.com',      '0917 200 0002'),
  ('c0000000-0000-4000-8000-000000000003', 'Ana Lim',          'ana.lim@example.com',          '0917 200 0003'),
  ('c0000000-0000-4000-8000-000000000004', 'Roberto Aquino',   'roberto.aquino@example.com',   '0917 200 0004'),
  ('c0000000-0000-4000-8000-000000000005', 'Sofia Reyes',      'sofia.reyes@example.com',      '0917 200 0005'),
  ('c0000000-0000-4000-8000-000000000006', 'Miguel Torres',    'miguel.torres@example.com',    '0917 200 0006')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.resort_ops_bookings (id, guest_id, unit_id, check_in, check_out, adults, children, platform, room_rate, paid_amount, addons_total, commission_applied, special_requests, notes, source, guest_login_count, checked_in_at, checked_out_at) VALUES
  -- In-house now (portal + bill + orders demo)
  ('c1000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', CURRENT_DATE - 2, CURRENT_DATE + 3, 2, 0, 'Direct', 22500, 15000, 0, 0, 'Anniversary stay — extra towels please', '', 'direct', 1, now() - interval '2 days', NULL),
  -- Arriving today, not yet checked in (reception demo)
  ('c1000000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002', CURRENT_DATE,     CURRENT_DATE + 2, 2, 1, 'Booking.com', 13500, 13500, 500, 0, 'Baby cot requested', '', 'ota', 0, NULL, NULL),
  -- In-house now
  ('c1000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000003', CURRENT_DATE - 1, CURRENT_DATE + 2, 1, 0, 'Agoda', 10500, 10500, 0, 0, '', '', 'ota', 2, now() - interval '1 day', NULL),
  -- Departing today with a balance (checkout + unpaid-alert demo)
  ('c1000000-0000-4000-8000-000000000004', 'c0000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000004', CURRENT_DATE - 3, CURRENT_DATE,     2, 0, 'Direct', 10500, 7000, 1500, 0, 'Late checkout if possible', '', 'direct', 3, now() - interval '3 days', NULL),
  -- Future reservation
  ('c1000000-0000-4000-8000-000000000005', 'c0000000-0000-4000-8000-000000000005', 'a0000000-0000-4000-8000-000000000005', CURRENT_DATE + 5, CURRENT_DATE + 8, 2, 0, 'Direct', 19500, 6500, 0, 0, 'Honeymoon setup on arrival', '', 'direct', 0, NULL, NULL),
  -- Completed past stay (reports/P&L history)
  ('c1000000-0000-4000-8000-000000000006', 'c0000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000006', CURRENT_DATE - 9, CURRENT_DATE - 6, 2, 2, 'Walk-in', 14400, 14400, 0, 0, '', '', 'direct', 1, now() - interval '9 days', now() - interval '6 days')
ON CONFLICT (id) DO NOTHING;

-- ── 6. Tabs + today's orders (online + POS, every status) ──────────────────

INSERT INTO public.tabs (id, location_type, location_detail, guest_name, status, payment_method) VALUES
  ('e2000000-0000-4000-8000-000000000001', 'DineIn', 'Table 3', 'Walk-in guest', 'Open', NULL),
  ('e2000000-0000-4000-8000-000000000002', 'WalkIn', 'Counter', 'Demo Family', 'Open', NULL)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.orders (id, order_type, location_detail, items, total, service_charge, status, kitchen_status, bar_status, payment_type, guest_name, staff_name, room_id, tab_id, tax_details, source, scheduled_for, created_at) VALUES
  -- 1: ONLINE guest order, brand new (kitchen + bar) — the chime test
  ('f0000000-0000-4000-8000-000000000001', 'Room', 'Villa Amihan',
   '[{"name":"Sinigang na Baboy","qty":1,"price":650,"department":"kitchen"},{"name":"Calamansi Juice","qty":2,"price":180,"department":"bar"}]'::jsonb,
   1010, 101, 'New', 'pending', 'pending', 'Charge to Room', 'Maria Dela Cruz', 'Guest Self-Service',
   'a0000000-0000-4000-8000-000000000001', NULL, '{}'::jsonb, 'online', NULL, now() - interval '12 minutes'),
  -- 2: POS dine-in, kitchen preparing, bar ready
  ('f0000000-0000-4000-8000-000000000002', 'DineIn', 'Table 3',
   '[{"name":"Chicken Inasal","qty":2,"price":480,"department":"kitchen"},{"name":"Mango Shake","qty":1,"price":200,"department":"bar"}]'::jsonb,
   1160, 116, 'Preparing', 'preparing', 'ready', 'Cash', 'Walk-in guest', 'Carla Diaz',
   NULL, 'e2000000-0000-4000-8000-000000000001', '{}'::jsonb, 'pos', NULL, now() - interval '35 minutes'),
  -- 3: ONLINE bar-only, new
  ('f0000000-0000-4000-8000-000000000003', 'Room', 'Garden Room 1',
   '[{"name":"Mojito Island","qty":2,"price":350,"department":"bar"},{"name":"Buko Juice","qty":1,"price":150,"department":"bar"}]'::jsonb,
   850, 85, 'New', 'ready', 'pending', 'Charge to Room', 'Ana Lim', 'Guest Self-Service',
   'a0000000-0000-4000-8000-000000000003', NULL, '{}'::jsonb, 'online', NULL, now() - interval '6 minutes'),
  -- 4: POS walk-in, everything ready (waitstaff/cashier demo)
  ('f0000000-0000-4000-8000-000000000004', 'WalkIn', 'Counter',
   '[{"name":"Silog Breakfast","qty":1,"price":250,"department":"kitchen"},{"name":"Calamansi Juice","qty":1,"price":180,"department":"bar"}]'::jsonb,
   430, 43, 'Ready', 'ready', 'ready', 'Cash', 'Demo Family', 'Marco Reyes',
   NULL, 'e2000000-0000-4000-8000-000000000002', '{}'::jsonb, 'pos', NULL, now() - interval '18 minutes'),
  -- 5: ONLINE room charge, already served (shows on the departing guest's bill)
  ('f0000000-0000-4000-8000-000000000005', 'Room', 'Garden Room 2',
   '[{"name":"Grilled Lapu-Lapu","qty":1,"price":890,"department":"kitchen"},{"name":"Extra Garlic Rice","qty":2,"price":60,"department":"kitchen"}]'::jsonb,
   1010, 101, 'Served', 'ready', 'ready', 'Charge to Room', 'Roberto Aquino', 'Guest Self-Service',
   'a0000000-0000-4000-8000-000000000004', NULL, '{}'::jsonb, 'online', NULL, now() - interval '2 hours'),
  -- 6: POS takeout, paid today (cashier/revenue demo)
  ('f0000000-0000-4000-8000-000000000006', 'Takeout', 'Counter',
   '[{"name":"Adobong Pusit","qty":1,"price":520,"department":"kitchen"}]'::jsonb,
   520, 52, 'Paid', 'ready', 'ready', 'GCash', 'Demo Family', 'Joy Aquino',
   NULL, 'e2000000-0000-4000-8000-000000000002', '{}'::jsonb, 'pos', NULL, now() - interval '1 hour'),
  -- 7: ONLINE scheduled breakfast tomorrow 8:00 AM (scheduled section demo)
  ('f0000000-0000-4000-8000-000000000007', 'Room', 'Villa Amihan',
   '[{"name":"Silog Breakfast","qty":2,"price":250,"department":"kitchen"}]'::jsonb,
   500, 50, 'New', 'pending', 'ready', 'Charge to Room', 'Maria Dela Cruz', 'Guest Self-Service',
   'a0000000-0000-4000-8000-000000000001', NULL, '{}'::jsonb, 'online', (CURRENT_DATE + 1 + INTERVAL '8 hours')::timestamptz, now() - interval '4 minutes'),
  -- 8: POS yesterday, closed (reports history)
  ('f0000000-0000-4000-8000-000000000008', 'DineIn', 'Table 5',
   '[{"name":"Pancakes with Mango","qty":1,"price":220,"department":"kitchen"},{"name":"Mango Shake","qty":2,"price":200,"department":"bar"}]'::jsonb,
   620, 62, 'Closed', 'ready', 'ready', 'Card', 'Demo Family', 'Carla Diaz',
   NULL, NULL, '{}'::jsonb, 'pos', NULL, now() - interval '1 day')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.room_transactions (id, booking_id, unit_id, unit_name, guest_name, staff_name, transaction_type, amount, tax_amount, service_charge_amount, total_amount, payment_method, notes, order_id) VALUES
  -- Villa Amihan stay (Maria): room charges, F&B charge-to-room from order 1, part payment
  ('f1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Villa Amihan', 'Maria Dela Cruz', 'Marco Reyes', 'accommodation', 22500, 0, 0, 22500, 'Cash', '5 nights x 4500 (demo)', NULL),
  ('f1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Villa Amihan', 'Maria Dela Cruz', 'Guest Self-Service', 'room_charge', 1010, 0, 101, 1111, 'Charge to Room', 'Online order #1 (demo)', 'f0000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Villa Amihan', 'Maria Dela Cruz', 'Marco Reyes', 'payment', -15000, 0, 0, -15000, 'GCash', 'Downpayment (demo)', NULL),
  -- Garden Room 2 departing today (Roberto): balance still owed at checkout
  ('f1000000-0000-4000-8000-000000000004', 'c1000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000004', 'Garden Room 2', 'Roberto Aquino', 'Marco Reyes', 'accommodation', 10500, 0, 0, 10500, 'Cash', '3 nights x 3500 (demo)', NULL),
  ('f1000000-0000-4000-8000-000000000005', 'c1000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000004', 'Garden Room 2', 'Roberto Aquino', 'Guest Self-Service', 'room_charge', 1010, 0, 101, 1111, 'Charge to Room', 'Online order #5 (demo)', 'f0000000-0000-4000-8000-000000000005'),
  ('f1000000-0000-4000-8000-000000000006', 'c1000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000004', 'Garden Room 2', 'Roberto Aquino', 'Marco Reyes', 'payment', -7000, 0, 0, -7000, 'Cash', 'Partial payment (demo)', NULL),
  -- Family Loft completed stay (Miguel): fully paid
  ('f1000000-0000-4000-8000-000000000007', 'c1000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000006', 'Family Loft', 'Miguel Torres', 'Marco Reyes', 'accommodation', 14400, 0, 0, 14400, 'Card', '3 nights (demo)', NULL),
  ('f1000000-0000-4000-8000-000000000008', 'c1000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000006', 'Family Loft', 'Miguel Torres', 'Marco Reyes', 'payment', -14400, 0, 0, -14400, 'Card', 'Paid in full (demo)', NULL)
ON CONFLICT (id) DO NOTHING;

-- ── 7. Guest requests, maintenance tasks, housekeeping ─────────────────────

INSERT INTO public.guest_requests (id, booking_id, room_id, guest_name, request_type, details, status, priority, routed_group, assigned_to, confirmed_by, resolution_notes) VALUES
  ('f2000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Maria Dela Cruz', 'Towels & Amenities', 'Extra bath towels and two pillows, please.', 'pending', 'normal', 'housekeeping', '', '', ''),
  ('f2000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Maria Dela Cruz', 'Maintenance', 'Aircon is dripping water near the bed.', 'in_progress', 'high', 'maintenance', 'Ben Torres', 'Marco Reyes', ''),
  ('f2000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000003', 'Ana Lim', 'Housekeeping', 'Room refresh done, thank you!', 'completed', 'normal', 'housekeeping', 'Rosa Lim', 'Marco Reyes', 'Done'),
  ('f2000000-0000-4000-8000-000000000004', 'c1000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000004', 'Roberto Aquino', 'Housekeeping', 'Can we check out at 2 PM today? Flight is late.', 'pending', 'high', 'reception', '', '', ''),
  ('f2000000-0000-4000-8000-000000000005', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Maria Dela Cruz', 'Transport', 'Airport van tomorrow at 9 AM for 2 please.', 'pending', 'normal', 'reception', '', '', '')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.employee_tasks (id, employee_id, title, description, status, created_by, due_date) VALUES
  ('f3000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000007', 'Fix leaking faucet — Villa Amihan', 'Bathroom faucet dripping; bring spare washer.', 'pending', 'Marco Reyes', CURRENT_DATE::text),
  ('f3000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000007', 'Repaint Garden Room 2 wall patch', 'Touch-up paint after checkout inspection.', 'in_progress', 'Ana Admin', (CURRENT_DATE + 1)::text),
  ('f3000000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000002', 'Restock welcome drinks fridge', 'Check Villa Amihan and Beachfront Suite minibars.', 'completed', 'Ana Admin', CURRENT_DATE::text)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.housekeeping_orders (id, unit_name, room_type_id, status, priority, cleaning_by_name, cleaning_notes, damage_notes, accepted_by_name) VALUES
  ('f4000000-0000-4000-8000-000000000001', 'Villa Habagat', 'a1000000-0000-4000-8000-000000000002', 'pre_inspection', 'normal', '', 'Arrival today — inspect then clean before check-in.', '', ''),
  ('f4000000-0000-4000-8000-000000000002', 'Garden Room 2', 'a1000000-0000-4000-8000-000000000001', 'cleaning', 'high', 'Rosa Lim', 'Departure clean after checkout.', '', 'Rosa Lim'),
  ('f4000000-0000-4000-8000-000000000003', 'Garden Room 1', 'a1000000-0000-4000-8000-000000000001', 'pending_inspection', 'normal', '', 'Stay-over refresh requested.', '', '')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.cleaning_packages (id, name, room_type_id) VALUES
  ('f5000000-0000-4000-8000-000000000001', 'Garden Room Standard Clean', 'a1000000-0000-4000-8000-000000000001'),
  ('f5000000-0000-4000-8000-000000000002', 'Villa Deep Clean', 'a1000000-0000-4000-8000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.housekeeping_checklists (id, room_type_id, item_label, count_expected, is_required, sort_order) VALUES
  ('f5100000-0000-4000-8000-000000000001', 'a1000000-0000-4000-8000-000000000001', 'Bed made with fresh sheets', 1, true, 1),
  ('f5100000-0000-4000-8000-000000000002', 'a1000000-0000-4000-8000-000000000001', 'Bath towels replaced', 2, true, 2),
  ('f5100000-0000-4000-8000-000000000003', 'a1000000-0000-4000-8000-000000000001', 'Toiletries restocked', 1, true, 3),
  ('f5100000-0000-4000-8000-000000000004', 'a1000000-0000-4000-8000-000000000002', 'Private plunge pool skimmed', 1, true, 1),
  ('f5100000-0000-4000-8000-000000000005', 'a1000000-0000-4000-8000-000000000002', 'Welcome fruit basket', 1, false, 2),
  ('f5100000-0000-4000-8000-000000000006', 'a1000000-0000-4000-8000-000000000002', 'Minibar restocked', 1, true, 3)
ON CONFLICT (id) DO NOTHING;

-- ── 8. Tours, transport, rentals, dining ────────────────────────────────────

INSERT INTO public.tours_config (id, name, description, price, duration, max_pax, schedule, sort_order, active) VALUES
  ('f6000000-0000-4000-8000-000000000001', 'Island Hopping Adventure', 'Full-day boat trip to hidden lagoons and sandbars with lunch.', 1800, '8 hours', 12, 'Daily 9:00 AM', 1, true),
  ('f6000000-0000-4000-8000-000000000002', 'Firefly River Cruise', 'Evening paddle through mangrove firefly trees with dinner.', 1200, '3 hours', 10, 'Daily 6:30 PM', 2, true),
  ('f6000000-0000-4000-8000-000000000003', 'Waterfall & Jungle Trek', 'Guided trek to Nagkakabud Falls with swim stop.', 950, '5 hours', 8, 'Mon/Wed/Fri 8:00 AM', 3, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.transport_rates (id, type, destination, description, price, sort_order, active) VALUES
  ('f6100000-0000-4000-8000-000000000001', 'pickup', 'San Vicente Airport (SWL)', 'One-way private van pickup, up to 6 pax', 1500, 1, true),
  ('f6100000-0000-4000-8000-000000000002', 'dropoff', 'El Nido Town', 'Private van transfer, approx. 1.5 hrs', 3500, 2, true),
  ('f6100000-0000-4000-8000-000000000003', 'tris', 'Port Barton day trip', 'Tricycle day hire with driver', 1200, 3, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.rental_rates (id, item_type, rate_name, price, description, sort_order, active) VALUES
  ('f6200000-0000-4000-8000-000000000001', 'Motorcycle', 'Honda Beat (24h)', 600, 'Helmet included, fuel full-to-full', 1, true),
  ('f6200000-0000-4000-8000-000000000002', 'Kayak', 'Single kayak (half day)', 400, 'Paddle and life vest included', 2, true),
  ('f6200000-0000-4000-8000-000000000003', 'Snorkel gear', 'Full snorkel set (day)', 300, 'Mask, snorkel, fins', 3, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tour_bookings (id, booking_id, room_id, tour_name, tour_date, pickup_time, pax, price, status, guest_name, confirmed_by, notes) VALUES
  ('f7000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Island Hopping Adventure', CURRENT_DATE::text, '09:00', 2, 3600, 'confirmed', 'Maria Dela Cruz', 'Paolo Vega', 'Vegetarian lunch for 1 (demo)'),
  ('f7000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000003', 'Firefly River Cruise', CURRENT_DATE::text, '18:30', 1, 1200, 'pending', 'Ana Lim', '', 'Awaiting captain confirmation (demo)')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.guest_tours (id, booking_id, room_id, unit_name, tour_name, tour_date, pickup_time, pax, price, status, provider, confirmed_by, notes) VALUES
  ('f7100000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'Villa Amihan', 'Island Hopping Adventure', CURRENT_DATE::text, '09:00', 2, 3600, 'confirmed', 'Demo Boat Tours', 'Paolo Vega', 'Demo booking'),
  ('f7100000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000003', 'Garden Room 1', 'Firefly River Cruise', CURRENT_DATE::text, '18:30', 1, 1200, 'pending', 'Demo River Tours', '', 'Demo booking')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.dining_reservations (id, guest_name, contact, contact_number, email, reservation_date, reservation_time, reservation_type, pax, table_name, location_type, location_detail, occasion, notes, status, items, pre_orders, created_by) VALUES
  ('f8000000-0000-4000-8000-000000000001', 'Sofia Reyes', 'Sofia Reyes', '0917 200 0005', 'sofia.reyes@example.com', CURRENT_DATE::text, '19:00', 'Dinner', 2, 'Table 4', 'DineIn', 'Table 4', 'Anniversary', 'Window seat if available (demo)', 'confirmed', '[]'::jsonb, '[]'::jsonb, 'Marco Reyes'),
  ('f8000000-0000-4000-8000-000000000002', 'Demo Family', 'Demo Family', '0917 200 0006', 'miguel.torres@example.com', CURRENT_DATE::text, '18:30', 'Dinner', 4, 'Table 6', 'DineIn', 'Table 6', '', 'Kids menu please (demo)', 'pending', '[]'::jsonb, '[]'::jsonb, 'Carla Diaz')
ON CONFLICT (id) DO NOTHING;

-- ── 9. Schedules, time entries, payroll ─────────────────────────────────────

INSERT INTO public.weekly_schedules (id, employee_id, schedule_date, time_in, time_out)
WITH emp(n, id) AS (
  VALUES (1,'b0000000-0000-4000-8000-000000000001'),(2,'b0000000-0000-4000-8000-000000000002'),
         (3,'b0000000-0000-4000-8000-000000000003'),(4,'b0000000-0000-4000-8000-000000000004'),
         (5,'b0000000-0000-4000-8000-000000000005'),(6,'b0000000-0000-4000-8000-000000000006'),
         (7,'b0000000-0000-4000-8000-000000000007'),(8,'b0000000-0000-4000-8000-000000000008'),
         (9,'b0000000-0000-4000-8000-000000000009')
)
SELECT '90000000-0000-4000-8000-' || lpad(((n - 1) * 7 + gs + 1)::text, 12, '0'),
       id, CURRENT_DATE + gs, '08:00', '17:00'
FROM emp CROSS JOIN generate_series(0, 6) AS gs
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.time_entries (id, employee_id, entry_date, clock_in, clock_out, is_paid, paid_amount)
WITH emp(n, id) AS (
  VALUES (1,'b0000000-0000-4000-8000-000000000001'),(2,'b0000000-0000-4000-8000-000000000002'),
         (3,'b0000000-0000-4000-8000-000000000003'),(4,'b0000000-0000-4000-8000-000000000004'),
         (5,'b0000000-0000-4000-8000-000000000005'),(6,'b0000000-0000-4000-8000-000000000006'),
         (7,'b0000000-0000-4000-8000-000000000007'),(8,'b0000000-0000-4000-8000-000000000008'),
         (9,'b0000000-0000-4000-8000-000000000009')
)
SELECT '91000000-0000-4000-8000-' || lpad(((n - 1) * 5 + gs)::text, 12, '0'),
       id,
       (CURRENT_DATE - gs)::text,
       ((CURRENT_DATE - gs) + INTERVAL '8 hours')::timestamptz,
       CASE WHEN gs = 0 AND n <= 3 THEN NULL ELSE ((CURRENT_DATE - gs) + INTERVAL '17 hours')::timestamptz END,
       false, NULL
FROM emp CROSS JOIN generate_series(0, 4) AS gs
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_payments (id, employee_id, amount, bonus_amount, payment_type, period_start, period_end, paid_at, notes)
WITH emp(n, id, amt) AS (
  VALUES (1,'b0000000-0000-4000-8000-000000000001',25000),(2,'b0000000-0000-4000-8000-000000000002',15600),
         (3,'b0000000-0000-4000-8000-000000000003',14400),(4,'b0000000-0000-4000-8000-000000000004',14400),
         (5,'b0000000-0000-4000-8000-000000000005',13200),(6,'b0000000-0000-4000-8000-000000000006',13200),
         (7,'b0000000-0000-4000-8000-000000000007',14400),(8,'b0000000-0000-4000-8000-000000000008',13200),
         (9,'b0000000-0000-4000-8000-000000000009',14400)
)
SELECT '92000000-0000-4000-8000-' || lpad(n::text, 12, '0'),
       id, amt, 0, 'salary',
       (date_trunc('month', CURRENT_DATE) - INTERVAL '1 month')::date::text,
       (date_trunc('month', CURRENT_DATE) - INTERVAL '1 day')::date::text,
       (date_trunc('month', CURRENT_DATE) - INTERVAL '1 day')::timestamptz,
       'Demo payroll (seed)'
FROM emp
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.employee_bonuses (id, employee_id, amount, reason, bonus_month, is_employee_of_month) VALUES
  ('93000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000006', 1000, 'Employee of the month — spotless inspections (demo)', to_char(CURRENT_DATE - INTERVAL '1 month', 'YYYY-MM'), true),
  ('93000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000003', 500, 'Zero waste week in kitchen (demo)', to_char(CURRENT_DATE - INTERVAL '1 month', 'YYYY-MM'), false)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_schedule (id, employee_name, role, shift_start, shift_end, status) VALUES
  ('6a000000-0000-4000-8000-000000000001', 'Marco Reyes', 'Reception',  (CURRENT_DATE + INTERVAL '8 hours')::timestamptz,  (CURRENT_DATE + INTERVAL '17 hours')::timestamptz, 'scheduled'),
  ('6a000000-0000-4000-8000-000000000002', 'Leo Cruz', 'Kitchen',       (CURRENT_DATE + INTERVAL '8 hours')::timestamptz,  (CURRENT_DATE + INTERVAL '17 hours')::timestamptz, 'scheduled'),
  ('6a000000-0000-4000-8000-000000000003', 'Rosa Lim', 'Housekeeping',  (CURRENT_DATE + INTERVAL '8 hours')::timestamptz,  (CURRENT_DATE + INTERVAL '17 hours')::timestamptz, 'scheduled'),
  ('6a000000-0000-4000-8000-000000000004', 'Joy Aquino', 'Cashier',     (CURRENT_DATE + INTERVAL '9 hours')::timestamptz,  (CURRENT_DATE + INTERVAL '18 hours')::timestamptz, 'scheduled')
ON CONFLICT (id) DO NOTHING;

-- ── 10. Expenses (P&L + receipt scan demo) ──────────────────────────────────

INSERT INTO public.resort_ops_expenses (id, name, description, category, amount, expense_date, is_paid, payment_method, invoice_number, vat_amount, vatable_sale, zero_rated_amount, withholding_tax) VALUES
  ('a2000000-0000-4000-8000-000000000001', 'Palawan Electric Cooperative', 'Monthly electricity (demo)', 'Utilities', 12450, (CURRENT_DATE - 2)::text, true, 'Bank', 'PEC-2026-001', 1334, 11116, 0, 0),
  ('a2000000-0000-4000-8000-000000000002', 'Fresh catch supplier', 'Fish and seafood restock (demo)', 'Supplies', 6800, CURRENT_DATE::text, false, 'GCash', 'FCS-8841', 729, 6071, 0, 0),
  ('a2000000-0000-4000-8000-000000000003', 'Fuel station', 'Van fuel for tours (demo)', 'Transport', 3200, (CURRENT_DATE - 1)::text, true, 'Cash', 'FS-5520', 343, 2857, 0, 0)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.expenses (id, category, vendor, amount, currency, expense_date, notes, status, tin, vat_type, tax_amount, created_by) VALUES
  ('a2100000-0000-4000-8000-000000000001', 'Utilities', 'Palawan Electric Cooperative', 12450, 'PHP', (CURRENT_DATE - 2)::text, 'Demo expense', 'reviewed', '010-000-000-001', 'VAT', 1334, 'Ana Admin'),
  ('a2100000-0000-4000-8000-000000000002', 'Supplies', 'Fresh catch supplier', 6800, 'PHP', CURRENT_DATE::text, 'Seafood restock (demo)', 'pending', '010-000-000-002', 'VAT', 729, 'Leo Cruz'),
  ('a2100000-0000-4000-8000-000000000003', 'Transport', 'Fuel station', 3200, 'PHP', (CURRENT_DATE - 1)::text, 'Van fuel (demo)', 'reviewed', '', 'Non-VAT', 0, 'Paolo Vega'),
  ('a2100000-0000-4000-8000-000000000004', 'Marketing', 'Social media ads', 2500, 'PHP', (CURRENT_DATE - 4)::text, 'December promo (demo)', 'reviewed', '', 'Non-VAT', 0, 'Ana Admin')
ON CONFLICT (id) DO NOTHING;

-- ── 11. Concierge brain food: FAQ memory, reviews, notes, audit ─────────────

INSERT INTO public.guest_faq_memory (id, question, answer, keywords, sort_order, active) VALUES
  ('66000000-0000-4000-8000-000000000001', 'What time is check-out?', 'Check-out is at 12:00 noon. Late check-out until 2:00 PM is free when available — just ask reception. (Demo answer)', 'check-out,checkout,late checkout,departure', 1, true),
  ('66000000-0000-4000-8000-000000000002', 'What time is breakfast and where?', 'Breakfast is served at the restaurant from 6:30 AM to 10:00 AM. Room delivery is available — order from the Food menu. (Demo answer)', 'breakfast,early food,morning', 2, true),
  ('66000000-0000-4000-8000-000000000003', 'What is the WiFi password?', 'Connect to "KAPWA-Demo-Guest" — the password is on the card in your room. (Demo answer)', 'wifi,internet,password', 3, true),
  ('66000000-0000-4000-8000-000000000004', 'How do I book a tour?', 'Open Experiences in this portal, pick a tour, and confirm. Reception confirms with the boat captain. Island hopping leaves at 9:00 AM. (Demo answer)', 'tour,boat,island hopping,firefly', 4, true),
  ('66000000-0000-4000-8000-000000000005', 'I need extra towels', 'Of course — tap Towels & Amenities in your portal or ask me here and housekeeping will bring them right away. (Demo answer)', 'towels,extra towels,pillows,blanket', 5, true),
  ('66000000-0000-4000-8000-000000000006', 'How do I pay my bill?', 'Open My Bill in this portal, review your charges, then pay by GCash or at the counter. Upload your GCash proof and reception verifies before check-out. (Demo answer)', 'pay,bill,payment,gcash,checkout bill', 6, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.review_settings (id, category_name, sort_order, active) VALUES
  ('67100000-0000-4000-8000-000000000001', 'Cleanliness', 1, true),
  ('67100000-0000-4000-8000-000000000002', 'Staff Friendliness', 2, true),
  ('67100000-0000-4000-8000-000000000003', 'Food & Drinks', 3, true),
  ('67100000-0000-4000-8000-000000000004', 'Location & Views', 4, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.guest_reviews (id, booking_id, room_id, guest_name, ratings, comments) VALUES
  ('67000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000006', 'Miguel Torres', '{"Cleanliness":5,"Staff Friendliness":5,"Food & Drinks":4,"Location & Views":5}'::jsonb, 'Family loved the loft and the staff were wonderful with the kids. (Demo review)'),
  ('67000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000004', 'Roberto Aquino', '{"Cleanliness":4,"Staff Friendliness":5,"Food & Drinks":5,"Location & Views":4}'::jsonb, 'Grilled lapu-lapu was the best we had in Palawan. (Demo review)')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.guest_notes (id, booking_id, unit_name, note_type, content, created_by) VALUES
  ('68000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000001', 'Villa Amihan', 'stay', 'Anniversary — set up flower petals on arrival day (demo).', 'Marco Reyes'),
  ('68000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000004', 'Garden Room 2', 'billing', 'Settled partially by GCash; balance due at checkout (demo).', 'Marco Reyes')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.inventory_logs (id, ingredient_id, order_id, change_qty, reason, department) VALUES
  ('6b000000-0000-4000-8000-000000000001', 'd2000000-0000-4000-8000-000000000001', 'f0000000-0000-4000-8000-000000000002', -1.0, 'order_deduction', 'kitchen'),
  ('6b000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000005', 'f0000000-0000-4000-8000-000000000003', -0.2, 'order_deduction', 'bar')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.audit_log (id, employee_id, employee_name, action, table_name, record_id, details) VALUES
  ('69000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000002', 'Marco Reyes', 'booking_checked_in', 'resort_ops_bookings', 'c1000000-0000-4000-8000-000000000001', 'Demo audit entry: Villa Amihan check-in'),
  ('69000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'Ana Admin', 'settings_updated', 'settings', '11000000-0000-4000-8000-000000000001', 'Demo audit entry: agent settings saved'),
  ('69000000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000003', 'Leo Cruz', 'order_preparing', 'orders', 'f0000000-0000-4000-8000-000000000002', 'Demo audit entry: POS order started')
ON CONFLICT (id) DO NOTHING;

COMMIT;

-- Quick verification (run after the seed to eyeball the demo):
--   SELECT (SELECT count(*) FROM orders WHERE created_at::date = CURRENT_DATE) AS orders_today,
--          (SELECT count(*) FROM resort_ops_bookings WHERE check_in <= CURRENT_DATE AND check_out >= CURRENT_DATE) AS stays_covering_today,
--          (SELECT count(*) FROM employees WHERE active) AS active_staff;
