# KAPWA Financial Upgrade — Master Implementation Checklist

**Status date:** 28 December 2026  
**Current stage:** Stage 12 — signed-admin approval decisions, with Stage 11 operating core and the two vertical workflows proven at SQL/API level and admin UI entry points. Final hardening and production-readiness review remain.  
**Rule:** a row is only “Done” with evidence: a test, a reconciliation, or a running check. “Partial” means a piece exists but the requirement is not met. “Not started” means no implementation.

---

## 1. Currency foundation

| # | Requirement | Status | Evidence / note | Next step |
|---|---|---|---|---|
| 1 | PHP is the default for new resorts | Partial — Stage 3 | `resorts.default_currency` defaults PHP; money-table trigger falls back PHP; currencies seeded | Add a resort admin selector |
| 2 | USD and EUR are optional | Partial — Stage 3 | `currencies` seeded with PHP/USD/EUR; `money.ts` formats/rounds; 4 unit tests | Add USD/EUR UI adoption |
| 3 | Resort admin can select PHP/USD/EUR | Partial — Stage 3 | `resorts.default_currency` stored; admin-only via existing config policy | Add selector + validation |
| 4 | Correct symbol, code, decimals and formatting everywhere | Partial — Stage 3 | `src/lib/money.ts` is the formatter; RoomBillingTab ledger uses it; many screens still hard-code ₱ | Replace remaining displays with `formatMoney` |
| 5 | Store currency code explicitly with every financial transaction | Partial — Stage 3 | `currency_code` on 10 money tables; trigger defaults to resort currency; expenses backfilled from verified PHP; other historical rows remain NULL until verified | Backfill/report unknown rows |
| 6 | Never change only the symbol while leaving the amount unchanged | Not implemented | Hard-coded symbols across UI | Enforce amount+currency together in the data/model |
| 7 | Never silently convert historical records | Not started | No conversion logic; risk exists | Immutable original amounts/currencies; explicit conversions only |
| 8 | Preserve original transaction amounts and currencies | Partial — Stage 3 | Amounts untouched; expenses `currency_code` backfilled from verified `currency` (all PHP); non-expense historical rows remain NULL, not silently converted | Document/verify before backfill |
| 9 | Support exchange rates and conversion records | Partial — Stage 3 | `exchange_rates` table with pair/date/source/rate; no conversion posting yet | Add conversion entries/reporting |
| 10 | Store the exchange rate used for each converted transaction | Not started | — | Rate + rate date + source per conversion |
| 11 | Reports distinguish original transaction currency from reporting currency | Not started | Reports assume one currency | Add currency columns/report grouping |
| 12 | One consistent currency configuration/formatting system; avoid duplicated logic | Not started | 49 files with hard-coded formatting | Shared module and lint/CI check |

---

## 2. Accounting foundation

