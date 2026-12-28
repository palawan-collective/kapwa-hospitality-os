# KAPWA Platform Status — Source of Truth

**Status date:** 28 December 2026  
**Scope:** Isla Verde demo data in the isolated local Supabase/PostgreSQL stack. No production/customer database, no deploy, no merge to `main`.  
**Rule:** this file records what exists and what is verified. A row is only “Done” with a test, reconciliation, or running check. “Partial” means a piece exists but the requirement is not met. “Not started” means no implementation.

---

## 1. Repository and environment

| Item | State |
|---|---|
| Repo | `palawan-collective/kapwa-hospitality-os` |
| Branch | `demo/isla-verde-financial-audit` |
| Local stack | Supabase local, PostgreSQL `postgres` and `kapwa_rls_test`, API at `127.0.0.1:54321` |
| Frontend | React + TypeScript + Tailwind; Vite build passes |
| Tests | `npm test` 35/35; SQL suites S1–S11 and S15 pass |
| Demo data | Isla Verde demo; one resort, five memberships, 4 bookings, 10 units |
| Customer/production access | None by design |

Current local DB shape (after Stage 12): 97 public base tables; 84 tables with `resort_id`; 16 with `currency_code`; 3 currencies seeded; 1 resort + 5 memberships; 0 null resort IDs on tenant rows; 0 tenant tables with RLS disabled; 345 policies.

---

## 2. Security and tenancy

- Stage 1: RLS on time/schedule tables; public writes removed from 57 tables; four narrow guest intake INSERT policies remain (`guest_payment_submissions`, `guest_requests`, `guest_reviews`, `orders`); anon denied on `guest_faq_memory` and updates/deletes. 23/23 tests.
- Stage 2: `resorts`/`resort_members`; 62 tenant tables scoped and backfilled (now 84 with `resort_id` after later stages); per-resort policies; `current_resort_id()`; trigger stamping; old-token fallback only when one resort exists. 10/10 tests.
- Stage 3: currencies, exchange rates, `currency_code` on money tables, defaults to resort currency, legacy `currency` preserved; no silent PHP backfill. 6/6 tests.
- Stage 9: approvals/reversals/audit; posted entries immutable; closed periods locked. 5/5 tests.
- Stage 11: RLS on workflow/event/agent tables; child policies tied to workflow/run membership; grants to `authenticated` only. 11 assertions in the Stage 11 suite.
- Stage 12: `decide_my_approval` reads `employee_id` from the signed staff JWT, requires `is_admin()`, and delegates to the existing approval/audit path. 1 test: admin decision, approver identity, audit row, non-admin blocked.

**Residual:** RLS beyond REST/RPC (storage, Edge Functions, RPC argument spoofing) is not exhaustively tested. The app still has no guest booking token for the new room-service RPC; anon guest creation remains limited to the existing `guest_requests` intake.

---

## 3. Financial foundation

- Stages 1–10 cover currency, chart of accounts, double-entry GL, idempotent journal automation, trial balance/P&L/balance sheet, AR/AP subledgers, bank accounts/reconciliations, cash flow, period close, approvals and audit.
- All suites pass on `kapwa_rls_test`:
  - S1 23/23
  - S2 10/10
  - S3 6/6
  - S4 2/2
  - S6 10/10
  - S7 8/8
  - S8 7/7
  - S9 5/5
  - S10 9/9
  - S11 11 assertions / pass
  - `npm test` 35/35
- `/admin/finance` exists with 10 tabs and real RPC/table reads; build passes. A local staff-token build previously showed `NO RESORT`/zeros because the local token was rejected by PostgREST; this is an auth-boundary issue, not missing tables.
- No AR/AP/bank seed data, no backfill, no reconciliation-versus-trial-balance report, and no production accounting close yet.

---

## 4. Operating core (Stage 11–12)

Implemented and tested:

- `workflow_instances` / `workflow_steps`
- `operational_events` outbox with processing and manual retry
- `agent_runs` / `agent_actions`
- `room_service_request`, `update_service_order`, `checkout_workflow_start`, `housekeeping_complete`, `checkout_complete`
- Journal mappings and processing for `order.closed` / `payment.received`
- Idempotency keys and unique indexes for orders, housekeeping tasks, events and approvals
- Agent/approval provenance on `approval_requests`

