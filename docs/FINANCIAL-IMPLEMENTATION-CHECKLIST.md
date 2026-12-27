# KAPWA Financial Upgrade — Master Implementation Checklist

**Status date:** 27 December 2026  
**Current stage:** Stage 2 multi-resort tenancy and per-resort RLS passed on the isolated test DB and applied to the local demo DB (single resort). Stage 3 ledger/journal foundation next.  
**Rule:** a row is only “Done” with evidence: a test, a reconciliation, or a running check. “Partial” means a piece exists but the requirement is not met. “Not started” means no implementation.

---

## 1. Currency foundation

| # | Requirement | Status | Evidence / note | Next step |
|---|---|---|---|---|
| 1 | PHP is the default for new resorts | Partial | Seed and UI assume PHP; there is no explicit default-currency setting checked in the audit | Add resort currency setting with PHP default |
| 2 | USD and EUR are optional | Not started | No currency data or formatter support | Add currency codes and formatter |
| 3 | Resort admin can select PHP/USD/EUR | Not started | No selector found | Add setting + validation |
| 4 | Correct symbol, code, decimals and formatting everywhere | Partial/Blocked | 49 files, 394 `₱` occurrences; 49 files with `en-PH` | One currency formatter, used by all screens/exports |
| 5 | Store currency code explicitly with every financial transaction | Not started | Only `expenses.currency` exists; bookings/orders/room transactions/payroll/time entries have none | Add currency to all money records; backfill explicitly |
| 6 | Never change only the symbol while leaving the amount unchanged | Not implemented | Hard-coded symbols across UI | Enforce amount+currency together in the data/model |
| 7 | Never silently convert historical records | Not started | No conversion logic; risk exists | Immutable original amounts/currencies; explicit conversions only |
| 8 | Preserve original transaction amounts and currencies | Not started | Amounts exist, currency mostly missing | Add fields and migration/backfill |
| 9 | Support exchange rates and conversion records | Not started | No rate tables | Add rate/conversion records |
| 10 | Store the exchange rate used for each converted transaction | Not started | — | Rate + rate date + source per conversion |
| 11 | Reports distinguish original transaction currency from reporting currency | Not started | Reports assume one currency | Add currency columns/report grouping |
| 12 | One consistent currency configuration/formatting system; avoid duplicated logic | Not started | 49 files with hard-coded formatting | Shared module and lint/CI check |

---

## 2. Accounting foundation

| # | Requirement | Status | Evidence / note | Next step |
|---|---|---|---|---|
| 13 | Configurable chart of accounts per resort | Not started | No COA tables | Add COA + admin UI |
| 14 | Standard categories: assets, liabilities, equity, revenue, expenses | Not started | — | COA taxonomy + validation |
| 15 | Journal entries with double-entry bookkeeping | Not started | No journal/GL | Add journal lines + balancing rule |
| 16 | General ledger | Not started | — | GL ledger from journal entries |
| 17 | Trial balance | Not started | — | Trial balance report + reconciliation |
| 18 | P&L | Partial | P&L report exists, but sums bookings/orders/expenses; not ledger-based | Replace/report from GL |
| 19 | Balance sheet | Not started | — | Build from GL/accounts |
| 20 | Cash flow | Not started | — | Build from payments/expenses/payroll |
| 21 | Accounts receivable / accounts payable | Not started | No AR/AP ledgers | Add AR/AP and aging |
| 22 | Booking/accommodation revenue | Partial | `paid_amount`/`addons_total`; add-on double-count (F-03) | Reconcile to payment ledger |
| 23 | POS/F&B/bar revenue | Partial | Orders exist; service charge handling and COGS need definition | Define gross/net + service charge treatment |
| 24 | Payments | Partial/Not started | `room_transactions` ledger; no payment table | Payment ledger + allocation |
| 25 | Deposits | Not started | Folded into `paid_amount`; no deposit field | Deposit ledger/allocation |
| 26 | Refunds | Not started | No refund table | Refund/reversal records |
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
| 38 | Audit trail and history | Partial | Audit logs/room transactions exist; not a complete financial audit trail | Append-only financial event log |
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
