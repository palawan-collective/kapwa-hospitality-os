-- ============================================================================
-- Isla Verde Resort — demo seed
-- ============================================================================
-- WARNING: DEMO DATA ONLY. This script truncates the tables listed below and
-- inserts fictional guests, staff, bookings, orders and expenses.
--
-- Run it ONLY against a dedicated demo Supabase project / local demo database.
-- Do not run it against production. The reset wrapper is the only supported way
-- to point it at a database.
--
-- PHP is the demo currency everywhere. No USD/EUR rows are seeded yet; that is
-- the subject of the approved currency-foundation stage.
-- ============================================================================

begin;

-- Clean slate for demo tables. Cascade handles FK order.
truncate table
  guest_faq_memory,
  guest_notes,
  guest_payment_submissions,
  guest_requests,
  housekeeping_orders,
  orders,
  tabs,
  order_types,
  menu_items,
  expenses,
  resort_ops_expenses,
  resort_ops_incoming_payments,
  room_transactions,
  expense_history,
  payroll_payments,
  employee_shifts,
  employee_permissions,
  employees,
  staff_roles,
  resort_ops_bookings,
  resort_ops_guests,
  resort_ops_units,
  resort_profile,
  units,
  room_types,
  payment_methods,
  invoice_settings,
  settings
restart identity cascade;

-- ----------------------------------------------------------------------------
-- Property
-- ----------------------------------------------------------------------------
insert into currencies (code, name, minor_units, symbol, locale, enabled)
values ('PHP','Philippine Peso',2,'₱','en-PH',true)
on conflict (code) do nothing;

insert into resorts (id, name, slug, default_currency, status)
values ('00000000-0000-4000-8000-000000000001','Isla Verde Resort','isla-verde','PHP','active')
on conflict (id) do nothing;

insert into accounts (resort_id, code, name, type, normal_balance)
values
  ('00000000-0000-4000-8000-000000000001','1000','Cash','asset','debit'),
  ('00000000-0000-4000-8000-000000000001','1010','Cash on hand','asset','debit'),
  ('00000000-0000-4000-8000-000000000001','1100','Cash on hand','asset','debit'),
  ('00000000-0000-4000-8000-000000000001','1200','Accounts receivable','asset','debit'),
  ('00000000-0000-4000-8000-000000000001','2000','Accounts payable','liability','credit'),
  ('00000000-0000-4000-8000-000000000001','2100','Accounts payable','liability','credit'),
  ('00000000-0000-4000-8000-000000000001','2200','Bank — MB Bank Isla Verde','asset','debit'),
  ('00000000-0000-4000-8000-000000000001','4000','Guest room revenue','revenue','credit'),
  ('00000000-0000-4000-8000-000000000001','4100','F&B revenue','revenue','credit'),
  ('00000000-0000-4000-8000-000000000001','5000','Food and beverage cost','expense','debit'),
  ('00000000-0000-4000-8000-000000000001','5100','Utilities','expense','debit'),
  ('00000000-0000-4000-8000-000000000001','6000','Salaries and wages','expense','debit'),
  ('00000000-0000-4000-8000-000000000001','3000','Owner''s equity','equity','credit')
on conflict (resort_id, code) do nothing;

insert into posting_periods (resort_id, period_start, period_end, status)
values ('00000000-0000-4000-8000-000000000001', date '2026-12-01', date '2026-12-31', 'open')
on conflict (resort_id, period_start) do nothing;

select public._post_journal(
  '00000000-0000-4000-8000-000000000001',
  'Opening bank balance',
  jsonb_build_array(
    jsonb_build_object('account_id', public._account_id('00000000-0000-4000-8000-000000000001','2200'), 'debit', 50000, 'credit', 0),
    jsonb_build_object('account_id', public._account_id('00000000-0000-4000-8000-000000000001','3000'), 'debit', 0, 'credit', 50000)
  ),
  date '2026-12-01'
);


insert into resorts (id, name, slug, default_currency, status)
values ('00000000-0000-4000-8000-000000000001','Isla Verde Resort','isla-verde','PHP','active')
on conflict (id) do nothing;

