# Stage 1 — RLS and Grant Inventory

**Status:** Inventory complete. Security fixes are staged for migration and test.
**Branch:** `demo/isla-verde-financial-audit`
**Baseline:** `8866be8` (main `02de865`)
**Date:** 2026-12-27

## Isolated test environment

- Source database: local demo Supabase PostgreSQL `postgres`.
- Backup: `C:/Users/growp/AppData/Local/hermes/cache/scratch/kapwa-stage1-20261227-171916.dump` (custom format), SHA-256 `76d6766e0305bbaa06aef192cca036705d4e9836a24b589a96c3b12203e2b1cd`.
- Test database: local `kapwa_rls_test`, restored from the backup before changes.
- Production and remote customer databases were not touched.
- Backup is local demo data only; do not commit it.

## Inventory method

- All policies in `public` from `pg_policies`.
- All table grants for `anon`, `authenticated`, `service_role`, and `PUBLIC` from `information_schema.role_table_grants`.
- RLS state from `pg_tables`.
- Counts are as of this inventory.

## Headline counts

| Item | Count |
|---|---:|
| Policies in `public` | 254 |
| Policies that are public/anon writes (INSERT/UPDATE/DELETE) | 168 |
| Tables with at least one public/anon write policy | 60 |
| Tables with RLS disabled | 2 (`time_entries`, `weekly_schedules`) |
| Grant rows to anon/authenticated/service_role/PUBLIC | 1,428 |
| Public/anon grants on financial tables | see CSV |

## Full inventory

- `stage1-policies.csv` — every policy (254 rows): table, command, roles, policy name, USING/WITH CHECK expressions.
- `stage1-grants.csv` — every relevant table grant (1,428 rows): table, grantee, privilege.

These files are the complete inventory. This summary identifies the risk and Stage 1 scope; the CSVs are the audit record.

## RLS disabled

| Table | Why it matters |
|---|---|
| `time_entries` | Payroll/time data with no RLS; currently fully public. Must be enabled and restricted. |
| `weekly_schedules` | HR scheduling data with no RLS; related perimeter issue. Stage 1 enables RLS and adds staff/payroll policies. |

## Public/anon write exposure

Sixty tables have public/anon INSERT/UPDATE/DELETE policies. This is the main Stage 1 finding. Not all are financial; the inventory separates them.

### Financial / operational tables in Stage 1 scope

These contain money, bookings, payroll, pricing/config, or time data and must stop public writes:

`resort_ops_bookings`, `resort_ops_units`, `resort_ops_guests`, `resort_ops_incoming_payments`, `resort_ops_expenses`, `expenses`, `orders`, `room_transactions`, `tabs`, `guest_payment_submissions`, `resort_profile`, `settings`, `invoice_settings`, `payroll_settings`, `guest_payment_settings`, `units`, `room_types`, `menu_items`, `order_types`, `payment_methods`, `rental_rates`, `tours_config`, `transport_rates`, `time_entries`, `weekly_schedules`, and the guest content table `guest_faq_memory`.

### Guest intake exceptions to preserve

These have legitimate guest INSERT workflows in the app. Stage 1 keeps public INSERT only where required, and removes public UPDATE/DELETE:

- `guest_requests` — guest inserts a request; staff updates/closes.
- `guest_reviews` — guest inserts a review; staff moderates.
- `guest_payment_submissions` — guest inserts a payment proof; staff reviews/applies. This is a submission queue, not an applied payment ledger.

`orders` also has a legitimate guest ordering INSERT from `CartDrawer.tsx`. Stage 1 keeps public INSERT for guest orders and removes public UPDATE/DELETE; staff use authenticated access. A guest access token/RPC is a follow-up hardening item, not a blocker for Stage 1.

### Other public writes found (not financial in Stage 1)

The inventory also shows public writes on operational/HR/content tables such as `employee_shifts`, `employees`, `guest_documents`, `guest_notes`, `guest_tours`, `guest_vibe_records`, `housekeeping_orders`, `inventory_logs`, `interventions`, `ops_cases`, `webhook_events`, and others. Stage 1 does not rewrite every non-financial workflow; these are reported for the next hardening pass. Some have legitimate employee self-service writes (`employee_shifts`, `employees`).

## Grant findings

- Table grants are broad; RLS is the primary boundary. Stage 1 revokes anonymous DML on financial/config tables where no public read is required, and removes public/anon write policies.
- `authenticated` grants remain because staff JWT calls use that role.
- Service-role grants remain server-side only; the browser must never receive the service key.

## Stage 1 security model

- Anonymous users cannot write financial tables or `time_entries`.
- Staff/admin writes require a staff JWT with `employee_id`; the app must attach it.
- Guest intake remains available only through narrow public INSERT policies with required fields, while UPDATE/DELETE requires an authenticated staff/admin JWT.
- `time_entries` and `weekly_schedules` get RLS and staff/payroll policies; employees may act on their own time entries where the app requires it.
- Role-level refinement is Stage 2/5; Stage 1 removes the public-write perimeter and preserves workflows.

## Evidence to produce

1. Before/after policy and grant counts.
2. Anonymous denial tests for every financial table and `time_entries`.
3. Authorised staff/admin allow tests for legitimate workflows.
4. Guest INSERT/UPDATE/DELETE separation tests.
5. App smoke tests for staff login, ordering, requests, billing and payroll.
6. A migration dry run on `kapwa_rls_test` and a documented production gate.
