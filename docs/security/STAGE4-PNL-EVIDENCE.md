# Stage 4 — P&L reporting foundation evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000004_stage4_pnl_foundation.sql`
**Test:** `supabase/tests/stage4_pnl_test.sql` (2 PASS / 0 FAIL)
**Existing suites:** Stage 1 23/23, Stage 2 10/10, Stage 3 6/6 after Stage 4.

## 1. What changed

- Added `public.pnl_settings` per resort: accrual/cash basis, include-pending flag, service-charge treatment (`already_in_total` default, or `separate`), and a COGS category list.
- Seeded settings for the active resort.
- Added `public.pnl_summary(resort, start_date, end_date)` returning revenue, direct costs, COGS, commission, payroll, pending expenses, service charge, and net profit.
- Explicit rules:
  - Revenue: `resort_ops_bookings.room_rate + addons_total` by check-in, plus non-cancelled/non-refunded `orders.total` by creation date. `paid_amount` is not used as revenue, so deposits/paid amounts do not double-count.
  - Costs: non-pending, non-deleted `expenses` (`amount + tax_amount`), minus the configured COGS categories; plus `commission_applied` and `payroll_payments.amount`.
  - Pending expenses are reported separately and excluded by default; including them is an explicit settings change.
  - Service charge is reported separately. It is not added twice when `already_in_total`; `separate` adds it once.
  - COGS is a subset of operating expenses, not an additional charge.
- RLS on `pnl_settings`: staff read their resort, admin write.

## 2. Test evidence (isolated `kapwa_rls_test`, rolled back)

Fixture: R4 revenue 1,600 (booking 1,100 + order 500), utilities 300, food COGS 200, commission 50, payroll 400, pending 999; R2 has 9,000/9,999 decoys.

| Check | Result |
|---|---|
| R1 accrual P&L: revenue 1,600, direct costs 300, COGS 200, commission 50, payroll 400, pending 999, net 650 | PASS |
| Pending included only after explicit config change: net -349 | PASS |
| R1 revenue excludes R2 decoy (would be 10,600 if leaked) | PASS (asserted by 1,600) |

The test also updates `pnl_settings.include_pending_expenses` and re-runs, proving the pending treatment is config-driven rather than hard-coded.

## 3. Demo state

- `pnl_settings`: one row for the active resort.
- `pnl_summary(...)` is available for the active resort; the demo has historical bookings/orders/expenses, so the exact report figure depends on those records.
- No production/remote migration; no UI page yet.

## 4. Limits / follow-ups

1. Not ledger-based: this is a reporting layer over current operational tables until Stage 6 GL. It does not create journal entries or audit trails.
2. No refunds/voids table yet; cancelled/refunded orders are excluded, but refund records are still a Stage 5 gap.
3. COGS is category-based and configured per resort; there is no item-level COGS mapping.
4. Payroll uses `paid_at`/`created_at`; pay components/deductions are not modeled here.
5. No UI/report screen consumes `pnl_summary` yet; Stage 5/6 should wire it into reports/exports.
6. `pnl_settings` changes are admin-only via RLS; every change is not yet audit-logged.

## 5. Rollback

Revert the migration commit or restore the pre-Stage 4 backup. The migration is additive; do not run a destructive rollback against production without approval.
