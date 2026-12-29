-- ---------------------------------------------------------------
-- Migration: 20260212101410_4eedd551-7ee8-43c7-a9dd-444f5246231f.sql
-- ---------------------------------------------------------------

-- Settings table (single row config)
CREATE TABLE IF NOT EXISTS public.settings (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  kitchen_whatsapp_number TEXT NOT NULL DEFAULT '',
  breakfast_start_time TIME DEFAULT '07:00',
  breakfast_end_time TIME DEFAULT '11:00',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Units table (rooms)
CREATE TABLE IF NOT EXISTS public.units (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  unit_name TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Tables table (dine-in)
CREATE TABLE IF NOT EXISTS public.resort_tables (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  table_name TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Menu items
CREATE TABLE IF NOT EXISTS public.menu_items (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'Main Courses',
  description TEXT DEFAULT '',
  food_cost NUMERIC(10,2) DEFAULT 0,
  price NUMERIC(10,2) NOT NULL DEFAULT 0,
  image_url TEXT DEFAULT '',
  available BOOLEAN NOT NULL DEFAULT true,
  featured BOOLEAN NOT NULL DEFAULT false,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Orders
CREATE TABLE IF NOT EXISTS public.orders (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  order_type TEXT NOT NULL DEFAULT 'WalkIn',
  location_detail TEXT DEFAULT '',
  items JSONB NOT NULL DEFAULT '[]'::jsonb,
  total NUMERIC(10,2) NOT NULL DEFAULT 0,
  payment_type TEXT DEFAULT '',
  status TEXT NOT NULL DEFAULT 'New',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Enable RLS
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resort_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.menu_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

-- Public read policies
CREATE POLICY "Public read settings" ON public.settings FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read units" ON public.units FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read tables" ON public.resort_tables FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read menu" ON public.menu_items FOR SELECT TO anon, authenticated USING (true);

-- Public insert on orders (guests can place orders)
CREATE POLICY "Public insert orders" ON public.orders FOR INSERT TO anon, authenticated WITH CHECK (true);
-- Admin read orders (via edge function with service role, but also allow for now)
CREATE POLICY "Public read orders" ON public.orders FOR SELECT TO anon, authenticated USING (true);

-- Seed settings
INSERT INTO public.settings (kitchen_whatsapp_number) VALUES ('');

-- Seed units
INSERT INTO public.units (unit_name) VALUES 
  ('Room 01'), ('Room 02'), ('Room 03');

-- Seed tables
INSERT INTO public.resort_tables (table_name) VALUES
  ('Table 1'), ('Table 2'), ('Table 3'), ('Table 4'), ('Table 5');

-- Seed menu items from the printed menu
INSERT INTO public.menu_items (name, category, description, price, sort_order) VALUES
  -- Starters
  ('Shrimp Tempura with Wasabi Mayo', 'Starters', 'Light, crispy battered shrimp served with a creamy wasabi mayo.', 460, 1),
  ('Tuna Tartare in Watermelon Gazpacho', 'Starters', 'Fresh diced tuna nestled in chilled watermelon gazpacho with micro greens.', 500, 2),
  ('Papas Bravas', 'Starters', 'Crispy potato cubes topped with spicy bravas sauce and garlic aioli.', 300, 3),
  ('Burrata with Grilled Peach', 'Starters', 'Creamy burrata cheese paired with caramelized grilled peaches and arugula.', 480, 4),
  ('Chicken Satay Skewers', 'Starters', 'Tender chicken skewers marinated in lemongrass, served with peanut sauce.', 350, 5),
  ('Crispy Calamari', 'Starters', 'Golden fried calamari rings with a zesty lemon-caper dipping sauce.', 380, 6),
  -- Main Courses
  ('Grilled Seafood Platter', 'Main Courses', 'A generous selection of grilled prawns, squid, and catch of the day.', 1200, 1),
  ('Wagyu Burger', 'Main Courses', 'Premium wagyu beef patty with truffle aioli, caramelized onions, and brioche bun.', 650, 2),
  ('Pan-Seared Salmon', 'Main Courses', 'Atlantic salmon fillet with lemon butter sauce, asparagus, and mashed potatoes.', 750, 3),
  ('Chicken Adobo', 'Main Courses', 'Traditional Filipino braised chicken in soy-vinegar glaze with steamed rice.', 400, 4),
  ('Pasta Vongole', 'Main Courses', 'Spaghetti with fresh clams in white wine, garlic, and chili.', 520, 5),
  ('Grilled Pork Belly', 'Main Courses', 'Slow-cooked pork belly with apple cider glaze and roasted vegetables.', 550, 6),
  -- Breakfast
  ('Eggs Benedict', 'Breakfast', 'Poached eggs on toasted English muffin with hollandaise sauce and ham.', 380, 1),
  ('Acai Bowl', 'Breakfast', 'Blended acai topped with granola, fresh fruits, and honey drizzle.', 350, 2),
  ('Filipino Breakfast', 'Breakfast', 'Garlic rice, longganisa, fried egg, and pickled papaya.', 320, 3),
  ('Pancake Stack', 'Breakfast', 'Fluffy buttermilk pancakes with maple syrup, berries, and whipped cream.', 300, 4),
  ('Avocado Toast', 'Breakfast', 'Sourdough toast with smashed avocado, poached egg, and chili flakes.', 340, 5);

-- Update timestamp trigger
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;

CREATE TRIGGER update_settings_updated_at
  BEFORE UPDATE ON public.settings
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();



-- ---------------------------------------------------------------
-- Migration: 20260212101715_26f83c34-620d-4fc5-88c4-f033a9e636f5.sql
-- ---------------------------------------------------------------

-- Allow anon to update/insert/delete for admin operations (passkey validated client-side)
-- Settings: allow update
CREATE POLICY "Public update settings" ON public.settings FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);

-- Units: allow insert, update, delete
CREATE POLICY "Public insert units" ON public.units FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update units" ON public.units FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete units" ON public.units FOR DELETE TO anon, authenticated USING (true);

-- Tables: allow insert, update, delete
CREATE POLICY "Public insert tables" ON public.resort_tables FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update tables" ON public.resort_tables FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tables" ON public.resort_tables FOR DELETE TO anon, authenticated USING (true);

-- Menu items: allow insert, update, delete
CREATE POLICY "Public insert menu" ON public.menu_items FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update menu" ON public.menu_items FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete menu" ON public.menu_items FOR DELETE TO anon, authenticated USING (true);

-- Orders: allow update, delete for admin
CREATE POLICY "Public update orders" ON public.orders FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete orders" ON public.orders FOR DELETE TO anon, authenticated USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260212104144_fcc49aee-25de-4d9f-a0d7-8242515b1a27.sql
-- ---------------------------------------------------------------

-- Add tracking columns to orders
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS closed_at timestamptz;

-- Auto-update updated_at on row change
CREATE TRIGGER update_orders_updated_at
  BEFORE UPDATE ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- Enable realtime for orders
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'orders') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.orders';
  END IF;
END $kapwa$;



-- ---------------------------------------------------------------
-- Migration: 20260212113747_57e87925-353e-4a5a-9816-1b404d2e86e5.sql
-- ---------------------------------------------------------------

-- Create tabs table
CREATE TABLE IF NOT EXISTS public.tabs (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  location_type TEXT NOT NULL DEFAULT 'WalkIn',
  location_detail TEXT NOT NULL DEFAULT '',
  guest_name TEXT,
  status TEXT NOT NULL DEFAULT 'Open',
  payment_method TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  closed_at TIMESTAMP WITH TIME ZONE
);

-- Enable RLS on tabs
ALTER TABLE public.tabs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read tabs" ON public.tabs FOR SELECT USING (true);
CREATE POLICY "Public insert tabs" ON public.tabs FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update tabs" ON public.tabs FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tabs" ON public.tabs FOR DELETE USING (true);

-- Add tab_id and service_charge to orders
ALTER TABLE public.orders ADD COLUMN tab_id UUID REFERENCES public.tabs(id);
ALTER TABLE public.orders ADD COLUMN service_charge NUMERIC NOT NULL DEFAULT 0;

-- Enable realtime on tabs
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'tabs') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.tabs';
  END IF;
END $kapwa$;



-- ---------------------------------------------------------------
-- Migration: 20260212123734_521eb2af-98ad-442f-a3e5-1c831d8bd283.sql
-- ---------------------------------------------------------------

-- Create resort_profile table (single-row config)
CREATE TABLE IF NOT EXISTS public.resort_profile (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  logo_url text DEFAULT '',
  resort_name text NOT NULL DEFAULT '',
  tagline text DEFAULT '',
  address text DEFAULT '',
  phone text DEFAULT '',
  contact_name text DEFAULT '',
  contact_number text DEFAULT '',
  email text DEFAULT '',
  google_map_embed text DEFAULT '',
  google_map_url text DEFAULT '',
  facebook_url text DEFAULT '',
  instagram_url text DEFAULT '',
  tiktok_url text DEFAULT '',
  website_url text DEFAULT '',
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

-- Enable RLS
ALTER TABLE public.resort_profile ENABLE ROW LEVEL SECURITY;

-- Public read
CREATE POLICY "Public read resort_profile"
  ON public.resort_profile FOR SELECT
  USING (true);

-- Public update
CREATE POLICY "Public update resort_profile"
  ON public.resort_profile FOR UPDATE
  USING (true)
  WITH CHECK (true);

-- Public insert
CREATE POLICY "Public insert resort_profile"
  ON public.resort_profile FOR INSERT
  WITH CHECK (true);

-- Seed one empty row so upsert works
INSERT INTO public.resort_profile (resort_name) VALUES ('');

-- Create logos storage bucket (public)
INSERT INTO storage.buckets (id, name, public) VALUES ('logos', 'logos', true) ON CONFLICT (id) DO NOTHING;

-- Storage policies for logos bucket
DROP POLICY IF EXISTS "Public read logos" ON storage.objects;
CREATE POLICY "Public read logos"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'logos');

DROP POLICY IF EXISTS "Public upload logos" ON storage.objects;
CREATE POLICY "Public upload logos"
  ON storage.objects FOR INSERT
  WITH CHECK (bucket_id = 'logos');

DROP POLICY IF EXISTS "Public update logos" ON storage.objects;
CREATE POLICY "Public update logos"
  ON storage.objects FOR UPDATE
  USING (bucket_id = 'logos')
  WITH CHECK (bucket_id = 'logos');

DROP POLICY IF EXISTS "Public delete logos" ON storage.objects;
CREATE POLICY "Public delete logos"
  ON storage.objects FOR DELETE
  USING (bucket_id = 'logos');



-- ---------------------------------------------------------------
-- Migration: 20260212124738_eb7003fe-9c34-405f-9164-9817bfdd37d9.sql
-- ---------------------------------------------------------------
ALTER TABLE public.resort_profile ADD COLUMN logo_size integer DEFAULT 128;


-- ---------------------------------------------------------------
-- Migration: 20260214043338_86ab5ff4-ae06-4ae2-abfa-a4a6b04d5b06.sql
-- ---------------------------------------------------------------

-- Allow inserting into settings
CREATE POLICY "Public insert settings"
ON public.settings FOR INSERT
WITH CHECK (true);



-- ---------------------------------------------------------------
-- Migration: 20260214045652_37cdd8a1-e902-4ab3-be8c-3ee2a793014b.sql
-- ---------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.order_types (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  label text NOT NULL,
  type_key text NOT NULL,
  input_mode text NOT NULL DEFAULT 'text',
  source_table text DEFAULT NULL,
  placeholder text DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

ALTER TABLE public.order_types ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read order_types" ON public.order_types FOR SELECT USING (true);
CREATE POLICY "Public insert order_types" ON public.order_types FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update order_types" ON public.order_types FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete order_types" ON public.order_types FOR DELETE USING (true);

-- Seed default order types
INSERT INTO public.order_types (label, type_key, input_mode, source_table, placeholder, sort_order) VALUES
('Room / Unit', 'Room', 'select', 'units', 'Select unit', 1),
('Dine In', 'DineIn', 'select', 'resort_tables', 'Select table', 2),
('Beach', 'Beach', 'text', NULL, 'Describe your location (e.g., near the kayaks)', 3),
('Walk-In', 'WalkIn', 'text', NULL, 'Your name', 4);



-- ---------------------------------------------------------------
-- Migration: 20260214050119_6a0ab4ac-a20b-405e-a942-e4ca1943d918.sql
-- ---------------------------------------------------------------

-- Create menu_categories table
CREATE TABLE IF NOT EXISTS public.menu_categories (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Enable RLS
ALTER TABLE public.menu_categories ENABLE ROW LEVEL SECURITY;

-- RLS policies (matching existing public pattern)
CREATE POLICY "Public read menu_categories" ON public.menu_categories FOR SELECT USING (true);
CREATE POLICY "Public insert menu_categories" ON public.menu_categories FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update menu_categories" ON public.menu_categories FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete menu_categories" ON public.menu_categories FOR DELETE USING (true);

-- Seed with 7 categories
INSERT INTO public.menu_categories (name, sort_order) VALUES
  ('Food Menu', 1),
  ('Non-Alcoholic', 2),
  ('Fruit Shakes', 3),
  ('Cocktails', 4),
  ('Wine', 5),
  ('Spirits', 6),
  ('Beer', 7);



-- ---------------------------------------------------------------
-- Migration: 20260215032947_bebdf48d-bf9b-4501-87b1-e55bf51a9b3d.sql
-- ---------------------------------------------------------------

-- Create employees table
CREATE TABLE IF NOT EXISTS public.employees (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  hourly_rate NUMERIC NOT NULL DEFAULT 0,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read employees" ON public.employees FOR SELECT USING (true);
CREATE POLICY "Public insert employees" ON public.employees FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employees" ON public.employees FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employees" ON public.employees FOR DELETE USING (true);

-- Create employee_shifts table
CREATE TABLE IF NOT EXISTS public.employee_shifts (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  clock_in TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  clock_out TIMESTAMP WITH TIME ZONE,
  hours_worked NUMERIC,
  total_pay NUMERIC,
  is_paid BOOLEAN NOT NULL DEFAULT false,
  paid_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.employee_shifts ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read employee_shifts" ON public.employee_shifts FOR SELECT USING (true);
CREATE POLICY "Public insert employee_shifts" ON public.employee_shifts FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_shifts" ON public.employee_shifts FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_shifts" ON public.employee_shifts FOR DELETE USING (true);

-- Enable realtime for shifts
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'employee_shifts') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.employee_shifts';
  END IF;
END $kapwa$;



-- ---------------------------------------------------------------
-- Migration: 20260215053201_17eb8bd3-7cf4-4d0e-9ee5-3002fcf76f3c.sql
-- ---------------------------------------------------------------

-- Ingredients master table
CREATE TABLE IF NOT EXISTS public.ingredients (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  unit TEXT NOT NULL DEFAULT 'grams',
  cost_per_unit NUMERIC NOT NULL DEFAULT 0,
  current_stock NUMERIC NOT NULL DEFAULT 0,
  low_stock_threshold NUMERIC NOT NULL DEFAULT 0,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.ingredients ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read ingredients" ON public.ingredients FOR SELECT USING (true);
CREATE POLICY "Public insert ingredients" ON public.ingredients FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update ingredients" ON public.ingredients FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete ingredients" ON public.ingredients FOR DELETE USING (true);

-- Recipe ingredients (links menu_items to ingredients with quantity)
CREATE TABLE IF NOT EXISTS public.recipe_ingredients (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  menu_item_id UUID NOT NULL REFERENCES public.menu_items(id) ON DELETE CASCADE,
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE CASCADE,
  quantity NUMERIC NOT NULL DEFAULT 0,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  UNIQUE(menu_item_id, ingredient_id)
);

ALTER TABLE public.recipe_ingredients ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read recipe_ingredients" ON public.recipe_ingredients FOR SELECT USING (true);
CREATE POLICY "Public insert recipe_ingredients" ON public.recipe_ingredients FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update recipe_ingredients" ON public.recipe_ingredients FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete recipe_ingredients" ON public.recipe_ingredients FOR DELETE USING (true);

-- Inventory log (for weekly stock inputs by chef)
CREATE TABLE IF NOT EXISTS public.inventory_logs (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE CASCADE,
  change_qty NUMERIC NOT NULL DEFAULT 0,
  reason TEXT NOT NULL DEFAULT 'stock_input',
  order_id UUID REFERENCES public.orders(id) ON DELETE SET NULL,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.inventory_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read inventory_logs" ON public.inventory_logs FOR SELECT USING (true);
CREATE POLICY "Public insert inventory_logs" ON public.inventory_logs FOR INSERT WITH CHECK (true);



-- ---------------------------------------------------------------
-- Migration: 20260215072654_8cf7c986-87b7-47fd-879a-abc56bfe6c03.sql
-- ---------------------------------------------------------------

-- Payment log table to track when employees get paid
CREATE TABLE IF NOT EXISTS public.payroll_payments (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  amount NUMERIC NOT NULL DEFAULT 0,
  payment_type TEXT NOT NULL DEFAULT 'regular', -- 'regular' or 'advance'
  period_start DATE,
  period_end DATE,
  notes TEXT DEFAULT '',
  paid_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.payroll_payments ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read payroll_payments" ON public.payroll_payments FOR SELECT USING (true);
CREATE POLICY "Public insert payroll_payments" ON public.payroll_payments FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update payroll_payments" ON public.payroll_payments FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete payroll_payments" ON public.payroll_payments FOR DELETE USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260216102132_4ca342f8-70dc-43a7-9642-0332f4b08f04.sql
-- ---------------------------------------------------------------

-- Create expenses table
CREATE TABLE IF NOT EXISTS public.expenses (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  status text NOT NULL DEFAULT 'draft',
  image_url text,
  pdf_url text,
  vendor text,
  expense_date date,
  amount numeric DEFAULT 0,
  vat_type text DEFAULT 'vatable',
  tin text,
  tax_amount numeric DEFAULT 0,
  category text,
  notes text,
  created_by text,
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_by text,
  reviewed_at timestamptz,
  pay_period_start date,
  pay_period_end date,
  deleted_at timestamptz
);

ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read expenses" ON public.expenses FOR SELECT USING (true);
CREATE POLICY "Public insert expenses" ON public.expenses FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update expenses" ON public.expenses FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete expenses" ON public.expenses FOR DELETE USING (true);

-- Create expense_history table
CREATE TABLE IF NOT EXISTS public.expense_history (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  expense_id uuid NOT NULL REFERENCES public.expenses(id) ON DELETE CASCADE,
  action text NOT NULL,
  user_name text,
  field text,
  old_value text,
  new_value text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.expense_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read expense_history" ON public.expense_history FOR SELECT USING (true);
CREATE POLICY "Public insert expense_history" ON public.expense_history FOR INSERT WITH CHECK (true);

-- Create receipts storage bucket
INSERT INTO storage.buckets (id, name, public) VALUES ('receipts', 'receipts', true) ON CONFLICT (id) DO NOTHING;

-- Storage policies for receipts bucket
DROP POLICY IF EXISTS "Public read receipts" ON storage.objects;
CREATE POLICY "Public read receipts" ON storage.objects FOR SELECT USING (bucket_id = 'receipts');
DROP POLICY IF EXISTS "Public upload receipts" ON storage.objects;
CREATE POLICY "Public upload receipts" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'receipts');
DROP POLICY IF EXISTS "Public update receipts" ON storage.objects;
CREATE POLICY "Public update receipts" ON storage.objects FOR UPDATE USING (bucket_id = 'receipts') WITH CHECK (bucket_id = 'receipts');
DROP POLICY IF EXISTS "Public delete receipts" ON storage.objects;
CREATE POLICY "Public delete receipts" ON storage.objects FOR DELETE USING (bucket_id = 'receipts');



-- ---------------------------------------------------------------
-- Migration: 20260216102859_e8270259-2e12-4d3d-9167-af263d2c5f3f.sql
-- ---------------------------------------------------------------

ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS currency text DEFAULT 'PHP';
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS ai_confidence jsonb DEFAULT null;



-- ---------------------------------------------------------------
-- Migration: 20260217063544_5019d24e-2b3c-4ddb-8c8f-c3c7a29abd91.sql
-- ---------------------------------------------------------------

-- resort_ops_units
CREATE TABLE IF NOT EXISTS public.resort_ops_units (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  type text NOT NULL DEFAULT '',
  base_price numeric NOT NULL DEFAULT 0,
  capacity integer NOT NULL DEFAULT 2,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_units ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_units" ON public.resort_ops_units FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_units" ON public.resort_ops_units FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_units" ON public.resort_ops_units FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_units" ON public.resort_ops_units FOR DELETE USING (true);

-- resort_ops_guests
CREATE TABLE IF NOT EXISTS public.resort_ops_guests (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  full_name text NOT NULL,
  email text,
  phone text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_guests ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_guests" ON public.resort_ops_guests FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_guests" ON public.resort_ops_guests FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_guests" ON public.resort_ops_guests FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_guests" ON public.resort_ops_guests FOR DELETE USING (true);

-- resort_ops_bookings
CREATE TABLE IF NOT EXISTS public.resort_ops_bookings (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  guest_id uuid REFERENCES public.resort_ops_guests(id),
  unit_id uuid REFERENCES public.resort_ops_units(id),
  platform text NOT NULL DEFAULT '',
  check_in date NOT NULL,
  check_out date NOT NULL,
  adults integer NOT NULL DEFAULT 1,
  room_rate numeric NOT NULL DEFAULT 0,
  addons_total numeric NOT NULL DEFAULT 0,
  paid_amount numeric NOT NULL DEFAULT 0,
  commission_applied numeric NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_bookings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_bookings" ON public.resort_ops_bookings FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_bookings" ON public.resort_ops_bookings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_bookings" ON public.resort_ops_bookings FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_bookings" ON public.resort_ops_bookings FOR DELETE USING (true);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'resort_ops_bookings') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.resort_ops_bookings';
  END IF;
END $kapwa$;

-- resort_ops_expenses
CREATE TABLE IF NOT EXISTS public.resort_ops_expenses (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  category text NOT NULL DEFAULT '',
  amount numeric NOT NULL DEFAULT 0,
  expense_date date NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_expenses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_expenses" ON public.resort_ops_expenses FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_expenses" ON public.resort_ops_expenses FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_expenses" ON public.resort_ops_expenses FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_expenses" ON public.resort_ops_expenses FOR DELETE USING (true);

-- resort_ops_tasks
CREATE TABLE IF NOT EXISTS public.resort_ops_tasks (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  title text NOT NULL,
  description text DEFAULT '',
  category text NOT NULL DEFAULT '',
  due_date date NOT NULL,
  priority text NOT NULL DEFAULT 'medium',
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_tasks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_tasks" ON public.resort_ops_tasks FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_tasks" ON public.resort_ops_tasks FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_tasks" ON public.resort_ops_tasks FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_tasks" ON public.resort_ops_tasks FOR DELETE USING (true);

-- resort_ops_assets
CREATE TABLE IF NOT EXISTS public.resort_ops_assets (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  balance numeric NOT NULL DEFAULT 0,
  type text NOT NULL DEFAULT '',
  last_updated timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_assets ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_assets" ON public.resort_ops_assets FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_assets" ON public.resort_ops_assets FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_assets" ON public.resort_ops_assets FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_assets" ON public.resort_ops_assets FOR DELETE USING (true);

-- resort_ops_incoming_payments
CREATE TABLE IF NOT EXISTS public.resort_ops_incoming_payments (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  source text NOT NULL,
  amount numeric NOT NULL DEFAULT 0,
  expected_date date NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_incoming_payments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR DELETE USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260217101832_82425dd1-bcbc-4245-8d64-5194fb081fa3.sql
-- ---------------------------------------------------------------

ALTER TABLE resort_ops_bookings 
  ADD COLUMN IF NOT EXISTS sirvoy_booking_id integer,
  ADD COLUMN IF NOT EXISTS notes text DEFAULT '';

ALTER TABLE resort_ops_guests 
  ADD COLUMN IF NOT EXISTS sirvoy_guest_ref text;

CREATE INDEX IF NOT EXISTS idx_bookings_sirvoy_id 
  ON resort_ops_bookings(sirvoy_booking_id);



-- ---------------------------------------------------------------
-- Migration: 20260218010457_abc61ce8-ae43-40f4-b30d-c0082f1b4d49.sql
-- ---------------------------------------------------------------
ALTER TABLE resort_ops_expenses
  ADD COLUMN IF NOT EXISTS notes text,
  ADD COLUMN IF NOT EXISTS image_url text,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

CREATE TRIGGER set_updated_at
  BEFORE UPDATE ON resort_ops_expenses
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();


-- ---------------------------------------------------------------
-- Migration: 20260218020759_80bc7910-e924-4331-8738-1033b97ed395.sql
-- ---------------------------------------------------------------

-- Add VAT-compliant columns to resort_ops_expenses
-- "name" column will serve as supplier_name in UI
-- "category" column will serve as expense_category in UI
-- "amount" column will serve as total_amount in UI

ALTER TABLE public.resort_ops_expenses
  ADD COLUMN IF NOT EXISTS supplier_tin text,
  ADD COLUMN IF NOT EXISTS vat_status text NOT NULL DEFAULT 'Non-VAT',
  ADD COLUMN IF NOT EXISTS invoice_number text,
  ADD COLUMN IF NOT EXISTS official_receipt_number text,
  ADD COLUMN IF NOT EXISTS description text,
  ADD COLUMN IF NOT EXISTS vatable_sale numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS vat_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS vat_exempt_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS zero_rated_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS withholding_tax numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS payment_method text,
  ADD COLUMN IF NOT EXISTS is_paid boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS project_unit text;

-- Backfill existing rows: set vatable_sale = amount for Non-VAT default
UPDATE public.resort_ops_expenses
SET vatable_sale = amount
WHERE vatable_sale = 0 AND amount > 0;



-- ---------------------------------------------------------------
-- Migration: 20260219043104_9528406e-cd20-4a85-bb23-85218f985136.sql
-- ---------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.invoice_settings (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  thank_you_message text NOT NULL DEFAULT 'Thank you for dining with us!',
  business_hours text NOT NULL DEFAULT 'Open daily: 7AM - 10PM',
  footer_text text NOT NULL DEFAULT '',
  tin_number text NOT NULL DEFAULT '',
  service_charge_pct numeric NOT NULL DEFAULT 10,
  show_service_charge boolean NOT NULL DEFAULT true,
  show_payment_method boolean NOT NULL DEFAULT true,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now()
);

ALTER TABLE public.invoice_settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read invoice_settings" ON public.invoice_settings FOR SELECT USING (true);
CREATE POLICY "Public insert invoice_settings" ON public.invoice_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update invoice_settings" ON public.invoice_settings FOR UPDATE USING (true) WITH CHECK (true);

CREATE TRIGGER update_invoice_settings_updated_at
  BEFORE UPDATE ON public.invoice_settings
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();



-- ---------------------------------------------------------------
-- Migration: 20260227114834_7a13bfd7-e241-40ab-943d-7306aea2d87b.sql
-- ---------------------------------------------------------------

-- 1. Alter employees table
ALTER TABLE public.employees
  ADD COLUMN rate_type text NOT NULL DEFAULT 'hourly',
  ADD COLUMN daily_rate numeric NOT NULL DEFAULT 0,
  ADD COLUMN monthly_rate numeric NOT NULL DEFAULT 0;

-- 2. Alter payroll_payments table
ALTER TABLE public.payroll_payments
  ADD COLUMN bonus_amount numeric NOT NULL DEFAULT 0;

-- 3. New table: employee_bonuses
CREATE TABLE IF NOT EXISTS public.employee_bonuses (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  amount numeric NOT NULL DEFAULT 0,
  reason text NOT NULL DEFAULT '',
  bonus_month date,
  is_employee_of_month boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.employee_bonuses ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read employee_bonuses" ON public.employee_bonuses FOR SELECT USING (true);
CREATE POLICY "Public insert employee_bonuses" ON public.employee_bonuses FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_bonuses" ON public.employee_bonuses FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_bonuses" ON public.employee_bonuses FOR DELETE USING (true);

-- 4. New table: payroll_settings
CREATE TABLE IF NOT EXISTS public.payroll_settings (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  payday_type text NOT NULL DEFAULT 'weekly',
  payday_day_of_week integer NOT NULL DEFAULT 6,
  payday_days_interval integer NOT NULL DEFAULT 15,
  eom_bonus_amount numeric NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.payroll_settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read payroll_settings" ON public.payroll_settings FOR SELECT USING (true);
CREATE POLICY "Public insert payroll_settings" ON public.payroll_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update payroll_settings" ON public.payroll_settings FOR UPDATE USING (true) WITH CHECK (true);

-- Add trigger for updated_at
CREATE TRIGGER update_payroll_settings_updated_at
  BEFORE UPDATE ON public.payroll_settings
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- Insert default row
INSERT INTO public.payroll_settings (payday_type, payday_day_of_week, payday_days_interval, eom_bonus_amount) 
VALUES ('weekly', 6, 15, 0);

-- Enable realtime for new tables
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'employee_bonuses') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.employee_bonuses';
  END IF;
END $kapwa$;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'payroll_settings') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.payroll_settings';
  END IF;
END $kapwa$;



-- ---------------------------------------------------------------
-- Migration: 20260227115817_d126ee2c-0b3f-487f-8e65-a2c3329f352f.sql
-- ---------------------------------------------------------------

-- Add contact & auth columns to employees
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS phone text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS messenger_link text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS password_hash text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS display_name text NOT NULL DEFAULT '';

-- Create employee_tasks table
CREATE TABLE IF NOT EXISTS public.employee_tasks (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending',
  due_date timestamptz,
  completed_at timestamptz,
  created_by text NOT NULL DEFAULT 'admin',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.employee_tasks ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read employee_tasks" ON public.employee_tasks FOR SELECT USING (true);
CREATE POLICY "Public insert employee_tasks" ON public.employee_tasks FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_tasks" ON public.employee_tasks FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_tasks" ON public.employee_tasks FOR DELETE USING (true);

-- Enable realtime for tasks
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'employee_tasks') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.employee_tasks';
  END IF;
END $kapwa$;

-- Trigger for updated_at
CREATE TRIGGER update_employee_tasks_updated_at
  BEFORE UPDATE ON public.employee_tasks
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();



-- ---------------------------------------------------------------
-- Migration: 20260227121457_28909d7c-6fa1-40da-b155-3751a42d9feb.sql
-- ---------------------------------------------------------------
ALTER TABLE public.orders ADD COLUMN scheduled_for timestamptz DEFAULT NULL;


-- ---------------------------------------------------------------
-- Migration: 20260227123712_298573bd-cc2e-445e-b92c-006142a9701e.sql
-- ---------------------------------------------------------------

-- 1. Employee permissions table
CREATE TABLE IF NOT EXISTS public.employee_permissions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  permission text NOT NULL,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  UNIQUE (employee_id, permission)
);

ALTER TABLE public.employee_permissions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read employee_permissions" ON public.employee_permissions FOR SELECT USING (true);
CREATE POLICY "Public insert employee_permissions" ON public.employee_permissions FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_permissions" ON public.employee_permissions FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_permissions" ON public.employee_permissions FOR DELETE USING (true);

-- 2. Guest documents table
CREATE TABLE IF NOT EXISTS public.guest_documents (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  guest_id uuid NOT NULL REFERENCES public.resort_ops_guests(id) ON DELETE CASCADE,
  document_type text NOT NULL DEFAULT 'passport',
  image_url text NOT NULL,
  notes text DEFAULT '',
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

ALTER TABLE public.guest_documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read guest_documents" ON public.guest_documents FOR SELECT USING (true);
CREATE POLICY "Public insert guest_documents" ON public.guest_documents FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_documents" ON public.guest_documents FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_documents" ON public.guest_documents FOR DELETE USING (true);

-- 3. Guest notes table
CREATE TABLE IF NOT EXISTS public.guest_notes (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  booking_id uuid REFERENCES public.resort_ops_bookings(id) ON DELETE SET NULL,
  unit_name text NOT NULL DEFAULT '',
  note_type text NOT NULL DEFAULT 'general',
  content text NOT NULL DEFAULT '',
  created_by text NOT NULL DEFAULT '',
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

ALTER TABLE public.guest_notes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read guest_notes" ON public.guest_notes FOR SELECT USING (true);
CREATE POLICY "Public insert guest_notes" ON public.guest_notes FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_notes" ON public.guest_notes FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_notes" ON public.guest_notes FOR DELETE USING (true);

-- 4. Guest tours table
CREATE TABLE IF NOT EXISTS public.guest_tours (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  booking_id uuid REFERENCES public.resort_ops_bookings(id) ON DELETE SET NULL,
  tour_name text NOT NULL DEFAULT '',
  tour_date date NOT NULL DEFAULT CURRENT_DATE,
  pax integer NOT NULL DEFAULT 1,
  price numeric NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'booked',
  notes text DEFAULT '',
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

ALTER TABLE public.guest_tours ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read guest_tours" ON public.guest_tours FOR SELECT USING (true);
CREATE POLICY "Public insert guest_tours" ON public.guest_tours FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_tours" ON public.guest_tours FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_tours" ON public.guest_tours FOR DELETE USING (true);

-- 5. Storage bucket for guest documents
INSERT INTO storage.buckets (id, name, public) VALUES ('guest-documents', 'guest-documents', true) ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Public read guest-documents" ON storage.objects;
CREATE POLICY "Public read guest-documents" ON storage.objects FOR SELECT USING (bucket_id = 'guest-documents');
DROP POLICY IF EXISTS "Public insert guest-documents" ON storage.objects;
CREATE POLICY "Public insert guest-documents" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'guest-documents');
DROP POLICY IF EXISTS "Public delete guest-documents" ON storage.objects;
CREATE POLICY "Public delete guest-documents" ON storage.objects FOR DELETE USING (bucket_id = 'guest-documents');



-- ---------------------------------------------------------------
-- Migration: 20260228004608_8e5bb3bd-49eb-4c41-acaa-789ebe16fdd6.sql
-- ---------------------------------------------------------------
ALTER TABLE public.employees ADD COLUMN preferred_contact_method text NOT NULL DEFAULT 'messenger';


-- ---------------------------------------------------------------
-- Migration: 20260228011244_03264762-5ec1-403a-9783-89660cae147f.sql
-- ---------------------------------------------------------------

-- App options table for dynamic pill/chip options
CREATE TABLE IF NOT EXISTS public.app_options (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  category text NOT NULL,
  label text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.app_options ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read app_options" ON public.app_options FOR SELECT USING (true);
CREATE POLICY "Public insert app_options" ON public.app_options FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update app_options" ON public.app_options FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete app_options" ON public.app_options FOR DELETE USING (true);

-- Guest vibe records
CREATE TABLE IF NOT EXISTS public.guest_vibe_records (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  unit_name text NOT NULL DEFAULT '',
  checkin_date date NOT NULL DEFAULT CURRENT_DATE,
  guest_name text NOT NULL DEFAULT '',
  nationality text NOT NULL DEFAULT '',
  age_range text[] NOT NULL DEFAULT '{}',
  travel_composition text[] NOT NULL DEFAULT '{}',
  arrival_energy text[] NOT NULL DEFAULT '{}',
  communication_style text[] NOT NULL DEFAULT '{}',
  personality_type text[] NOT NULL DEFAULT '{}',
  mood_state text[] NOT NULL DEFAULT '{}',
  special_context text[] NOT NULL DEFAULT '{}',
  early_signals text[] NOT NULL DEFAULT '{}',
  gut_feeling text[] NOT NULL DEFAULT '{}',
  review_risk_level text[] NOT NULL DEFAULT '{}',
  staff_notes text NOT NULL DEFAULT '',
  food_allergies text NOT NULL DEFAULT '',
  medical_conditions text NOT NULL DEFAULT '',
  personal_preferences text NOT NULL DEFAULT '',
  checked_out boolean NOT NULL DEFAULT false,
  checkout_date date,
  checkout_outcome text NOT NULL DEFAULT '',
  review_status text NOT NULL DEFAULT '',
  checkout_notes text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_vibe_records ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_vibe_records" ON public.guest_vibe_records FOR SELECT USING (true);
CREATE POLICY "Public insert guest_vibe_records" ON public.guest_vibe_records FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_vibe_records" ON public.guest_vibe_records FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_vibe_records" ON public.guest_vibe_records FOR DELETE USING (true);

-- Vibe updates history
CREATE TABLE IF NOT EXISTS public.vibe_updates (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  vibe_record_id uuid NOT NULL REFERENCES public.guest_vibe_records(id) ON DELETE CASCADE,
  updated_fields jsonb NOT NULL DEFAULT '{}',
  updated_by text NOT NULL DEFAULT 'staff',
  notes text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.vibe_updates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read vibe_updates" ON public.vibe_updates FOR SELECT USING (true);
CREATE POLICY "Public insert vibe_updates" ON public.vibe_updates FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update vibe_updates" ON public.vibe_updates FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete vibe_updates" ON public.vibe_updates FOR DELETE USING (true);

-- Interventions log
CREATE TABLE IF NOT EXISTS public.interventions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  vibe_record_id uuid NOT NULL REFERENCES public.guest_vibe_records(id) ON DELETE CASCADE,
  note text NOT NULL DEFAULT '',
  created_by text NOT NULL DEFAULT 'staff',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.interventions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read interventions" ON public.interventions FOR SELECT USING (true);
CREATE POLICY "Public insert interventions" ON public.interventions FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update interventions" ON public.interventions FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete interventions" ON public.interventions FOR DELETE USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260228014150_41322871-d130-416a-b7e2-4a9843dbe72a.sql
-- ---------------------------------------------------------------

-- Backfill resort_ops_units from the units table where not already present
INSERT INTO public.resort_ops_units (name, type, capacity)
SELECT u.unit_name, 'room', 2
FROM public.units u
WHERE u.active = true
  AND NOT EXISTS (
    SELECT 1 FROM public.resort_ops_units rou
    WHERE lower(trim(rou.name)) = lower(trim(u.unit_name))
  );

-- Add a unique index on normalized name to prevent future duplicates
CREATE UNIQUE INDEX IF NOT EXISTS idx_resort_ops_units_name_unique ON public.resort_ops_units (lower(trim(name)));



-- ---------------------------------------------------------------
-- Migration: 20260228014936_13712308-54a8-4174-92f0-5e35a1379f95.sql
-- ---------------------------------------------------------------

-- Add unit_name to guest_documents so docs work without a guest check-in
ALTER TABLE public.guest_documents 
  ADD COLUMN IF NOT EXISTS unit_name text NOT NULL DEFAULT '',
  ALTER COLUMN guest_id DROP NOT NULL;

-- Add unit_name, provider, pickup_time to guest_tours
ALTER TABLE public.guest_tours
  ADD COLUMN IF NOT EXISTS unit_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS provider text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS pickup_time text NOT NULL DEFAULT '';

-- Add children and special_requests to resort_ops_bookings
ALTER TABLE public.resort_ops_bookings
  ADD COLUMN IF NOT EXISTS children integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS special_requests text NOT NULL DEFAULT '';



-- ---------------------------------------------------------------
-- Migration: 20260228055415_9684238a-2261-40a7-9eb8-3a3512d2db09.sql
-- ---------------------------------------------------------------
ALTER TABLE public.employees ADD COLUMN whatsapp_number TEXT NOT NULL DEFAULT '';


-- ---------------------------------------------------------------
-- Migration: 20260228073702_8be8e565-1eba-49fa-8aa5-c0ed372f989e.sql
-- ---------------------------------------------------------------

-- Create audit_log table for tracking all staff modifications
CREATE TABLE IF NOT EXISTS public.audit_log (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid,
  employee_name text NOT NULL DEFAULT '',
  action text NOT NULL DEFAULT '',
  table_name text NOT NULL DEFAULT '',
  record_id text NOT NULL DEFAULT '',
  details text NOT NULL DEFAULT '',
  created_at timestamp with time zone NOT NULL DEFAULT now()
);

-- Enable RLS
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

-- Public read access
CREATE POLICY "Public read audit_log" ON public.audit_log FOR SELECT USING (true);

-- Public insert access
CREATE POLICY "Public insert audit_log" ON public.audit_log FOR INSERT WITH CHECK (true);



-- ---------------------------------------------------------------
-- Migration: 20260228081654_cb16ecab-531c-45d8-b54f-24adc42e50db.sql
-- ---------------------------------------------------------------

-- Create time_entries table
CREATE TABLE IF NOT EXISTS public.time_entries (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  entry_date date NOT NULL DEFAULT CURRENT_DATE,
  clock_in timestamptz NOT NULL DEFAULT now(),
  clock_out timestamptz,
  is_paid boolean NOT NULL DEFAULT false,
  paid_amount numeric,
  paid_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Disable RLS on time_entries
ALTER TABLE public.time_entries DISABLE ROW LEVEL SECURITY;

-- Create weekly_schedules table
CREATE TABLE IF NOT EXISTS public.weekly_schedules (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  schedule_date date NOT NULL,
  time_in time NOT NULL,
  time_out time NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Disable RLS on weekly_schedules
ALTER TABLE public.weekly_schedules DISABLE ROW LEVEL SECURITY;

-- Enable realtime on weekly_schedules
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'weekly_schedules') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.weekly_schedules';
  END IF;
END $kapwa$;

-- Add updated_at trigger to both tables
CREATE TRIGGER update_time_entries_updated_at
  BEFORE UPDATE ON public.time_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_weekly_schedules_updated_at
  BEFORE UPDATE ON public.weekly_schedules
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();



-- ---------------------------------------------------------------
-- Migration: 20260302002323_e0d18a5c-4a33-43c7-b3f0-5d4a3c3af8c6.sql
-- ---------------------------------------------------------------

-- 1. room_types
CREATE TABLE IF NOT EXISTS public.room_types (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  created_at timestamp with time zone NOT NULL DEFAULT now()
);
ALTER TABLE public.room_types ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read room_types" ON public.room_types FOR SELECT USING (true);
CREATE POLICY "Public insert room_types" ON public.room_types FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update room_types" ON public.room_types FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete room_types" ON public.room_types FOR DELETE USING (true);

-- 2. housekeeping_checklists
CREATE TABLE IF NOT EXISTS public.housekeeping_checklists (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  room_type_id uuid NOT NULL REFERENCES public.room_types(id) ON DELETE CASCADE,
  item_label text NOT NULL,
  is_required boolean NOT NULL DEFAULT true,
  count_expected integer,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT now()
);
ALTER TABLE public.housekeeping_checklists ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read housekeeping_checklists" ON public.housekeeping_checklists FOR SELECT USING (true);
CREATE POLICY "Public insert housekeeping_checklists" ON public.housekeeping_checklists FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update housekeeping_checklists" ON public.housekeeping_checklists FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete housekeeping_checklists" ON public.housekeeping_checklists FOR DELETE USING (true);

-- 3. cleaning_packages
CREATE TABLE IF NOT EXISTS public.cleaning_packages (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  room_type_id uuid NOT NULL REFERENCES public.room_types(id) ON DELETE CASCADE,
  name text NOT NULL DEFAULT 'Standard Clean',
  created_at timestamp with time zone NOT NULL DEFAULT now()
);
ALTER TABLE public.cleaning_packages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read cleaning_packages" ON public.cleaning_packages FOR SELECT USING (true);
CREATE POLICY "Public insert cleaning_packages" ON public.cleaning_packages FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update cleaning_packages" ON public.cleaning_packages FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete cleaning_packages" ON public.cleaning_packages FOR DELETE USING (true);

-- 4. cleaning_package_items
CREATE TABLE IF NOT EXISTS public.cleaning_package_items (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  package_id uuid NOT NULL REFERENCES public.cleaning_packages(id) ON DELETE CASCADE,
  ingredient_id uuid NOT NULL REFERENCES public.ingredients(id) ON DELETE CASCADE,
  default_quantity numeric NOT NULL DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT now()
);
ALTER TABLE public.cleaning_package_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read cleaning_package_items" ON public.cleaning_package_items FOR SELECT USING (true);
CREATE POLICY "Public insert cleaning_package_items" ON public.cleaning_package_items FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update cleaning_package_items" ON public.cleaning_package_items FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete cleaning_package_items" ON public.cleaning_package_items FOR DELETE USING (true);

-- 5. housekeeping_orders
CREATE TABLE IF NOT EXISTS public.housekeeping_orders (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  unit_name text NOT NULL DEFAULT '',
  room_type_id uuid REFERENCES public.room_types(id),
  status text NOT NULL DEFAULT 'pending_inspection',
  assigned_to uuid REFERENCES public.employees(id),
  inspection_data jsonb DEFAULT '[]'::jsonb,
  damage_notes text NOT NULL DEFAULT '',
  cleaning_notes text NOT NULL DEFAULT '',
  supplies_used jsonb DEFAULT '[]'::jsonb,
  inspection_completed_at timestamp with time zone,
  cleaning_completed_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now()
);
ALTER TABLE public.housekeeping_orders ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read housekeeping_orders" ON public.housekeeping_orders FOR SELECT USING (true);
CREATE POLICY "Public insert housekeeping_orders" ON public.housekeeping_orders FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update housekeeping_orders" ON public.housekeeping_orders FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete housekeeping_orders" ON public.housekeeping_orders FOR DELETE USING (true);

-- Enable realtime on housekeeping_orders
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'housekeeping_orders') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.housekeeping_orders';
  END IF;
END $kapwa$;

-- 6. Add columns to units table
ALTER TABLE public.units ADD COLUMN room_type_id uuid REFERENCES public.room_types(id);
ALTER TABLE public.units ADD COLUMN status text NOT NULL DEFAULT 'ready';



-- ---------------------------------------------------------------
-- Migration: 20260302012110_ca0d3c4a-253f-46ce-b9b9-662a7d474dde.sql
-- ---------------------------------------------------------------

-- 1a. Add department column to menu_items
ALTER TABLE public.menu_items ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';

-- 1b. Add department column to menu_categories
ALTER TABLE public.menu_categories ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';

-- 1c. Create devices table
CREATE TABLE IF NOT EXISTS public.devices (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  device_name TEXT NOT NULL,
  device_id TEXT UNIQUE NOT NULL,
  department TEXT NOT NULL DEFAULT 'kitchen',
  is_active BOOLEAN NOT NULL DEFAULT true,
  last_login_at TIMESTAMPTZ,
  last_login_employee_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Enable RLS on devices (public access matching existing app pattern)
ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read devices" ON public.devices FOR SELECT USING (true);
CREATE POLICY "Public insert devices" ON public.devices FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update devices" ON public.devices FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete devices" ON public.devices FOR DELETE USING (true);

-- Enable realtime for orders (for department views)
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'orders') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.orders';
  END IF;
END $kapwa$;



-- ---------------------------------------------------------------
-- Migration: 20260302012811_cab81fb7-6f40-4a41-b70f-5924b76fb823.sql
-- ---------------------------------------------------------------
-- Add department-specific status tracking to orders
ALTER TABLE public.orders
  ADD COLUMN kitchen_status TEXT NOT NULL DEFAULT 'pending',
  ADD COLUMN bar_status TEXT NOT NULL DEFAULT 'pending';

-- For existing orders, set department statuses based on current overall status
-- If an order is already past New, set the department statuses accordingly
UPDATE public.orders SET 
  kitchen_status = CASE 
    WHEN status IN ('Preparing') THEN 'preparing'
    WHEN status IN ('Served', 'Paid', 'Closed') THEN 'ready'
    ELSE 'pending'
  END,
  bar_status = CASE 
    WHEN status IN ('Preparing') THEN 'preparing'
    WHEN status IN ('Served', 'Paid', 'Closed') THEN 'ready'
    ELSE 'pending'
  END;


-- ---------------------------------------------------------------
-- Migration: 20260302014649_bd42f097-36ff-478b-8fdd-1ffd5e76d05d.sql
-- ---------------------------------------------------------------

-- 1. billing_config (single-row settings)
CREATE TABLE IF NOT EXISTS public.billing_config (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  enable_tax BOOLEAN NOT NULL DEFAULT true,
  tax_name TEXT NOT NULL DEFAULT 'VAT',
  tax_rate NUMERIC(5,2) NOT NULL DEFAULT 12,
  enable_service_charge BOOLEAN NOT NULL DEFAULT true,
  service_charge_name TEXT NOT NULL DEFAULT 'Service Charge',
  service_charge_rate NUMERIC(5,2) NOT NULL DEFAULT 10,
  enable_city_tax BOOLEAN NOT NULL DEFAULT false,
  city_tax_name TEXT NOT NULL DEFAULT '',
  city_tax_rate NUMERIC(5,2) NOT NULL DEFAULT 0,
  allow_room_charging BOOLEAN NOT NULL DEFAULT true,
  require_deposit BOOLEAN NOT NULL DEFAULT false,
  require_signature_above NUMERIC NOT NULL DEFAULT 5000,
  notify_charges_above NUMERIC NOT NULL DEFAULT 10000,
  default_payment_method TEXT NOT NULL DEFAULT 'Charge to Room',
  show_staff_on_receipt BOOLEAN NOT NULL DEFAULT true,
  show_itemized_taxes BOOLEAN NOT NULL DEFAULT true,
  show_payment_on_receipt BOOLEAN NOT NULL DEFAULT true,
  show_room_on_receipt BOOLEAN NOT NULL DEFAULT false,
  receipt_header TEXT NOT NULL DEFAULT '',
  receipt_footer TEXT NOT NULL DEFAULT 'Thank you! Please come again',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.billing_config ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read billing_config" ON public.billing_config FOR SELECT USING (true);
CREATE POLICY "Public insert billing_config" ON public.billing_config FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update billing_config" ON public.billing_config FOR UPDATE USING (true) WITH CHECK (true);

CREATE TRIGGER update_billing_config_updated_at
  BEFORE UPDATE ON public.billing_config
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- Seed default row
INSERT INTO public.billing_config (id) VALUES (gen_random_uuid());

-- 2. payment_methods
CREATE TABLE IF NOT EXISTS public.payment_methods (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT true,
  requires_approval BOOLEAN NOT NULL DEFAULT false,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.payment_methods ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read payment_methods" ON public.payment_methods FOR SELECT USING (true);
CREATE POLICY "Public insert payment_methods" ON public.payment_methods FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update payment_methods" ON public.payment_methods FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete payment_methods" ON public.payment_methods FOR DELETE USING (true);

-- Seed default payment methods
INSERT INTO public.payment_methods (name, sort_order) VALUES
  ('Cash', 1),
  ('Credit Card', 2),
  ('Debit Card', 3),
  ('Charge to Room', 4),
  ('Complimentary', 5),
  ('Bank Transfer', 6),
  ('Foreign Currency', 7);

-- 3. room_transactions
CREATE TABLE IF NOT EXISTS public.room_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  unit_id UUID REFERENCES public.units(id),
  unit_name TEXT NOT NULL DEFAULT '',
  guest_name TEXT DEFAULT '',
  booking_id UUID REFERENCES public.resort_ops_bookings(id),
  transaction_type TEXT NOT NULL DEFAULT 'room_charge',
  order_id UUID REFERENCES public.orders(id),
  amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  tax_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  service_charge_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  total_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  payment_method TEXT NOT NULL DEFAULT '',
  staff_name TEXT NOT NULL DEFAULT '',
  notes TEXT DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.room_transactions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read room_transactions" ON public.room_transactions FOR SELECT USING (true);
CREATE POLICY "Public insert room_transactions" ON public.room_transactions FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update room_transactions" ON public.room_transactions FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete room_transactions" ON public.room_transactions FOR DELETE USING (true);

-- 4. Add columns to orders
ALTER TABLE public.orders ADD COLUMN guest_name TEXT NOT NULL DEFAULT '';
ALTER TABLE public.orders ADD COLUMN room_id UUID REFERENCES public.units(id);
ALTER TABLE public.orders ADD COLUMN tax_details JSONB NOT NULL DEFAULT '{}';
ALTER TABLE public.orders ADD COLUMN staff_name TEXT NOT NULL DEFAULT '';



-- ---------------------------------------------------------------
-- Migration: 20260302015847_290d3185-072b-40a4-a155-becdd1e2db9c.sql
-- ---------------------------------------------------------------
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'audit_log') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.audit_log';
  END IF;
END $kapwa$;


-- ---------------------------------------------------------------
-- Migration: 20260302085851_bfb25887-4c62-4e53-910e-e76006f9b943.sql
-- ---------------------------------------------------------------

-- Add room password columns to resort_ops_bookings
ALTER TABLE public.resort_ops_bookings 
ADD COLUMN room_password TEXT,
ADD COLUMN password_expires_at TIMESTAMPTZ;

-- Add index for quick password lookup
CREATE INDEX idx_bookings_room_password ON public.resort_ops_bookings(room_password) WHERE room_password IS NOT NULL;



-- ---------------------------------------------------------------
-- Migration: 20260302091931_ab3f6bd4-bbc7-4a2e-92f5-cc4e4182236f.sql
-- ---------------------------------------------------------------

-- Add department column to ingredients table
ALTER TABLE public.ingredients 
ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';

-- Add department column to inventory_logs table
ALTER TABLE public.inventory_logs 
ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';



-- ---------------------------------------------------------------
-- Migration: 20260302092751_bda59180-d1a5-4cc3-b565-42b0755ed3c9.sql
-- ---------------------------------------------------------------

ALTER TABLE public.housekeeping_orders
  ADD COLUMN accepted_by UUID REFERENCES public.employees(id),
  ADD COLUMN accepted_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN accepted_at TIMESTAMPTZ,
  ADD COLUMN completed_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN priority TEXT NOT NULL DEFAULT 'normal',
  ADD COLUMN inspection_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN cleaning_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN time_to_complete_minutes INTEGER;



-- ---------------------------------------------------------------
-- Migration: 20260302120502_dd31c40b-9feb-44ff-ac42-ee84c754473d.sql
-- ---------------------------------------------------------------

-- Guest Portal: Request categories config
CREATE TABLE IF NOT EXISTS public.request_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  icon text NOT NULL DEFAULT '📋',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.request_categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read request_categories" ON public.request_categories FOR SELECT USING (true);
CREATE POLICY "Public insert request_categories" ON public.request_categories FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update request_categories" ON public.request_categories FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete request_categories" ON public.request_categories FOR DELETE USING (true);

-- Guest requests
CREATE TABLE IF NOT EXISTS public.guest_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid REFERENCES public.resort_ops_bookings(id),
  room_id uuid REFERENCES public.units(id),
  guest_name text NOT NULL DEFAULT '',
  request_type text NOT NULL DEFAULT '',
  details text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_requests ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_requests" ON public.guest_requests FOR SELECT USING (true);
CREATE POLICY "Public insert guest_requests" ON public.guest_requests FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_requests" ON public.guest_requests FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_requests" ON public.guest_requests FOR DELETE USING (true);

-- Review settings (admin-configurable categories)
CREATE TABLE IF NOT EXISTS public.review_settings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_name text NOT NULL,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.review_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read review_settings" ON public.review_settings FOR SELECT USING (true);
CREATE POLICY "Public insert review_settings" ON public.review_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update review_settings" ON public.review_settings FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete review_settings" ON public.review_settings FOR DELETE USING (true);

-- Guest reviews
CREATE TABLE IF NOT EXISTS public.guest_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid REFERENCES public.resort_ops_bookings(id),
  room_id uuid REFERENCES public.units(id),
  guest_name text NOT NULL DEFAULT '',
  ratings jsonb NOT NULL DEFAULT '{}',
  comments text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_reviews ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_reviews" ON public.guest_reviews FOR SELECT USING (true);
CREATE POLICY "Public insert guest_reviews" ON public.guest_reviews FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_reviews" ON public.guest_reviews FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_reviews" ON public.guest_reviews FOR DELETE USING (true);

-- Tours config (admin-managed)
CREATE TABLE IF NOT EXISTS public.tours_config (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  price numeric NOT NULL DEFAULT 0,
  duration text NOT NULL DEFAULT '',
  schedule text NOT NULL DEFAULT '',
  max_pax integer NOT NULL DEFAULT 10,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tours_config ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read tours_config" ON public.tours_config FOR SELECT USING (true);
CREATE POLICY "Public insert tours_config" ON public.tours_config FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update tours_config" ON public.tours_config FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tours_config" ON public.tours_config FOR DELETE USING (true);

-- Tour bookings (guest-created)
CREATE TABLE IF NOT EXISTS public.tour_bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid REFERENCES public.resort_ops_bookings(id),
  guest_name text NOT NULL DEFAULT '',
  tour_name text NOT NULL DEFAULT '',
  tour_date date NOT NULL DEFAULT CURRENT_DATE,
  pax integer NOT NULL DEFAULT 1,
  price numeric NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'confirmed',
  room_id uuid REFERENCES public.units(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tour_bookings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read tour_bookings" ON public.tour_bookings FOR SELECT USING (true);
CREATE POLICY "Public insert tour_bookings" ON public.tour_bookings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update tour_bookings" ON public.tour_bookings FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tour_bookings" ON public.tour_bookings FOR DELETE USING (true);

-- Transport rates (admin-managed)
CREATE TABLE IF NOT EXISTS public.transport_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  type text NOT NULL,
  price numeric NOT NULL DEFAULT 0,
  description text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.transport_rates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read transport_rates" ON public.transport_rates FOR SELECT USING (true);
CREATE POLICY "Public insert transport_rates" ON public.transport_rates FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update transport_rates" ON public.transport_rates FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete transport_rates" ON public.transport_rates FOR DELETE USING (true);

-- Rental rates (admin-managed)
CREATE TABLE IF NOT EXISTS public.rental_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_type text NOT NULL DEFAULT 'Scooter',
  rate_name text NOT NULL,
  price numeric NOT NULL DEFAULT 0,
  description text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.rental_rates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read rental_rates" ON public.rental_rates FOR SELECT USING (true);
CREATE POLICY "Public insert rental_rates" ON public.rental_rates FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update rental_rates" ON public.rental_rates FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete rental_rates" ON public.rental_rates FOR DELETE USING (true);

-- Add guest login tracking to bookings
ALTER TABLE public.resort_ops_bookings
  ADD COLUMN IF NOT EXISTS last_guest_login timestamptz,
  ADD COLUMN IF NOT EXISTS guest_login_count integer NOT NULL DEFAULT 0;

-- Seed default request categories
INSERT INTO public.request_categories (name, icon, sort_order) VALUES
  ('Housekeeping', '🧹', 1),
  ('Maintenance', '🔧', 2),
  ('Towels & Linens', '🛁', 3),
  ('Room Service', '🍽️', 4),
  ('Other', '📋', 5);

-- Seed default review categories
INSERT INTO public.review_settings (category_name, sort_order) VALUES
  ('Cleanliness', 1),
  ('Staff Friendliness', 2),
  ('Food & Drinks', 3),
  ('Location', 4),
  ('Value for Money', 5),
  ('Overall Experience', 6);



-- ---------------------------------------------------------------
-- Migration: 20260302124212_c90c6169-dacb-40de-a167-04f784fd85e9.sql
-- ---------------------------------------------------------------

-- Add origin/destination columns to transport_rates, migrate existing type data to origin
ALTER TABLE public.transport_rates ADD COLUMN IF NOT EXISTS origin text NOT NULL DEFAULT 'San Vicente';
ALTER TABLE public.transport_rates ADD COLUMN IF NOT EXISTS destination text NOT NULL DEFAULT '';

-- Migrate existing data: copy type to destination
UPDATE public.transport_rates SET destination = type WHERE destination = '';



-- ---------------------------------------------------------------
-- Migration: 20260302132947_ac24601f-31b9-4f36-9c63-c33a6a9cbf24.sql
-- ---------------------------------------------------------------

-- Add confirmed_by to guest_tours (the actual tour bookings table)
ALTER TABLE public.guest_tours ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';

-- Add confirmed_by to guest_requests
ALTER TABLE public.guest_requests ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';

-- Add confirmed_by to guest_reviews
ALTER TABLE public.guest_reviews ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';



-- ---------------------------------------------------------------
-- Migration: 20260302133041_19441993-0e0c-41a8-9867-92e93ad1a4f1.sql
-- ---------------------------------------------------------------

ALTER TABLE public.tour_bookings ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';
ALTER TABLE public.tour_bookings ADD COLUMN IF NOT EXISTS notes text NOT NULL DEFAULT '';
ALTER TABLE public.tour_bookings ADD COLUMN IF NOT EXISTS pickup_time text NOT NULL DEFAULT '';



-- ---------------------------------------------------------------
-- Migration: 20260303112102_71f06696-4c8e-4f9e-bf88-0b86e7b15665.sql
-- ---------------------------------------------------------------
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'guest_tours') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.guest_tours';
  END IF;
END $kapwa$;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'guest_requests') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.guest_requests';
  END IF;
END $kapwa$;


-- ---------------------------------------------------------------
-- Migration: 20260303121118_c5a511f4-a7d0-4a70-a9e6-c4783e88237a.sql
-- ---------------------------------------------------------------
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'room_transactions') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.room_transactions';
  END IF;
END $kapwa$;


-- ---------------------------------------------------------------
-- Migration: 20260307045547_9fd963a7-8551-45e5-baa5-adbcd35d21b6.sql
-- ---------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.staff_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  permissions text[] NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.staff_roles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read staff_roles" ON public.staff_roles FOR SELECT USING (true);
CREATE POLICY "Public insert staff_roles" ON public.staff_roles FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update staff_roles" ON public.staff_roles FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete staff_roles" ON public.staff_roles FOR DELETE USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260307071824_8c86df1e-b36b-4306-8ffc-ad91d8177c10.sql
-- ---------------------------------------------------------------
ALTER TABLE public.room_types ADD COLUMN base_rate numeric NOT NULL DEFAULT 0;


-- ---------------------------------------------------------------
-- Migration: 20260308231056_493460f3-1335-4c73-9ed3-268b1ab3fa7b.sql
-- ---------------------------------------------------------------
ALTER TABLE public.employee_tasks ADD COLUMN IF NOT EXISTS completion_meta jsonb DEFAULT '{}'::jsonb;


-- ---------------------------------------------------------------
-- Migration: 20260308232319_82f38d01-1fde-4f50-b01e-81df88182b93.sql
-- ---------------------------------------------------------------
ALTER TABLE public.employee_tasks ADD COLUMN IF NOT EXISTS archived_at timestamptz DEFAULT NULL;


-- ---------------------------------------------------------------
-- Migration: 20260309020315_db261881-332e-482b-9884-f432c082099c.sql
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.task_comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL,
  author_name text NOT NULL DEFAULT '',
  content text NOT NULL DEFAULT '',
  image_url text,
  link_url text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.task_comments ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read task_comments" ON public.task_comments FOR SELECT USING (true);
CREATE POLICY "Public insert task_comments" ON public.task_comments FOR INSERT WITH CHECK (true);
CREATE POLICY "Public delete task_comments" ON public.task_comments FOR DELETE USING (true);
CREATE POLICY "Public update task_comments" ON public.task_comments FOR UPDATE USING (true) WITH CHECK (true);


-- ---------------------------------------------------------------
-- Migration: 20260309033514_c1d86107-1d78-4bc3-9195-6dce42e469fe.sql
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.decrement_stock(p_ingredient_id uuid, p_amount numeric)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  UPDATE public.ingredients
  SET current_stock = GREATEST(0, current_stock - p_amount)
  WHERE id = p_ingredient_id;
$$;


-- ---------------------------------------------------------------
-- Migration: 20260310042520_37726fdf-9e9e-4d9f-a0cb-25b3104ca3eb.sql
-- ---------------------------------------------------------------
UPDATE order_types SET source_table = 'resort_tables', input_mode = 'select', placeholder = 'Select table' WHERE id = 'a8269faf-a8aa-41d9-9615-4b96b43ad0cd';

UPDATE order_types SET source_table = NULL, input_mode = 'text', placeholder = 'Guest name or details' WHERE id = 'b83702a8-2998-4bb6-a3fb-e9228269b58b';


-- ---------------------------------------------------------------
-- Migration: 20260310044502_4aa5442a-c94b-4fea-84f0-a1b053515cf0.sql
-- ---------------------------------------------------------------
ALTER TABLE resort_ops_bookings ADD COLUMN IF NOT EXISTS bill_agreed_at timestamptz DEFAULT NULL;


-- ---------------------------------------------------------------
-- Migration: 20260310081109_4e9ddc81-28df-4c5a-b3f7-ea47cbde9741.sql
-- ---------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.bill_disputes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL,
  room_id uuid,
  unit_name text NOT NULL DEFAULT '',
  guest_name text NOT NULL DEFAULT '',
  guest_message text NOT NULL DEFAULT '',
  staff_response text NOT NULL DEFAULT '',
  responded_by text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'open',
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);

ALTER TABLE public.bill_disputes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read bill_disputes" ON public.bill_disputes FOR SELECT TO public USING (true);
CREATE POLICY "Public insert bill_disputes" ON public.bill_disputes FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Public update bill_disputes" ON public.bill_disputes FOR UPDATE TO public USING (true) WITH CHECK (true);

DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'bill_disputes') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.bill_disputes';
  END IF;
END $kapwa$;



-- ---------------------------------------------------------------
-- Migration: 20260310093434_194dd34a-5409-499f-94aa-4cdf306c5e44.sql
-- ---------------------------------------------------------------

-- Update foreign keys on resort_ops_bookings to CASCADE on delete
ALTER TABLE public.guest_notes DROP CONSTRAINT guest_notes_booking_id_fkey;
ALTER TABLE public.guest_notes ADD CONSTRAINT guest_notes_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.guest_tours DROP CONSTRAINT guest_tours_booking_id_fkey;
ALTER TABLE public.guest_tours ADD CONSTRAINT guest_tours_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.room_transactions DROP CONSTRAINT room_transactions_booking_id_fkey;
ALTER TABLE public.room_transactions ADD CONSTRAINT room_transactions_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.guest_requests DROP CONSTRAINT guest_requests_booking_id_fkey;
ALTER TABLE public.guest_requests ADD CONSTRAINT guest_requests_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.guest_reviews DROP CONSTRAINT guest_reviews_booking_id_fkey;
ALTER TABLE public.guest_reviews ADD CONSTRAINT guest_reviews_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.tour_bookings DROP CONSTRAINT tour_bookings_booking_id_fkey;
ALTER TABLE public.tour_bookings ADD CONSTRAINT tour_bookings_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.bill_disputes DROP CONSTRAINT IF EXISTS bill_disputes_booking_id_fkey;
ALTER TABLE public.bill_disputes ADD CONSTRAINT bill_disputes_booking_id_fkey 
  FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;



-- ---------------------------------------------------------------
-- Migration: 20260310095248_b17bab74-09f5-4c1c-abbf-6eaa1e501673.sql
-- ---------------------------------------------------------------
UPDATE units SET status = 'ready' WHERE unit_name = 'Double Room #2' AND status = 'to_clean';


-- ---------------------------------------------------------------
-- Migration: 20260310095600_a712776e-91c6-4804-94e4-9aa5d0dd2534.sql
-- ---------------------------------------------------------------
DELETE FROM resort_ops_bookings WHERE id = '0b754d15-345e-4b43-b0c0-b3e16b69eb23';


-- ---------------------------------------------------------------
-- Migration: 20260310104239_4ba84979-74f3-4a3d-bcab-59950d741e27.sql
-- ---------------------------------------------------------------

-- Add integration-readiness columns to resort_ops_bookings (all nullable/defaulted)
ALTER TABLE resort_ops_bookings
  ADD COLUMN IF NOT EXISTS source text DEFAULT 'walkin',
  ADD COLUMN IF NOT EXISTS external_reservation_id text NULL,
  ADD COLUMN IF NOT EXISTS last_synced_at timestamptz NULL,
  ADD COLUMN IF NOT EXISTS external_data jsonb NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_bookings_external_res_id
  ON resort_ops_bookings (external_reservation_id) WHERE external_reservation_id IS NOT NULL;

-- Create webhook_events table
CREATE TABLE IF NOT EXISTS webhook_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id text NOT NULL,
  event_type text NOT NULL,
  source text NOT NULL DEFAULT 'unknown',
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'pending',
  retry_count int NOT NULL DEFAULT 0,
  error_message text NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz NULL
);

CREATE INDEX IF NOT EXISTS idx_webhook_events_status ON webhook_events (status);
CREATE UNIQUE INDEX IF NOT EXISTS idx_webhook_events_event_id ON webhook_events (event_id);

-- RLS for webhook_events
ALTER TABLE webhook_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read webhook_events" ON webhook_events
  FOR SELECT TO public USING (true);

CREATE POLICY "Public insert webhook_events" ON webhook_events
  FOR INSERT TO public WITH CHECK (true);

CREATE POLICY "Public update webhook_events" ON webhook_events
  FOR UPDATE TO public USING (true) WITH CHECK (true);

CREATE POLICY "Public delete webhook_events" ON webhook_events
  FOR DELETE TO public USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260311013816_6e69da48-5eec-4be9-8054-9471d25756ae.sql
-- ---------------------------------------------------------------
UPDATE order_types SET source_table = 'resort_tables' WHERE type_key = 'WalkIn';


-- ---------------------------------------------------------------
-- Migration: 20260311030219_6b0ca933-fc96-4d33-955d-f3d5bca2828e.sql
-- ---------------------------------------------------------------
UPDATE order_types SET active = false WHERE type_key IN ('DineIn', 'Friends');


-- ---------------------------------------------------------------
-- Migration: 20260314011303_75ba0d3b-fb97-448f-9a94-be328381ce34.sql
-- ---------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.employee_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  role_key TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(employee_id, role_key)
);

ALTER TABLE public.employee_roles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read employee_roles" ON public.employee_roles FOR SELECT USING (true);
CREATE POLICY "Public insert employee_roles" ON public.employee_roles FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_roles" ON public.employee_roles FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_roles" ON public.employee_roles FOR DELETE USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260314021410_972eb5f5-2171-4545-adf2-1d55a78ef6e2.sql
-- ---------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_resort_ops_bookings_dates ON public.resort_ops_bookings(check_in, check_out);
CREATE INDEX IF NOT EXISTS idx_resort_ops_bookings_unit_id ON public.resort_ops_bookings(unit_id);


-- ---------------------------------------------------------------
-- Migration: 20260314054834_1b80ea22-f97c-44a5-a0cc-5763c5b5b4aa.sql
-- ---------------------------------------------------------------
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'payroll_payments') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.payroll_payments';
  END IF;
END $kapwa$;


-- ---------------------------------------------------------------
-- Migration: 20260317043522_d64a6c3b-73c3-4f4c-99fa-7652990d9619.sql
-- ---------------------------------------------------------------
ALTER TABLE public.resort_ops_bookings
ADD COLUMN IF NOT EXISTS checked_in_at TIMESTAMP WITH TIME ZONE,
ADD COLUMN IF NOT EXISTS checked_out_at TIMESTAMP WITH TIME ZONE;

UPDATE public.resort_ops_bookings
SET checked_in_at = COALESCE(checked_in_at, created_at, now())
WHERE checked_in_at IS NULL
  AND checked_out_at IS NULL
  AND room_password IS NOT NULL
  AND btrim(room_password) <> ''
  AND check_in <= (now() AT TIME ZONE 'Asia/Manila')::date
  AND check_out >= (now() AT TIME ZONE 'Asia/Manila')::date;


-- ---------------------------------------------------------------
-- Migration: 20260319004001_dee930b2-0c79-441b-9172-8da3a975df36.sql
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.it_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL DEFAULT '',
  urls jsonb NOT NULL DEFAULT '[]'::jsonb,
  comments text NOT NULL DEFAULT '',
  category text NOT NULL DEFAULT 'general',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.it_notes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Public read it_notes" ON public.it_notes FOR SELECT TO public USING (true);
CREATE POLICY "Public insert it_notes" ON public.it_notes FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Public update it_notes" ON public.it_notes FOR UPDATE TO public USING (true) WITH CHECK (true);
CREATE POLICY "Public delete it_notes" ON public.it_notes FOR DELETE TO public USING (true);


-- ---------------------------------------------------------------
-- Migration: 20260502105205_a896c3e2-7a03-4b45-ae5c-645d4b4e63e6.sql
-- ---------------------------------------------------------------
UPDATE public.employees SET active = true WHERE id = 'ab7b55a0-3b15-46e9-b9db-b2d97ddb3424';


-- ---------------------------------------------------------------
-- Migration: 20260707024859_72b80e3f-183a-43ea-b2c6-4a40031bc6b2.sql
-- ---------------------------------------------------------------
-- ==== 20260212101410 ====
CREATE TABLE IF NOT EXISTS public.settings (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  kitchen_whatsapp_number TEXT NOT NULL DEFAULT '',
  breakfast_start_time TIME DEFAULT '07:00',
  breakfast_end_time TIME DEFAULT '11:00',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.units (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  unit_name TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.resort_tables (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  table_name TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.menu_items (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'Main Courses',
  description TEXT DEFAULT '',
  food_cost NUMERIC(10,2) DEFAULT 0,
  price NUMERIC(10,2) NOT NULL DEFAULT 0,
  image_url TEXT DEFAULT '',
  available BOOLEAN NOT NULL DEFAULT true,
  featured BOOLEAN NOT NULL DEFAULT false,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.orders (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  order_type TEXT NOT NULL DEFAULT 'WalkIn',
  location_detail TEXT DEFAULT '',
  items JSONB NOT NULL DEFAULT '[]'::jsonb,
  total NUMERIC(10,2) NOT NULL DEFAULT 0,
  payment_type TEXT DEFAULT '',
  status TEXT NOT NULL DEFAULT 'New',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resort_tables ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.menu_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read settings" ON public.settings FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read units" ON public.units FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read tables" ON public.resort_tables FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read menu" ON public.menu_items FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public insert orders" ON public.orders FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public read orders" ON public.orders FOR SELECT TO anon, authenticated USING (true);
INSERT INTO public.settings (kitchen_whatsapp_number) VALUES ('');
INSERT INTO public.units (unit_name) VALUES
  ('Room 01'), ('Room 02'), ('Room 03');
INSERT INTO public.resort_tables (table_name) VALUES
  ('Table 1'), ('Table 2'), ('Table 3'), ('Table 4'), ('Table 5');
INSERT INTO public.menu_items (name, category, description, price, sort_order) VALUES
  ('Shrimp Tempura with Wasabi Mayo', 'Starters', 'Light, crispy battered shrimp served with a creamy wasabi mayo.', 460, 1),
  ('Tuna Tartare in Watermelon Gazpacho', 'Starters', 'Fresh diced tuna nestled in chilled watermelon gazpacho with micro greens.', 500, 2),
  ('Papas Bravas', 'Starters', 'Crispy potato cubes topped with spicy bravas sauce and garlic aioli.', 300, 3),
  ('Burrata with Grilled Peach', 'Starters', 'Creamy burrata cheese paired with caramelized grilled peaches and arugula.', 480, 4),
  ('Chicken Satay Skewers', 'Starters', 'Tender chicken skewers marinated in lemongrass, served with peanut sauce.', 350, 5),
  ('Crispy Calamari', 'Starters', 'Golden fried calamari rings with a zesty lemon-caper dipping sauce.', 380, 6),
  ('Grilled Seafood Platter', 'Main Courses', 'A generous selection of grilled prawns, squid, and catch of the day.', 1200, 1),
  ('Wagyu Burger', 'Main Courses', 'Premium wagyu beef patty with truffle aioli, caramelized onions, and brioche bun.', 650, 2),
  ('Pan-Seared Salmon', 'Main Courses', 'Atlantic salmon fillet with lemon butter sauce, asparagus, and mashed potatoes.', 750, 3),
  ('Chicken Adobo', 'Main Courses', 'Traditional Filipino braised chicken in soy-vinegar glaze with steamed rice.', 400, 4),
  ('Pasta Vongole', 'Main Courses', 'Spaghetti with fresh clams in white wine, garlic, and chili.', 520, 5),
  ('Grilled Pork Belly', 'Main Courses', 'Slow-cooked pork belly with apple cider glaze and roasted vegetables.', 550, 6),
  ('Eggs Benedict', 'Breakfast', 'Poached eggs on toasted English muffin with hollandaise sauce and ham.', 380, 1),
  ('Acai Bowl', 'Breakfast', 'Blended acai topped with granola, fresh fruits, and honey drizzle.', 350, 2),
  ('Filipino Breakfast', 'Breakfast', 'Garlic rice, longganisa, fried egg, and pickled papaya.', 320, 3),
  ('Pancake Stack', 'Breakfast', 'Fluffy buttermilk pancakes with maple syrup, berries, and whipped cream.', 300, 4),
  ('Avocado Toast', 'Breakfast', 'Sourdough toast with smashed avocado, poached egg, and chili flakes.', 340, 5);
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;
CREATE TRIGGER update_settings_updated_at BEFORE UPDATE ON public.settings FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ==== 20260212101715 ====
CREATE POLICY "Public update settings" ON public.settings FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public insert units" ON public.units FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update units" ON public.units FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete units" ON public.units FOR DELETE TO anon, authenticated USING (true);
CREATE POLICY "Public insert tables" ON public.resort_tables FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update tables" ON public.resort_tables FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tables" ON public.resort_tables FOR DELETE TO anon, authenticated USING (true);
CREATE POLICY "Public insert menu" ON public.menu_items FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update menu" ON public.menu_items FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete menu" ON public.menu_items FOR DELETE TO anon, authenticated USING (true);
CREATE POLICY "Public update orders" ON public.orders FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete orders" ON public.orders FOR DELETE TO anon, authenticated USING (true);

-- ==== 20260212104144 ====
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS closed_at timestamptz;
CREATE TRIGGER update_orders_updated_at BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'orders') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.orders';
  END IF;
END $kapwa$;

-- ==== 20260212113747 ====
CREATE TABLE IF NOT EXISTS public.tabs (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  location_type TEXT NOT NULL DEFAULT 'WalkIn',
  location_detail TEXT NOT NULL DEFAULT '',
  guest_name TEXT,
  status TEXT NOT NULL DEFAULT 'Open',
  payment_method TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_at TIMESTAMPTZ
);
ALTER TABLE public.tabs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read tabs" ON public.tabs FOR SELECT USING (true);
CREATE POLICY "Public insert tabs" ON public.tabs FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update tabs" ON public.tabs FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tabs" ON public.tabs FOR DELETE USING (true);
ALTER TABLE public.orders ADD COLUMN tab_id UUID REFERENCES public.tabs(id);
ALTER TABLE public.orders ADD COLUMN service_charge NUMERIC NOT NULL DEFAULT 0;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'tabs') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.tabs';
  END IF;
END $kapwa$;

-- ==== 20260212123734 ====
CREATE TABLE IF NOT EXISTS public.resort_profile (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  logo_url text DEFAULT '',
  resort_name text NOT NULL DEFAULT '',
  tagline text DEFAULT '',
  address text DEFAULT '',
  phone text DEFAULT '',
  contact_name text DEFAULT '',
  contact_number text DEFAULT '',
  email text DEFAULT '',
  google_map_embed text DEFAULT '',
  google_map_url text DEFAULT '',
  facebook_url text DEFAULT '',
  instagram_url text DEFAULT '',
  tiktok_url text DEFAULT '',
  website_url text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_profile ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_profile" ON public.resort_profile FOR SELECT USING (true);
CREATE POLICY "Public update resort_profile" ON public.resort_profile FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public insert resort_profile" ON public.resort_profile FOR INSERT WITH CHECK (true);
INSERT INTO public.resort_profile (resort_name) VALUES ('');
DROP POLICY IF EXISTS "Public read logos" ON storage.objects;
CREATE POLICY "Public read logos" ON storage.objects FOR SELECT USING (bucket_id = 'logos');
DROP POLICY IF EXISTS "Public upload logos" ON storage.objects;
CREATE POLICY "Public upload logos" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'logos');
DROP POLICY IF EXISTS "Public update logos" ON storage.objects;
CREATE POLICY "Public update logos" ON storage.objects FOR UPDATE USING (bucket_id = 'logos') WITH CHECK (bucket_id = 'logos');
DROP POLICY IF EXISTS "Public delete logos" ON storage.objects;
CREATE POLICY "Public delete logos" ON storage.objects FOR DELETE USING (bucket_id = 'logos');

-- ==== 20260212124738 ====
ALTER TABLE public.resort_profile ADD COLUMN logo_size integer DEFAULT 128;

-- ==== 20260214043338 ====
CREATE POLICY "Public insert settings" ON public.settings FOR INSERT WITH CHECK (true);

-- ==== 20260214045652 ====
CREATE TABLE IF NOT EXISTS public.order_types (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  label text NOT NULL,
  type_key text NOT NULL,
  input_mode text NOT NULL DEFAULT 'text',
  source_table text DEFAULT NULL,
  placeholder text DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.order_types ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read order_types" ON public.order_types FOR SELECT USING (true);
CREATE POLICY "Public insert order_types" ON public.order_types FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update order_types" ON public.order_types FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete order_types" ON public.order_types FOR DELETE USING (true);
INSERT INTO public.order_types (label, type_key, input_mode, source_table, placeholder, sort_order) VALUES
('Room / Unit', 'Room', 'select', 'units', 'Select unit', 1),
('Dine In', 'DineIn', 'select', 'resort_tables', 'Select table', 2),
('Beach', 'Beach', 'text', NULL, 'Describe your location (e.g., near the kayaks)', 3),
('Walk-In', 'WalkIn', 'text', NULL, 'Your name', 4);

-- ==== 20260214050119 ====
CREATE TABLE IF NOT EXISTS public.menu_categories (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.menu_categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read menu_categories" ON public.menu_categories FOR SELECT USING (true);
CREATE POLICY "Public insert menu_categories" ON public.menu_categories FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update menu_categories" ON public.menu_categories FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete menu_categories" ON public.menu_categories FOR DELETE USING (true);
INSERT INTO public.menu_categories (name, sort_order) VALUES
  ('Food Menu', 1), ('Non-Alcoholic', 2), ('Fruit Shakes', 3),
  ('Cocktails', 4), ('Wine', 5), ('Spirits', 6), ('Beer', 7);

-- ==== 20260215032947 ====
CREATE TABLE IF NOT EXISTS public.employees (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  hourly_rate NUMERIC NOT NULL DEFAULT 0,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read employees" ON public.employees FOR SELECT USING (true);
CREATE POLICY "Public insert employees" ON public.employees FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employees" ON public.employees FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employees" ON public.employees FOR DELETE USING (true);
CREATE TABLE IF NOT EXISTS public.employee_shifts (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  clock_in TIMESTAMPTZ NOT NULL DEFAULT now(),
  clock_out TIMESTAMPTZ,
  hours_worked NUMERIC,
  total_pay NUMERIC,
  is_paid BOOLEAN NOT NULL DEFAULT false,
  paid_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.employee_shifts ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read employee_shifts" ON public.employee_shifts FOR SELECT USING (true);
CREATE POLICY "Public insert employee_shifts" ON public.employee_shifts FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_shifts" ON public.employee_shifts FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_shifts" ON public.employee_shifts FOR DELETE USING (true);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'employee_shifts') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.employee_shifts';
  END IF;
END $kapwa$;

-- ==== 20260215053201 ====
CREATE TABLE IF NOT EXISTS public.ingredients (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  unit TEXT NOT NULL DEFAULT 'grams',
  cost_per_unit NUMERIC NOT NULL DEFAULT 0,
  current_stock NUMERIC NOT NULL DEFAULT 0,
  low_stock_threshold NUMERIC NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.ingredients ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read ingredients" ON public.ingredients FOR SELECT USING (true);
CREATE POLICY "Public insert ingredients" ON public.ingredients FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update ingredients" ON public.ingredients FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete ingredients" ON public.ingredients FOR DELETE USING (true);
CREATE TABLE IF NOT EXISTS public.recipe_ingredients (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  menu_item_id UUID NOT NULL REFERENCES public.menu_items(id) ON DELETE CASCADE,
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE CASCADE,
  quantity NUMERIC NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(menu_item_id, ingredient_id)
);
ALTER TABLE public.recipe_ingredients ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read recipe_ingredients" ON public.recipe_ingredients FOR SELECT USING (true);
CREATE POLICY "Public insert recipe_ingredients" ON public.recipe_ingredients FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update recipe_ingredients" ON public.recipe_ingredients FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete recipe_ingredients" ON public.recipe_ingredients FOR DELETE USING (true);
CREATE TABLE IF NOT EXISTS public.inventory_logs (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  ingredient_id UUID NOT NULL REFERENCES public.ingredients(id) ON DELETE CASCADE,
  change_qty NUMERIC NOT NULL DEFAULT 0,
  reason TEXT NOT NULL DEFAULT 'stock_input',
  order_id UUID REFERENCES public.orders(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.inventory_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read inventory_logs" ON public.inventory_logs FOR SELECT USING (true);
CREATE POLICY "Public insert inventory_logs" ON public.inventory_logs FOR INSERT WITH CHECK (true);

-- ==== 20260215072654 ====
CREATE TABLE IF NOT EXISTS public.payroll_payments (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  amount NUMERIC NOT NULL DEFAULT 0,
  payment_type TEXT NOT NULL DEFAULT 'regular',
  period_start DATE,
  period_end DATE,
  notes TEXT DEFAULT '',
  paid_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.payroll_payments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read payroll_payments" ON public.payroll_payments FOR SELECT USING (true);
CREATE POLICY "Public insert payroll_payments" ON public.payroll_payments FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update payroll_payments" ON public.payroll_payments FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete payroll_payments" ON public.payroll_payments FOR DELETE USING (true);

-- ==== 20260216102132 ====
CREATE TABLE IF NOT EXISTS public.expenses (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  status text NOT NULL DEFAULT 'draft',
  image_url text, pdf_url text, vendor text,
  expense_date date, amount numeric DEFAULT 0,
  vat_type text DEFAULT 'vatable', tin text,
  tax_amount numeric DEFAULT 0, category text, notes text,
  created_by text, created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_by text, reviewed_at timestamptz,
  pay_period_start date, pay_period_end date, deleted_at timestamptz
);
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read expenses" ON public.expenses FOR SELECT USING (true);
CREATE POLICY "Public insert expenses" ON public.expenses FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update expenses" ON public.expenses FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete expenses" ON public.expenses FOR DELETE USING (true);
CREATE TABLE IF NOT EXISTS public.expense_history (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  expense_id uuid NOT NULL REFERENCES public.expenses(id) ON DELETE CASCADE,
  action text NOT NULL, user_name text, field text,
  old_value text, new_value text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.expense_history ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read expense_history" ON public.expense_history FOR SELECT USING (true);
CREATE POLICY "Public insert expense_history" ON public.expense_history FOR INSERT WITH CHECK (true);
DROP POLICY IF EXISTS "Public read receipts" ON storage.objects;
CREATE POLICY "Public read receipts" ON storage.objects FOR SELECT USING (bucket_id = 'receipts');
DROP POLICY IF EXISTS "Public upload receipts" ON storage.objects;
CREATE POLICY "Public upload receipts" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'receipts');
DROP POLICY IF EXISTS "Public update receipts" ON storage.objects;
CREATE POLICY "Public update receipts" ON storage.objects FOR UPDATE USING (bucket_id = 'receipts') WITH CHECK (bucket_id = 'receipts');
DROP POLICY IF EXISTS "Public delete receipts" ON storage.objects;
CREATE POLICY "Public delete receipts" ON storage.objects FOR DELETE USING (bucket_id = 'receipts');

-- ==== 20260216102859 ====
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS currency text DEFAULT 'PHP';
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS ai_confidence jsonb DEFAULT null;



-- ---------------------------------------------------------------
-- Migration: 20260707025244_1df4bf1b-5bc5-437f-866a-6050a509754d.sql
-- ---------------------------------------------------------------
-- resort_ops_units
CREATE TABLE IF NOT EXISTS public.resort_ops_units (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL, type text NOT NULL DEFAULT '',
  base_price numeric NOT NULL DEFAULT 0, capacity integer NOT NULL DEFAULT 2,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_units ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_units" ON public.resort_ops_units FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_units" ON public.resort_ops_units FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_units" ON public.resort_ops_units FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_units" ON public.resort_ops_units FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.resort_ops_guests (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  full_name text NOT NULL, email text, phone text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_guests ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_guests" ON public.resort_ops_guests FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_guests" ON public.resort_ops_guests FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_guests" ON public.resort_ops_guests FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_guests" ON public.resort_ops_guests FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.resort_ops_bookings (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  guest_id uuid REFERENCES public.resort_ops_guests(id),
  unit_id uuid REFERENCES public.resort_ops_units(id),
  platform text NOT NULL DEFAULT '',
  check_in date NOT NULL, check_out date NOT NULL,
  adults integer NOT NULL DEFAULT 1,
  room_rate numeric NOT NULL DEFAULT 0,
  addons_total numeric NOT NULL DEFAULT 0,
  paid_amount numeric NOT NULL DEFAULT 0,
  commission_applied numeric NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_bookings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_bookings" ON public.resort_ops_bookings FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_bookings" ON public.resort_ops_bookings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_bookings" ON public.resort_ops_bookings FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_bookings" ON public.resort_ops_bookings FOR DELETE USING (true);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'resort_ops_bookings') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.resort_ops_bookings';
  END IF;
END $kapwa$;

CREATE TABLE IF NOT EXISTS public.resort_ops_expenses (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL, category text NOT NULL DEFAULT '',
  amount numeric NOT NULL DEFAULT 0,
  expense_date date NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_expenses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_expenses" ON public.resort_ops_expenses FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_expenses" ON public.resort_ops_expenses FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_expenses" ON public.resort_ops_expenses FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_expenses" ON public.resort_ops_expenses FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.resort_ops_tasks (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  title text NOT NULL, description text DEFAULT '',
  category text NOT NULL DEFAULT '',
  due_date date NOT NULL,
  priority text NOT NULL DEFAULT 'medium',
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_tasks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_tasks" ON public.resort_ops_tasks FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_tasks" ON public.resort_ops_tasks FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_tasks" ON public.resort_ops_tasks FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_tasks" ON public.resort_ops_tasks FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.resort_ops_assets (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL, balance numeric NOT NULL DEFAULT 0,
  type text NOT NULL DEFAULT '',
  last_updated timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_assets ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_assets" ON public.resort_ops_assets FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_assets" ON public.resort_ops_assets FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_assets" ON public.resort_ops_assets FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_assets" ON public.resort_ops_assets FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.resort_ops_incoming_payments (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  source text NOT NULL, amount numeric NOT NULL DEFAULT 0,
  expected_date date NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.resort_ops_incoming_payments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR SELECT USING (true);
CREATE POLICY "Public insert resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete resort_ops_incoming_payments" ON public.resort_ops_incoming_payments FOR DELETE USING (true);

ALTER TABLE public.resort_ops_bookings ADD COLUMN IF NOT EXISTS sirvoy_booking_id integer, ADD COLUMN IF NOT EXISTS notes text DEFAULT '';
ALTER TABLE public.resort_ops_guests ADD COLUMN IF NOT EXISTS sirvoy_guest_ref text;
CREATE INDEX IF NOT EXISTS idx_bookings_sirvoy_id ON public.resort_ops_bookings(sirvoy_booking_id);

ALTER TABLE public.resort_ops_expenses
  ADD COLUMN IF NOT EXISTS notes text,
  ADD COLUMN IF NOT EXISTS image_url text,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.resort_ops_expenses FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.resort_ops_expenses
  ADD COLUMN IF NOT EXISTS supplier_tin text,
  ADD COLUMN IF NOT EXISTS vat_status text NOT NULL DEFAULT 'Non-VAT',
  ADD COLUMN IF NOT EXISTS invoice_number text,
  ADD COLUMN IF NOT EXISTS official_receipt_number text,
  ADD COLUMN IF NOT EXISTS description text,
  ADD COLUMN IF NOT EXISTS vatable_sale numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS vat_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS vat_exempt_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS zero_rated_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS withholding_tax numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS payment_method text,
  ADD COLUMN IF NOT EXISTS is_paid boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS project_unit text;

CREATE TABLE IF NOT EXISTS public.invoice_settings (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  thank_you_message text NOT NULL DEFAULT 'Thank you for dining with us!',
  business_hours text NOT NULL DEFAULT 'Open daily: 7AM - 10PM',
  footer_text text NOT NULL DEFAULT '',
  tin_number text NOT NULL DEFAULT '',
  service_charge_pct numeric NOT NULL DEFAULT 10,
  show_service_charge boolean NOT NULL DEFAULT true,
  show_payment_method boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.invoice_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read invoice_settings" ON public.invoice_settings FOR SELECT USING (true);
CREATE POLICY "Public insert invoice_settings" ON public.invoice_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update invoice_settings" ON public.invoice_settings FOR UPDATE USING (true) WITH CHECK (true);
CREATE TRIGGER update_invoice_settings_updated_at BEFORE UPDATE ON public.invoice_settings FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.employees
  ADD COLUMN rate_type text NOT NULL DEFAULT 'hourly',
  ADD COLUMN daily_rate numeric NOT NULL DEFAULT 0,
  ADD COLUMN monthly_rate numeric NOT NULL DEFAULT 0;
ALTER TABLE public.payroll_payments ADD COLUMN bonus_amount numeric NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS public.employee_bonuses (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  amount numeric NOT NULL DEFAULT 0,
  reason text NOT NULL DEFAULT '',
  bonus_month date,
  is_employee_of_month boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.employee_bonuses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read employee_bonuses" ON public.employee_bonuses FOR SELECT USING (true);
CREATE POLICY "Public insert employee_bonuses" ON public.employee_bonuses FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_bonuses" ON public.employee_bonuses FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_bonuses" ON public.employee_bonuses FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.payroll_settings (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  payday_type text NOT NULL DEFAULT 'weekly',
  payday_day_of_week integer NOT NULL DEFAULT 6,
  payday_days_interval integer NOT NULL DEFAULT 15,
  eom_bonus_amount numeric NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.payroll_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read payroll_settings" ON public.payroll_settings FOR SELECT USING (true);
CREATE POLICY "Public insert payroll_settings" ON public.payroll_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update payroll_settings" ON public.payroll_settings FOR UPDATE USING (true) WITH CHECK (true);
CREATE TRIGGER update_payroll_settings_updated_at BEFORE UPDATE ON public.payroll_settings FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
INSERT INTO public.payroll_settings (payday_type, payday_day_of_week, payday_days_interval, eom_bonus_amount) VALUES ('weekly', 6, 15, 0);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'employee_bonuses') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.employee_bonuses';
  END IF;
END $kapwa$;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'payroll_settings') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.payroll_settings';
  END IF;
END $kapwa$;

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS phone text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS messenger_link text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS password_hash text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS display_name text NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS public.employee_tasks (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  title text NOT NULL, description text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending',
  due_date timestamptz, completed_at timestamptz,
  created_by text NOT NULL DEFAULT 'admin',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.employee_tasks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read employee_tasks" ON public.employee_tasks FOR SELECT USING (true);
CREATE POLICY "Public insert employee_tasks" ON public.employee_tasks FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_tasks" ON public.employee_tasks FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_tasks" ON public.employee_tasks FOR DELETE USING (true);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'employee_tasks') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.employee_tasks';
  END IF;
END $kapwa$;
CREATE TRIGGER update_employee_tasks_updated_at BEFORE UPDATE ON public.employee_tasks FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.orders ADD COLUMN scheduled_for timestamptz DEFAULT NULL;

CREATE TABLE IF NOT EXISTS public.employee_permissions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  permission text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (employee_id, permission)
);
ALTER TABLE public.employee_permissions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read employee_permissions" ON public.employee_permissions FOR SELECT USING (true);
CREATE POLICY "Public insert employee_permissions" ON public.employee_permissions FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_permissions" ON public.employee_permissions FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_permissions" ON public.employee_permissions FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.guest_documents (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  guest_id uuid REFERENCES public.resort_ops_guests(id) ON DELETE CASCADE,
  document_type text NOT NULL DEFAULT 'passport',
  image_url text NOT NULL,
  notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_documents ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_documents" ON public.guest_documents FOR SELECT USING (true);
CREATE POLICY "Public insert guest_documents" ON public.guest_documents FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_documents" ON public.guest_documents FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_documents" ON public.guest_documents FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.guest_notes (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  booking_id uuid REFERENCES public.resort_ops_bookings(id) ON DELETE SET NULL,
  unit_name text NOT NULL DEFAULT '',
  note_type text NOT NULL DEFAULT 'general',
  content text NOT NULL DEFAULT '',
  created_by text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_notes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_notes" ON public.guest_notes FOR SELECT USING (true);
CREATE POLICY "Public insert guest_notes" ON public.guest_notes FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_notes" ON public.guest_notes FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_notes" ON public.guest_notes FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.guest_tours (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  booking_id uuid REFERENCES public.resort_ops_bookings(id) ON DELETE SET NULL,
  tour_name text NOT NULL DEFAULT '',
  tour_date date NOT NULL DEFAULT CURRENT_DATE,
  pax integer NOT NULL DEFAULT 1,
  price numeric NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'booked',
  notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_tours ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_tours" ON public.guest_tours FOR SELECT USING (true);
CREATE POLICY "Public insert guest_tours" ON public.guest_tours FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_tours" ON public.guest_tours FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_tours" ON public.guest_tours FOR DELETE USING (true);
DROP POLICY IF EXISTS "Public insert guest-documents" ON storage.objects;
CREATE POLICY "Public insert guest-documents" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'guest-documents');
DROP POLICY IF EXISTS "Public delete guest-documents" ON storage.objects;
CREATE POLICY "Public delete guest-documents" ON storage.objects FOR DELETE USING (bucket_id = 'guest-documents');

ALTER TABLE public.employees ADD COLUMN preferred_contact_method text NOT NULL DEFAULT 'messenger';

CREATE TABLE IF NOT EXISTS public.app_options (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  category text NOT NULL, label text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.app_options ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read app_options" ON public.app_options FOR SELECT USING (true);
CREATE POLICY "Public insert app_options" ON public.app_options FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update app_options" ON public.app_options FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete app_options" ON public.app_options FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.guest_vibe_records (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  unit_name text NOT NULL DEFAULT '',
  checkin_date date NOT NULL DEFAULT CURRENT_DATE,
  guest_name text NOT NULL DEFAULT '',
  nationality text NOT NULL DEFAULT '',
  age_range text[] NOT NULL DEFAULT '{}',
  travel_composition text[] NOT NULL DEFAULT '{}',
  arrival_energy text[] NOT NULL DEFAULT '{}',
  communication_style text[] NOT NULL DEFAULT '{}',
  personality_type text[] NOT NULL DEFAULT '{}',
  mood_state text[] NOT NULL DEFAULT '{}',
  special_context text[] NOT NULL DEFAULT '{}',
  early_signals text[] NOT NULL DEFAULT '{}',
  gut_feeling text[] NOT NULL DEFAULT '{}',
  review_risk_level text[] NOT NULL DEFAULT '{}',
  staff_notes text NOT NULL DEFAULT '',
  food_allergies text NOT NULL DEFAULT '',
  medical_conditions text NOT NULL DEFAULT '',
  personal_preferences text NOT NULL DEFAULT '',
  checked_out boolean NOT NULL DEFAULT false,
  checkout_date date,
  checkout_outcome text NOT NULL DEFAULT '',
  review_status text NOT NULL DEFAULT '',
  checkout_notes text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_vibe_records ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_vibe_records" ON public.guest_vibe_records FOR SELECT USING (true);
CREATE POLICY "Public insert guest_vibe_records" ON public.guest_vibe_records FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_vibe_records" ON public.guest_vibe_records FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_vibe_records" ON public.guest_vibe_records FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.vibe_updates (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  vibe_record_id uuid NOT NULL REFERENCES public.guest_vibe_records(id) ON DELETE CASCADE,
  updated_fields jsonb NOT NULL DEFAULT '{}',
  updated_by text NOT NULL DEFAULT 'staff',
  notes text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.vibe_updates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read vibe_updates" ON public.vibe_updates FOR SELECT USING (true);
CREATE POLICY "Public insert vibe_updates" ON public.vibe_updates FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update vibe_updates" ON public.vibe_updates FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete vibe_updates" ON public.vibe_updates FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.interventions (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  vibe_record_id uuid NOT NULL REFERENCES public.guest_vibe_records(id) ON DELETE CASCADE,
  note text NOT NULL DEFAULT '',
  created_by text NOT NULL DEFAULT 'staff',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.interventions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read interventions" ON public.interventions FOR SELECT USING (true);
CREATE POLICY "Public insert interventions" ON public.interventions FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update interventions" ON public.interventions FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete interventions" ON public.interventions FOR DELETE USING (true);

INSERT INTO public.resort_ops_units (name, type, capacity)
SELECT u.unit_name, 'room', 2 FROM public.units u
WHERE u.active = true
  AND NOT EXISTS (SELECT 1 FROM public.resort_ops_units rou WHERE lower(trim(rou.name)) = lower(trim(u.unit_name)));
CREATE UNIQUE INDEX IF NOT EXISTS idx_resort_ops_units_name_unique ON public.resort_ops_units (lower(trim(name)));

ALTER TABLE public.guest_documents ADD COLUMN IF NOT EXISTS unit_name text NOT NULL DEFAULT '', ALTER COLUMN guest_id DROP NOT NULL;
ALTER TABLE public.guest_tours
  ADD COLUMN IF NOT EXISTS unit_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS provider text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS pickup_time text NOT NULL DEFAULT '';
ALTER TABLE public.resort_ops_bookings
  ADD COLUMN IF NOT EXISTS children integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS special_requests text NOT NULL DEFAULT '';
ALTER TABLE public.employees ADD COLUMN whatsapp_number TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS public.audit_log (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid,
  employee_name text NOT NULL DEFAULT '',
  action text NOT NULL DEFAULT '',
  table_name text NOT NULL DEFAULT '',
  record_id text NOT NULL DEFAULT '',
  details text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read audit_log" ON public.audit_log FOR SELECT USING (true);
CREATE POLICY "Public insert audit_log" ON public.audit_log FOR INSERT WITH CHECK (true);

CREATE TABLE IF NOT EXISTS public.time_entries (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  entry_date date NOT NULL DEFAULT CURRENT_DATE,
  clock_in timestamptz NOT NULL DEFAULT now(),
  clock_out timestamptz,
  is_paid boolean NOT NULL DEFAULT false,
  paid_amount numeric, paid_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.time_entries DISABLE ROW LEVEL SECURITY;

CREATE TABLE IF NOT EXISTS public.weekly_schedules (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  employee_id uuid NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  schedule_date date NOT NULL,
  time_in time NOT NULL, time_out time NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.weekly_schedules DISABLE ROW LEVEL SECURITY;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'weekly_schedules') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.weekly_schedules';
  END IF;
END $kapwa$;
CREATE TRIGGER update_time_entries_updated_at BEFORE UPDATE ON public.time_entries FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER update_weekly_schedules_updated_at BEFORE UPDATE ON public.weekly_schedules FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TABLE IF NOT EXISTS public.room_types (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.room_types ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read room_types" ON public.room_types FOR SELECT USING (true);
CREATE POLICY "Public insert room_types" ON public.room_types FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update room_types" ON public.room_types FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete room_types" ON public.room_types FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.housekeeping_checklists (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  room_type_id uuid NOT NULL REFERENCES public.room_types(id) ON DELETE CASCADE,
  item_label text NOT NULL,
  is_required boolean NOT NULL DEFAULT true,
  count_expected integer,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.housekeeping_checklists ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read housekeeping_checklists" ON public.housekeeping_checklists FOR SELECT USING (true);
CREATE POLICY "Public insert housekeeping_checklists" ON public.housekeeping_checklists FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update housekeeping_checklists" ON public.housekeeping_checklists FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete housekeeping_checklists" ON public.housekeeping_checklists FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.cleaning_packages (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  room_type_id uuid NOT NULL REFERENCES public.room_types(id) ON DELETE CASCADE,
  name text NOT NULL DEFAULT 'Standard Clean',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.cleaning_packages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read cleaning_packages" ON public.cleaning_packages FOR SELECT USING (true);
CREATE POLICY "Public insert cleaning_packages" ON public.cleaning_packages FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update cleaning_packages" ON public.cleaning_packages FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete cleaning_packages" ON public.cleaning_packages FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.cleaning_package_items (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  package_id uuid NOT NULL REFERENCES public.cleaning_packages(id) ON DELETE CASCADE,
  ingredient_id uuid NOT NULL REFERENCES public.ingredients(id) ON DELETE CASCADE,
  default_quantity numeric NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.cleaning_package_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read cleaning_package_items" ON public.cleaning_package_items FOR SELECT USING (true);
CREATE POLICY "Public insert cleaning_package_items" ON public.cleaning_package_items FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update cleaning_package_items" ON public.cleaning_package_items FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete cleaning_package_items" ON public.cleaning_package_items FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.housekeeping_orders (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  unit_name text NOT NULL DEFAULT '',
  room_type_id uuid REFERENCES public.room_types(id),
  status text NOT NULL DEFAULT 'pending_inspection',
  assigned_to uuid REFERENCES public.employees(id),
  inspection_data jsonb DEFAULT '[]'::jsonb,
  damage_notes text NOT NULL DEFAULT '',
  cleaning_notes text NOT NULL DEFAULT '',
  supplies_used jsonb DEFAULT '[]'::jsonb,
  inspection_completed_at timestamptz,
  cleaning_completed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.housekeeping_orders ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read housekeeping_orders" ON public.housekeeping_orders FOR SELECT USING (true);
CREATE POLICY "Public insert housekeeping_orders" ON public.housekeeping_orders FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update housekeeping_orders" ON public.housekeeping_orders FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete housekeeping_orders" ON public.housekeeping_orders FOR DELETE USING (true);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'housekeeping_orders') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.housekeeping_orders';
  END IF;
END $kapwa$;
ALTER TABLE public.units ADD COLUMN room_type_id uuid REFERENCES public.room_types(id);
ALTER TABLE public.units ADD COLUMN status text NOT NULL DEFAULT 'ready';

ALTER TABLE public.menu_items ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';
ALTER TABLE public.menu_categories ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';

CREATE TABLE IF NOT EXISTS public.devices (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  device_name TEXT NOT NULL, device_id TEXT UNIQUE NOT NULL,
  department TEXT NOT NULL DEFAULT 'kitchen',
  is_active BOOLEAN NOT NULL DEFAULT true,
  last_login_at TIMESTAMPTZ, last_login_employee_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read devices" ON public.devices FOR SELECT USING (true);
CREATE POLICY "Public insert devices" ON public.devices FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update devices" ON public.devices FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete devices" ON public.devices FOR DELETE USING (true);

ALTER TABLE public.orders
  ADD COLUMN kitchen_status TEXT NOT NULL DEFAULT 'pending',
  ADD COLUMN bar_status TEXT NOT NULL DEFAULT 'pending';

CREATE TABLE IF NOT EXISTS public.billing_config (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  enable_tax BOOLEAN NOT NULL DEFAULT true,
  tax_name TEXT NOT NULL DEFAULT 'VAT',
  tax_rate NUMERIC(5,2) NOT NULL DEFAULT 12,
  enable_service_charge BOOLEAN NOT NULL DEFAULT true,
  service_charge_name TEXT NOT NULL DEFAULT 'Service Charge',
  service_charge_rate NUMERIC(5,2) NOT NULL DEFAULT 10,
  enable_city_tax BOOLEAN NOT NULL DEFAULT false,
  city_tax_name TEXT NOT NULL DEFAULT '',
  city_tax_rate NUMERIC(5,2) NOT NULL DEFAULT 0,
  allow_room_charging BOOLEAN NOT NULL DEFAULT true,
  require_deposit BOOLEAN NOT NULL DEFAULT false,
  require_signature_above NUMERIC NOT NULL DEFAULT 5000,
  notify_charges_above NUMERIC NOT NULL DEFAULT 10000,
  default_payment_method TEXT NOT NULL DEFAULT 'Charge to Room',
  show_staff_on_receipt BOOLEAN NOT NULL DEFAULT true,
  show_itemized_taxes BOOLEAN NOT NULL DEFAULT true,
  show_payment_on_receipt BOOLEAN NOT NULL DEFAULT true,
  show_room_on_receipt BOOLEAN NOT NULL DEFAULT false,
  receipt_header TEXT NOT NULL DEFAULT '',
  receipt_footer TEXT NOT NULL DEFAULT 'Thank you! Please come again',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.billing_config ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read billing_config" ON public.billing_config FOR SELECT USING (true);
CREATE POLICY "Public insert billing_config" ON public.billing_config FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update billing_config" ON public.billing_config FOR UPDATE USING (true) WITH CHECK (true);
CREATE TRIGGER update_billing_config_updated_at BEFORE UPDATE ON public.billing_config FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
INSERT INTO public.billing_config (id) VALUES (gen_random_uuid());

CREATE TABLE IF NOT EXISTS public.payment_methods (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT true,
  requires_approval BOOLEAN NOT NULL DEFAULT false,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.payment_methods ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read payment_methods" ON public.payment_methods FOR SELECT USING (true);
CREATE POLICY "Public insert payment_methods" ON public.payment_methods FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update payment_methods" ON public.payment_methods FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete payment_methods" ON public.payment_methods FOR DELETE USING (true);
INSERT INTO public.payment_methods (name, sort_order) VALUES
  ('Cash', 1), ('Credit Card', 2), ('Debit Card', 3),
  ('Charge to Room', 4), ('Complimentary', 5),
  ('Bank Transfer', 6), ('Foreign Currency', 7);

CREATE TABLE IF NOT EXISTS public.room_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  unit_id UUID REFERENCES public.units(id),
  unit_name TEXT NOT NULL DEFAULT '',
  guest_name TEXT DEFAULT '',
  booking_id UUID REFERENCES public.resort_ops_bookings(id),
  transaction_type TEXT NOT NULL DEFAULT 'room_charge',
  order_id UUID REFERENCES public.orders(id),
  amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  tax_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  service_charge_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  total_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
  payment_method TEXT NOT NULL DEFAULT '',
  staff_name TEXT NOT NULL DEFAULT '',
  notes TEXT DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.room_transactions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read room_transactions" ON public.room_transactions FOR SELECT USING (true);
CREATE POLICY "Public insert room_transactions" ON public.room_transactions FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update room_transactions" ON public.room_transactions FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete room_transactions" ON public.room_transactions FOR DELETE USING (true);

ALTER TABLE public.orders ADD COLUMN guest_name TEXT NOT NULL DEFAULT '';
ALTER TABLE public.orders ADD COLUMN room_id UUID REFERENCES public.units(id);
ALTER TABLE public.orders ADD COLUMN tax_details JSONB NOT NULL DEFAULT '{}';
ALTER TABLE public.orders ADD COLUMN staff_name TEXT NOT NULL DEFAULT '';

DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'audit_log') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.audit_log';
  END IF;
END $kapwa$;

ALTER TABLE public.resort_ops_bookings ADD COLUMN room_password TEXT, ADD COLUMN password_expires_at TIMESTAMPTZ;
CREATE INDEX idx_bookings_room_password ON public.resort_ops_bookings(room_password) WHERE room_password IS NOT NULL;

ALTER TABLE public.ingredients ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';
ALTER TABLE public.inventory_logs ADD COLUMN department TEXT NOT NULL DEFAULT 'kitchen';

ALTER TABLE public.housekeeping_orders
  ADD COLUMN accepted_by UUID REFERENCES public.employees(id),
  ADD COLUMN accepted_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN accepted_at TIMESTAMPTZ,
  ADD COLUMN completed_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN priority TEXT NOT NULL DEFAULT 'normal',
  ADD COLUMN inspection_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN cleaning_by_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN time_to_complete_minutes INTEGER;

CREATE TABLE IF NOT EXISTS public.request_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL, icon text NOT NULL DEFAULT '📋',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.request_categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read request_categories" ON public.request_categories FOR SELECT USING (true);
CREATE POLICY "Public insert request_categories" ON public.request_categories FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update request_categories" ON public.request_categories FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete request_categories" ON public.request_categories FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.guest_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid REFERENCES public.resort_ops_bookings(id),
  room_id uuid REFERENCES public.units(id),
  guest_name text NOT NULL DEFAULT '',
  request_type text NOT NULL DEFAULT '',
  details text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_requests ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_requests" ON public.guest_requests FOR SELECT USING (true);
CREATE POLICY "Public insert guest_requests" ON public.guest_requests FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_requests" ON public.guest_requests FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_requests" ON public.guest_requests FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.review_settings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_name text NOT NULL,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.review_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read review_settings" ON public.review_settings FOR SELECT USING (true);
CREATE POLICY "Public insert review_settings" ON public.review_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update review_settings" ON public.review_settings FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete review_settings" ON public.review_settings FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.guest_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid REFERENCES public.resort_ops_bookings(id),
  room_id uuid REFERENCES public.units(id),
  guest_name text NOT NULL DEFAULT '',
  ratings jsonb NOT NULL DEFAULT '{}',
  comments text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_reviews ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest_reviews" ON public.guest_reviews FOR SELECT USING (true);
CREATE POLICY "Public insert guest_reviews" ON public.guest_reviews FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update guest_reviews" ON public.guest_reviews FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest_reviews" ON public.guest_reviews FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.tours_config (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL, description text NOT NULL DEFAULT '',
  price numeric NOT NULL DEFAULT 0,
  duration text NOT NULL DEFAULT '',
  schedule text NOT NULL DEFAULT '',
  max_pax integer NOT NULL DEFAULT 10,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tours_config ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read tours_config" ON public.tours_config FOR SELECT USING (true);
CREATE POLICY "Public insert tours_config" ON public.tours_config FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update tours_config" ON public.tours_config FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tours_config" ON public.tours_config FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.tour_bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid REFERENCES public.resort_ops_bookings(id),
  guest_name text NOT NULL DEFAULT '',
  tour_name text NOT NULL DEFAULT '',
  tour_date date NOT NULL DEFAULT CURRENT_DATE,
  pax integer NOT NULL DEFAULT 1,
  price numeric NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'confirmed',
  room_id uuid REFERENCES public.units(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tour_bookings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read tour_bookings" ON public.tour_bookings FOR SELECT USING (true);
CREATE POLICY "Public insert tour_bookings" ON public.tour_bookings FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update tour_bookings" ON public.tour_bookings FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete tour_bookings" ON public.tour_bookings FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.transport_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  type text NOT NULL, price numeric NOT NULL DEFAULT 0,
  description text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.transport_rates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read transport_rates" ON public.transport_rates FOR SELECT USING (true);
CREATE POLICY "Public insert transport_rates" ON public.transport_rates FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update transport_rates" ON public.transport_rates FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete transport_rates" ON public.transport_rates FOR DELETE USING (true);

CREATE TABLE IF NOT EXISTS public.rental_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_type text NOT NULL DEFAULT 'Scooter',
  rate_name text NOT NULL,
  price numeric NOT NULL DEFAULT 0,
  description text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.rental_rates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read rental_rates" ON public.rental_rates FOR SELECT USING (true);
CREATE POLICY "Public insert rental_rates" ON public.rental_rates FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update rental_rates" ON public.rental_rates FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete rental_rates" ON public.rental_rates FOR DELETE USING (true);

ALTER TABLE public.resort_ops_bookings
  ADD COLUMN IF NOT EXISTS last_guest_login timestamptz,
  ADD COLUMN IF NOT EXISTS guest_login_count integer NOT NULL DEFAULT 0;

INSERT INTO public.request_categories (name, icon, sort_order) VALUES
  ('Housekeeping', '🧹', 1), ('Maintenance', '🔧', 2),
  ('Towels & Linens', '🛁', 3), ('Room Service', '🍽️', 4),
  ('Other', '📋', 5);
INSERT INTO public.review_settings (category_name, sort_order) VALUES
  ('Cleanliness', 1), ('Staff Friendliness', 2), ('Food & Drinks', 3),
  ('Location', 4), ('Value for Money', 5), ('Overall Experience', 6);

ALTER TABLE public.transport_rates ADD COLUMN IF NOT EXISTS origin text NOT NULL DEFAULT 'San Vicente';
ALTER TABLE public.transport_rates ADD COLUMN IF NOT EXISTS destination text NOT NULL DEFAULT '';
UPDATE public.transport_rates SET destination = type WHERE destination = '';

ALTER TABLE public.guest_tours ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';
ALTER TABLE public.guest_requests ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';
ALTER TABLE public.guest_reviews ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';
ALTER TABLE public.tour_bookings ADD COLUMN IF NOT EXISTS confirmed_by text NOT NULL DEFAULT '';
ALTER TABLE public.tour_bookings ADD COLUMN IF NOT EXISTS notes text NOT NULL DEFAULT '';
ALTER TABLE public.tour_bookings ADD COLUMN IF NOT EXISTS pickup_time text NOT NULL DEFAULT '';

DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'guest_tours') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.guest_tours';
  END IF;
END $kapwa$;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'guest_requests') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.guest_requests';
  END IF;
END $kapwa$;
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'room_transactions') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.room_transactions';
  END IF;
END $kapwa$;

CREATE TABLE IF NOT EXISTS public.staff_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  permissions text[] NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.staff_roles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read staff_roles" ON public.staff_roles FOR SELECT USING (true);
CREATE POLICY "Public insert staff_roles" ON public.staff_roles FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update staff_roles" ON public.staff_roles FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete staff_roles" ON public.staff_roles FOR DELETE USING (true);

ALTER TABLE public.room_types ADD COLUMN base_rate numeric NOT NULL DEFAULT 0;
ALTER TABLE public.employee_tasks ADD COLUMN IF NOT EXISTS completion_meta jsonb DEFAULT '{}'::jsonb;
ALTER TABLE public.employee_tasks ADD COLUMN IF NOT EXISTS archived_at timestamptz DEFAULT NULL;

CREATE TABLE IF NOT EXISTS public.task_comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL,
  author_name text NOT NULL DEFAULT '',
  content text NOT NULL DEFAULT '',
  image_url text, link_url text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.task_comments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read task_comments" ON public.task_comments FOR SELECT USING (true);
CREATE POLICY "Public insert task_comments" ON public.task_comments FOR INSERT WITH CHECK (true);
CREATE POLICY "Public delete task_comments" ON public.task_comments FOR DELETE USING (true);
CREATE POLICY "Public update task_comments" ON public.task_comments FOR UPDATE USING (true) WITH CHECK (true);

CREATE OR REPLACE FUNCTION public.decrement_stock(p_ingredient_id uuid, p_amount numeric)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public
AS $$
  UPDATE public.ingredients SET current_stock = GREATEST(0, current_stock - p_amount) WHERE id = p_ingredient_id;
$$;

ALTER TABLE public.resort_ops_bookings ADD COLUMN IF NOT EXISTS bill_agreed_at timestamptz DEFAULT NULL;

CREATE TABLE IF NOT EXISTS public.bill_disputes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL,
  room_id uuid, unit_name text NOT NULL DEFAULT '',
  guest_name text NOT NULL DEFAULT '',
  guest_message text NOT NULL DEFAULT '',
  staff_response text NOT NULL DEFAULT '',
  responded_by text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'open',
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);
ALTER TABLE public.bill_disputes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read bill_disputes" ON public.bill_disputes FOR SELECT TO public USING (true);
CREATE POLICY "Public insert bill_disputes" ON public.bill_disputes FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Public update bill_disputes" ON public.bill_disputes FOR UPDATE TO public USING (true) WITH CHECK (true);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'bill_disputes') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.bill_disputes';
  END IF;
END $kapwa$;

ALTER TABLE public.guest_notes DROP CONSTRAINT guest_notes_booking_id_fkey;
ALTER TABLE public.guest_notes ADD CONSTRAINT guest_notes_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;
ALTER TABLE public.guest_tours DROP CONSTRAINT guest_tours_booking_id_fkey;
ALTER TABLE public.guest_tours ADD CONSTRAINT guest_tours_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;
ALTER TABLE public.room_transactions DROP CONSTRAINT room_transactions_booking_id_fkey;
ALTER TABLE public.room_transactions ADD CONSTRAINT room_transactions_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;
ALTER TABLE public.guest_requests DROP CONSTRAINT guest_requests_booking_id_fkey;
ALTER TABLE public.guest_requests ADD CONSTRAINT guest_requests_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;
ALTER TABLE public.guest_reviews DROP CONSTRAINT guest_reviews_booking_id_fkey;
ALTER TABLE public.guest_reviews ADD CONSTRAINT guest_reviews_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;
ALTER TABLE public.tour_bookings DROP CONSTRAINT tour_bookings_booking_id_fkey;
ALTER TABLE public.tour_bookings ADD CONSTRAINT tour_bookings_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;
ALTER TABLE public.bill_disputes DROP CONSTRAINT IF EXISTS bill_disputes_booking_id_fkey;
ALTER TABLE public.bill_disputes ADD CONSTRAINT bill_disputes_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.resort_ops_bookings(id) ON DELETE CASCADE;

ALTER TABLE public.resort_ops_bookings
  ADD COLUMN IF NOT EXISTS source text DEFAULT 'walkin',
  ADD COLUMN IF NOT EXISTS external_reservation_id text NULL,
  ADD COLUMN IF NOT EXISTS last_synced_at timestamptz NULL,
  ADD COLUMN IF NOT EXISTS external_data jsonb NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_bookings_external_res_id ON public.resort_ops_bookings (external_reservation_id) WHERE external_reservation_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.webhook_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id text NOT NULL, event_type text NOT NULL,
  source text NOT NULL DEFAULT 'unknown',
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'pending',
  retry_count int NOT NULL DEFAULT 0,
  error_message text NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz NULL
);
CREATE INDEX IF NOT EXISTS idx_webhook_events_status ON public.webhook_events (status);
CREATE UNIQUE INDEX IF NOT EXISTS idx_webhook_events_event_id ON public.webhook_events (event_id);
ALTER TABLE public.webhook_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read webhook_events" ON public.webhook_events FOR SELECT TO public USING (true);
CREATE POLICY "Public insert webhook_events" ON public.webhook_events FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Public update webhook_events" ON public.webhook_events FOR UPDATE TO public USING (true) WITH CHECK (true);
CREATE POLICY "Public delete webhook_events" ON public.webhook_events FOR DELETE TO public USING (true);

CREATE TABLE IF NOT EXISTS public.employee_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  role_key TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(employee_id, role_key)
);
ALTER TABLE public.employee_roles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read employee_roles" ON public.employee_roles FOR SELECT USING (true);
CREATE POLICY "Public insert employee_roles" ON public.employee_roles FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update employee_roles" ON public.employee_roles FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete employee_roles" ON public.employee_roles FOR DELETE USING (true);

CREATE INDEX IF NOT EXISTS idx_resort_ops_bookings_dates ON public.resort_ops_bookings(check_in, check_out);
CREATE INDEX IF NOT EXISTS idx_resort_ops_bookings_unit_id ON public.resort_ops_bookings(unit_id);
DO $kapwa$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'payroll_payments') THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.payroll_payments';
  END IF;
END $kapwa$;

ALTER TABLE public.resort_ops_bookings
  ADD COLUMN IF NOT EXISTS checked_in_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS checked_out_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS public.it_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL DEFAULT '',
  urls jsonb NOT NULL DEFAULT '[]'::jsonb,
  comments text NOT NULL DEFAULT '',
  category text NOT NULL DEFAULT 'general',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.it_notes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read it_notes" ON public.it_notes FOR SELECT TO public USING (true);
CREATE POLICY "Public insert it_notes" ON public.it_notes FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Public update it_notes" ON public.it_notes FOR UPDATE TO public USING (true) WITH CHECK (true);
CREATE POLICY "Public delete it_notes" ON public.it_notes FOR DELETE TO public USING (true);

ALTER TABLE public.settings
  ADD COLUMN IF NOT EXISTS bot_enabled BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS bot_provider TEXT NOT NULL DEFAULT 'ollama',
  ADD COLUMN IF NOT EXISTS bot_base_url TEXT NOT NULL DEFAULT 'http://127.0.0.1:11434',
  ADD COLUMN IF NOT EXISTS bot_model TEXT NOT NULL DEFAULT 'qwen2.5:3b',
  ADD COLUMN IF NOT EXISTS bot_temperature NUMERIC(3,2) NOT NULL DEFAULT 0.20,
  ADD COLUMN IF NOT EXISTS bot_max_tokens INTEGER NOT NULL DEFAULT 180;

CREATE TABLE IF NOT EXISTS public.guest_faq_memory (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  question TEXT NOT NULL,
  keywords TEXT NOT NULL DEFAULT '',
  answer TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.guest_faq_memory ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read guest FAQ memory" ON public.guest_faq_memory FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public insert guest FAQ memory" ON public.guest_faq_memory FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Public update guest FAQ memory" ON public.guest_faq_memory FOR UPDATE TO anon, authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Public delete guest FAQ memory" ON public.guest_faq_memory FOR DELETE TO anon, authenticated USING (true);

CREATE OR REPLACE FUNCTION public.update_guest_faq_memory_updated_at()
RETURNS TRIGGER AS $$ BEGIN NEW.updated_at = now(); RETURN NEW; END; $$
LANGUAGE plpgsql SET search_path = public;
CREATE TRIGGER update_guest_faq_memory_updated_at BEFORE UPDATE ON public.guest_faq_memory FOR EACH ROW EXECUTE FUNCTION public.update_guest_faq_memory_updated_at();

-- Targeted GRANTs for frontend-reachable tables
DO $$
DECLARE t text;
BEGIN
  FOR t IN SELECT unnest(ARRAY[
    'app_options','audit_log','bill_disputes','billing_config',
    'cleaning_package_items','cleaning_packages','devices',
    'employee_bonuses','employee_permissions','employee_roles','employee_shifts',
    'employee_tasks','employees','expenses','expense_history',
    'guest_documents','guest_faq_memory','guest_notes','guest_requests',
    'guest_reviews','guest_tours','guest_vibe_records',
    'housekeeping_checklists','housekeeping_orders','ingredients',
    'interventions','inventory_logs','invoice_settings','it_notes',
    'menu_categories','menu_items','order_types','orders','payment_methods',
    'payroll_payments','payroll_settings','recipe_ingredients','rental_rates',
    'request_categories','resort_ops_assets','resort_ops_bookings',
    'resort_ops_expenses','resort_ops_guests','resort_ops_incoming_payments',
    'resort_ops_tasks','resort_ops_units','resort_profile','resort_tables',
    'review_settings','room_transactions','room_types','settings',
    'staff_roles','tabs','task_comments','time_entries','tour_bookings',
    'tours_config','transport_rates','units','vibe_updates','webhook_events',
    'weekly_schedules'
  ]) LOOP
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO anon, authenticated', t);
    EXECUTE format('GRANT ALL ON public.%I TO service_role', t);
  END LOOP;
END $$;


-- ---------------------------------------------------------------
-- Migration: 20260707025328_44736af3-837a-4e51-b651-e626946417e4.sql
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.dining_reservations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  guest_name text NOT NULL DEFAULT '',
  contact text NOT NULL DEFAULT '',
  reservation_date date NOT NULL DEFAULT CURRENT_DATE,
  reservation_time text NOT NULL DEFAULT '',
  pax integer NOT NULL DEFAULT 1,
  table_name text NOT NULL DEFAULT '',
  location_type text NOT NULL DEFAULT 'DineIn',
  location_detail text NOT NULL DEFAULT '',
  notes text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'confirmed',
  items jsonb NOT NULL DEFAULT '[]'::jsonb,
  created_by text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.dining_reservations TO anon, authenticated;
GRANT ALL ON public.dining_reservations TO service_role;
ALTER TABLE public.dining_reservations ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read dining_reservations" ON public.dining_reservations FOR SELECT USING (true);
CREATE POLICY "Public insert dining_reservations" ON public.dining_reservations FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update dining_reservations" ON public.dining_reservations FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete dining_reservations" ON public.dining_reservations FOR DELETE USING (true);
CREATE TRIGGER update_dining_reservations_updated_at BEFORE UPDATE ON public.dining_reservations FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS ready_for_billing boolean NOT NULL DEFAULT false;


-- ---------------------------------------------------------------
-- Migration: 20260707025356_f3fb66c6-f608-4b31-9720-9daf6a5ce138.sql
-- ---------------------------------------------------------------
ALTER TABLE public.dining_reservations
  ADD COLUMN IF NOT EXISTS occasion text,
  ADD COLUMN IF NOT EXISTS contact_number text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS reservation_type text NOT NULL DEFAULT 'walk-in',
  ADD COLUMN IF NOT EXISTS pre_orders jsonb;


-- ---------------------------------------------------------------
-- Migration: 20260707035810_fb9757dd-9d95-4b30-be47-1e58ae166eda.sql
-- ---------------------------------------------------------------

-- ============================================================================
-- Phase 2 crown-jewel RLS + guest_faq_memory/settings lockdown
-- Scope: employees, employee_permissions, payroll_payments, employee_bonuses,
--        audit_log, guest_faq_memory, settings
-- ============================================================================

-- ── Claim helpers (read staff JWT claims minted by employee-auth) ───────────
CREATE OR REPLACE FUNCTION public.jwt_permissions()
RETURNS jsonb LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(auth.jwt() -> 'permissions', '[]'::jsonb);
$$;

CREATE OR REPLACE FUNCTION public.is_staff()
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(NULLIF(auth.jwt() ->> 'employee_id', ''), NULL) IS NOT NULL;
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(public.jwt_permissions() ? 'admin', false);
$$;

CREATE OR REPLACE FUNCTION public.has_permission(section text)
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(
    public.jwt_permissions() ? 'admin'
    OR public.jwt_permissions() ? section
    OR public.jwt_permissions() ? (section || ':view')
    OR public.jwt_permissions() ? (section || ':edit')
    OR public.jwt_permissions() ? (section || ':manage'),
    false
  );
$$;

-- Restrict EXECUTE on the claim helpers so they're callable from RLS only
REVOKE EXECUTE ON FUNCTION public.jwt_permissions()           FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.is_staff()                  FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.is_admin()                  FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.has_permission(text)        FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.jwt_permissions()           TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_staff()                  TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_admin()                  TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.has_permission(text)        TO authenticated, service_role;

-- ── employees ───────────────────────────────────────────────────────────────
DROP POLICY IF EXISTS "Public read employees"   ON public.employees;
DROP POLICY IF EXISTS "Public insert employees" ON public.employees;
DROP POLICY IF EXISTS "Public update employees" ON public.employees;
DROP POLICY IF EXISTS "Public delete employees" ON public.employees;
CREATE POLICY "Staff read employees"   ON public.employees FOR SELECT TO authenticated USING (public.is_staff());
CREATE POLICY "Admin insert employees" ON public.employees FOR INSERT TO authenticated WITH CHECK (public.is_admin());
CREATE POLICY "Admin update employees" ON public.employees FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "Admin delete employees" ON public.employees FOR DELETE TO authenticated USING (public.is_admin());

-- ── employee_permissions ────────────────────────────────────────────────────
DROP POLICY IF EXISTS "Public read employee_permissions"   ON public.employee_permissions;
DROP POLICY IF EXISTS "Public insert employee_permissions" ON public.employee_permissions;
DROP POLICY IF EXISTS "Public update employee_permissions" ON public.employee_permissions;
DROP POLICY IF EXISTS "Public delete employee_permissions" ON public.employee_permissions;
CREATE POLICY "Staff read employee_permissions"   ON public.employee_permissions FOR SELECT TO authenticated USING (public.is_staff());
CREATE POLICY "Admin insert employee_permissions" ON public.employee_permissions FOR INSERT TO authenticated WITH CHECK (public.is_admin());
CREATE POLICY "Admin update employee_permissions" ON public.employee_permissions FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "Admin delete employee_permissions" ON public.employee_permissions FOR DELETE TO authenticated USING (public.is_admin());

-- ── payroll_payments ────────────────────────────────────────────────────────
DROP POLICY IF EXISTS "Public read payroll_payments"   ON public.payroll_payments;
DROP POLICY IF EXISTS "Public insert payroll_payments" ON public.payroll_payments;
DROP POLICY IF EXISTS "Public update payroll_payments" ON public.payroll_payments;
DROP POLICY IF EXISTS "Public delete payroll_payments" ON public.payroll_payments;
CREATE POLICY "Payroll read payroll_payments"   ON public.payroll_payments FOR SELECT TO authenticated USING (public.has_permission('payroll'));
CREATE POLICY "Payroll insert payroll_payments" ON public.payroll_payments FOR INSERT TO authenticated WITH CHECK (public.has_permission('payroll'));
CREATE POLICY "Payroll update payroll_payments" ON public.payroll_payments FOR UPDATE TO authenticated USING (public.has_permission('payroll')) WITH CHECK (public.has_permission('payroll'));
CREATE POLICY "Payroll delete payroll_payments" ON public.payroll_payments FOR DELETE TO authenticated USING (public.has_permission('payroll'));

-- ── employee_bonuses ────────────────────────────────────────────────────────
DROP POLICY IF EXISTS "Public read employee_bonuses"   ON public.employee_bonuses;
DROP POLICY IF EXISTS "Public insert employee_bonuses" ON public.employee_bonuses;
DROP POLICY IF EXISTS "Public update employee_bonuses" ON public.employee_bonuses;
DROP POLICY IF EXISTS "Public delete employee_bonuses" ON public.employee_bonuses;
CREATE POLICY "Payroll read employee_bonuses"   ON public.employee_bonuses FOR SELECT TO authenticated USING (public.has_permission('payroll'));
CREATE POLICY "Payroll insert employee_bonuses" ON public.employee_bonuses FOR INSERT TO authenticated WITH CHECK (public.has_permission('payroll'));
CREATE POLICY "Payroll update employee_bonuses" ON public.employee_bonuses FOR UPDATE TO authenticated USING (public.has_permission('payroll')) WITH CHECK (public.has_permission('payroll'));
CREATE POLICY "Payroll delete employee_bonuses" ON public.employee_bonuses FOR DELETE TO authenticated USING (public.has_permission('payroll'));

-- ── audit_log ───────────────────────────────────────────────────────────────
DROP POLICY IF EXISTS "Public read audit_log"   ON public.audit_log;
DROP POLICY IF EXISTS "Public insert audit_log" ON public.audit_log;
CREATE POLICY "Admin read audit_log"   ON public.audit_log FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "Staff insert audit_log" ON public.audit_log FOR INSERT TO authenticated WITH CHECK (public.is_staff());

-- ── guest_faq_memory: keep anon SELECT for active FAQs only; remove anon writes ─
DROP POLICY IF EXISTS "Public read guest_faq_memory"   ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public insert guest_faq_memory" ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public update guest_faq_memory" ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public delete guest_faq_memory" ON public.guest_faq_memory;
CREATE POLICY "Guest read active guest_faq_memory"
  ON public.guest_faq_memory FOR SELECT TO anon, authenticated USING (active = true);
CREATE POLICY "Staff read all guest_faq_memory"
  ON public.guest_faq_memory FOR SELECT TO authenticated USING (public.is_staff());
CREATE POLICY "Staff insert guest_faq_memory"
  ON public.guest_faq_memory FOR INSERT TO authenticated WITH CHECK (public.is_staff());
CREATE POLICY "Staff update guest_faq_memory"
  ON public.guest_faq_memory FOR UPDATE TO authenticated USING (public.is_staff()) WITH CHECK (public.is_staff());
CREATE POLICY "Staff delete guest_faq_memory"
  ON public.guest_faq_memory FOR DELETE TO authenticated USING (public.is_staff());

-- ── settings: remove anon writes, keep anon read (Guest Portal reads settings) ─
DROP POLICY IF EXISTS "Public insert settings" ON public.settings;
DROP POLICY IF EXISTS "Public update settings" ON public.settings;
DROP POLICY IF EXISTS "Public delete settings" ON public.settings;
CREATE POLICY "Staff insert settings"
  ON public.settings FOR INSERT TO authenticated WITH CHECK (public.is_staff());
CREATE POLICY "Staff update settings"
  ON public.settings FOR UPDATE TO authenticated USING (public.is_staff()) WITH CHECK (public.is_staff());
CREATE POLICY "Staff delete settings"
  ON public.settings FOR DELETE TO authenticated USING (public.is_staff());



-- ---------------------------------------------------------------
-- Migration: 20260707093000_guest_bot_memory.sql
-- ---------------------------------------------------------------
-- Shared Guest Portal bot settings and reusable FAQ memory.
-- This follows the repository's current permissive policy model so the guest portal
-- can read active answers without signing in. Tighten write policies when staff JWT
-- enforcement is enabled across the app.

ALTER TABLE public.settings
  ADD COLUMN IF NOT EXISTS bot_enabled BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS bot_provider TEXT NOT NULL DEFAULT 'ollama',
  ADD COLUMN IF NOT EXISTS bot_base_url TEXT NOT NULL DEFAULT 'http://127.0.0.1:11434',
  ADD COLUMN IF NOT EXISTS bot_model TEXT NOT NULL DEFAULT 'qwen2.5:3b',
  ADD COLUMN IF NOT EXISTS bot_temperature NUMERIC(3,2) NOT NULL DEFAULT 0.20,
  ADD COLUMN IF NOT EXISTS bot_max_tokens INTEGER NOT NULL DEFAULT 180;

CREATE TABLE IF NOT EXISTS public.guest_faq_memory (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  question TEXT NOT NULL,
  keywords TEXT NOT NULL DEFAULT '',
  answer TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.guest_faq_memory ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read guest FAQ memory" ON public.guest_faq_memory;
CREATE POLICY "Public read guest FAQ memory"
  ON public.guest_faq_memory
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "Public insert guest FAQ memory" ON public.guest_faq_memory;
CREATE POLICY "Public insert guest FAQ memory"
  ON public.guest_faq_memory
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (true);

DROP POLICY IF EXISTS "Public update guest FAQ memory" ON public.guest_faq_memory;
CREATE POLICY "Public update guest FAQ memory"
  ON public.guest_faq_memory
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);

DROP POLICY IF EXISTS "Public delete guest FAQ memory" ON public.guest_faq_memory;
CREATE POLICY "Public delete guest FAQ memory"
  ON public.guest_faq_memory
  FOR DELETE
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "Public update settings" ON public.settings;
CREATE POLICY "Public update settings"
  ON public.settings
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);

CREATE OR REPLACE FUNCTION public.update_guest_faq_memory_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;

DROP TRIGGER IF EXISTS update_guest_faq_memory_updated_at ON public.guest_faq_memory;
CREATE TRIGGER update_guest_faq_memory_updated_at
  BEFORE UPDATE ON public.guest_faq_memory
  FOR EACH ROW EXECUTE FUNCTION public.update_guest_faq_memory_updated_at();



-- ---------------------------------------------------------------
-- Migration: 20260712053000_close_guest_request_loop.sql
-- ---------------------------------------------------------------
alter table public.guest_requests
  add column if not exists routed_group text,
  add column if not exists assigned_to text,
  add column if not exists assigned_at timestamptz,
  add column if not exists completed_by text,
  add column if not exists completed_at timestamptz,
  add column if not exists escalated_at timestamptz,
  add column if not exists telegram_chat_id bigint,
  add column if not exists telegram_message_id bigint,
  add column if not exists resolution_notes text not null default '';

create index if not exists guest_requests_status_created_idx
  on public.guest_requests(status, created_at);

create index if not exists guest_requests_routed_group_idx
  on public.guest_requests(routed_group, status);

comment on column public.guest_requests.routed_group is 'Telegram department group selected by concierge routing.';
comment on column public.guest_requests.assigned_to is 'Telegram staff identity that accepted the request.';
comment on column public.guest_requests.telegram_message_id is 'Telegram message used for accept/complete callbacks.';



-- ---------------------------------------------------------------
-- Migration: 20260712080000_ops_cases.sql
-- ---------------------------------------------------------------
-- Shared operational case model for the resort operator agent.
-- One case = one tracked problem from detection to verified resolution.
-- Designed against two dissimilar domains first: guest_request and unpaid_balance.

create table if not exists public.ops_cases (
  id uuid primary key default gen_random_uuid(),
  domain text not null,                          -- 'guest_request' | 'unpaid_balance' | future domains
  issue_type text not null default '',           -- e.g. 'towels', 'departure_unpaid'
  source_table text not null default '',         -- table the case was detected from
  source_id uuid,                                -- row in that table
  booking_id uuid references public.resort_ops_bookings(id),
  guest_name text not null default '',
  unit_label text not null default '',
  department text not null default '',           -- routed department / telegram group key
  priority text not null default 'medium',       -- low | medium | high | urgent
  risk text not null default '',                 -- short human description of what is at stake
  status text not null default 'open',           -- open | assigned | in_progress | pending_approval | resolved | escalated | closed
  owner text not null default '',                -- staff identity if assigned
  due_at timestamptz,
  required_action text not null default '',
  approval_required boolean not null default false,
  approved_by text,
  approved_at timestamptz,
  verification_rule text not null default '',    -- machine-readable rule key the verifier evaluates
  verified boolean not null default false,
  verified_at timestamptz,
  retry_count integer not null default 0,
  escalation_level integer not null default 0,
  resolution_evidence jsonb not null default '{}'::jsonb,
  history jsonb not null default '[]'::jsonb,    -- append-only [{at, event, detail}]
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  closed_at timestamptz
);

-- One open case per source record: dedupe guard the planner relies on.
create unique index if not exists ops_cases_open_source_uidx
  on public.ops_cases(domain, source_table, source_id)
  where status not in ('resolved', 'closed');

create index if not exists ops_cases_status_idx on public.ops_cases(status, priority);
create index if not exists ops_cases_domain_idx on public.ops_cases(domain, status);
create index if not exists ops_cases_due_idx on public.ops_cases(due_at) where status not in ('resolved','closed');

alter table public.ops_cases enable row level security;
create policy "Public read ops_cases" on public.ops_cases for select using (true);
create policy "Public insert ops_cases" on public.ops_cases for insert with check (true);
create policy "Public update ops_cases" on public.ops_cases for update using (true) with check (true);

create or replace function public.ops_cases_touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

drop trigger if exists ops_cases_touch on public.ops_cases;
create trigger ops_cases_touch before update on public.ops_cases
  for each row execute function public.ops_cases_touch_updated_at();

comment on table public.ops_cases is 'Central operational case ledger used by the resort-operator agent runtime.';



-- ---------------------------------------------------------------
-- Migration: 20260712081000_operator_schedule.sql
-- ---------------------------------------------------------------
-- Event + schedule triggers for the resort-operator loop.
-- 1) Every 30 minutes: full operator cycle (detect, plan, verify, escalate).
-- Uses pg_cron + pg_net, both available on hosted Supabase.
-- Auth is a shared secret (x-internal-secret header), matching
-- INTERNAL_FN_SECRET on the resort-operator edge function. NOT the
-- service_role_key -- that was an earlier draft, superseded before deploy.
--
-- REQUIRED ONE-TIME SETUP (run in SQL editor after deploy):
--   select vault.create_secret('<PROJECT_URL>', 'project_url');
--   select vault.create_secret('<SAME VALUE AS EDGE FUNCTION INTERNAL_FN_SECRET>', 'internal_fn_secret');

create extension if not exists pg_cron;
create extension if not exists pg_net;

create or replace function public.trigger_resort_operator()
returns void language plpgsql security definer as $$
declare
  url text;
  secret text;
begin
  select decrypted_secret into url from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into secret from vault.decrypted_secrets where name = 'internal_fn_secret';
  if url is null or secret is null then
    raise notice 'resort-operator trigger skipped: vault secrets project_url/internal_fn_secret not set';
    return;
  end if;
  perform net.http_post(
    url := url || '/functions/v1/resort-operator',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-internal-secret', secret
    ),
    body := '{"action":"cycle"}'::jsonb
  );
end $$;

-- Every 30 minutes, resort operating hours bias handled inside the planner.
select cron.unschedule('resort-operator-cycle')
  where exists (select 1 from cron.job where jobname = 'resort-operator-cycle');
select cron.schedule('resort-operator-cycle', '*/30 * * * *', 'select public.trigger_resort_operator()');

-- 2) Event trigger: new guest request immediately runs a cycle.
create or replace function public.on_guest_request_created()
returns trigger language plpgsql security definer as $$
begin
  perform public.trigger_resort_operator();
  return new;
end $$;

drop trigger if exists guest_request_operator_trigger on public.guest_requests;
create trigger guest_request_operator_trigger
  after insert on public.guest_requests
  for each row execute function public.on_guest_request_created();



-- ---------------------------------------------------------------
-- Migration: 20260713025613_31c87436-3513-46e7-b4ed-ca30e56c93c2.sql
-- ---------------------------------------------------------------
ALTER TABLE public.settings
  ADD COLUMN IF NOT EXISTS openrouter_api_key TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS openrouter_model TEXT NOT NULL DEFAULT 'openai/gpt-4o-mini',
  ADD COLUMN IF NOT EXISTS hermes_sub_provider TEXT NOT NULL DEFAULT 'ollama';


-- ---------------------------------------------------------------
-- Migration: 20260713120000_agent_provider_settings.sql
-- ---------------------------------------------------------------
-- Add provider-specific columns for the agent settings page
ALTER TABLE public.settings
  ADD COLUMN IF NOT EXISTS openrouter_api_key TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS openrouter_model TEXT NOT NULL DEFAULT 'openai/gpt-4o-mini',
  ADD COLUMN IF NOT EXISTS hermes_sub_provider TEXT NOT NULL DEFAULT 'ollama';



-- ---------------------------------------------------------------
-- Migration: 20260715000000_kapwa_tenants.sql
-- ---------------------------------------------------------------
-- ============================================================================
-- KAPWA tenants: one row per sold property (webshop order -> this table).
-- Each tenant maps to its own Supabase project per the pilot plan scope
-- (one property, one customer-controlled Supabase project).
-- ============================================================================
create type public.tenant_status as enum (
  'provisioning',   -- order approved, awaiting Mission Control Setup
  'active',         -- project scaffolded + agent runtime enabled
  'suspended',
  'cancelled'
);

CREATE TABLE IF NOT EXISTS public.kapwa_tenants (
  id            uuid primary key default gen_random_uuid(),
  property_name text not null default '',
  contact_email text not null,
  order_ref     text not null,                 -- webshop orders.order_ref bridge
  status        public.tenant_status not null default 'provisioning',
  supabase_project_ref text,                   -- filled during Mission Control Setup
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (order_ref)
);

alter table public.kapwa_tenants enable row level security;

-- Tenants are backend/provisioning data. No anon/authenticated read/write:
-- all access is via the service-role (Mission Control Setup) only.
create policy "tenants: service role only"
  on public.kapwa_tenants for all
  using (false) with check (false);

-- Keep updated_at fresh.
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger kapwa_tenants_touch before update on public.kapwa_tenants
  for each row execute function public.touch_updated_at();



-- ---------------------------------------------------------------
-- Migration: 20260727120000_reconcile_rls_phase2.sql
-- ---------------------------------------------------------------
-- ============================================================================
-- Reconcile the contradictory Phase 2 RLS migrations
-- ============================================================================
--
-- Two migrations currently disagree about the same two tables:
--
--   20260707035810 (Phase 2)       locks guest_faq_memory and settings to
--                                  staff claims, dropping anon writes.
--   20260707093000 (guest_bot_..)  runs *after* it and re-creates
--                                  "Public insert/update/delete guest FAQ
--                                  memory" and "Public update settings" for
--                                  anon with USING (true).
--
-- Whichever ran last wins, so the live policy set depends on migration order
-- rather than intent. This migration states the intent once:
--
--   guest_faq_memory  anon may read *active* entries (the Guest Portal needs
--                     them). Writes are staff-only.
--   settings          anon may read (the Guest Portal renders from it).
--                     Writes are staff-only.
--
-- ── Why there are COMPAT policies ───────────────────────────────────────────
--
-- "Staff-only" means `auth.jwt()` carries staff claims, which only happens once
-- STAFF_JWT_SECRET is set on employee-auth *and* the frontend attaches the
-- resulting token. Until then staff browsers are the anon role, so tightening
-- these two tables now would break Admin → Agent Settings and the FAQ editor —
-- the same wrong-phase mistake that made the crown-jewel tables read as empty.
--
-- So the claim-based policies below are the destination, and each is paired
-- with an explicitly named `COMPAT` policy that reproduces today's anon access.
-- The cutover is then a single reviewable step: run
-- docs/security/rls-cutover-drop-compat.sql, which drops *only* the COMPAT
-- policies and leaves the claim-based set standing.
--
-- ── What this migration deliberately does NOT do ────────────────────────────
--
-- It does not add COMPAT policies for employees, employee_permissions,
-- payroll_payments, employee_bonuses or audit_log. Those are the crown jewels;
-- an anon bridge there would republish payroll and staff records to anyone with
-- the publishable key. If those screens read as empty today, the fix is to
-- finish the cutover (set STAFF_JWT_SECRET, confirm Admin → Diagnostics reports
-- "active"), not to reopen the tables. docs/security/rls-phase2-rollback.sql
-- remains available as an emergency revert.
--
-- Safe to apply in either state: pre-cutover the COMPAT policies carry the app,
-- post-cutover the claim policies do.
-- ============================================================================

-- ── Claim helpers ───────────────────────────────────────────────────────────
-- Recreated idempotently: this migration must be runnable on a database where
-- 20260707035810 was applied, partially applied, or never applied at all.

CREATE OR REPLACE FUNCTION public.jwt_permissions()
RETURNS jsonb LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(auth.jwt() -> 'permissions', '[]'::jsonb);
$$;

CREATE OR REPLACE FUNCTION public.is_staff()
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(NULLIF(auth.jwt() ->> 'employee_id', ''), NULL) IS NOT NULL;
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(public.jwt_permissions() ? 'admin', false);
$$;

CREATE OR REPLACE FUNCTION public.has_permission(section text)
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE(
    public.jwt_permissions() ? 'admin'
    OR public.jwt_permissions() ? section
    OR public.jwt_permissions() ? (section || ':view')
    OR public.jwt_permissions() ? (section || ':edit')
    OR public.jwt_permissions() ? (section || ':manage'),
    false
  );
$$;

REVOKE EXECUTE ON FUNCTION public.jwt_permissions()    FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.is_staff()           FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.is_admin()           FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.has_permission(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.jwt_permissions()     TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_staff()            TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_admin()            TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.has_permission(text)  TO authenticated, service_role;

-- ── guest_faq_memory ────────────────────────────────────────────────────────
-- Drop every prior spelling from both competing migrations.
DROP POLICY IF EXISTS "Public read guest FAQ memory"          ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public insert guest FAQ memory"        ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public update guest FAQ memory"        ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public delete guest FAQ memory"        ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public read guest_faq_memory"          ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public insert guest_faq_memory"        ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public update guest_faq_memory"        ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Public delete guest_faq_memory"        ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Guest read active guest_faq_memory"    ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Staff read all guest_faq_memory"       ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Staff insert guest_faq_memory"         ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Staff update guest_faq_memory"         ON public.guest_faq_memory;
DROP POLICY IF EXISTS "Staff delete guest_faq_memory"         ON public.guest_faq_memory;
DROP POLICY IF EXISTS "COMPAT anon write guest_faq_memory"    ON public.guest_faq_memory;
DROP POLICY IF EXISTS "COMPAT anon update guest_faq_memory"   ON public.guest_faq_memory;
DROP POLICY IF EXISTS "COMPAT anon delete guest_faq_memory"   ON public.guest_faq_memory;

-- Destination policies.
CREATE POLICY "Guest read active guest_faq_memory"
  ON public.guest_faq_memory FOR SELECT TO anon, authenticated USING (active = true);
CREATE POLICY "Staff read all guest_faq_memory"
  ON public.guest_faq_memory FOR SELECT TO authenticated USING (public.is_staff());
CREATE POLICY "Staff insert guest_faq_memory"
  ON public.guest_faq_memory FOR INSERT TO authenticated WITH CHECK (public.is_staff());
CREATE POLICY "Staff update guest_faq_memory"
  ON public.guest_faq_memory FOR UPDATE TO authenticated
  USING (public.is_staff()) WITH CHECK (public.is_staff());
CREATE POLICY "Staff delete guest_faq_memory"
  ON public.guest_faq_memory FOR DELETE TO authenticated USING (public.is_staff());

-- Pre-cutover bridge. Drop via docs/security/rls-cutover-drop-compat.sql.
CREATE POLICY "COMPAT anon write guest_faq_memory"
  ON public.guest_faq_memory FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "COMPAT anon update guest_faq_memory"
  ON public.guest_faq_memory FOR UPDATE TO anon USING (true) WITH CHECK (true);
CREATE POLICY "COMPAT anon delete guest_faq_memory"
  ON public.guest_faq_memory FOR DELETE TO anon USING (true);

-- ── settings ────────────────────────────────────────────────────────────────
DROP POLICY IF EXISTS "Public insert settings"        ON public.settings;
DROP POLICY IF EXISTS "Public update settings"        ON public.settings;
DROP POLICY IF EXISTS "Public delete settings"        ON public.settings;
DROP POLICY IF EXISTS "Staff insert settings"         ON public.settings;
DROP POLICY IF EXISTS "Staff update settings"         ON public.settings;
DROP POLICY IF EXISTS "Staff delete settings"         ON public.settings;
DROP POLICY IF EXISTS "COMPAT anon insert settings"   ON public.settings;
DROP POLICY IF EXISTS "COMPAT anon update settings"   ON public.settings;
DROP POLICY IF EXISTS "COMPAT anon delete settings"   ON public.settings;

CREATE POLICY "Staff insert settings"
  ON public.settings FOR INSERT TO authenticated WITH CHECK (public.is_staff());
CREATE POLICY "Staff update settings"
  ON public.settings FOR UPDATE TO authenticated
  USING (public.is_staff()) WITH CHECK (public.is_staff());
CREATE POLICY "Staff delete settings"
  ON public.settings FOR DELETE TO authenticated USING (public.is_staff());

-- Pre-cutover bridge. Drop via docs/security/rls-cutover-drop-compat.sql.
--
-- NOTE: `settings` holds openrouter_api_key. While this COMPAT policy exists,
-- anyone holding the publishable key can overwrite it. That is the access level
-- the app has today; dropping these policies at cutover is what closes it.
CREATE POLICY "COMPAT anon insert settings"
  ON public.settings FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "COMPAT anon update settings"
  ON public.settings FOR UPDATE TO anon USING (true) WITH CHECK (true);
CREATE POLICY "COMPAT anon delete settings"
  ON public.settings FOR DELETE TO anon USING (true);



-- ---------------------------------------------------------------
-- Migration: 20260813024558_031b18ed-78e5-4c98-90f3-183cd0a270f3.sql
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.guest_payment_settings (
  id uuid primary key default gen_random_uuid(),
  stripe_enabled boolean not null default false,
  stripe_link text not null default '',
  stripe_instructions text not null default '',
  gcash_enabled boolean not null default false,
  gcash_account_name text not null default '',
  gcash_number text not null default '',
  gcash_qr_image text not null default '',
  qrph_enabled boolean not null default false,
  qrph_account_name text not null default '',
  qrph_qr_image text not null default '',
  payment_instructions text not null default '',
  require_admin_verification boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

GRANT SELECT ON public.guest_payment_settings TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.guest_payment_settings TO authenticated;
GRANT ALL ON public.guest_payment_settings TO service_role;

ALTER TABLE public.guest_payment_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "payment settings readable" ON public.guest_payment_settings FOR SELECT USING (true);
CREATE POLICY "payment settings insert" ON public.guest_payment_settings FOR INSERT WITH CHECK (true);
CREATE POLICY "payment settings update" ON public.guest_payment_settings FOR UPDATE USING (true) WITH CHECK (true);

CREATE TRIGGER update_guest_payment_settings_updated_at
BEFORE UPDATE ON public.guest_payment_settings
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

INSERT INTO public.guest_payment_settings (payment_instructions)
VALUES ('Please review your bill, agree to all charges, then pay using one of the methods below and upload your proof of payment. Reception will verify before check-out.');

CREATE TABLE IF NOT EXISTS public.guest_payment_submissions (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid references public.resort_ops_bookings(id) on delete set null,
  room_id uuid,
  unit_name text not null default '',
  guest_name text not null default '',
  method text not null,
  amount numeric not null default 0,
  reference text not null default '',
  proof_image text not null default '',
  agreed_to_charges boolean not null default false,
  agreed_at timestamptz,
  status text not null default 'pending',
  reviewed_by text not null default '',
  reviewed_at timestamptz,
  review_notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

GRANT SELECT, INSERT ON public.guest_payment_submissions TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.guest_payment_submissions TO authenticated;
GRANT ALL ON public.guest_payment_submissions TO service_role;

ALTER TABLE public.guest_payment_submissions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "payment submissions readable" ON public.guest_payment_submissions FOR SELECT USING (true);
CREATE POLICY "payment submissions insert" ON public.guest_payment_submissions FOR INSERT WITH CHECK (true);
CREATE POLICY "payment submissions update" ON public.guest_payment_submissions FOR UPDATE USING (true) WITH CHECK (true);

CREATE TRIGGER update_guest_payment_submissions_updated_at
BEFORE UPDATE ON public.guest_payment_submissions
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE INDEX guest_payment_submissions_booking_idx ON public.guest_payment_submissions(booking_id);
CREATE INDEX guest_payment_submissions_status_idx ON public.guest_payment_submissions(status);


