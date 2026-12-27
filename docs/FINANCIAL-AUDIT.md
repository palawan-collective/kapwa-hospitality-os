# KAPWA Hospitality OS — Financial Audit (read-only)

**Date:** 27 December 2026  
**Repository:** `palawan-collective/kapwa-hospitality-os`  
**Commit inspected:** `02de865` (main)  
**Branch used:** `demo/isla-verde-financial-audit`  
**Scope:** source code, Supabase migrations, the isolated local demo schema, and the running demo UI.  
**Constraint honoured:** no schema changes, no production data changes, no deploy, no merge to `main`. The repository working tree was restored to its clean base before delivery; the demo seed and these reports are the only new files.

---

## 1. Verdict

The app is demo-ready and the financial data model is usable for a single resort. It is **not accounting-ready** for the multi-resort, multi-currency system in the approved brief.

The main problems:

1. **Currency is mostly not stored.** Only `expenses.currency` exists. Bookings, orders, room transactions, payroll payments and time entries store amounts without a currency code. The UI hard-codes ₱ in 49 files (394 occurrences).
2. **Row Level Security is wide open on financial tables.** Public policies allow anonymous insert/update/delete on bookings, orders, room transactions, expenses and the Resort Ops mirror. `time_entries` has RLS disabled. Payroll itself is role-gated, but the surrounding ledger is not.
3. **The P&L double-counts add-ons.** It adds `paid_amount` and `addons_total`, but `paid_amount` already includes add-ons in the current booking flow.
4. **Pending expenses count as incurred.** The P&L filters by date, not payment status.
5. **There are two different net-profit definitions** on the dashboard and in the P&L report.
6. **Payments, deposits, refunds, invoices and receipts are not modelled as ledgers.** There is no payments/refunds/deposits table, no invoice/receipt table, and bookings have no separate deposit/balance fields.
7. **Payroll is only partially modelled.** Amounts exist, but there is no currency, gross/net/deduction structure, or confirmed overtime/night-differential logic.

The demo is intentionally isolated. The public policies are a real production risk, not just a local convenience.

---

## 2. What already works

- Reservations, units, room types, guests and guest requests.
- Housekeeping task boards and status updates.
- Orders/tabs and kitchen/bar workflow.
- Expense entry with VAT fields and a Resort Ops expense mirror.
- A dashboard with occupancy, housekeeping, current guests and task alerts.
- A P&L report with revenue lines, expense categories, net profit, margin, VAT breakdown and PDF export.
- Invoice PDF generation and room-charge/payment display through `room_transactions`.
- Payroll payments, time entries, payroll settings and a role-gated payroll policy.
- Basic RLS helpers (`is_admin`, `is_staff`, `has_permission`) and role-gated policies on `employees`, `employee_permissions` and `payroll_payments`.

These should be preserved. The upgrade is not a rebuild.

---

## 3. Findings

### F-01 — Currency is not stored on most financial records — High

**Evidence**

- `expenses` has a `currency` text column. That is the only financial table with one.
- `resort_ops_bookings` has `room_rate`, `addons_total`, `paid_amount`, `commission_applied`, all numeric, with no currency.
- `orders.total`, `room_transactions.amount`, `payroll_payments.amount`, `payroll_payments.bonus_amount`, and `time_entries.paid_amount` are numeric with no currency.
- `menu_items.price`, `room_types.base_rate` and other rate fields have no currency.
- `src/components/admin/ResortOpsPnLReport.tsx` formats with `toLocaleString('en-PH')` and hard-coded `₱` (lines 46–47, 153–155).
- A scan of `src/` found **49 files containing ₱ or `en-PH` formatting (394 `₱`
  occurrences and 17 explicit `en-PH` calls)**.
- `src/lib/generateInvoicePdf.ts` uses a `P` prefix in some invoice lines, while the rest of the app uses `₱`; the formats disagree.

**Impact**

- USD/EUR cannot be represented correctly.
- Changing the symbol without changing the amount would be wrong.
- Historical records cannot be distinguished by currency.
- Any report, invoice, agent response or export inherits the hard-coded PHP assumption.

**Recommendation**

Introduce one currency configuration and formatter, store a currency code on every money-bearing record, and migrate existing rows explicitly (PHP by default, with a review of any non-PHP legacy data). Do not silently relabel existing amounts.

---

### F-02 — Public RLS policies allow anonymous writes to financial data — Critical

**Evidence**

`pg_policies` shows policies such as:

- `resort_ops_bookings`: `Public insert/update/delete ... true`
- `orders`: `Public insert/update/delete ... true` for `anon,authenticated`
- `room_transactions`: `Public insert/update/delete ... true`
- `expenses`: `Public insert/update/delete ... true`
- `resort_ops_units`, `resort_ops_guests`, `resort_ops_incoming_payments`, `resort_ops_expenses`: public insert/update/delete
- `guest_payment_submissions`: public insert, read and update
- `time_entries`: RLS is disabled (`rowsecurity = false`)