insert into resort_profile (id, resort_id, resort_name, tagline, address, phone, contact_name, contact_number, email, website_url, facebook_url, instagram_url, logo_size)
values (
  '00000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-000000000001',
  'Isla Verde Resort',
  'Tropical calm, Filipino hospitality',
  'Purok 4, Maimpis, Antipolo, Rizal',
  '+63 2 8888 0101',
  'Maria Santos',
  '+63 917 000 0101',
  'info@islaverde.demo',
  'https://islaverde.demo',
  'https://facebook.com/islaverde.demo',
  'https://instagram.com/islaverde.demo',
  128
);

insert into settings (
  id, resort_id, kitchen_whatsapp_number, breakfast_start_time, breakfast_end_time,
  bot_enabled, bot_provider, bot_base_url, bot_model
)
values (
  '00000000-0000-4000-8000-000000000010',
  '00000000-0000-4000-8000-000000000001',
  '+63 917 000 0102',
  '06:30',
  '10:30',
  true, 'ollama', 'http://host.docker.internal:11434', 'qwen3.5:4b'
);

insert into invoice_settings (
  id, resort_id, thank_you_message, business_hours, footer_text, tin_number,
  service_charge_pct, show_service_charge, show_payment_method
) values (
  '00000000-0000-4000-8000-000000000011',
  '00000000-0000-4000-8000-000000000001',
  'Thank you for staying with us. See you again.',
  '07:00 - 22:00',
  'Isla Verde Resort · This is a demo document.',
  '000-000-000-000',
  10,
  true,
  true
);

-- ----------------------------------------------------------------------------
-- Room types and 10 rooms (kept in both room tables: the app reads `units`
-- for status and resort_ops_units for bookings)
-- ----------------------------------------------------------------------------
insert into room_types (id, name, base_rate) values
  ('00000000-0000-4000-8000-000000000020', 'Deluxe Room', 9800),
  ('00000000-0000-4000-8000-000000000021', 'Standard Room', 7500),
  ('00000000-0000-4000-8000-000000000022', 'Suite', 12500);

-- 10 rooms: A-101..A-104, B-201..B-204, C-301..C-302
insert into resort_ops_units (id, name, type, base_price, capacity) values
  ('00000000-0000-4000-8000-000000000030', 'A-101', 'Deluxe Room', 9800, 3),
  ('00000000-0000-4000-8000-000000000031', 'A-102', 'Standard Room', 7500, 2),
  ('00000000-0000-4000-8000-000000000032', 'A-103', 'Standard Room', 7500, 2),
  ('00000000-0000-4000-8000-000000000033', 'A-104', 'Standard Room', 7500, 2),
  ('00000000-0000-4000-8000-000000000034', 'B-201', 'Deluxe Room', 9800, 3),
  ('00000000-0000-4000-8000-000000000035', 'B-202', 'Deluxe Room', 9800, 3),
  ('00000000-0000-4000-8000-000000000036', 'B-203', 'Standard Room', 7500, 2),
  ('00000000-0000-4000-8000-000000000037', 'B-204', 'Standard Room', 7500, 2),
  ('00000000-0000-4000-8000-000000000038', 'C-301', 'Suite', 12500, 4),
  ('00000000-0000-4000-8000-000000000039', 'C-302', 'Suite', 12500, 4);

insert into units (id, unit_name, active, room_type_id, status) values
  ('00000000-0000-4000-8000-000000000040', 'A-101', true, '00000000-0000-4000-8000-000000000020', 'to_clean'),
  ('00000000-0000-4000-8000-000000000041', 'A-102', true, '00000000-0000-4000-8000-000000000021', 'ready'),
  ('00000000-0000-4000-8000-000000000042', 'A-103', true, '00000000-0000-4000-8000-000000000021', 'ready'),
  ('00000000-0000-4000-8000-000000000043', 'A-104', true, '00000000-0000-4000-8000-000000000021', 'ready'),
  ('00000000-0000-4000-8000-000000000044', 'B-201', true, '00000000-0000-4000-8000-000000000020', 'ready'),
  ('00000000-0000-4000-8000-000000000045', 'B-202', true, '00000000-0000-4000-8000-000000000020', 'ready'),
  ('00000000-0000-4000-8000-000000000046', 'B-203', true, '00000000-0000-4000-8000-000000000021', 'to_clean'),
  ('00000000-0000-4000-8000-000000000047', 'B-204', true, '00000000-0000-4000-8000-000000000021', 'ready'),
  ('00000000-0000-4000-8000-000000000048', 'C-301', true, '00000000-0000-4000-8000-000000000022', 'ready'),
  ('00000000-0000-4000-8000-000000000049', 'C-302', true, '00000000-0000-4000-8000-000000000022', 'ready');