| # | Requirement | Status | Evidence / note | Next step |
|---|---|---|---|---|
| 13 | Configurable chart of accounts per resort | Partial — Stage 6 | `accounts` per resort with code/name/type/normal balance/parent/active; demo COA seeded; no admin UI | COA admin UI + mappings |
| 14 | Standard categories: assets, liabilities, equity, revenue, expenses | Partial — Stage 6 | Account type and normal-balance checks; demo accounts cover all five categories | Validation/reporting |
| 15 | Journal entries with double-entry bookkeeping | Partial — Stage 7 + Stage 11 | `journal_entries` + `journal_lines`; draft posting, balance check, immutability, closed-period guard; idempotent outbox/mapping processor creates balanced drafts. Stage 11 wires `order.closed` and `payment.received` from room-service/checkout workflows; tests prove 890/1000 journals and replay safety. Booking/expense/payment sources beyond these workflows remain. | Wire remaining booking/expense/payment event sources; UI posting gate |
| 16 | General ledger | Partial — Stage 8 / 10 / 11 | Journal entries/lines are the GL source; automated drafts via outbox; `trial_balance`, `pnl_gl_summary`, `balance_sheet_summary` read posted entries only. Stage 10 adds AR/AP subledgers, bank accounts/reconciliations, cash flow and period close. Stage 11 adds workflow/agent event tables and routes room-service/checkout events into drafts; all executed SQL suites pass. | UI data-load test with a staff token; production deploy |
| 17 | Trial balance | Partial — Stage 8 | `trial_balance(resort, start, end)` returns account debit/credit/balance from posted journal lines; test 700/700 | Period locks/reconciliation |
| 18 | P&L | Partial — Stage 8 | `pnl_settings` + `pnl_summary` (operational/accrual); new `pnl_gl_summary` from posted GL lines; test 500 revenue / 200 expenses / 300 net | UI adoption and mapping reconciliation |
| 19 | Balance sheet | Partial — Stage 8 | `balance_sheet_summary` from posted GL: assets/liabilities/equity plus net profit; test difference 0 with 300 assets/300 net | Retained-earnings rollforward and full equity |
| 20 | Cash flow | Partial — Stage 10 | `cash_flow_statement` derives operating cash from posted 1000/1010 GL lines; test verifies operating cash 400 and closing cash 400 on a balanced fixture. | Wire into `/admin/finance`; reconcile to bank statements |
| 21 | Accounts receivable / accounts payable | Partial — Stage 10 | `customers`, `suppliers`, `ar_invoices`, `ap_invoices`, `ar_aging`, `ap_aging` exist with RLS and admin writes; test verifies AR 800/1-30 and AP 500/1-30. | Seed AR/AP from operational records; wire into `/admin/finance`; reconcile aging to source invoices |
| 22 | Booking/accommodation revenue | Partial | `paid_amount`/`addons_total`; add-on double-count (F-03) | Reconcile to payment ledger |
| 23 | POS/F&B/bar revenue | Partial | Orders exist; service charge handling and COGS need definition | Define gross/net + service charge treatment |
| 24 | Payments | Partial — Stage 5 | `payments` + `payment_allocations`; record/allocate/refund functions; full allocation/refund balance checks; existing `room_transactions` retained | Reconcile/backfill to old ledger; app UI |
| 25 | Deposits | Partial — Stage 5 | `deposits` table with held/applied/refunded/cancelled status | Apply/release deposits; app UI |
| 26 | Refunds | Partial — Stage 9 | `refunds` table with balance cap; `approval_requests` + `financial_audit_log`; approved-only reversal path; rejected approval cannot reverse | Payment/refund posting gate and UI |
| 27 | Expenses | Partial | `expenses` + Resort Ops mirror; pending included; currency only on one table | Normalize + status/currency |
| 28 | Payroll | Partial | Rates/time entries/payments exist; no currency/net/components/deductions | Payroll register + components |
| 29 | Tax/VAT | Partial | VAT fields/breakdowns exist; no tax register/return | Tax ledger + register |
| 30 | Invoices and receipts | Partial | PDF generation only; no ledger/sequence/archive | Invoice/receipt ledger |
| 31 | Financial dashboards and charts | Partial — Stage 10 / 11 | `/admin/finance` renders overview/COA/GL/journals/approvals/payments/AR-AP/bank/periods/audit and uses `formatMoney`; build passes and the page renders. Stage 11 adds `/admin/agents` (Agent Control Centre: workflows, runs, actions, approvals, events, retry) and `/admin/workflows` (Workflow Lab: create room service, serve/pay, start checkout, complete HK/checkout). Both build and are admin-only. | Staff-token/browser data-load test; production deploy |
| 32 | Reports and accounting exports | Partial | PDF export exists; accounting export not verified | CSV/PDF exports tied to ledger |
| 33 | Guest-facing interfaces | Partial | Guest portal/payments exist; ₱ hard-coded | Currency + ledger-aware display |
| 34 | Admin/staff interfaces | Partial | Screens exist; ₱ hard-coded; permissions weak | Currency + RLS + role checks |
| 35 | Agent responses and financial summaries | Partial | TALA/operator exist; financial summaries may hard-code ₱ | Currency-aware agent context |
| 36 | Resort-level permissions and RLS | Partial — Stage 1 passed; Stage 2 tenancy + per-resort RLS passed on test/demo | Stage 2 added `resort_id` to 62 tenant tables, `resorts`/`resort_members`, backfill, trigger stamping, per-resort policies, and admin-only config updates. Stage1 suite still passes. See `docs/security/STAGE2-TENANCY-EVIDENCE.md`. | Stage 3 ledger + role refinement |
| 37 | Multi-resort support | Partial — Stage 2 implemented on test/demo | `resorts`/`resort_members`; 84 tenant tables scoped and backfilled (0 nulls); 0 tenant tables with RLS off; 345 policies. Multi-resort demo install and app active-resort selector remain. | Stage 3 + app selector/Edge deploy |
| 38 | Audit trail and history | Partial — Stage 9 / 11 / 12 | `financial_audit_log` for approvals/reversals; Stage 11 adds `operational_events`, `agent_runs`, `agent_actions`, workflow steps and idempotency keys, with append-oriented event/outbox state and retry. Stage 12 records the signed approver on decisions. Existing audit logs/room transactions remain; not every source is wired. | Wire remaining sources; browser/RLS proof |
| 39 | Historical records preservation | Not started/risk | No currency/ledger history; risk of relabeling | Migration plan + immutability |
| 40 | Testing/acceptance for every financial flow | Partial — Stages 1–4, 6–12 SQL suites pass; Stage 5 draft is not run; full financial flows remain | Executed suites on `kapwa_rls_test` exit 0: Stage 1 23/23, Stage 2 10/10, Stage 3 6/6, Stage 4 2/2, Stage 6 GL guards, Stage 7 idempotent automation, Stage 8 reports, Stage 9 approvals/audit, Stage 10 AR/AP/bank/cash-flow/period-close, Stage 11 operating core (idempotent room service/checkout, journals 890/1000, no duplicate payments/housekeeping, agent history), Stage 12 approval actions (admin decision, approver identity, audit, non-admin blocked). `npm test` 35/35. See `docs/security/` and `docs/FINANCIAL-IMPLEMENTATION-PLAN.md`. | UI data-load/E2E, backfill reconciliation, failed-event/concurrency tests, production-readiness review |

