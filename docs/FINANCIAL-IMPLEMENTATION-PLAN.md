# KAPWA Financial Upgrade — Revised Implementation Plan

**Status:** Stages 1–12 are implemented and passing on the isolated test DB and applied to the local demo DB (single resort): tenancy/RLS, currency foundation, explicit P&L reporting, payment records, chart-of-accounts/double-entry journal foundation, idempotent automated draft entries, trial balance/GL P&L/balance-sheet reporting, approval/reversal/audit controls, Stage 10 AR/AP subledgers, bank accounts/reconciliation, cash flow and period close, Stage 11 shared operating core (workflow records, outbox/events, idempotency, agent runs/actions, approval provenance, and room-service/checkout workflows), and Stage 12 signed-admin approval decisions. Final hardening and production-readiness review remain.  
**Branch:** `demo/isla-verde-financial-audit`  
**Current commit:** `cf9d821`  
**Baseline:** `c20c705` (main `02de865`)
**Current data shape:** 97 public base tables; **84 tenant-owned tables** have `resort_id`; **16 money tables** have `currency_code`; 3 currencies are seeded; 0 exchange rates yet; 1 resort, 5 memberships, 0 null resort IDs, and 0 tenant tables with RLS disabled; `pnl_settings` is seeded for the active resort; Stage 5 payment tables, Stage 6 COA/journal tables, Stage 7 outbox/mapping tables, Stage 9 approval/audit tables, and Stage 11 workflow/event/agent tables are tenant-scoped; Stage 8 adds reporting functions over the same GL tables; Stage 10 adds AR/AP subledgers, bank accounts/transactions/reconciliations and period-close columns; Stage 11 adds workflow/step/event/agent-run/agent-action tables and links orders/guest requests/housekeeping to workflows with idempotency keys. The app is still single-resort per database.  
**Accepted stage-1 through stage-11 deliverables:** demo data/reset plus `docs/FINANCIAL-AUDIT.md`, `docs/FINANCIAL-IMPLEMENTATION-CHECKLIST.md`, `docs/security/STAGE2-TENANCY-EVIDENCE.md`, `docs/security/STAGE3-CURRENCY-EVIDENCE.md`, `docs/security/STAGE4-PNL-EVIDENCE.md`, `docs/security/STAGE5-PAYMENTS-EVIDENCE.md`, `docs/security/STAGE6-GL-EVIDENCE.md`, `docs/security/STAGE7-JOURNAL-AUTOMATION-EVIDENCE.md`, `docs/security/STAGE8-REPORTS-EVIDENCE.md`, `docs/security/STAGE9-APPROVALS-EVIDENCE.md`, the Stage 10 migration/test, the Stage 11 migration/test/evidence, the Stage 12 approval-action migration/test, `KAPWA-PLATFORM-STATUS.md`, and the Agent Control Centre / Workflow Lab admin pages. Rows 15, 16, 31, 37, 38, 40 and the Stage 11/12 checklist sections are updated.

This plan keeps the original 40-row checklist intact and adds stage/gate mapping. No requirement is removed. “Done” requires evidence: a migration dry run, a reconciliation, or an automated test.

---

## 0. Non-negotiables

- Work only on the current feature branch. No merge to `main`, no production deploy, no production data changes without explicit approval.
- Additive-first migrations. No `DROP`/destructive change until a later, separately approved gate and after a soak period.
- Expand/contract: add new columns/tables, backfill, switch reads/writes, then constrain. Keep old working paths available during transition.
- Every stage has happy-path and failure-path tests. A stage is not complete because the UI renders.
- Tenant context is server-side. Never trust a client-supplied `resort_id`.
- Preserve original amounts/currencies. No silent conversion or relabeling.
- Use a dedicated demo/local database for all data work; production only with explicit approval.
- Back up before every migration. Dry run on a clone. Record row counts, sums, orphan checks and RLS tests.

---

## 1. Multi-resort target model

### 1.1 Core tenancy objects