-- ----------------------------------------------------------------------------
-- Guests and four bookings
-- ----------------------------------------------------------------------------
insert into resort_ops_guests (id, full_name, email, phone) values
  ('00000000-0000-4000-8000-000000000060', 'Luis Alvarez', 'luis.alvarez@example.com', '+63 917 111 0101'),
  ('00000000-0000-4000-8000-000000000061', 'Sofia Bennett', 'sofia.bennett@example.com', '+63 917 111 0102'),
  ('00000000-0000-4000-8000-000000000062', 'Marco Reyes', 'marco.reyes@example.com', '+63 917 111 0103'),
  ('00000000-0000-4000-8000-000000000063', 'Aiko Tanaka', 'aiko.tanaka@example.com', '+63 917 111 0104');

insert into resort_ops_bookings (
  id, guest_id, unit_id, platform, check_in, check_out, adults, children,
  room_rate, addons_total, paid_amount, commission_applied, notes, special_requests,
  source, checked_in_at, checked_out_at
) values
  (
    '00000000-0000-4000-8000-000000000070',
    '00000000-0000-4000-8000-000000000060',
    '00000000-0000-4000-8000-000000000030',
    'Direct', '2026-12-19', '2026-12-21', 2, 0,
    7500, 0, 15000, 0,
    'Stayed in A-101. Departure luggage storage requested.',
    'High floor if available.',
    'Front Desk', '2026-12-19 15:10:00+08:00', '2026-12-21 11:20:00+08:00'
  ),
  (
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000061',
    '00000000-0000-4000-8000-000000000034',
    'Booking.com', '2026-12-27', '2026-12-30', 2, 0,
    9800, 0, 29400, 1500,
    'Three-night stay. Airport transfer requested for arrival.',
    'Non-smoking. Extra pillow requested.',
    'OTA', '2026-12-27 14:05:00+08:00', null
  ),
  (
    '00000000-0000-4000-8000-000000000072',
    '00000000-0000-4000-8000-000000000062',
    '00000000-0000-4000-8000-000000000031',
    'Direct', '2027-01-02', '2027-01-04', 2, 0,
    7500, 0, 5000, 0,
    'Two-night stay. Deposit received; balance at checkout.',
    'Birthday cake requested for the anniversary.',
    'Front Desk', null, null
  ),
  (
    '00000000-0000-4000-8000-000000000073',
    '00000000-0000-4000-8000-000000000063',
    '00000000-0000-4000-8000-000000000038',
    'Airbnb', '2027-01-10', '2027-01-12', 3, 0,
    12500, 0, 0, 0,
    'Two-night suite stay. No deposit yet.',
    'Crib requested.',
    'OTA', null, null
  );

-- ----------------------------------------------------------------------------
-- Staff (5) and permissions. Demo PIN for all staff: 1234
-- ----------------------------------------------------------------------------
insert into employees (id, name, display_name, active, hourly_rate, daily_rate, monthly_rate, rate_type, phone, password_hash) values
  ('00000000-0000-4000-8000-000000000080', 'Maria Santos', 'Maria Santos', true, 1200, 0, 0, 'hourly', '+63 917 000 0101', 'BNwdWt0neJ7+jiHp0MD7H7AaLXCBSUIGXAvLjDw50TqsiGKT4LgXlMR9drJ4tgq4'),
  ('00000000-0000-4000-8000-000000000081', 'Jose Reyes', 'Jose Reyes', true, 0, 900, 0, 'daily', '+63 917 000 0102', 'reewKgZnoJD4L0rDBhBtouBMFZ4UxvmTjzhwP+rCIOa4mBnD3ArLA7tOOhBX3nKP'),
  ('00000000-0000-4000-8000-000000000082', 'Ana Cruz', 'Ana Cruz', true, 0, 700, 0, 'daily', '+63 917 000 0103', '6IT0a0ZpaE7ALe5Omv2h96hMFjYAItqO1Bj/V5qUUGVW1CtMsXBlZdJPMb784b4j'),
  ('00000000-0000-4000-8000-000000000083', 'Benito Lim', 'Benito Lim', true, 150, 0, 0, 'hourly', '+63 917 000 0104', 'MKwmBclD92Z3n4fux/TZ5mL7LKfQUY4PDBWqwpyl1JBXlXfrL+KC12lDmtg9UxeY'),
  ('00000000-0000-4000-8000-000000000084', 'Carla Diaz', 'Carla Diaz', true, 0, 800, 0, 'daily', '+63 917 000 0105', 'VqpJE6ZvvY16+LC9oO37zIKioMeNH9C/DmJMBtUW8RBt8JN8rPHok+pK6Ur5rqd5');

