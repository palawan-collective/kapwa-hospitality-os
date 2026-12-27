# Stage 9 — Approval gates, approved reversals, and audit trail evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000009_stage9_approvals_audit.sql`
**Test:** `supabase/tests/stage9_approvals_audit_test.sql` (3 PASS / 0 FAIL)
**Existing suites:** Stage 1 23/23, Stage 2 10/10, Stage 3 6/6, Stage 4 2/2, Stage 5 4/4, Stage 6 5/5, Stage 7 2/2, Stage 8 1/1 after Stage 9.

## 1. What changed

- `approval_requests` per resort: entity type/id, action (`post`/`refund`/`adjustment`/`reverse`), amount, currency, requester, status (`pending`/`approved`/`rejected`/`processed`), approver/timestamps, rejection reason.
- `financial_audit_log` per resort: action, entity, actor, JSON payload, timestamp.
- `request_financial_approval(...)` creates a pending request and an audit entry.
- `decide_financial_approval(request, decision, reason, decider)` only allows `approved`/`rejected`, requires `pending`, records the decision, and writes an audit entry.
- `reverse_journal_entry(entry, reason, approval_id)`:
  - requires the original to be posted;
  - requires an approved request matching the entry and `reverse` action;
  - creates a new draft entry with opposite debit/credit lines in the open current period;
  - posts the reversal;
  - marks the original `reversed` with a link to the reversal;
  - writes an audit entry.
- RLS: staff read approval requests/audit for their resort; admin write approvals and audit inserts. Rejected approvals cannot be used for reversal.

## 2. Test evidence (isolated `kapwa_rls_test`, rolled back)

| Check | Result |
|---|---|
| Approved reversal of a posted 100 entry | PASS — original `reversed`, new reversal posted with 100/100 |
| Audit trail contains approval and reversal actions | PASS |
| Rejected approval cannot reverse | PASS |
| Non-admin cannot decide an approval | PASS |

The test rolls back; no approval/journal/audit rows remain in the demo DB.

## 3. Demo state

- `approval_requests` and `financial_audit_log` created; RLS enabled.
- No approvals/audit rows seeded.
- No production/remote migration; no UI for approval workflows yet.

## 4. Limits / follow-ups

1. Reversal is implemented for journal entries only; payment/refund/adjustment approvals are records and decisions, not yet enforced as gates on those writes.
2. No automatic posting of approved requests; `reverse_journal_entry` is explicit.
3. No UI/approval inbox; the tables/functions are backend controls.
4. Audit log is not yet a fully append-only ledger (no triggers blocking UPDATE/DELETE); it is currently read-only to staff and admin-insert only.
5. No period-lock checks on approval decisions beyond the reversal posting guard.
6. No production/remote migration.

## 5. Rollback

Revert the migration commit or restore the pre-Stage 9 backup. The migration is additive; do not run a destructive rollback against production without approval.
