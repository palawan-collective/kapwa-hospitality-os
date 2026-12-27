# KAPWA Financial Upgrade — Master Implementation Checklist

**Status date:** 27 December 2026  
**Current stage:** Stage 9 approval/reversal/audit controls passed on the isolated test DB and applied to the local demo DB (single resort). Final hardening and production-readiness review remain.  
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
| 15 | Journal entries with double-entry bookkeeping | Partial — Stage 7 | `journal_entries` + `journal_lines`; draft posting, balance check, immutability, closed-period guard; idempotent outbox/mapping processor creates balanced drafts; no production event sources yet | Wire real booking/order/expense/payment events |
| 16 | General ledger | Partial — Stage 8 | Journal entries/lines are the GL source; automated drafts via outbox; `trial_balance`, `pnl_gl_summary`, `balance_sheet_summary` read posted entries only | AP/AR subledger + cash flow |
| 17 | Trial balance | Partial — Stage 8 | `trial_balance(resort, start, end)` returns account debit/credit/balance from posted journal lines; test 700/700 | Period locks/reconciliation |
| 18 | P&L | Partial — Stage 8 | `pnl_settings` + `pnl_summary` (operational/accrual); new `pnl_gl_summary` from posted GL lines; test 500 revenue / 200 expenses / 300 net | UI adoption and mapping reconciliation |
| 19 | Balance sheet | Partial — Stage 8 | `balance_sheet_summary` from posted GL: assets/liabilities/equity plus net profit; test difference 0 with 300 assets/300 net | Retained-earnings rollforward and full equity |
| 20 | Cash flow | Not started | — | Build from payments/expenses/payroll |
| 21 | Accounts receivable / accounts payable | Not started | No AR/AP ledgers | Add AR/AP and aging |
| 22 | Booking/accommodation revenue | Partial | `paid_amount`/`addons_total`; add-on double-count (F-03) | Reconcile to payment ledger |
| 23 | POS/F&B/bar revenue | Partial | Orders exist; service charge handling and COGS need definition | Define gross/net + service charge treatment |
| 24 | Payments | Partial — Stage 5 | `payments` + `payment_allocations`; record/allocate/refund functions; full allocation/refund balance checks; existing `room_transactions` retained | Reconcile/backfill to old ledger; app UI |
| 25 | Deposits | Partial — Stage 5 | `deposits` table with held/applied/refunded/cancelled status | Apply/release deposits; app UI |
| 26 | Refunds | Partial — Stage 9 | `refunds` table with balance cap; `approval_requests` + `financial_audit_log`; approved-only reversal path; rejected approval cannot reverse | Payment/refund posting gate and UI |
| 27 | Expenses | Partial | `expenses` + Resort Ops mirror; pending included; currency only on one table | Normalize + status/currency |
| 28 | Payroll | Partial | Rates/time entries/payments exist; no currency/net/components/deductions | Payroll register + components |
| 29 | Tax/VAT | Partial | VAT fields/breakdowns exist; no tax register/return | Tax ledger + register |
| 30 | Invoices and receipts | Partial | PDF generation only; no ledger/sequence/archive | Invoice/receipt ledger |
| 31 | Financial dashboards and charts | Partial | Dashboard/P&L exist; not ledger-backed | One reporting engine |
| 32 | Reports and accounting exports | Partial | PDF export exists; accounting export not verified | CSV/PDF exports tied to ledger |
| 33 | Guest-facing interfaces | Partial | Guest portal/payments exist; ₱ hard-coded | Currency + ledger-aware display |
| 34 | Admin/staff interfaces | Partial | Screens exist; ₱ hard-coded; permissions weak | Currency + RLS + role checks |
| 35 | Agent responses and financial summaries | Partial | TALA/operator exist; financial summaries may hard-code ₱ | Currency-aware agent context |
| 36 | Resort-level permissions and RLS | Partial — Stage 1 passed; Stage 2 tenancy + per-resort RLS passed on test/demo | Stage 2 added `resort_id` to 62 tenant tables, `resorts`/`resort_members`, backfill, trigger stamping, per-resort policies, and admin-only config updates. Stage1 suite still passes. See `docs/security/STAGE2-TENANCY-EVIDENCE.md`. | Stage 3 ledger + role refinement |
| 37 | Multi-resort support | Partial — Stage 2 implemented on test/demo | `resorts`/`resort_members`; 62 tenant tables scoped and backfilled (0 nulls); 0 tenant tables with RLS off; 292 policies. Multi-resort demo install and app active-resort selector remain. | Stage 3 + app selector/Edge deploy |
| 38 | Audit trail and history | Partial — Stage 9 | `financial_audit_log` for approvals/reversals; existing audit logs/room transactions remain; not a complete event ledger | Append-only event log + UI |
| 39 | Historical records preservation | Not started/risk | No currency/ledger history; risk of relabeling | Migration plan + immutability |
| 40 | Testing/acceptance for every financial flow | Partial — Stage 1 security tests pass; full financial flows remain | `supabase/tests/stage1_rls_test.sql` passes (exit 0); live API evidence: anon writes denied, Maria allowed, guest intake INSERT allowed, guest UPDATE denied. See `docs/security/STAGE1-RLS-EVIDENCE.md`. | Continue financial-flow and reconciliation tests |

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

## 5. Stage 1 evidence (27 December 2026)

- Migration: `supabase/migrations/20261227000001_stage1_rls_security.sql`.
- Tests: `supabase/tests/stage1_rls_test.sql` — passes on isolated `kapwa_rls_test` DB (exit 0), all writes rolled back.
- Backup: local demo dump SHA-256 `76d6766e0305bbaa06aef192cca036705d4e9836a24b589a96c3b12203e2b1cd`.
- Policies: 254 before → 293 after. Public/anon write policies: 168 → 4 guest INSERT intake policies. RLS-disabled tables: 2 (`time_entries`, `weekly_schedules`) → 0.
- Live API: anon INSERT expenses denied (401/42501); Maria INSERT/PATCH allowed; Jose PATCH settings 0 rows; anon guest order INSERT allowed; Maria order PATCH allowed; anon guest-request UPDATE denied; Maria guest-request INSERT allowed.
- Full detail: `docs/security/STAGE1-RLS-EVIDENCE.md`; inventory CSVs in `docs/security/`.
- Not done: production apply, merge to main, deploy, tenancy/resort scoping, full role-based access control.