Test evidence: journal 890.00 for a room service and 1000.00 for a checkout; no duplicate orders, payments, housekeeping tasks or journal entries on replay; agent runs/actions recorded; events processed.

Stage 15 — guest conversation ownership (implemented 28 Dec 2026, commit `37972ee`):
- `guest_conversations` + append-only `guest_conversation_events`; states `agent_handling`, `takeover_requested`, `assigned`, `human_handling`, `returned_to_agent`, `resolved`.
- `conversation_takeover_request`, `conversation_assign`, `conversation_release`, `conversation_resolve` with idempotency keys, owner-only release/resolve, and one active staff owner per booking.
- `/reception` “Guest conversations” panel: request takeover, accept, release to TALA, resolve.
- Browser evidence: Maria accepted and released Test Guest through takeover → assigned → human handling → released; Maria was denied releasing an Ana-owned chat; Ana was denied assigning a Maria-owned chat; a second takeover request by Maria while Ana owns it was rejected.
- SQL evidence: `supabase/tests/stage15_conversation_ownership_test.sql` passes takeover, one active owner, idempotency, permission, release and resolve, with rollback.
- `guest-chat` now refuses to generate a model reply when the booking has a staff owner (`assigned`/`human_handling`) and returns a handoff message. The RPC gate returns `false` while owned and `true` after release. The local edge runtime was not running, so the full edge-function reply path was not exercised in the browser at the time of this update.

UI:

- `/admin/agents` — Agent Control Centre: workflows, runs, actions, approvals, events, retry, and admin approve/reject actions.
- `/admin/workflows` — Workflow Lab: create room-service orders, serve/pay, start checkout, complete housekeeping, complete checkout.
- Both are admin-only, build, and read/write the same functions. The guest portal has not been wired to `room_service_request` yet.

---

## 5. Vertical workflows — acceptance position

| Workflow | Database/API | SQL proof | UI | Status |
|---|---|---|---|---|
| Guest room service → delivery → POS → accounting → dashboard | Implemented | Pass: total 890, payment 1, journal 890, replay safe | Workflow Lab (staff/admin) | Core proven; guest-facing trigger not wired |
| Guest checkout → housekeeping → inspection/readiness → reception → payment → accounting | Implemented | Pass: one HK task, unit ready, checkout payment 1000, replay safe | Workflow Lab (staff/admin) **and browser Reception**: B-201 checked out with ₱2,800 late-check-out payment; one posted payment, one balanced journal, HK completed, unit ready; double-click created one payment/HK/workflow | Core proven in browser |

The acceptance standard is a complete transaction from the guest interface. The database/API path is complete; the guest interface path still needs the booking/token integration and a check-in/checkout flow that calls these functions.

---

## 6. Agent Control Centre

Implemented: task/workflow history, retries, errors, pending approvals with admin approve/reject, failed/waiting runs, and a human-attention panel. Decisions require a signed admin staff JWT; the approver and audit row are written by the existing approval path. No TALA/specialist worker expansion yet; the Management Agent is not modified.

---

## 7. Explicitly not done

- No merge to `main`, no production deploy, no customer Supabase connection.
- No WhatsApp/email (no real credentials/webhooks).
- No TALA/specialist expansion beyond the existing agents.
- No guest-facing workflow UI yet (the staff Reception checkout is proven in the browser).
- No backfill, AR/AP/bank seeding, or production accounting close.
- No final RLS matrix for storage/Edge Functions/RPC argument spoofing.
- No performance/load test or multi-resort app selector.
- Known test-data defect (not code): repeated checkout attempts before the idempotency fix left extra `inspection_cleared` housekeeping orders for B-201; reset the demo before beta.
- Known blocker: the local Edge runtime container is not running, so `guest-chat` end-to-end and the full handoff reply path have not been exercised in the browser; the ownership RPC gate is proven.

---

## 8. Next actions (in order)

1. Wire `room_service_request` into the guest portal behind a booking access token, and wire checkout start/completion into the reception/checkout screen.
2. Add human-takeover state and failed-event/concurrency tests; verify the approval UI in a browser with a signed admin session.
3. Seed a demo AR/AP/bank fixture and add reconciliation-to-trial-balance proof.
4. Finish the multi-resort app selector and test the staff-token data path.
5. Only then expand TALA/specialists and WhatsApp/email with real credentials/webhooks.