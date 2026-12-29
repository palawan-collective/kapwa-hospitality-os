# KAPWA Platform Status — Source of Truth

**Status date:** 29 December 2026 (production/deployment state added and verified; demo-branch feature work unchanged since 28 December)  
**Scope:** Demo-branch feature work concerns Isla Verde demo data in the isolated local Supabase/PostgreSQL stack; no merge to `main` and no customer data connected by agent work. **Correction (verified 29 Dec):** a demo-branch build WAS deployed to production (os.merqato.digital) on 29 Dec 10:36 SGT via CLI upload — see §0. The earlier "no deploy" statement held only until that upload.  
**Rule:** this file records what exists and what is verified. A row is only “Done” with a test, reconciliation, or running check. “Partial” means a piece exists but the requirement is not met. “Not started” means no implementation.

---

## 0. Production & deployment state (verified 2026-12-29, read-only discovery)

### 0.1 Repository map (relationships established, not assumed)

| Repo | State | Relationship |
|---|---|---|
| `palawan-collective/kapwa-hospitality-os` | **Canonical.** Public, MIT. `main` = v0.1.0 (tag `v0.1.0`, `d28f80a`, 28 Dec). Active branch `demo/isla-verde-financial-audit` (`963719a`, 29 Dec). Independent history from a "clean open-source baseline" (`eb44db3`, 20 Sep). CI green on `main`. | The development target; backs Vercel project `kapwa-hospitality-os` (os.merqato.digital). |
| `palawan-collective/kapwa-resort-os` (= `sanvicpalawan/kapwa-resort-os`, transferred 7 Oct — same repo, both URLs resolve to it) | **On hold per owner instruction.** 11 remote branches incl. historical agent work (`agent/resort-operator`, `guest-chat-cloud`, …). Last push 7 Oct. | Separate lineage; not an ancestor of hospitality-os. Do not develop without approval. |
| `palawan-collective/kapwa-resort-webapp` | Historical (last push 3 Oct). Local clone `C:\Users\growp\pc-lab\kapwa-resort-webapp`. | Served the OLD live app at kapwa-resort-webapp.vercel.app (§0.2). |
| `kapwa-resort-webapp-neon` | **Deleted on GitHub.** Only local bare backup `C:\Users\growp\backups\github\palawan-collective__kapwa-resort-webapp-neon.git` ("Migrate off Supabase onto Neon", 11 Oct). | Neon migration experiment; never merged. Do not revive without an owner decision. |
| `digitalnativepalawan/kapwa-resort-webapp` | Not accessible with current credentials (user exists; repo 404 — private or removed). | Earliest historical reference; uninspectable from here. |

Local working copies: `C:\Users\growp\Documents\Default Project\kapwa-hospitality-os` (demo branch; Vercel + Supabase linked; used for this work) and `C:\Users\growp\pc-lab\kapwa-hospitality-os` (`main`, was 2 commits behind, clean).

### 0.2 Two live frontends, two backends (do not conflate)

