# Stage 3 — Currency foundation evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000003_stage3_currency_foundation.sql`
**Tests:** `supabase/tests/stage3_currency_test.sql` (6/6 PASS), plus the Stage 1 (23/23) and Stage 2 (10/10) suites still passing.
**App:** `src/lib/money.ts` + `src/lib/money.test.ts` (4/4); `RoomBillingTab` ledger now uses `formatMoney`.

## 1. What changed

- Added `public.currencies` (PHP, USD, EUR with minor units, symbol, locale, enabled).
- Added `public.exchange_rates` (base/quote, rate, rate_date, source) with positive-rate, same-pair, and duplicate-date constraints.
- Added `public.resorts.default_currency` (default `PHP`, FK to `currencies`).
- Added `currency_code char(3)` to 10 money tables: `employee_bonuses`, `expenses`, `guest_payment_submissions`, `orders`, `payroll_payments`, `resort_ops_bookings`, `resort_ops_expenses`, `resort_ops_incoming_payments`, `room_transactions`, `time_entries`.
- Added a BEFORE INSERT/UPDATE trigger that fills a missing `currency_code` from the resort's default currency (PHP by default). Existing rows are not silently changed.
- Backfilled `expenses.currency_code` from the verified existing `currency` column. All 6 demo expenses were `PHP`, so the backfill is explicit and limited to that evidence.
- Added `expenses_sync_currency` so the legacy `expenses.currency` text stays aligned with the canonical `currency_code`.
- Added per-resort policies for the money tables (reusing the Stage 2 scope) and admin-only writes for config tables.
- Added `src/lib/money.ts`: rounding to minor units, formatting, minor-unit conversion, and largest-remainder allocation with an exact sum.

### Exclusions / limits

- Employee pay rates (`employees.hourly_rate`, etc.) are rates, not posted transactions; they were not given `currency_code` in this slice.
- `orders`, `room_transactions`, payroll and time-entry historical rows are `NULL` until their original currency is verified. The trigger only affects new/updated rows. They are not silently treated as PHP.
- The UI formatter is adopted in `RoomBillingTab`'s ledger; other screens still contain hard-coded `₱`. Stage 4/5 should complete the sweep.
- No FX conversion postings or rate selection on transactions yet. `exchange_rates` is the storage foundation; Stage 5/6 wiring is still needed.

## 2. Test evidence (isolated `kapwa_rls_test`)

- Stage 1: **23 PASS / 0 FAIL** after Stage 3.
- Stage 2: **10 PASS / 0 FAIL** after Stage 3.
- Stage 3: **6 PASS / 0 FAIL**:
  - currencies seeded and existing expenses explicitly PHP;
  - explicit USD kept;
  - omitted currency defaults PHP via trigger;
  - invalid currency code rejected;
  - valid exchange rate inserted;
  - duplicate rate date rejected;
  - non-positive rate rejected.

The Stage 3 test inserts USD/PHP expenses, checks the legacy `currency` sync, inserts/validates a rate, and rolls back. It does not leave test data in the demo DB.

## 3. Demo DB state (local, single resort)

- Public base tables: 70.
- `currencies`: 3; `exchange_rates`: 0.
- `resorts.default_currency`: `PHP`.
- Money tables with `currency_code`: 10.
- `expenses` rows with null `currency_code`: 0; rows where `currency` differs from `currency_code`: 0.
- Backup before Stage 3: see git/preflight note; the migration is additive.

Local API checks with a Maria JWT (resort `...0001`):

| Call | Result |
|---|---|
| INSERT expense without `currency_code` | 201, `currency_code: PHP`, legacy `currency: PHP` |
| INSERT expense with `currency_code: USD` | 201, `currency_code: USD`, legacy `currency: USD` |
| INSERT with `currency_code: GBP` | 409 FK violation (not a currency) |
| GET safe anon settings | still 200 with only the safe columns |

## 4. App/deployment notes

- `formatMoney` and allocation helpers are in `src/lib/money.ts`; unit tests cover PHP/USD/EUR formatting, rounding, minor-unit conversion, and allocation.
- `RoomBillingTab` ledger lines now use `money()`/`formatMoney`; audit messages for edits/deletes also use it.
- The Edge Function and app still use the existing session/resort token from Stage 2. Multi-resort redeployment and an active-resort selector remain open.
- No production deployment, `main` merge, or remote migration.

## 5. Rollback

Restore the pre-Stage 3 backup or revert the migration commit. The migration is additive; do not run a destructive rollback against production without approval.