The payroll policies are better: `payroll_payments` requires `has_permission('payroll')`. But the ledger behind payroll is not similarly gated.

**Impact**

Anyone with the publishable/anon key can insert, change or delete bookings, orders, charges, payments and expenses. Client-side login is not a security boundary. The demo relies on this openness, so it must never be exposed without a lockdown.

**Recommendation**

Enable RLS everywhere, replace public policies with authenticated/staff/owner policies, add resort scoping, and test the failure path (anonymous write must fail). Keep the local demo exception explicit and documented.

---

### F-03 — P&L double-counts booking add-ons — High

**Evidence**

`src/components/admin/ResortOpsPnLReport.tsx`:

- `hotelAccommodation` sums `paid_amount`.
- `hotelServices` sums `addons_total`.
- `totalRevenue` adds both.

In the current booking flow, `paid_amount` includes add-ons. Example from the demo booking `...070`:

- 2 nights × ₱7,500 = ₱15,000
- add-ons = ₱1,200
- `paid_amount` = ₱16,200

The P&L would report ₱16,200 + ₱1,200 = ₱17,400, overstating revenue by ₱1,200 for that booking.

The demo seed sets `addons_total` to zero so the visible demo is not inflated. That masks the symptom, not the code path.

**Impact**

Revenue and profit are overstated whenever a booking has add-ons. This also affects any future commission/net-revenue calculation.

**Recommendation**

Define one source of truth: either `paid_amount` excludes add-ons and `addons_total` is separate revenue, or `paid_amount` includes everything and the report must not add add-ons again. Add a reconciliation check/bookmark for the difference.

---

### F-04 — Pending expenses are included as incurred — Medium

**Evidence**

`ResortOpsDashboard.tsx` filters `monthExpenses` by `expense_date` only (lines 285–292). It does not filter on `expenses.status` or `resort_ops_expenses.is_paid`.

The seed includes a pending ₱6,800 Food & Beverage expense. The P&L includes it.

**Impact**

Profit is understated before an expense is actually paid or owed, and the report cannot distinguish paid from accrued.

**Recommendation**

Decide the accounting basis (cash vs accrual) explicitly. If cash-basis, filter to paid; if accrual, keep pending but label it accrued and show it separately. Add a paid/pending summary.

---

### F-05 — Two net-profit calculations — Medium

**Evidence**

- `ResortOpsDashboard.tsx` line ~308: `netProfit = totalRevenue - foodCost - totalExpenses`.
- `ResortOpsPnLReport.tsx` line ~149: `netProfit = totalRevenue - totalExpenses`.

The dashboard subtracts food cost; the P&L report does not. They can show different net profit for the same period.

**Impact**

Staff and management get two different answers. The P&L may also treat food cost as an expense category elsewhere, creating a double subtraction risk.

**Recommendation**

Use one P&L engine and one definition of net profit. Decide whether food cost is COGS or an expense, and show COGS separately from operating expenses.

---

### F-06 — Payments, deposits and refunds are not ledgers — High

**Evidence**

- No tables named `payments`, `refunds`, or `deposits`.
- `room_transactions` is the charge/payment ledger, with `transaction_type`, amount, tax, service charge and payment method.
- `resort_ops_incoming_payments` has only source, amount and expected date — no booking, guest, status or allocation.
- `resort_ops_bookings` has `paid_amount`, but no deposit, balance due, or refunded amount columns.
- Deposits are effectively folded into `paid_amount`.
- `guest_payment_submissions` has status/review fields, but it is a submission queue, not an applied payment ledger.

**Impact**

You cannot reliably reconcile payments to bookings, age receivables, process refunds, or answer “how much deposit is held for this booking?”.

**Recommendation**

Add an explicit payment/deposit/refund model with booking/order allocation, method, reference, currency, status, reversal and audit fields. Reconcile against `room_transactions` and booking paid amounts. Keep the existing ledger for history.

---

### F-07 — No invoice/receipt ledger; PDFs are generated on demand — Medium

**Evidence**

- Only `invoice_settings` exists; there is no `invoices` or `receipts` table.
- `PrintBill`, `generateInvoicePdf` and related components generate documents from current bookings/orders/transactions.
- There is no invoice number sequence, issued-date archive, email log, or reprint history in the schema.
- `generateInvoicePdf.ts` uses `P` instead of `₱` in several lines and hard-codes `en-PH`.

**Impact**

The system cannot prove which invoice/receipt was issued, when, to whom, or in what amount. A reprint can differ from the original. Audit and accounting requests will need a document ledger.

**Recommendation**

Add an invoice/receipt ledger with type, number, booking/order, currency, totals, tax, status, issued-at, PDF path and immutable history. Generate PDFs from the ledger, not from mutable screen state.

---

### F-08 — Payroll lacks currency, net pay and deduction structure — Medium/High

**Evidence**