insert into staff_roles (id, name, permissions) values
  ('00000000-0000-4000-8000-000000000180', 'Administrator', '{admin}'),
  ('00000000-0000-4000-8000-000000000181', 'Front Desk', '{rooms,guest}'),
  ('00000000-0000-4000-8000-000000000182', 'Housekeeping', '{housekeeping}'),
  ('00000000-0000-4000-8000-000000000183', 'Maintenance', '{maintenance}'),
  ('00000000-0000-4000-8000-000000000184', 'F&B / Room Service', '{fb,rooms}');

insert into employee_permissions (employee_id, permission) values
  ('00000000-0000-4000-8000-000000000080', 'admin'),
  ('00000000-0000-4000-8000-000000000081', 'rooms'),
  ('00000000-0000-4000-8000-000000000081', 'guest'),
  ('00000000-0000-4000-8000-000000000082', 'housekeeping'),
  ('00000000-0000-4000-8000-000000000083', 'maintenance'),
  ('00000000-0000-4000-8000-000000000084', 'fb'),
  ('00000000-0000-4000-8000-000000000084', 'rooms');

insert into resort_members (employee_id, resort_id, role, status, active)
values ('00000000-0000-4000-8000-000000000080', '00000000-0000-4000-8000-000000000001', 'admin', 'active', true)
on conflict (employee_id, resort_id) do update set active = true, status = 'active';

-- ----------------------------------------------------------------------------
-- Guest requests routed to the right departments
-- ----------------------------------------------------------------------------
insert into guest_requests (
  id, booking_id, room_id, guest_name, request_type, details, status,
  routed_group, assigned_to, assigned_at, completed_by, completed_at, resolution_notes
) values
  (
    '00000000-0000-4000-8000-000000000190',
    '00000000-0000-4000-8000-000000000070',
    '00000000-0000-4000-8000-000000000040',
    'Luis Alvarez', 'Late checkout', 'Requested 2:00 PM checkout on 21 Dec.',
    'completed', 'Front Desk', '00000000-0000-4000-8000-000000000080',
    '2026-12-21 09:10:00+08:00', '00000000-0000-4000-8000-000000000080',
    '2026-12-21 11:00:00+08:00', 'Approved; room held until 14:00.'
  ),
  (
    '00000000-0000-4000-8000-000000000191',
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    'Sofia Bennett', 'Airport transfer', 'Pickup at NAIA terminal 3, 28 Dec 20:30.',
    'completed', 'Front Desk', '00000000-0000-4000-8000-000000000081',
    '2026-12-27 10:00:00+08:00', '00000000-0000-4000-8000-000000000081',
    '2026-12-27 20:45:00+08:00', 'Transfer arranged with partner driver.'
  ),
  (
    '00000000-0000-4000-8000-000000000192',
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    'Sofia Bennett', 'Room service', 'Requested grilled chicken and two pandan shakes.',
    'in_progress', 'F&B', '00000000-0000-4000-8000-000000000084',
    '2026-12-27 18:20:00+08:00', null, null, ''
      ),
      (
        '00000000-0000-4000-8000-000000000193',
        '00000000-0000-4000-8000-000000000072',
        '00000000-0000-4000-8000-000000000041',
        'Marco Reyes', 'Extra towels', 'Four extra towels and two shampoo bottles.',
        'pending', 'Housekeeping', '00000000-0000-4000-8000-000000000082',
        null, null, null, ''
      );