- `resorts`: id, name, slug, timezone, default currency, status, dates, settings.
- `resort_members`: employee/user identity, resort_id, role, status, active flag. One person may belong to multiple resorts; the JWT carries the **active resort**.
- A server-side `current_resort_id()` function reads the authenticated JWT/resort membership. RLS uses it. The client cannot choose another resort without a valid membership and a new active-resort session.

Existing `resort_profile` becomes the first resort / compatibility source. Existing employee PIN/JWT data must be mapped to a membership. If staff can work at more than one resort, the app needs an active-resort selector; if not, each employee is pinned to one resort. **Resolved in Stage 2:** the installation is single-resort by default. `resorts`/`resort_members` allow authorised multi-resort membership; the JWT carries the active resort. No client-chosen resort is trusted.

### 1.2 Classify all 68 tables before adding columns

Not every table is tenant-owned. Classify into:

1. **Tenant-owned:** resort operations, guests, bookings, units, rooms, orders, tabs, room transactions, expenses, payroll, time entries, invoices/receipts, documents, settings, menu, inventory, housekeeping, guest requests, etc.
2. **Global/reference:** genuinely shared catalogs or platform data (e.g., tax templates, countries, system config). Keep global only if justified; otherwise make tenant-scoped.
3. **Platform/system:** migrations, auth, outbox/audit infrastructure. Not tenant rows.

Only tenant-owned tables get `resort_id`. Shared reference tables need an explicit rule (`is_global` or a mapping table) so they do not silently leak across resorts.

### 1.3 Safe single-resort → multi-resort migration

Use an expand/contract sequence, all in one approved migration plan:

1. **Freeze and back up.** Stop writes or put the app in maintenance mode for the migration window. Take a verified backup. Clone the database for a dry run.
2. **Add tenancy scaffolding.** Create `resorts` and `resort_members`. Insert the current resort from `resort_profile`. Create the existing owner/admin membership from the current identity mapping. Do not change existing financial rows yet.
3. **Expand columns.** Add nullable `resort_id` to every tenant-owned table. Add composite indexes (`resort_id`, date/status columns) and foreign keys to `resorts`. Do not set `NOT NULL` yet.
4. **Backfill.** Set every existing row to the current resort. Preserve IDs, amounts, dates and relationships. Do not renumber records. Run validation: row counts per table, sums by financial table, orphan `resort_id` rows, and referential-integrity checks.
5. **Compatibility layer.** Add compatibility views/triggers if old queries need to keep working during the transition. The app can read the new `resort_id` while old queries still work. Avoid dual-writing to two different schemas.
6. **App switch.** Deploy a feature-flagged build that writes `resort_id` on new records and filters reads by the active resort. Old screens remain functional through compatibility paths. Monitor errors and reconciliation.
7. **Enforce RLS.** Enable RLS on tenant tables. Deny anonymous access. Add staff/admin/guest policies scoped to `current_resort_id()`. Keep service-role access only in controlled Edge Functions/server code with membership checks.
8. **Enforce constraints.** Add `NOT NULL` after backfill, check constraints for currency/status/amounts, and unique constraints where needed. Validate before locking.
9. **Contract later.** After a soak period and successful isolation tests, remove legacy compatibility policies/columns only in a separate approved migration. No destructive step in the first rollout.
10. **Rollback.** Reverse the expand phase (drop new columns/tables added in that phase) or restore the backup if the clone/migration fails. Keep the pre-migration backup until the gate is signed off.

**Migration evidence required:** clone dry run, backup restore check, before/after row counts and financial sums, orphan/integrity reports, RLS matrix (anonymous, staff, other resort, invalid resort), and app smoke tests for every financial screen.

---

## 2. Stage plan

### Stage 1 — Resolve critical RLS/security

**Goal:** No financial table or `time_entries` is publicly writable. Anonymous writes fail; staff/admin access is explicit; guest payment intake is secure.