- `payroll_payments` has `amount`, `bonus_amount`, `payment_type`, period dates, notes and `paid_at`; no currency, gross, deductions, net pay, tax or cost centre.
- `time_entries` has `paid_amount` and `is_paid`; no currency or pay-component breakdown.
- Code searches found no overtime, night-differential, gross/deduction/net-pay calculation.
- `PayrollDashboard` and `TimesheetDashboard` hard-code ₱.

**Impact**

Payroll cannot be audited across currencies, and there is no clear gross-to-net trail. Bonuses are separate from base payments.

**Recommendation**

Model pay components (base, overtime, night differential, bonus, deduction, tax) with currency and rates, then compute gross, deductions and net. Keep `payroll_payments` as the approved payment record.

---

### F-09 — Single-tenant schema; multi-resort isolation is not implemented — High (architectural)

**Evidence**

- The app is one resort per database/install. Many financial tables have no `resort_id`.
- RLS policies that exist are role-based, not resort-scoped; most financial tables are public.
- The long-term brief requires multi-resort support and resort-level data isolation.

**Impact**

The current schema cannot safely host multiple resorts. Multi-resort work requires a tenancy key, RLS policies, indexes and a migration plan; it should not be layered on top of the public policies.

**Recommendation**

Keep the current single-resort demo separate. When building multi-resort, add `resort_id`/tenant keys, composite RLS policies, and a migration/backfill plan. Do not expose the demo to other tenants.

---

### F-10 — TALA live model is slow/unavailable in this local CPU environment — Demo limitation

**Evidence**

- `guest-chat` resolves the guest bot to local Ollama and calls `127.0.0.1:11434`.
- The demo seed sets `bot_base_url` to `http://host.docker.internal:11434` and model `qwen3.5:4b`.
- A live test with booking `...070` did not return within the test window (HTTP 000 after a long wait); the 4B model on CPU is too slow for a 10-minute demo.
- The seed includes `guest_faq_memory` and guest requests, but there is no conversation log table for TALA transcripts.

**Impact**

The demo can show the TALA panel, FAQ memory and request flow, but not a reliable live reply. This is an environment/model-latency limitation, not proof that the TALA code is broken.

**Recommendation**

Before a client demo, either use a faster/cloud model for the guest bot or record a scripted TALA interaction. Do not claim real-time TALA on the current CPU setup. Add a conversation log if transcripts are required.

---

## 4. What to preserve

- The existing screens and staff/guest workflows.
- The booking/room ledger pattern (`room_transactions`) as the charge/payment history.
- Invoice PDF generation and print layouts.
- Payroll payment/time-entry records and the payroll permission helper.
- The isolated demo seed and reset process.
- The read-only audit approach: no schema changes until the plan is approved.

---

## 5. Proposed sequence (no code until approved)

1. **Lock the perimeter:** enable RLS, remove public write policies, add authentication/staff roles, and separate demo from production. Exit: anonymous writes fail; staff role tests pass.
2. **Currency foundation:** one currency config/formatter, default PHP, USD/EUR optional, currency code and rate on every money record, explicit historical migration. Exit: every amount displays and stores correctly; old records keep original currency.
3. **Payments/deposits/refunds:** payment ledger, allocation, deposits, refunds, reversals, reconciliation. Exit: booking/payment/room-transaction reconciliation balances; refund flow is traceable.
4. **Accounting foundation:** chart of accounts, journal entries, general ledger, trial balance. Exit: every transaction posts; trial balance balances; reports derive from the ledger.
5. **Tax/invoices/receipts:** VAT treatment, tax register, invoice/receipt ledger, archived PDFs, numbering. Exit: documents are immutable/reassemblable and tie to the ledger.
6. **Payroll:** pay components, gross/deductions/net, overtime/night differential, payroll payments. Exit: payroll register reconciles to payments and time.
7. **Reports/exports/audit trail:** P&L, balance sheet, cash flow, AR/AP, exports, audit log. Exit: reports match the ledger and exports are reproducible.
8. **Multi-resort:** tenancy keys, RLS, migration/backfill, per-resort settings. Exit: one resort cannot read another’s data.

Each stage should be tested happy path and failure path, with a backup/restore check.

---

## 6. Demo status and evidence

- One-command reset tested: `pwsh -File demo\reset-demo.ps1` resets the local demo DB, applies the demo schema, loads the seed and prints counts.
- Seed counts: 10 rooms, 5 staff, 4 bookings, 4 guest requests, 2 orders, 6 expenses, 6 Resort Ops expenses.
- Booking paid total: ₱49,400 (15,000 + 29,400 + 5,000 + 0).
- Resort Ops expense total: ₱31,250.
- Order total field: ₱3,680 (includes ₱150 service charge); P&L item sum used: ₱3,530.
- P&L with the current seed: revenue ₱52,930, expenses ₱31,250, net ₱21,680.
- TALA live test: did not return in the test window; see F-10.

The demo uses PHP only and zeroes booking add-ons to avoid masking F-03. The code bug remains in the report component.