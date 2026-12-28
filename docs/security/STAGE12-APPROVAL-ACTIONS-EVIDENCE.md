# Stage 12 — Signed-Admin Approval Actions: Evidence

**Status date:** 28 December 2026  
**Branch:** `demo/isla-verde-financial-audit`  
**Scope:** Isla Verde demo data in the isolated local Supabase/PostgreSQL stack. No production/customer database, no deploy, no merge.

## 1. What was added

- `public.decide_my_approval(p_request, p_decision, p_reason)` — reads `employee_id` from the signed staff JWT, requires `is_admin()`, and delegates to the existing `decide_financial_approval` path.
- The approver is therefore the signed employee identity, not a client-supplied UUID.
- Agent Control Centre approval queue now has Approve/Reject actions; rejection prompts for a reason.
- Migration: `supabase/migrations/20261228000012_stage12_approval_actions.sql`
- Test: `supabase/tests/stage12_approval_actions_test.sql`

## 2. Test evidence

Executed on `kapwa_rls_test` inside a transaction, then rolled back:

1. Admin signed JWT (`employee_id ...0080`, permissions `admin`) approves a pending post-entry approval.
2. Approval status becomes `approved`; `approved_by` is `...0080`.
3. Exactly one `approved_approval` row exists in `financial_audit_log` for the journal entity.
4. Non-admin signed JWT (`employee_id ...0081`, permissions `reception`) is rejected with `Only an administrator can decide financial approvals`.

Actual result: exit 0, notices:

- `PASS non-admin approval denied (Only an administrator can decide financial approvals)`
- `PASS Stage 12: admin decision, approver identity, audit trail, non-admin blocked`

## 3. Notes and residual

- Rejection reason is accepted by the API and prompted by the UI; the automated test covers approval and the non-admin block, not a full rejection-path assertion.
- The test uses a synthetic journal entity id; it does not post a real journal entry.
- Browser-level UI verification with a real signed admin session is still required.
- No concurrent/decision race test; `decide_financial_approval` locks the row and rejects non-pending requests.

## 4. Artifacts

- `supabase/migrations/20261228000012_stage12_approval_actions.sql`
- `supabase/tests/stage12_approval_actions_test.sql`
- `src/pages/AgentControlCentre.tsx` (Approve/Reject buttons)