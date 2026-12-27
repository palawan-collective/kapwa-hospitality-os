# Stage 10 — AR/AP Subledgers, Bank, Cash Flow, Period Close

**Date:** 28 December 2026  
**Branch:** `demo/isla-verde-financial-audit`  
**Commit:** staged for `c20c705` / next commit

## Scope

Add the missing AR/AP subledgers, bank accounts/transactions/reconciliations, a cash-flow statement derived from posted GL lines, and period-close controls. All new operational/financial data is resort-specific and RLS-protected.

## Migration

`supabase/migrations/20261227000010_stage10_subledgers_reports.sql`

Creates:

- `customers`, `suppliers` — resort-scoped master data.
- `ar_invoices`, `ap_invoices` — resort-scoped invoice subledgers with paid amounts, status, currency, source reference and booking/order/expense links.
- `bank_accounts`, `bank_transactions`, `bank_reconciliations` — resort-scoped bank data.
- `posting_periods.closed_at`, `closed_reason`, `closed_by`.
- `ar_aging`, `ap_aging`, `cash_flow_statement`, `bank_reconciliation`, `close_posting_period`.

RLS: enabled on all new tenant tables; authenticated SELECT is scoped to `current_resort_id()`; admin-only write policies. `posting_periods` is scoped and admin-write only. Grants are explicit.

## Test

`supabase/tests/stage10_subledgers_test.sql`

Run on isolated `kapwa_rls_test`; the test wraps in a transaction and rolls back.

Actual result:

- `RC 0`
- `PASS draft blocks period close`
- `PASS AR/AP aging, bank reconciliation, cash flow 400, period close guard`
- Assertions: AR balance 800 / bucket 1-30; AP balance 500 / bucket 1-30; bank computed balance 400 / difference 0; operating cash flow 400; closing cash 400; draft entry blocks January close; posted January entry allows close.

## Demo apply

Applied the migration to local `postgres`:

- Tables exist and are empty: `ar_invoices` 0, `ap_invoices` 0, `bank_accounts` 0.
- No AR/AP or bank data has been seeded yet. This is schema/reporting readiness, not historical integration.
- `posting_periods` gained `closed_at`, `closed_reason`, `closed_by`.

## Full suite

All `supabase/tests/stage*_test.sql` pass on `kapwa_rls_test` (exit 0):

- Stage 1 RLS — 23/23
- Stage 2 tenancy — 10/10
- Stage 3 currency — 6/6
- Stage 4 P&L — 2/2
- Stage 5 payments/refunds/tenancy — pass
- Stage 6 GL posting guards — pass
- Stage 7 idempotent automation — pass
- Stage 8 reports — pass
- Stage 9 approvals/reversals/audit — pass
- Stage 10 AR/AP/bank/cash-flow/period close — pass

`npm test`: 35/35 across 5 files. `npm run build`: passes.

## Not done / next

- Seed AR/AP from bookings, orders, expenses and payments; produce a legacy-to-ledger reconciliation with explained differences.
- Add the bank reconciliation UI flow (statement upload/entry, match/ignore, approve).
- Wire Stage 10 functions into `/admin/finance` with loading/error states and a staff-token data-load test.
- Add backfill idempotency/unique source references if source data is ever migrated.
- Production apply, merge/deploy and multi-resort AR/AP tenancy tests remain.