| Frontend | Vercel | Backend (Supabase) | Data seen via public anon key (29 Dec, counts only) |
|---|---|---|---|
| **os.merqato.digital** (branded) | project `kapwa-hospitality-os`, deployment `dpl_9AWhzhQnE7mrkFD79D2Dx8yt4TR5`, target production, Ready, created 29 Dec 10:36 SGT | `jvfbjqgnegnxrsrsvjer.supabase.co` (the project linked in this repo) | 0 bookings, 0 guest requests, 3 units, 1 employee; stage tables (workflow/agent/journal/resorts…) return 404 → **pre-stage schema, essentially empty** |
| **kapwa-resort-webapp.vercel.app** (old README demo URL; still live) | not under the current `merqato-digital` Vercel account (outside this CLI's scope) | `bjxxojkkmkbbhexhypvd.supabase.co` | 3 bookings, 3 units, 1 guest request, 0 employees readable; **original/live resort app — untouched** |

The os.merqato.digital production deployment is a build of the **demo branch**: bundle `index-CAauDgMy.js` contains demo-only strings (`admin/finance`, `Workflow Lab`, `decide_my_approval`, `Isla Verde`, `room_service_request`, `Agent Control`); none exist on `main`. The deployment was created 27 s after demo commit `8ecd46a` (10:35:37 SGT). The repo has **no GitHub webhook — Vercel is not git-connected**; this was a CLI/dashboard upload not tied to a git ref, so git pushes do not deploy.

### 0.3 Security finding: demo admin entry exposed in production (fixed on branch; deploy pending authorization)

- The production build (from `8ecd46a`) renders a "Dev mode · temporary" box on the public login page with **"Enter as Admin"** (`devEnterAdmin`): it attempts `employee-auth` with a hardcoded demo employee/PIN, and on failure sets a **client-side admin session** (`isAdmin: true`, `permissions: ['admin']`) and navigates to `/admin`. The latest demo commit (`963719a`, after the deploy) replaced it with a larger, still ungated "Demo mock data" button promising seeded data the cloud backend does not have.
- Actual exposure on 29 Dec was limited (cloud project nearly empty and pre-stage), but the pattern is unacceptable on a public branded domain and would become critical if ever pointed at a real database.
- **Fix (this branch, 29 Dec):** the demo entry now renders only on the Vite dev server or an explicit `VITE_ENABLE_DEMO_ENTRY=true` demo build (`src/lib/demoEntry.ts` + tests; production builds hide it). Verified: `npm test` 38/38, `npm run build` passes, changed files lint-clean, `node --check server/index.js` OK. **Not deployed** — production changes require owner authorization (§0.7).
- Related cloud-posture issue (REPORTED/INFERRED, not re-tested): the cloud project still runs the pre-stage-1 permissive policy set (the 11 Dec `migration-report.json` shows "Public read/insert/update/delete" policies already existing on many tables); the stage-1 RLS closures exist only in the repo migrations and the local stack. Applying them to the cloud is a production database change → owner authorization required.

### 0.4 Unintended Vercel side effect during discovery (owner must revoke)

`vercel curl … --yes` run during read-only discovery (29 Dec ~12:03 SGT) caused the CLI to **add a "Protection Bypass for Automation" secret** to project `kapwa-hospitality-os` (`protectionBypass.count = 1`). The secret value is not recoverable via CLI; revoke it in the Vercel dashboard → Project → Settings → Deployment Protection (or `vercel project protection disable … --protection-bypass --protection-bypass-secret <value>` if the dashboard shows it). Pre-existing protection settings (`ssoProtection: all_except_custom_domains`, `gitForkProtection: true`) are Vercel defaults and were unchanged. No data was exposed; this is hygiene.

### 0.5 Local stack state (verified 29 Dec, read-only)

- Supabase local stack up ~23 h (kong 54321, db 54322, studio 54323; edge runtime up ~3 h). `supabase_vector_kapwa-hospitality-os` restart-loops on a docker-log socket connection error — log collection only, harmless to app function; left untouched.
- `postgres` database: 103 public tables, **103/103 RLS enabled**; stage tables present (workflow_instances/steps, operational_events, agent_runs/actions, guest_conversations(+events), guest_access_tokens, approval_requests, journal_entries/lines/mappings/outbox, posting_periods, accounts, ar_/ap_/bank_ tables, resorts, resort_members, currencies, exchange_rates). Demo data: 1 resort, 10 units, 4 bookings, 5 employees, 4 guest requests — matches §1.
- Cloud edge functions respond (i.e. deployed): `employee-auth` (500 on GET), `guest-chat` (405), `resort-operator` (401), `concierge-ai` (403), `today-ops` (401).
- Local `.env` points the frontend at the **cloud** project and lacks `SUPABASE_SERVICE_ROLE_KEY` / `INTERNAL_FN_SECRET` → the local agent runtime's operator actions cannot run against the cloud until credentials are provided (owner). `.env.demo` (git-ignored) points at the local stack; it now also carries `VITE_ENABLE_DEMO_ENTRY=true`.
- `kapwa_rls_test` (isolated suite DB) was schema-stale on 29 Dec (missing stage-15/16/17 objects: `guest_conversations`, the stage-16 `request_financial_approval` signature, `ar_payments`/`ap_payments`). Applied the repo's own additive migrations `20261228000015`, `20261228000016`, `20261228000017` to it; S15–S17 then pass. Fixtures: resort `00000000-0000-4000-8000-000000000001` (Isla Verde), employee `…080`, booking `…072`; financial tables start empty — the fixture suites assume that, which is why they must not run against the demo-loaded `postgres` DB.
- No Supabase credentials exist in `C:\Users\growp\.merqato\secrets\` (headings checked; names only, values never read).

### 0.6 Rollback points (documented before further changes)

- `origin/main` = `d28f80a` (tag `v0.1.0`) — released, CI-green baseline.
- `origin/demo/isla-verde-financial-audit` = `963719a` — demo branch before the 29 Dec gating fix.
- `origin/arena/3b140b41-kapwa-hospitality-os` = `e8686cd` — arena sandbox branch (26 Dec; demo seed, PIN script, NVIDIA NIM provider; independent of main/demo).
- Production: `dpl_9AWhzhQnE7mrkFD79D2Dx8yt4TR5` is the current os.merqato.digital build; the previous production state is not recorded in git (CLI upload).
- Bare mirrors of all four historical repos: `C:\Users\growp\backups\github\*.git`.

### 0.7 Owner decisions required (production/credentials — nothing above was changed without authorization)

1. What should os.merqato.digital serve: (a) redeploy production from `main` (v0.1.0), (b) redeploy the demo branch **with the gating fix** (demo entry hidden; cloud backend still pre-stage/empty), or (c) take it offline? Each is a production deploy → explicit authorization.
2. Authorize applying stage-1+ RLS closures (and remaining stage migrations) to cloud project `jvfbjqgnegnxrsrsvjer`? Production DB change; needs backup/rollback plan first.
3. Revoke the Vercel protection-bypass secret (§0.4) — dashboard action.
4. Provide/authorize Supabase service credentials (service-role key, `INTERNAL_FN_SECRET`, `STAFF_JWT_SECRET` alignment) if the cloud backend is to run the operator agent or the staff-JWT cutover.
5. Disposition of the old live app (kapwa-resort-webapp.vercel.app + `bjxxojkkmkbbhexhypvd`): keep as-is (current default: untouched), archive, or migrate — owner decision.
6. Demo-branch lint debt: 1,549 errors (1,530 `no-explicit-any`, concentrated in ~15 demo-branch files). `main` CI is green. Options: fix incrementally as files are touched, or adjust eslint policy for Deno function code — owner preference; not urgent while `main` is green.

---

## 1. Repository and environment

| Item | State |
|---|---|
| Repo | `palawan-collective/kapwa-hospitality-os` |
| Branch | `demo/isla-verde-financial-audit` |
| Local stack | Supabase local, PostgreSQL `postgres` and `kapwa_rls_test`, API at `127.0.0.1:54321` |
| Frontend | React + TypeScript + Tailwind; Vite build passes |
| Tests | `npm test` 38/38 (29 Dec: +3 demo-entry gating tests). SQL suites **S1–S17 re-run and passing 17/17 on 29 Dec** on the isolated `kapwa_rls_test` DB (after applying the repo's stage-15/16/17 migrations to it — §0.5). On the demo-loaded `postgres` DB: S1/S2/S4–S7/S12–S16 pass; the fixture-dependent suites (S3, S8–S11, S17) fail **by design** against seeded demo financials — run those on `kapwa_rls_test`. Before/after row counts identical on both DBs: no state leaked from any run. `npm run build` passes; changed files lint-clean; `node --check server/index.js` OK. |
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
  - `npm test` 35/35 (29 Dec: 38/38 with the demo-entry gating tests; S12–S17 additionally re-run and passing 17/17 on the updated `kapwa_rls_test` — §0.5/§1)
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

- No merge to `main`, no customer Supabase connection. Correction (29 Dec): a demo-branch build WAS deployed to os.merqato.digital (CLI upload, 29 Dec 10:36 SGT) — see §0.2/§0.3; the gating fix for the exposed demo entry is committed on this branch and awaits deploy authorization.
- No WhatsApp/email (no real credentials/webhooks).
- No TALA/specialist expansion beyond the existing agents.
- No guest-facing workflow UI yet (the staff Reception checkout is proven in the browser).
- No backfill, AR/AP/bank seeding, or production accounting close.
- No final RLS matrix for storage/Edge Functions/RPC argument spoofing.
- No performance/load test or multi-resort app selector.
- Known test-data defect (not code): repeated checkout attempts before the idempotency fix left extra `inspection_cleared` housekeeping orders for B-201; reset the demo before beta.
- Known blocker (29 Dec update: the local Edge runtime container IS now running — `supabase_edge_runtime_kapwa-hospitality-os`, up since ~09:00 SGT): `guest-chat` end-to-end and the full handoff reply path have still not been re-verified in the browser; the ownership RPC gate is proven. Re-verification is a next action (§8).

---

## 8. Next actions (in order)

0. Owner decisions on production posture, cloud RLS, the Vercel bypass secret and Supabase service credentials (§0.7) — required before any deploy or cloud change.
1. Wire `room_service_request` into the guest portal behind a booking access token, and wire checkout start/completion into the reception/checkout screen.
2. Add human-takeover state and failed-event/concurrency tests; verify the approval UI in a browser with a signed admin session.
3. Seed a demo AR/AP/bank fixture and add reconciliation-to-trial-balance proof.
4. Finish the multi-resort app selector and test the staff-token data path.
5. Only then expand TALA/specialists and WhatsApp/email with real credentials/webhooks.