-- ----------------------------------------------------------------------------
-- TALA FAQ memory (the concierge reads these answers verbatim)
-- ----------------------------------------------------------------------------
insert into guest_faq_memory (id, question, keywords, answer, active, sort_order) values
  ('00000000-0000-4000-8000-000000000200', 'What time is check-in?', 'check-in, arrival, early', 'Check-in starts at 2:00 PM and check-out is at 12:00 NN. Early check-in is subject to availability.', true, 1),
  ('00000000-0000-4000-8000-000000000201', 'What is the Wi-Fi password?', 'wifi, internet, password', 'The Wi-Fi network is IslaVerde and the password is shown on the room card. If it does not work, message the front desk.', true, 2),
  ('00000000-0000-4000-8000-000000000202', 'Is there a pool?', 'pool, swim', 'Yes. The main pool is open from 7:00 AM to 8:00 PM. Life vests are available at the pool desk.', true, 3),
  ('00000000-0000-4000-8000-000000000203', 'Where is breakfast served?', 'breakfast, buffet, morning', 'Breakfast is served in the lobby restaurant from 6:30 AM to 10:30 AM. Room service is available for in-suite breakfast.', true, 4),
  ('00000000-0000-4000-8000-000000000204', 'Can I request a late checkout?', 'late checkout, departure', 'Late checkout may be approved subject to availability. Please request at least 24 hours in advance through the front desk or TALA.', true, 5),
  ('00000000-0000-4000-8000-000000000205', 'How do I order room service?', 'room service, food, order', 'You can call the front desk, use the guest portal, or ask TALA. Room service is available 7:00 AM to 10:00 PM.', true, 6);

-- ----------------------------------------------------------------------------
-- Menu, order types and payment methods
-- ----------------------------------------------------------------------------
insert into menu_items (id, name, category, description, food_cost, price, available, featured, sort_order, department) values
  ('00000000-0000-4000-8000-000000000300', 'Chicken Inasal', 'Room Service', 'Grilled chicken with rice and vinegar dip', 280, 650, true, true, 1, 'kitchen'),
  ('00000000-0000-4000-8000-000000000301', 'Beef Steak', 'Room Service', 'Sirloin with garlic mash', 520, 1450, true, true, 2, 'kitchen'),
  ('00000000-0000-4000-8000-000000000302', 'Pandan Shake', 'Room Service', 'Fresh pandan milk shake', 90, 280, true, false, 3, 'kitchen'),
  ('00000000-0000-4000-8000-000000000303', 'Coconut Water', 'Room Service', 'Fresh young coconut', 60, 220, true, false, 4, 'kitchen'),
  ('00000000-0000-4000-8000-000000000304', 'Red Wine Glass', 'Bar', 'House red wine', 180, 650, true, true, 5, 'bar'),
  ('00000000-0000-4000-8000-000000000305', 'Crispy Prawns', 'Bar', 'Butter prawns with lemon', 240, 1200, true, false, 6, 'bar'),
  ('00000000-0000-4000-8000-000000000306', 'Coke', 'Bar', 'Ice-cold can', 20, 220, true, false, 7, 'bar');

insert into order_types (id, label, type_key, input_mode, source_table, placeholder, active, sort_order) values
  ('00000000-0000-4000-8000-000000000310', 'Room Service', 'room_service', 'items', 'orders', 'What would you like?', true, 1),
  ('00000000-0000-4000-8000-000000000311', 'Turndown Service', 'turndown', 'items', 'orders', 'What would you like for turndown?', true, 2),
  ('00000000-0000-4000-8000-000000000312', 'Bar Order', 'bar', 'items', 'orders', 'What can I get you?', true, 3);

insert into payment_methods (id, name, is_active, requires_approval, sort_order) values
  ('00000000-0000-4000-8000-000000000320', 'Cash', true, false, 1),
  ('00000000-0000-4000-8000-000000000321', 'Card', true, false, 2),
  ('00000000-0000-4000-8000-000000000322', 'GCash', true, true, 3);

-- ----------------------------------------------------------------------------
-- Tabs and room-service orders
-- ----------------------------------------------------------------------------
insert into tabs (id, location_type, location_detail, guest_name, status, payment_method, created_at, closed_at) values
  ('00000000-0000-4000-8000-000000000330', 'Room Service', 'B-205', 'Sofia Bennett', 'closed', 'Cash', '2026-12-27 18:25:00+08:00', '2026-12-27 19:10:00+08:00'),
  ('00000000-0000-4000-8000-000000000331', 'Room Service', 'B-205', 'Sofia Bennett', 'open', null, '2026-12-27 18:40:00+08:00', null);