**Database changes**
- Enable RLS on `time_entries` (currently off).
- Remove public INSERT/UPDATE/DELETE policies on bookings, orders, room transactions, expenses, Resort Ops mirrors, guest payment submissions and related financial tables.
- Revoke anonymous table grants where appropriate; expose controlled views/RPCs instead of direct public writes.
- Add staff/admin policies based on JWT claims (`employee_id`, permissions). Standardize token claims; do not accept client-side role flags.
- Replace public guest payment submission with a validated RPC/token flow that inserts and returns only safe data.
- Add audit logging for permission denials and privileged writes.

**Affected modules**
- Admin/control tower, reception, orders, room billing, cashier, guest portal, employee-auth, Edge Functions (`guest-chat`, `employee-auth`, guest request/order functions), client session handling.

**Security implications**
- Critical: anonymous writes must fail. Service role must not be exposed to the browser. Guest submissions need a booking access token or authenticated guest session.
- Audit who can read/write payroll, expenses and payments; enforce least privilege.

**Tests/evidence**
- Anonymous INSERT/UPDATE/DELETE on every financial table returns zero/401/permission error.
- Staff and admin writes still work; payroll permission still enforced.
- Guest submission succeeds only with valid booking context; invalid/forged context fails.
- Grant/policy inventory before and after; denial logs; app smoke tests.

**Preserve**
- Existing staff workflows, demo bypass (isolated), seed data, invoice PDFs, payroll screens. Do not change financial amounts in this stage.

---

### Stage 2 — Multi-resort tenancy and isolation

**Goal:** Multiple independent resorts with secure data isolation; existing single-resort data migrates safely.

**Database changes**
- Create `resorts`, `resort_members`, and `resort_id` on all tenant-owned tables (see 1.3).
- Add constraints/indexes; backfill current resort; enforce `NOT NULL` and FKs after validation.
- Add active-resort claim to the auth token and membership validation.
- Enable per-resort RLS; define guest access via booking token/RPC scoped to the resort.

**Affected modules**
- Auth/session and active-resort selector; AdminPage navigation; every operational screen; Reception/Orders/Rooms/Cashier/Payroll/Expenses; Guest Portal/TALA; Edge Functions; storage paths; demo/seed.

**Security implications**
- Cross-tenant read/write must fail for staff, guests and anonymous users. Service-role Edge Functions must verify membership and resort context. Storage and exported files must be tenant-scoped.

**Tests/evidence**
- Two seeded resorts; user A cannot read/write B; invalid/missing resort fails; anonymous fails.
- Migration counts/sums match pre-migration baseline for the single resort; no orphans.
- All key screens work for the existing resort; demo reset still works.

**Preserve**
- Existing resort IDs/records, staff logins/PIN flow where possible, current demo, invoice PDFs, payroll and reports. Use compatibility paths during transition.

---

### Stage 3 — Application-wide currency foundation

**Goal:** PHP default; USD/EUR optional; every money record stores its currency; exchange rates are explicit; one formatter everywhere.

**Database changes**
- `currencies` (code, name, minor units, symbol/formatting metadata), `exchange_rates` (base/quote, rate, date, source), resort default currency.
- Add `currency_code` to every money-bearing table: booking rates/paid amounts/add-ons, orders/tabs, room transactions, expenses, payroll payments/time entries, invoices/receipts, payment/deposit/refund records (when introduced).
- Add exchange-rate/conversion fields where a converted amount is stored; preserve original amount and currency. Decide line-level currency for mixed-currency orders; default to order currency, with optional line currency if mixed.
- Backfill existing rows with the resort default (PHP for current data) explicitly; do not retroactively convert. Add constraints for code format, amount scale and consistency.
- One money formatting module used by UI, PDFs, exports and agent responses.

**Affected modules**
- Currency settings, Admin/Setup, all financial screens, invoice/receipt PDFs, CSV/PDF exports, agent/operator summaries, demo seed.

**Security/implications**
- No silent conversion; historical records keep original currency. Currency changes require authorization and audit. Formatting differences must not change amounts.

