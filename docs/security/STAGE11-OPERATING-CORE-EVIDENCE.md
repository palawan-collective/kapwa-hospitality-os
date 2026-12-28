# Stage 11 — Shared Operating Core: Evidence

**Status date:** 28 December 2026  
**Branch:** `demo/isla-verde-financial-audit`  
**Scope:** Isla Verde demo data in the isolated local Supabase/PostgreSQL stack. No production/customer database, no deploy, no merge.

## 1. What was added

### 1.1 Canonical workflow records

- `workflow_instances` — room-service and checkout workflows with resort scope, source record, idempotency key, status, current step and completion time.
- `workflow_steps` — per-workflow step state, attempts, input/output and errors.
- Link columns on `orders`, `guest_requests` and `housekeeping_orders`:
  - `orders.source_request_id`, `orders.workflow_id`, `orders.idempotency_key`
  - `guest_requests.order_id`, `guest_requests.workflow_id`
  - `housekeeping_orders.booking_id`, `workflow_id`, `idempotency_key`, `inspection_required`

Unique partial indexes prevent duplicate orders/housekeeping tasks for the same resort + idempotency key.

### 1.2 Event/outbox

- `operational_events` — append-oriented operational event log with resort scope, event type, aggregate, payload, status, attempts, error and processed timestamp.
- `process_operational_events(resort, limit)` — claims pending events, dispatches handlers, marks processed/failed and records errors.
- `retry_operational_event(event)` — resets a failed/pending event and reprocesses it.
- Journal mappings for `order.closed` (1200 AR / 4100 revenue) and `payment.received` (1000 cash / 1200 AR) for every resort.

### 1.3 Agent history

- `agent_runs` — agent name, trigger, status, idempotency key, input/output/error and timestamps.
- `agent_actions` — ordered actions per run: tool, action type, target, status, approval link, payload/result/error.
- `approval_requests` extended with `workflow_id`, `agent_name`, `request_type` and `idempotency_key`; unique partial index on resort + idempotency key.

### 1.4 Workflow functions

- `room_service_request(...)` — idempotent create; reuses an open guest request; creates workflow, order, event, agent run/action; returns workflow/order/total.
- `update_service_order(...)` — serves or posts payment; immutable paid/closed orders; inserts `order.closed` and `payment.received` events; processes journal drafts; updates workflow.
- `checkout_workflow_start(...)` — idempotent; creates or reuses one housekeeping task; sets unit `to_clean`; records event/agent history.
- `housekeeping_complete(...)` — idempotent; completes the task, sets unit `ready`, records event/agent history.
- `checkout_complete(...)` — records final payment, closes booking, sets unit `to_clean`, records checkout/payment events and processes the outbox.
- `process_operational_events(...)` and `retry_operational_event(...)`.

All functions are `security invoker`; RLS remains the access boundary. The Agent Control Centre and Workflow Lab are admin-only UI entry points.

## 2. Tests

`supabase/tests/stage11_operating_core_test.sql` runs on `kapwa_rls_test` in a transaction and rolls back.

Verified:

1. Room-service request total = 890.00 PHP.
2. Same idempotency key returns a replay and does not create a second order.
3. Served order creates no revenue journal.
4. Paid order creates exactly one posted payment; replay does not duplicate it.
5. `order.closed` journal is balanced and posts 890.00 debit to 1200 AR / 890.00 credit to 4100 revenue — the payload amount, not the mapping default of 1.
6. Checkout start with the same key does not create a second housekeeping task.
7. Housekeeping completion twice does not duplicate the completed task; unit becomes ready.
8. Checkout with 1000.00 creates one posted payment; replay does not duplicate it.
9. Room-service and checkout events are processed; no pending events remain.
10. At least three agent runs and three executed agent actions exist.
11. Final notice: `PASS Stage 11: idempotent room service/checkout, journal 890/1000, no duplicate payments or housekeeping tasks, agent history`.

Actual result: exit 0, `PASS Stage 11 ...`, `ROLLBACK`.

## 3. Data and integrity checks

- `orders` unique `(resort_id, idempotency_key)` where key is present.
- `housekeeping_orders` unique `(resort_id, idempotency_key)` where key is present.
- `operational_events` unique `(resort_id, idempotency_key)`.
- `approval_requests` unique `(resort_id, idempotency_key)` where key is present.
- New tables have RLS enabled; authenticated policies use `current_resort_id()`; child tables use workflow/run membership.
- Journal entries from Stage 11 are drafts until an authorised human posts them; paid/closed orders are immutable in the workflow functions.

## 4. Residual gaps

- The SQL/API workflows are proven. The admin Workflow Lab is wired to the same functions; the guest portal does not yet call `room_service_request` because the guest session is anon and the function is invoker/RLS-scoped. A guest booking/token path is required before guest-initiated orders can be exposed.
- The Workflow Lab is admin-only and uses the current resort; it is an operations tool, not a replacement for every station screen.
- Approval UI is a read-only queue. Approve/reject/post actions remain in the financial approval path; no new approve/reject RPC was added in this stage.
- Concurrency/lock contention is not stress-tested; idempotency is tested sequentially by replay.
- No WhatsApp/email integration, no TALA expansion, and no production deployment.

## 5. Artifacts

- Migration: `supabase/migrations/20261228000011_stage11_operating_core.sql`
- Test: `supabase/tests/stage11_operating_core_test.sql`
- UI: `src/pages/AgentControlCentre.tsx`, `src/pages/WorkflowLab.tsx`, routes in `src/App.tsx`, admin entry buttons in `src/pages/AdminPage.tsx`