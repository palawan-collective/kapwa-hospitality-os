# Stage 1 — RLS and Security Evidence

**Status:** Stage 1 database/RLS perimeter passed on isolated test DB and applied to the local demo database.  
**Branch:** `demo/isla-verde-financial-audit`  
**Migration:** `supabase/migrations/20261227000001_stage1_rls_security.sql`  
**Tests:** `supabase/tests/stage1_rls_test.sql`  
**Inventory:** `STAGE1-RLS-INVENTORY.md`, `stage1-policies.csv`, `stage1-grants.csv`

## Isolation and backup

- Local demo backup before changes: `C:/Users/growp/AppData/Local/hermes/cache/scratch/kapwa-stage1-20261227-171916.dump`, SHA-256 `76d6766e0305bbaa06aef192cca036705d4e9836a24b589a96c3b12203e2b1cd`.
- Isolated test database: `kapwa_rls_test`, restored from the backup, then the migration applied and tested.
- Production/remote customer databases: not touched.
- No merge to `main`, no production deploy, no destructive production migration.

## Inventory before → after

| Measure | Before | After |
|---|---:|---:|
| Policies in `public` | 254 | 266 |
| Public/anon INSERT/UPDATE/DELETE policies | 168 | 4 (all guest INSERT intake) |
| Tables with public/anon write policy | 60 | 4 (guest intake inserts only) |
| Tables with RLS disabled | 2 (`time_entries`, `weekly_schedules`) | 0 |
| Public/anon write policies on financial/config/time tables | many | 0 |

The four remaining public policies are narrow INSERT paths:

- `orders` — guest ordering (`room_id is not null`).
- `guest_requests` — guest request intake (`booking_id is not null`).
- `guest_reviews` — guest review intake (`booking_id is not null`).
- `guest_payment_submissions` — guest payment proof (`agreed_to_charges = true and amount > 0`).

All UPDATE/DELETE on those tables requires an authenticated staff/admin JWT. The migration also revokes anonymous DML on financial/config/time tables.

## SQL acceptance tests

`supabase/tests/stage1_rls_test.sql` passes on the isolated test DB (exit 0). All writes are rolled back.

Observed results:

- PASS anon update expenses denied (0 rows)
- PASS anon delete orders denied (0 rows)
- PASS anon insert time_entries denied (privilege/RLS)
- PASS anon update guest payment submission denied (0 rows)
- PASS anon guest payment insert allowed; update denied
- PASS anon guest order insert allowed; update/delete denied
- PASS anon guest request insert allowed; update denied
- PASS anon insert guest_faq_memory denied (privilege/RLS)
- PASS anon update guest_faq_memory denied (0 rows)
- PASS anon delete guest_faq_memory denied (0 rows)
- PASS staff FAQ insert/update allowed
- PASS authenticated no-staff update expenses denied (0 rows)
- PASS authenticated no-staff delete orders denied (0 rows)
- PASS admin time insert allowed
- PASS admin expense update allowed
- PASS admin settings update allowed
- PASS staff guest request update allowed
- PASS staff order update allowed
- PASS staff payment insert allowed
- PASS staff menu update allowed
- PASS staff unit update allowed
- PASS admin schedule insert allowed
- PASS non-admin update settings denied (0 rows)

The test setup grants temporary table privileges to `anon`/`authenticated` so the assertions test RLS rather than missing grants. The migration itself revokes anonymous DML; the demo still has the service/anon grants needed by public read/guest-intake paths.

## Live API evidence (local demo, after migration)

Staff JWTs were signed with the local staff JWT secret and sent as Bearer tokens; anonymous requests used the publishable key only.

| Check | Result |
|---|---|
| Anonymous INSERT `expenses` | 401 / `42501` permission denied |
| Maria admin INSERT `expenses` | 201 created |
| Maria admin PATCH `settings` | 200 updated |
| Jose non-admin PATCH `settings` | 200 with `[]` (0 rows; RLS filtered) |
| Anonymous INSERT guest `orders` | 201 created (legitimate guest intake) |
| Maria staff PATCH `orders` | 200 updated |
| Anonymous UPDATE `guest_requests` | 401 / `42501` permission denied |
| Anonymous safe `settings` select (`kitchen_whatsapp_number`, `bot_enabled`) | 200 safe row, no key |
| Anonymous full `settings` select | 401 / `42501` permission denied |
| Maria full `settings` select | includes `openrouter_api_key` (staff-only) |
| Anonymous INSERT/UPDATE `guest_faq_memory` | 401 / `42501` permission denied |
| Maria INSERT/UPDATE `guest_faq_memory` | 201/200 allowed; test row deleted |
| Maria staff INSERT `guest_requests` | 201 created |
| Cleanup | Test expense, test order, test guest request deleted with Maria |

## Preserved workflows

- Staff/admin writes to expenses, settings, orders, guest requests, payments, menu items and units pass with an admin/staff JWT.
- Guest order insertion, guest request insertion, guest review insertion and guest payment submission insertion remain available through narrow public INSERT policies.
- Staff UPDATE/DELETE on guest requests/reviews/payment submissions passes with an authenticated JWT.
- `time_entries` and `weekly_schedules` are RLS-enabled; admin/payroll inserts pass.

## Notes / limits

- Stage 1 is a perimeter fix, not full role-based access control. The current staff policies use `is_staff()` for operational financial tables; role refinement follows in Stage 2/5.
- `employee_shifts`, `employees` and some non-financial operational tables still have public/employee self-service writes; they were inventoried and left for the next hardening pass unless they are financial/time data.
- `settings.openrouter_api_key` is not readable by anonymous; anonymous gets a column allowlist on `settings` for guest-safe fields. `CartDrawer` now selects only `kitchen_whatsapp_number` instead of `settings.*`.
- Guest ordering remains an anonymous INSERT because the guest portal has no Supabase auth session yet. A booking access token/RPC is a follow-up hardening item (Stage 5/guest auth).
- `Jose PATCH settings` returns HTTP 200 with `[]` because PostgREST returns an empty array when RLS filters the row; it is a denial in effect. The SQL test asserts 0 rows explicitly.

## Production gate

Stage 1 is not deployed to production. Before any production apply: review the migration, run it on a production clone, verify backup restore, rerun this suite, then apply in a maintenance window with a separate approval.
