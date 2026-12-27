# Stage 8 — Trial balance and GL P&L / balance-sheet reporting evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000008_stage8_reports.sql`
**Test:** `supabase/tests/stage8_reports_test.sql` (1 PASS / 0 FAIL)
**Existing suites:** Stage 1 23/23, Stage 2 10/10, Stage 3 6/6, Stage 4 2/2, Stage 5 4/4, Stage 6 5/5, Stage 7 2/2 after Stage 8.

## 1. What changed

- `trial_balance(resort, start, end)`: every account for the resort with posted journal-line debit/credit totals and debit−credit balance. Accounts with no activity appear with zero amounts.
- `pnl_gl_summary(resort, start, end)`: revenue = credit−debit on revenue accounts; expenses = debit−credit on expense accounts; net profit = revenue − expenses. Posted entries only.
- `balance_sheet_summary(resort, as_of)`: assets = debit−credit on asset accounts; liabilities = credit−debit on liability accounts; equity = credit−debit on equity accounts; net profit from P&L; `difference = assets − liabilities − equity − net profit`.
- Reports are SQL functions, invoker security, scoped to the caller's resort. No draft entries, outbox events, or payment-only records are counted.

## 2. Test evidence (isolated `kapwa_rls_test`, rolled back)

Fixture: two posted entries — cash 500 / room revenue 500, and cash credit 200 / utilities expense debit 200.

| Check | Result |
|---|---|
| Trial balance totals | PASS — 700 debits / 700 credits |
| GL P&L | PASS — revenue 500, expenses 200, net 300 |
| Balance sheet | PASS — assets 300, net profit 300, difference 0 |

The test rolls back; no journal rows remain in the demo DB.

## 3. Demo state

- Functions created; no seeded reports or journal entries.
- Stage 6 COA/journal tables and Stage 7 outbox remain available.
- No production/remote migration; no UI/report screen yet.

## 4. Limits / follow-ups

1. Cash-flow reporting is not implemented; this stage covers trial balance, GL P&L, and a balance-sheet summary.
2. Balance-sheet equity includes only explicit equity accounts; retained earnings/closed-period rollforward is not represented, so historical periods need a retained-earnings account or rollforward in a later stage.
3. AP/AR subledgers, bank reconciliation, and aged debtor/creditor reports are not built; payment allocations exist but are not tied to invoice/bill records.
4. Reports read posted entries only; drafts and failed outbox events are intentionally excluded.
5. No period-lock UI or report permissions beyond the existing RLS/admin model.
6. No production/remote migration; no UI adoption of `pnl_summary` vs `pnl_gl_summary` yet.

## 5. Rollback

Revert the migration commit or restore the pre-Stage 8 backup. The migration is additive; do not run a destructive rollback against production without approval.