---

## 2A. Stage 11 — shared operating core

Status: **PASS at SQL/API level** on `kapwa_rls_test`; applied to local `postgres`; admin UI entry points build.

| Requirement | Status | Evidence |
|---|---|---|
| Canonical workflow records | PASS | `workflow_instances`, `workflow_steps`; links on orders/guest requests/housekeeping |
| Event/outbox processing | PASS | `operational_events`, `process_operational_events`, `retry_operational_event`; journal mappings |
| Idempotency | PASS | Unique keys/indexes; replay tests for room service, payment, checkout start, HK completion, checkout complete |
| Agent action history | PASS | `agent_runs`, `agent_actions`; 3+ runs/actions in test |
| Approval workflows/provenance | PARTIAL | `approval_requests` extended with workflow/agent/idempotency; queue read-only in Agent Control Centre; approve/reject/post still in financial path |
| Two vertical workflows | PARTIAL at UI, PASS at DB/API | Room service and checkout end-to-end SQL tests; Workflow Lab admin UI; guest interface not wired |
| No duplicate orders/payments/journals/housekeeping | PASS in tests | Replay tests; unique indexes; journal 890/1000 balanced |
| Dashboard from real records | PARTIAL | Admin pages query real tables/RPCs; browser/staff-token data-load not verified |
| Traceability | PASS in test | Events, agent runs/actions, workflow steps, journal drafts |

Residual: guest-facing integration, human-takeover state, concurrency/load, failed-event retry test, remaining booking/expense sources, and production hardening.

---

## 2B. Stage 12 — signed-admin approval decisions

Status: **PASS** on `kapwa_rls_test`; applied to local `postgres`.

| Requirement | Status | Evidence |
|---|---|---|
| Admin-only decision | PASS | `decide_my_approval` requires `employee_id` in signed JWT and `is_admin()`; non-admin rejected |
| Approver identity | PASS | `approved_by` set to the JWT employee (`...0080` in test) |
| Audit trail | PASS | one `approved_approval` row in `financial_audit_log` |
| Rejection reason | PARTIAL | API accepts `p_reason`; UI prompts for rejection text; test covers approval path and non-admin block |
| Human takeover state | PARTIAL | failed/waiting runs visible; explicit takeover state not modeled |