**Tests/evidence**
- PHP/USD/EUR display and storage; rounding/allocation rules; FX conversion with stored rate; old records unchanged; formatter snapshots; PDF/export checks.
- Migration backfill report and constraint validation.

**Preserve**
- PHP demo data and existing amounts. Existing reports remain readable; feature-flag new formatter if needed.

---

### Stage 4 — Correct P&L calculations

**Goal:** One correct P&L logic: no duplicate add-ons, clear treatment of pending expenses, service charge, refunds/commissions, COGS and one net-profit definition.

**Database changes**
- Add/reporting configuration for accounting basis (cash/accrual), service-charge treatment, add-on source of truth, and COGS mapping. Prefer explicit settings/views over hidden logic. Do not create the full GL yet.
- Fix the revenue/expense definitions at the query/service layer; use the existing bookings/orders/expenses data until Stage 6.

**Affected modules**
- `ResortOpsPnLReport`, `ResortOpsDashboard`, Admin reports, demo P&L, PDF export.

**Security implications**
- Same tenant/RLS boundaries; no new public read/write paths. Report access follows staff/admin roles.

**Tests/evidence**
- Fixtures: booking with add-ons, pending expense, refund, commission, service charge, COGS. Expected P&L and net profit. Old vs new comparison. One net-profit definition. Pending shown separately or excluded per declared basis.
- Demo P&L reconciliation and a written explanation of any expected number change.

**Preserve**
- Existing report screens and demo. Keep old report available until the corrected one is approved; do not silently change historical numbers.

---

### Stage 5 — Payment, deposit, refund and invoice/receipt records

**Goal:** Explicit ledgers for payments, deposits, refunds, invoices and receipts; allocations and reconciliation; documents generated from immutable data.

**Database changes**
- `payments`, `payment_allocations`, `deposits`, `refunds`, `invoices`, `receipts`, `document_items`, numbering/sequence tables, plus status/currency/rate/reference/method/audit fields.
- Link to bookings/orders/room transactions. Backfill from existing `room_transactions`, `paid_amount`, guest submissions and invoices/PDFs where possible. Idempotent, reversible backfill.
- Keep existing ledgers during transition; add new ledgers as the system of record only after reconciliation.

**Affected modules**
- Add payment, checkout, cashier, guest payment submission, room billing, invoice/receipt PDF, print bill, admin archives, guest portal.

**Security implications**
- Payment/refund mutations server-side or via authorized RPCs; idempotency keys; refund approvals; tenant scope; no client-supplied totals; audit every mutation.

**Tests/evidence**
- Partial/overpayment, deposit held, refund/reversal, invoice/receipt numbering, reprint from ledger, reconciliation to bookings/orders/room transactions. Failure paths: duplicate payment, failed refund, mismatched allocation.

**Preserve**
- Existing payment records/ledgers, PDF layouts, demo data. Dual-read until new ledger reconciles; no destruction of old records.

---

### Stage 6 — Chart of accounts and double-entry general ledger

**Goal:** Configurable per-resort COA, balanced journal entries, general ledger, draft entries that later post.

**Database changes**
- `accounts` (per resort, type, normal balance, parent/children, active), `journal_entries`, `journal_lines`, `posting_periods`, optional balance views.
- Account mappings from financial events. Draft entries first; posting is a separate controlled action.
- Constraints: balanced debits/credits, valid account/period, positive quantities where applicable; no direct updates to posted lines.

**Affected modules**
- Admin/COA settings, reports, audit, payroll/expenses/payment integrations (later), demo.

**Security implications**
- Posting permissions, role separation, tenant scope, period locks, audit. Draft entries are editable; posted entries are not (Stage 9).

**Tests/evidence**
- Every journal balances; invalid accounts/periods fail; trial balance balances; reports tie to GL; multi-resort isolation; migration from existing reports reconciled.

**Preserve**
- Existing reports and data. GL starts in draft/parallel mode; old reports remain available until cutover.

---

### Stage 7 — Automate draft journal entries

**Goal:** Bookings, POS, expenses, payroll, payments/refunds and other events create balanced draft entries automatically, idempotently.

