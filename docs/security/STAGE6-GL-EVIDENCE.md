# Stage 6 — Chart of accounts and double-entry journal foundation evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000006_stage6_gl_foundation.sql`
**Test:** `supabase/tests/stage6_gl_test.sql` (5 PASS / 0 FAIL)
**Existing suites:** Stage 1 23/23, Stage 2 10/10, Stage 3 6/6, Stage 4 2/2, Stage 5 4/4 after Stage 6.

## 1. What changed

- Added `accounts` per resort: code, name, type (`asset`/`liability`/`equity`/`revenue`/`expense`), normal balance, parent, active flag, unique resort/code.
- Added `posting_periods` per resort with open/closed status and unique resort/start.
- Added `journal_entries` (resort, period, date, memo, draft/posted/reversed, reversal link, timestamps) and `journal_lines` (entry, account, line number, debit/credit, non-negative, one-sided).
- Seeded an 11-account demo COA for the active resort: cash, bank, AR, AP, service-charge payable, equity, room revenue, order/F&B revenue, food cost, utilities, payroll.
- Seeded an open 2026-12 posting period for the active resort.
- RLS: staff read their resort; admin write for accounts/periods/entries/lines. Lines are visible through the parent entry.
- `post_journal_entry(uuid)`:
  - locks the entry;
  - requires draft status;
  - requires an open period;
  - requires debit total = credit total and a non-zero value;
  - marks the entry posted with `posted_at`.
- Triggers reject updates to posted entries (except a `reversed` status placeholder) and any insert/update/delete on lines of a non-draft entry.

## 2. Test evidence (isolated `kapwa_rls_test`, rolled back)

| Check | Result |
|---|---|
| Balanced draft (cash debit 500 / revenue credit 500) posts and stays balanced | PASS |
| Unbalanced draft (100/50) cannot post | PASS |
| Updating a posted line is rejected | PASS |
| Posting into a closed period is rejected | PASS |
| All posting guards pass together | PASS |

The test uses the R1 open December period and seeded COA accounts, then rolls back. It does not leave journal rows in the demo DB.

## 3. Demo state

- 11 accounts and one open December period for the active resort.
- No journal entries/lines seeded; the ledger starts empty.
- No production/remote migration; no UI or event automation yet.

## 4. Limits / follow-ups

1. No automatic draft entries from bookings/orders/expenses/payments; that is Stage 7. Manual draft entry is the only path.
2. No trial-balance report/view yet; the ledger exists but reporting is still Stage 8.
3. No reversal entry workflow or audit log for postings yet; `reversed` is a placeholder status.
4. No account mappings from operational events; accounts are configurational only.
5. No UI/COA admin or journal-entry screen; the schema/functions are backend foundation.
6. Posted entries are immutable, but correcting them requires a reversal entry (not implemented yet) or a later approved adjustment flow.

## 5. Rollback

Revert the migration commit or restore the pre-Stage 6 backup. The migration is additive; do not run a destructive rollback against production without approval.