Residual: browser-level approval UI test with a signed admin session, concurrency/load, and full rejection-path test.

---

## 3. Decisions needed before implementation

1. **Accounting basis:** cash or accrual for expenses/payroll? This changes F-04 and the reports.
2. **Service charge:** is the 10% service charge revenue, a pass-through, or an expense? This changes POS revenue and margins.
3. **Add-ons:** should `paid_amount` include add-ons or exclude them? Pick one source of truth (F-03).
4. **Multi-resort:** single-resort first, or tenant-scoped from the start? This affects the schema/RLS sequence.
5. **TALA:** live model for demos (cloud/faster) or scripted/FAQ-only for now?
6. **Legacy data:** how much existing production data must be preserved/backfilled, and who signs off on the currency backfill?

---

## 4. Stage gates

- **Gate 1 — Perimeter:** RLS/auth locked; demo isolated; anonymous writes fail.
- **Gate 2 — Currency:** every money record has a code; one formatter; historical preservation verified.
- **Gate 3 — Payments:** payment/deposit/refund ledger reconciles to bookings/orders/room transactions.
- **Gate 4 — Ledger:** journal entries balance; trial balance balances; P&L/balance sheet/cash flow derive from the ledger.
- **Gate 5 — Tax/documents:** VAT register and invoice/receipt ledger tie to the ledger; documents are reissuable from immutable data.
- **Gate 6 — Payroll:** gross/deductions/net reconcile to time and payments.
- **Gate 7 — Multi-resort:** tenant isolation tests pass; no cross-resort reads/writes.

Do not start the next gate until the current gate has passing happy-path and failure-path tests.

---

## 5. Stage 10 evidence (28 December 2026)

- Migration: `supabase/migrations/20261227000010_stage10_subledgers_reports.sql`.
- Test: `supabase/tests/stage10_subledgers_test.sql` — passes on isolated `kapwa_rls_test` (exit 0, rolled back): AR aging 800 / 1-30, AP aging 500 / 1-30, bank reconciliation computed 400 / difference 0, operating cash flow 400, closing cash 400, draft blocks period close, posted period closes.
- Applied to local demo `postgres`; `ar_invoices`, `ap_invoices`, `bank_accounts`, `bank_transactions`, `bank_reconciliations` exist and are empty (no seeded AR/AP/bank data yet).
- Security: RLS enabled on the new subledger/bank tables; authenticated SELECT scoped by `current_resort_id()`; admin-only writes; `posting_periods` scoped; audit row written on close.
- Full detail: `docs/FINANCIAL-IMPLEMENTATION-PLAN.md` data-shape block; this checklist rows 16, 20, 21 and 40.
- Not done: AR/AP seeding from bookings/orders/expenses, bank reconciliation UI, backfill/reconciliation report, production apply, merge/deploy.

## 6. Stage 1 evidence (27 December 2026)

- Migration: `supabase/migrations/20261227000001_stage1_rls_security.sql`.
- Tests: `supabase/tests/stage1_rls_test.sql` — passes on isolated `kapwa_rls_test` DB (exit 0), all writes rolled back.
- Backup: local demo dump SHA-256 `76d6766e0305bbaa06aef192cca036705d4e9836a24b589a96c3b12203e2b1cd`.
- Policies: 254 before → 293 after. Public/anon write policies: 168 → 4 guest INSERT intake policies. RLS-disabled tables: 2 (`time_entries`, `weekly_schedules`) → 0.
- Live API: anon INSERT expenses denied (401/42501); Maria INSERT/PATCH allowed; Jose PATCH settings 0 rows; anon guest order INSERT allowed; Maria order PATCH allowed; anon guest-request UPDATE denied; Maria guest-request INSERT allowed.
- Full detail: `docs/security/STAGE1-RLS-EVIDENCE.md`; inventory CSVs in `docs/security/`.
- Not done: production apply, merge to main, deploy, tenancy/resort scoping, full role-based access control.
