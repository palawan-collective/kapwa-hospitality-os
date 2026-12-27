# Stage 2 — Multi-resort tenancy and per-resort RLS evidence

**Status:** Implemented and passing on the isolated test DB; applied to the local demo DB (one resort).
**Branch:** `demo/isla-verde-financial-audit`
**Migration:** `supabase/migrations/20261227000002_stage2_multi_resort_tenancy.sql`
**Tests:** `supabase/tests/stage2_tenancy_test.sql` (10/10 PASS, 0 FAIL)
**Code change:** `supabase/functions/employee-auth/index.ts` now resolves an active resort membership and puts `resort_id` in the staff JWT.

## 1. What changed

- Added `public.resorts` (id, name, slug, timezone, default currency, status) and `public.resort_members` (employee, resort, role, status, active).
- Created the existing resort from `resort_profile` (`...0001`, Isla Verde Resort) and memberships for all 5 employees. Maria Santos is admin; the rest are staff.
- Added `resort_id uuid not null` to 62 tenant tables, backfilled from the current resort, added `on delete restrict` FKs, `(resort_id)` indexes and a `before insert or update` trigger that stamps `current_resort_id()` when the client omits it.
- Replaced policies on every tenant table with authenticated per-resort policies (`resort_id = current_resort_id()`), plus narrow guest INSERT policies for orders/guest requests/reviews/payment submissions and guest READ policies for catalog/guest-facing tables.
- Restricted `settings`, `resort_profile`, `billing_config`, `invoice_settings` and `payroll_settings` INSERT/UPDATE/DELETE to `is_admin()`; staff can still read them.
- Replaced `current_resort_id()` with a SECURITY DEFINER resolver that reads the JWT `employee_id` + `resort_id` and validates membership. A token without a resort claim falls back only when there is exactly one active resort. Anon falls back to a single resort for guest reads; with two active resorts, anon has no fallback and is denied.

### Classification (68 tables total)

- Tenant-scoped with `resort_id`: 62.
- Global/platform, intentionally not tenant-scoped: `employees`, `employee_permissions`, `employee_roles`, `staff_roles`, `app_options`, `kapwa_tenants`.
- New tenancy objects: `resorts`, `resort_members`.

This keeps the staff master and platform config shared while every operational/financial table is resort-specific. Staff multi-resort is authorised through `resort_members`, not through the `employees` table.

## 2. Test evidence (isolated `kapwa_rls_test`)

Stage 1 suite after Stage 2: **23 PASS / 0 FAIL**.

Key Stage 1 results retained:

- anon update/deny expenses, orders, `time_entries` INSERT, guest submissions, FAQ memory: denied (0 rows / privilege).
- authenticated no-staff update expenses / delete orders: denied (0 rows).
- admin/staff authorised inserts/updates: allowed.
- non-admin settings update: denied.

Stage 2 suite: **10 PASS / 0 FAIL**.

| Test | Result |
|---|---|
| Maria R1 sees R1 expense row only | PASS |
| Maria R1 cannot update R2 rows | PASS |
| Maria R1 cannot insert an R2 row | PASS |
| Trigger stamps R1 when `resort_id` omitted | PASS |
| Maria R2 sees R2 expense row only | PASS |
| Maria R2 cannot update R1 rows | PASS |
| Jose R2 is scoped to R2 (non-admin) | PASS |
| Anon multi-resort cannot read tenant settings | PASS |
| Anon multi-resort cannot insert tenant expense | PASS |
| Old token without `resort_id` falls back to the only resort | PASS |

The test transaction creates a second resort, memberships and two test rows, runs the assertions, then rolls back. It does not leave test data in the demo DB.

## 3. Demo DB state (local, single resort)

- `resorts`: 1; `resort_members`: 5.
- Tenant tables with `resort_id`: 62.
- Tenant tables with RLS disabled: 0.
- Tenant rows with `resort_id IS NULL`: 0 (`expenses`, `orders`, `time_entries` checked).
- Public policies: 292.
- Backup before Stage 2: `kapwa-stage2-20261227-174359.dump`, SHA-256 `1be8ffb5a7f10a8d59cd2e3f2bf971191ccb3bf7b99449903ea7309417aed5d4`.

Local API checks with a Maria JWT carrying `resort_id` `...0001`:

| Call | Result |
|---|---|
| Maria R1 INSERT expense | 201, row stamped R1 |
| Old token without `resort_id` (Maria, single resort) | 201, fallback allowed |
| Same token with nonexistent R2 `resort_id` | 403 RLS violation |
| Jose (staff, non-admin) PATCH settings | 200 with 0 rows affected (denied) |
| Maria PATCH settings | 200, row updated |
| Anon GET safe settings columns | 200, only `kitchen_whatsapp_number` / `bot_enabled` |

The same checks for cross-resort read/update were run in the isolated DB because the demo intentionally has one resort.

## 4. Code/deployment notes

- `employee-auth` now accepts an optional `resort_id`, verifies membership, defaults to the employee's first active membership, mints a token with `resort_id`, and returns `resort_id` with the session.
- The local Edge Function must be redeployed for the new claim to be issued in production. The demo app still works single-resort via the old token and the one-resort fallback.
- There is no active-resort selector in the UI yet. For multi-resort installations, the login response returns `resort_id`; a selector must be added and the client must send it on login/refresh.
- The app still sends no `resort_id` on writes. The database trigger supplies it server-side, so existing app inserts keep working; for explicit multi-resort sessions the trigger uses the JWT resort.

## 5. Known limits / follow-ups

1. **Anon single-resort fallback:** guest-facing reads still work without a resort claim when there is one active resort. With two active resorts, anon is denied until the guest portal supplies a validated resort context or a guest token.
2. **Role refinement:** all authenticated staff in the current resort can read/write tenant tables; only config tables are admin-only. Fine-grained permissions (Stage 3/4) still needed.
3. **Employee master is global:** `employees` has no `resort_id`; membership is authoritative. This is intentional for shared HR master data, but a global employee directory is visible to staff in any resort they belong to only through memberships/queries; review directory exposure in Stage 3.
4. **Remote/production not tested:** all evidence is local Supabase and the local demo DB. No remote JWT verification, no production migration, no `main` merge.
5. **Migration idempotence:** re-running Stage 2 is safe; it drops/recreates the affected policies and notices existing objects. The backup remains the rollback point.

## 6. Rollback

Restore the pre-Stage 2 backup, or revert the migration commit on the feature branch. Do not run a destructive rollback against production without approval. The migration is additive; dropping it later is a separate, reviewed operation.
