# Demo data — run the whole site on mock data

A fictional resort (**KAPWA Demo Resort**) with staff, guests, bookings,
menu, today's orders (online + POS), requests, housekeeping, tours, payroll,
expenses, FAQs and reviews — all dates relative to **today**, so every
screen and today-endpoint shows live-looking data the day you load it.

## Load it (3 steps)

1. **Migrations first** — including `20261226120000_add_order_source.sql`
   (the seed stamps `orders.source`). Either `supabase db push`, or apply
   the files under `supabase/migrations/` in order in the SQL editor.
2. **Seed data** — run `supabase/seed.demo.sql` whole in
   Supabase Dashboard → SQL Editor → Run (or
   `psql "$DATABASE_URL" -f supabase/seed.demo.sql`).
   Safe to re-run: every insert skips existing demo rows.
3. **PINs + AI** (sets staff PIN hashes; optionally wires a free AI key):

   ```sh
   export SUPABASE_URL=https://<your-project>.supabase.co
   export SUPABASE_SERVICE_ROLE_KEY=<service-role key>   # Dashboard → Settings → API

   npm run seed:demo
   # …or with a FREE OpenRouter key (model defaults to openrouter/free):
   npm run seed:demo -- --openrouter-key=sk-or-v1-...
   # …or NVIDIA free-tier (also set the env secret, see AI below):
   npm run seed:demo -- --nvidia
   ```

## Demo logins

Staff sign-in is name + PIN on the home page (no email/password):

| Name | PIN | Lands on |
|---|---|---|
| Ana Admin | `1111` | `/admin` (dashboard, payroll, reports, settings) |
| Marco Reyes | `2222` | Reception + orders |
| Leo Cruz | `3333` | Kitchen |
| Nico Ramos | `4444` | Bar |
| Carla Diaz | `5555` | Waitstaff + orders |
| Rosa Lim | `6666` | Housekeeping |
| Ben Torres | `7777` | Maintenance |
| Joy Aquino | `8888` | Cashier |
| Paolo Vega | `9999` | Tours / experiences |

Guest portal (`/guest-portal` — room + surname):

| Room | Surname | Scenario |
|---|---|---|
| Villa Amihan | Dela Cruz | In-house: bill, online orders, scheduled breakfast, requests |
| Garden Room 1 | Lim | In-house: bar order, firefly tour pending |
| Garden Room 2 | Aquino | Departs today with balance (checkout demo) |
| Villa Habagat | Santos | Arrives today, not checked in (reception demo) |

## What to click to see it all working

- **`/guest-portal`** (Villa Amihan / Dela Cruz) — home tiles, My Orders
  (live statuses), My Requests, My Bill (charges + GCash payment), tours,
  TALA chat.
- **`/service`** — department hub with live counts → **`/service/kitchen`**
  and **`/service/bar`**: today's rail with **Online / POS badges and
  All/Online/POS filters**. Online order #1 is brand-new (chime), POS
  order #2 is Preparing, #4 is Ready, scheduled breakfast sits in the
  scheduled section. `/kitchen` and `/bar` forward here.
- **`/staff`** (any staff PIN) — department home with morning briefing.
- **`/reception`** — Santos arriving today (check in), Aquino departing
  today with balance (bill → checkout), dining reservations tonight.
- **`/housekeeper`** — Habagat pre-inspection, Garden Room 2 cleaning.
- **`/maintenance`** — Ben's tasks (faucet leak, repaint).
- **`/service/cashier`** — Ready/Paid orders to settle.
- **`/admin`** — occupancy + unpaid-balance alerts, rooms, payroll
  (seeded schedules/time entries/last payroll), inventory (calamansi is
  low!), expenses + P&L, reports.
- **`/admin/bot-settings`** — FAQ memory (the guest agent's brain food),
  provider settings. **`/admin/operator`** — AI operator over the seeded
  bookings/orders.

Backend endpoints fed by the seed: `frontdesk-today`, `orders-today`,
`housekeeping`, `tours-today`, `today-ops`, `admin-summary`,
`forecast-7day`, `guest-search`, `employee-auth`, `guest-chat`, and the
local runtime in `server/`.

## AI agent — demo mode now, free model next

**Now (no key needed):** every agent runs in built-in **demo mode** —
instant, labelled replies for resort basics (check-out, breakfast, WiFi,
towels, tours, billing), powered by the seeded FAQ memory plus the
gateway's demo responder:

- Hosted: `supabase secrets set AGENT_DEMO_MODE=true` then redeploy functions.
- Local runtime (`server/`): `KAPWA_DEMO_AGENT=true npm run dev:server`.

**Next (free real model, pick one):**

- **OpenRouter free** — create a free key at openrouter.ai, then
  `npm run seed:demo -- --openrouter-key=sk-or-v1-...`
  (defaults to the `openrouter/free` auto-router; a specific free model
  works too, e.g. `--model=meta-llama/llama-3.3-70b-instruct:free`).
  Or paste the key in **Admin → Agent Settings** and pick a `:free` model
  there (the model list has a “Free only” toggle).
- **NVIDIA NIM free tier** — key from build.nvidia.com, then
  `npm run seed:demo -- --nvidia`, plus
  `supabase secrets set NVIDIA_API_KEY=nvapi-...` for the hosted
  functions and `NVIDIA_API_KEY=...` in `.env` for the local server.
  Select/confirm the model in **Admin → Agent Settings → NVIDIA NIM**.

With a key configured, unset the demo-mode flags so the real model answers.

## Notes

- All people, prices, and numbers are fictional demo data. The seed is
  additive and idempotent; it never deletes existing rows.
- Staff PINs are demo-only (`1111`–`9999` by person). Change or remove
  the demo staff before any real deployment.
- Reloading the seed on a later day re-uses the same rows; the relative
  dates were computed when it first ran. For a fresh day, the orders'
  `created_at` can be refreshed with an `UPDATE … SET created_at = now() - …`
  — or simply re-run against a new demo project.