**Database changes**
- Event/outbox table, journal mapping tables, idempotency keys, posting jobs/status, retry/dead-letter, approval fields if required.

**Affected modules**
- Booking/reception, orders/tabs/kitchen/bar, expenses, payroll, payments/refunds, Edge Functions/server workers, admin automation queue, audit.

**Security implications**
- Service-role workers must verify tenant/membership; no arbitrary code; idempotent event IDs; failed jobs visible; no silent financial writes; audit every posting.

**Tests/evidence**
- Each event creates exactly one draft; duplicate events do not duplicate; failed jobs retry; amounts/currencies correct; draft balances; approval/reversal flows; end-to-end reconciliation.

**Preserve**
- Manual entry and existing workflows. Automation can be feature-flagged; fallback remains.

---

### Stage 8 — Trial balance, P&L, balance sheet, cash flow, AP/AR, bank reconciliation

**Goal:** Reports and subledgers derived from the GL; bank reconciliation; exports.

**Database changes**
- AR/AP subledger and aging views, bank accounts/transactions, reconciliation records, report/export metadata. Ensure reports read from GL/ledger, not direct transaction sums.

**Affected modules**
- Reports dashboard, P&L/balance sheet/cash flow, AP/AR, bank reconciliation, exports, admin.

**Security implications**
- Role-based report/export access; tenant scope; export audit; no unauthorized download of financial data.

**Tests/evidence**
- Trial balance balances; P&L/BS/cash flow tie to GL; AR/AP aging; bank rec differences explained; multi-resort isolation; deterministic exports; reconciliation to payments.

**Preserve**
- Existing P&L/dashboard during transition. Dual reporting until GL-based reports pass reconciliation.

---

### Stage 9 — Immutable posting history, reversals and approvals

**Goal:** Posted financial history is append-only; reversals are new entries; approvals are controlled; audit is complete.

**Database changes**
- Append-only posting history/audit tables, approval records, reversal entries, constraints/triggers blocking update/delete on posted data, optional hash/chain for integrity.

**Affected modules**
- Audit/backoffice, approval workflows, reporting, Edge Functions, payroll/expenses/payments.

**Security implications**
- Role-based approvals, no client-side bypass, service-role restrictions, tamper attempts logged/blocked, tenant scope, backup/restore.

**Tests/evidence**
- UPDATE/DELETE on posted entries fails; reversal creates balanced opposite entry; approval required where configured; audit shows actor/time/before-after; restore test; multi-resort isolation.

**Preserve**
- Existing audit logs/payroll/reports. Migration of current history into the new append-only model with a clear cutoff and reconciliation.

---

## 3. Stage gates and checklist

Each stage is a gate:

1. Perimeter/RLS locked; anon writes fail.
2. Multi-resort isolation passes; migration reconciled.
3. Currency on every money record; one formatter; historical preservation verified.
4. P&L rules corrected; one net-profit definition; fixtures pass.
5. Payments/deposits/refunds/documents reconcile.
6. COA/GL entries balance; trial balance balances.
7. Automation idempotent and reconciled.
8. Reports/AR/AP/bank rec tie to GL.
9. Posted history immutable; reversals/approvals auditable.

The original 40-row checklist remains the requirement source. This plan adds stages and gates; no checklist row is removed. A row moves to “Done” only with the evidence required by its stage.

## 4. Decisions needed before Stage 1/2

1. Accounting basis: cash or accrual for expenses/payroll.
2. Service charge: revenue, pass-through, or expense.
3. Add-ons: included in `paid_amount` or separate revenue (one source of truth).
4. Staff multi-resort: one resort per employee, or active-resort switching.
5. Shared vs tenant-scoped reference data (menus, tax templates, payment methods).
6. Legacy data: preserve/backfill policy and who signs off on currency backfill.
7. Posting authority/approval matrix and period-close rules.
8. Rounding/allocation rules for multi-line payments and FX conversions.

No implementation starts until the plan is approved and Stage 1 scope is confirmed.