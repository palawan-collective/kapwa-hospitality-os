# Stage 7 — Automated balanced draft journal entries evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000007_stage7_journal_automation.sql`
**Test:** `supabase/tests/stage7_journal_automation_test.sql` (2 PASS / 0 FAIL)
**Existing suites:** Stage 1 23/23, Stage 2 10/10, Stage 3 6/6, Stage 4 2/2, Stage 5 4/4, Stage 6 5/5 after Stage 7.

## 1. What changed

- Added `journal_mappings` per resort: event type, debit/credit account codes, fallback amount, active flag.
- Added `journal_event_outbox` per resort: event type, payload, idempotency key (unique per resort), status (`pending`/`processing`/`done`/`failed`), attempts, last error, timestamps.
- Added `queue_journal_event(resort, event_type, payload, idempotency_key)`: inserts or returns the existing event for the same key; never duplicates.
- Added `process_next_journal_event(resort)`:
  - picks one pending event for the resort;
  - loads an active mapping;
  - resolves debit/credit accounts;
  - uses `payload.amount` when present, otherwise mapping amount;
  - finds an open posting period for the current date;
  - inserts a **draft** journal entry and two balanced lines;
  - marks `done`; on any failure marks `failed` with `last_error` and no partial entry.
- RLS: staff read mappings/outbox for their resort; admin write. The processor runs as the caller, so authorization still applies.

## 2. Test evidence (isolated `kapwa_rls_test`, rolled back)

| Check | Result |
|---|---|
| Queue `test.income` amount 250 twice with the same idempotency key | PASS — one outbox row |
| Process creates a draft entry with 250 debit / 250 credit | PASS — balanced and draft |
| Processing again does not duplicate or pick a non-pending event | PASS |
| Event with a missing mapping is marked `failed` and creates no entry | PASS |

The test uses the R1 open period/seeded COA and rolls back. It does not leave outbox rows or journal entries in the demo DB.

## 3. Demo state

- `journal_mappings` and `journal_event_outbox` created; RLS enabled.
- No mappings/outbox rows seeded; the processor is ready for operational events.
- No production/remote migration; no worker/UI yet.

## 4. Limits / follow-ups

1. No automatic worker/scheduler; `process_next_journal_event` is called explicitly. A scheduled worker is still needed.
2. Failed events are visible but have no automatic retry/reset function; an operator would need a controlled retry path (Stage 9 approval scope).
3. No production event sources wired to bookings/orders/expenses/payments yet; mappings are configurational.
4. Drafts are not posted automatically; posting remains the separate controlled `post_journal_entry` action.
5. No audit log for queue/process transitions yet; outbox status/attempts/last_error provide operational visibility.
6. Period selection uses the current date; backdated events require an explicit period/date parameter in a future version.

## 5. Rollback

Revert the migration commit or restore the pre-Stage 7 backup. The migration is additive; do not run a destructive rollback against production without approval.