insert into orders (
  id, order_type, location_detail, items, total, payment_type, status, created_at,
  updated_at, closed_at, tab_id, service_charge, guest_name, room_id, tax_details, staff_name,
  kitchen_status, bar_status, ready_for_billing
) values
  (
    '00000000-0000-4000-8000-000000000340',
    'room_service', 'B-205',
    '[{"name":"Chicken Inasal","qty":2,"price":650},{"name":"Pandan Shake","qty":2,"price":280}]'::jsonb,
    2010, 'Cash', 'closed', '2026-12-27 18:25:00+08:00',
    '2026-12-27 19:10:00+08:00', '2026-12-27 19:10:00+08:00',
    '00000000-0000-4000-8000-000000000330', 150,
    'Sofia Bennett', '00000000-0000-4000-8000-000000000044',
    '{"tax":0,"service_charge":150}'::jsonb, 'Carla Diaz',
    'served', 'not_applicable', true
  ),
  (
    '00000000-0000-4000-8000-000000000341',
    'room_service', 'B-205',
    '[{"name":"Beef Steak","qty":1,"price":1450},{"name":"Coke","qty":1,"price":220}]'::jsonb,
    1670, 'Cash', 'served', '2026-12-27 18:40:00+08:00',
    '2026-12-27 19:20:00+08:00', null,
    '00000000-0000-4000-8000-000000000331', 0,
    'Sofia Bennett', '00000000-0000-4000-8000-000000000044',
    '{"tax":0,"service_charge":0}'::jsonb, 'Carla Diaz',
    'preparing', 'not_applicable', false
  );

-- ----------------------------------------------------------------------------
-- Housekeeping updates
-- ----------------------------------------------------------------------------
insert into housekeeping_orders (
  id, unit_name, room_type_id, status, assigned_to, inspection_data, damage_notes,
  cleaning_notes, supplies_used, inspection_completed_at, cleaning_completed_at,
  accepted_by, accepted_by_name, accepted_at, completed_by_name, priority,
  inspection_by_name, cleaning_by_name, time_to_complete_minutes
) values
  (
    '00000000-0000-4000-8000-000000000350',
    'A-101', '00000000-0000-4000-8000-000000000020', 'completed',
    '00000000-0000-4000-8000-000000000082',
    '{"windows":true,"towels":4,"bed":true}'::jsonb, '',
    'Changed linens, restocked amenities, cleaned bathroom.',
    '{"toiletries":2,"towels":4}'::jsonb,
    '2026-12-21 12:10:00+08:00', '2026-12-21 12:45:00+08:00',
    '00000000-0000-4000-8000-000000000080', 'Maria Santos',
    '2026-12-21 12:50:00+08:00', 'Ana Cruz', 'normal',
    'Ana Cruz', 'Ana Cruz', 35
  ),
  (
    '00000000-0000-4000-8000-000000000351',
    'B-205', '00000000-0000-4000-8000-000000000020', 'in_progress',
    '00000000-0000-4000-8000-000000000082',
    '{"windows":false,"towels":2,"bed":false}'::jsonb, '',
    'Vacuuming and bathroom clean in progress.',
    '{"toiletries":1}'::jsonb,
    null, null, null, '', null, '', 'high',
    '', 'Ana Cruz', null
  ),
  (
    '00000000-0000-4000-8000-000000000352',
    'B-203', '00000000-0000-4000-8000-000000000021', 'pending',
    '00000000-0000-4000-8000-000000000082',
    null, '', '', null, null, null, null, '', null, '', 'normal',
    '', '', null
  ),
  (
    '00000000-0000-4000-8000-000000000353',
    'C-301', '00000000-0000-4000-8000-000000000022', 'completed',
    '00000000-0000-4000-8000-000000000083',
    '{"windows":true,"towels":6,"bed":true}'::jsonb, '',
    'Suite cleaned; linens replaced; toiletries restocked.',
    '{"toiletries":4,"towels":6}'::jsonb,
    '2026-12-21 13:00:00+08:00', '2026-12-21 14:00:00+08:00',
    '00000000-0000-4000-8000-000000000080', 'Maria Santos',
    '2026-12-21 14:05:00+08:00', 'Benito Lim', 'normal',
    'Benito Lim', 'Benito Lim', 60
  );

