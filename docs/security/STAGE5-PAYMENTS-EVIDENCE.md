# Stage 5 — Payment, allocation, refund and deposit records evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (single resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000005_stage5_payments_foundation.sql`
**Test:** `supabase/tests/stage5_payments_test.sql` (4 PASS / 0 FAIL)
**Existing suites:** Stage 1 23/23, Stage 2 10/10, Stage 3 6/6, Stage 4 2/2 after Stage 5.

## 1. What changed

- Added `payments` (resort, booking/order/room-transaction link, amount, currency, method, status, reference, paid_at).
- Added `payment_allocations` (payment, target type/id, amount, unique per payment/target) with a remaining-balance check.
- Added `refunds` (resort, payment, amount, reason, status, approver, timestamps) with a refund-balance cap.
- Added `deposits` (resort, booking, amount, currency, held/applied/refunded/cancelled status).
- Added RLS: staff/read and admin write for payment/deposit tables; allocations/refunds scoped through the parent payment/resort.
- Added `record_payment`, `allocate_payment`, and `refund_payment` functions. They enforce positive amounts, allocation totals not exceeding the payment, refund totals not exceeding the payment, and mark a payment `refunded` when fully refunded.
- Existing `room_transactions` and other operational ledgers are retained; this is a parallel ledger, not a replacement/backfill yet.

## 2. Test evidence (isolated `kapwa_rls_test`, rolled back)

Fixture: R1 booking/order, R2 booking/decoy.

| Check | Result |
|---|---|
| Record R1 payment 1,000; allocate 400 to booking and 600 to order | PASS |
| Allocate 1 more after full allocation | PASS (rejected) |
| Refund the full 1,000; payment status becomes `refunded` | PASS |
| Refund 1 more after full refund | PASS (rejected) |
| R1 cannot refund an R2 payment | PASS |

The test uses the `record_payment`/`allocate_payment`/`refund_payment` functions and the RLS policies, then rolls back. It does not leave payment data in the demo DB.

## 3. Demo state

- `payments`, `payment_allocations`, `refunds`, `deposits` created; RLS enabled.
- No payment rows seeded in the demo; the existing `room_transactions` ledger remains the historical record.
- No production/remote migration; no app UI yet.

## 4. Limits / follow-ups

1. No invoice/receipt ledger or numbering yet; Stage 5 plan includes those but this slice is payment/refund/deposit records only.
2. No automatic backfill from `room_transactions`/`paid_amount`; that requires a reconciliation plan and idempotent migration.
3. Allocations are generic and do not verify the target's resort in the trigger; the function/policies rely on the payment's resort. Add target validation before production use.
4. Posting/refunds are admin-only in this slice; cashier/staff role separation and approval workflows are still needed.
5. No UI or API surface yet; the functions are callable by authorized staff/admin roles.
6. Refunds are not reversal ledger entries; Stage 6 GL should map them.

## 5. Rollback

Revert the migration commit or restore the pre-Stage 5 backup. The migration is additive; do not run a destructive rollback against production without approval.
