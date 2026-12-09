-- Reconcile schema drift: these objects existed on the legacy hosted project
-- (and are present in src/integrations/supabase/types.ts) but no earlier
-- migration created them, so a fresh install was missing them.

-- ── inventory ────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.inventory (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_name text NOT NULL,
  category text NOT NULL,
  quantity numeric NOT NULL DEFAULT 0,
  unit text,
  min_stock numeric,
  updated_at timestamptz DEFAULT now()
);

ALTER TABLE public.inventory ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read inventory" ON public.inventory;
DROP POLICY IF EXISTS "Public insert inventory" ON public.inventory;
DROP POLICY IF EXISTS "Public update inventory" ON public.inventory;
DROP POLICY IF EXISTS "Public delete inventory" ON public.inventory;

CREATE POLICY "Public read inventory" ON public.inventory FOR SELECT USING (true);
CREATE POLICY "Public insert inventory" ON public.inventory FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update inventory" ON public.inventory FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete inventory" ON public.inventory FOR DELETE USING (true);

CREATE INDEX IF NOT EXISTS idx_inventory_category ON public.inventory(category);

-- ── staff_schedule ───────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.staff_schedule (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_name text NOT NULL,
  role text NOT NULL,
  shift_start timestamptz NOT NULL,
  shift_end timestamptz,
  status text
);

ALTER TABLE public.staff_schedule ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read staff_schedule" ON public.staff_schedule;
DROP POLICY IF EXISTS "Public insert staff_schedule" ON public.staff_schedule;
DROP POLICY IF EXISTS "Public update staff_schedule" ON public.staff_schedule;
DROP POLICY IF EXISTS "Public delete staff_schedule" ON public.staff_schedule;

CREATE POLICY "Public read staff_schedule" ON public.staff_schedule FOR SELECT USING (true);
CREATE POLICY "Public insert staff_schedule" ON public.staff_schedule FOR INSERT WITH CHECK (true);
CREATE POLICY "Public update staff_schedule" ON public.staff_schedule FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "Public delete staff_schedule" ON public.staff_schedule FOR DELETE USING (true);

CREATE INDEX IF NOT EXISTS idx_staff_schedule_start ON public.staff_schedule(shift_start);

-- ── guest_requests.priority ──────────────────────────────────────────────────
ALTER TABLE public.guest_requests
  ADD COLUMN IF NOT EXISTS priority text DEFAULT 'normal';