-- ----------------------------------------------------------------------------
-- Expenses (PHP)
-- ----------------------------------------------------------------------------
insert into expenses (
  id, status, vendor, expense_date, amount, vat_type, category, notes,
  currency, created_by
) values
  (
    '00000000-0000-4000-8000-000000000360', 'paid', 'Villanueva Electric',
    '2026-12-05', 12400, 'vatable', 'Utilities', 'December electricity, main and annex.',
    'PHP', '00000000-0000-4000-8000-000000000080'
  ),
  (
    '00000000-0000-4000-8000-000000000361', 'paid', 'Maynilad Water Services',
    '2026-12-08', 1850, 'vatable', 'Utilities', 'December water consumption.',
    'PHP', '00000000-0000-4000-8000-000000000080'
  ),
  (
    '00000000-0000-4000-8000-000000000362', 'paid', 'Ace Supplies',
    '2026-12-12', 3200, 'vatable', 'Supplies', 'Cleaning supplies and toiletries.',
    'PHP', '00000000-0000-4000-8000-000000000082'
  ),
  (
    '00000000-0000-4000-8000-000000000363', 'paid', 'Rizal Maintenance Services',
    '2026-12-15', 4600, 'vatable', 'Maintenance', 'Air conditioning repair in B-wing.',
    'PHP', '00000000-0000-4000-8000-000000000083'
  ),
  (
    '00000000-0000-4000-8000-000000000364', 'pending', 'Isla Verde Market',
    '2026-12-20', 6800, 'vatable', 'Food & Beverage', 'Bar and room-service supplies.',
    'PHP', '00000000-0000-4000-8000-000000000084'
  ),
  (
    '00000000-0000-4000-8000-000000000365', 'paid', 'TVAL Transport',
    '2026-12-24', 2400, 'zero_rated', 'Transportation', 'Staff transport to the airport.',
    'PHP', '00000000-0000-4000-8000-000000000080'
  );


-- ----------------------------------------------------------------------------
-- Resort Ops expense mirror (used by the Resort Ops P&L report)
-- ----------------------------------------------------------------------------
insert into resort_ops_expenses (
  id, name, category, amount, expense_date, notes, payment_method, is_paid,
  vatable_sale, vat_amount, vat_exempt_amount, zero_rated_amount, withholding_tax
) values
  (
    '00000000-0000-4000-8000-000000000360', 'Villanueva Electric', 'Utilities', 12400, '2026-12-05',
    'December electricity, main and annex.', 'Bank Transfer', true,
    11071.43, 1328.57, 0, 0, 0
  ),
  (
    '00000000-0000-4000-8000-000000000361', 'Maynilad Water Services', 'Utilities', 1850, '2026-12-08',
    'December water consumption.', 'Cash', true,
    1651.79, 198.21, 0, 0, 0
  ),
  (
    '00000000-0000-4000-8000-000000000362', 'Ace Supplies', 'Supplies', 3200, '2026-12-12',
    'Cleaning supplies and toiletries.', 'Cash', true,
    2857.14, 342.86, 0, 0, 0
  ),
  (
    '00000000-0000-4000-8000-000000000363', 'Rizal Maintenance Services', 'Maintenance', 4600, '2026-12-15',
    'Air conditioning repair in B-wing.', 'Bank Transfer', true,
    4107.14, 492.86, 0, 0, 0
  ),
  (
    '00000000-0000-4000-8000-000000000364', 'Isla Verde Market', 'Food & Beverage', 6800, '2026-12-20',
    'Bar and room-service supplies.', 'Cash', false,
    6071.43, 728.57, 0, 0, 0
  ),
  (
    '00000000-0000-4000-8000-000000000365', 'TVAL Transport', 'Transportation', 2400, '2026-12-24',
    'Staff transport to the airport.', 'Cash', true,
    0, 0, 0, 2400, 0
  );

-- NOT NULL defaults for rows still in progress
update guest_requests set resolution_notes = coalesce(resolution_notes, '');

commit;

-- Verification counts (demo only)
select 'rooms' as check, count(*)::text as value from units
union all select 'staff', count(*)::text from employees
union all select 'bookings', count(*)::text from resort_ops_bookings
union all select 'requests', count(*)::text from guest_requests
union all select 'orders', count(*)::text from orders
union all select 'expenses', count(*)::text from expenses;