-- ============================================================================
-- orders.source: where each order came from.
--
--   'online' — guest self-service (Guest Portal, TALA guest chat, menu page
--              in guest-order mode)
--   'pos'    — entered by staff at the counter/table (CartDrawer staff mode,
--              StaffOrdersView "add items", TabInvoice, Admin "add items")
--   'import' — historical rows loaded by the CSV import
--
-- The kitchen/bar boards badge each ticket with its source and offer
-- All / Online / POS filter chips, so online and POS orders sharing one
-- kitchen rail are distinguishable at a glance.
--
-- Backfill for pre-existing rows uses the only provenance signal the old
-- inserts wrote: both guest paths force staff_name = 'Guest Self-Service',
-- while staff paths store the employee's name. Everything else (including
-- the TabInvoice path, which wrote no staff_name) was staff-entered.
--
-- APPLY ORDER: run this migration BEFORE deploying frontend/edge code that
-- stamps `source` on insert — PostgREST rejects inserts naming a column
-- that does not exist yet.
-- ============================================================================

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS source text;

COMMENT ON COLUMN public.orders.source IS
  'Order origin: online (guest self-service) | pos (staff-entered) | import (CSV history). NULL on rows predating this migration until backfilled below.';

UPDATE public.orders
SET source = CASE
  WHEN staff_name = 'Guest Self-Service' THEN 'online'
  ELSE 'pos'
END
WHERE source IS NULL;
