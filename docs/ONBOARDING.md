# New property onboarding

How to stand up KAPWA Hospitality OS for a new resort, from clone to a tested
guest portal. Target: under an hour on a laptop, with the AI guide optional.

The app is **single-tenant per install**: one database, one property. To run a
second resort, deploy a second Supabase project and frontend.

---

## 1. Prerequisites

- Node.js 20+ and npm
- A Supabase project (cloud or self-hosted)
- Supabase CLI (`npm i -g supabase`) for migrations and function deploys
- Optional: OpenRouter account, or Ollama running locally

## 2. Install

```bash
git clone https://github.com/sanvicpalawan/kapwa-hospitality-os.git
cd kapwa-hospitality-os
npm install
cp .env.example .env
```

Fill `.env`:

| Variable | Where to get it |
|---|---|
| `VITE_SUPABASE_URL` | Supabase → Project Settings → API |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | same page, **anon/publishable** key |
| `VITE_AGENT_RUNTIME_URL` | `http://127.0.0.1:3000/api` (must include `/api`) |
| `SUPABASE_SERVICE_ROLE_KEY` | same page, service role — **server only** |
| `KAPWA_ADMIN_TOKEN` | generate: `node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"` |
| `KAPWA_SETTINGS_ENCRYPTION_KEY` | generate: `node -e "console.log(require('crypto').randomBytes(32).toString('base64'))"` |
| `INTERNAL_FN_SECRET` | generate a second random hex string; also set it in Supabase |

Never put the service role key or `KAPWA_*` secrets in a `VITE_` variable —
those are shipped to the browser.

## 3. Database and edge functions

```bash
supabase link --project-ref <your-project-ref>
supabase db push                       # applies supabase/migrations in order
supabase functions deploy              # deploys every function in config.toml
```

`supabase/config.toml` holds a **local** project name only — never edit it to
point at a real ref. The remote target comes from `supabase link`. Before
`db push`, confirm you are linked to the property's own project:

```bash
cat supabase/.temp/project-ref   # must be the intended project
```

If it shows another project, run `supabase link --project-ref <correct-ref>`
again. Pushing KAPWA migrations into an unrelated Supabase project is hard to
undo.

Set Edge Function secrets (Dashboard → Edge Functions → Secrets, or
`supabase secrets set`):

| Secret | Required | Purpose |
|---|---|---|
| `INTERNAL_FN_SECRET` | yes | server-to-server calls (operator loop, cron) |
| `INTEGRATION_WEBHOOK_SECRET` | if using webhooks | generic webhook signature |
| `TELEGRAM_WEBHOOK_SECRET` | if using Telegram | validates Telegram callbacks |
| `OPENROUTER_API_KEY` | optional | fallback when no key is saved in Admin |
| `STAFF_JWT_SECRET` | optional | turns on staff JWT enforcement (see `docs/security/`) |

`STAFF_JWT_SECRET` is a deliberate cutover: leave it unset and the guards stay
inert. Set it only after reading `docs/security/`.

## 4. Start it

Two processes during development:

```bash
# terminal 1 – UI
npm run dev

# terminal 2 – local agent runtime (onboarding guide, operator, Ollama)
npm run dev:server
```

Open `http://localhost:8080` (or the port Vite prints).

Check the runtime without a browser:

```bash
curl -s http://127.0.0.1:3000/api/health
# {"ok":true}

curl -s -H "x-kapwa-admin-token: $KAPWA_ADMIN_TOKEN" \
  http://127.0.0.1:3000/api/runtime/settings
```

Both the runtime and the UI are loopback-only by default (`HOST=127.0.0.1`).
Do not bind `0.0.0.0` without authentication and TLS in front.

## 5. Create the first admin

1. Open `/admin` → the login gate.
2. The first PIN can be set without an existing admin (bootstrap). Once any
   admin has a PIN, every later reset requires admin re-authentication.
3. Set a PIN of at least 4 digits, then sign in.
4. Add the rest of the staff under **Setup → Staff Access**: name, role,
   permissions, PIN.

PIN verification is rate limited to 8 failures per 10 minutes per name/IP.

## 6. Use the checklist

Admin → **Setup** opens with **Finish setting up your property**. It detects
progress from the database and can be re-checked at any time. Optional steps
can be ticked manually.

| Step | Where | Notes |
|---|---|---|
| Property profile | Setup | Name, address, logo, contacts. Drives the guest concierge's property facts. |
| Rooms / units | Setup | Reception, housekeeping and the guest portal read this list. |
| Staff and roles | Setup | PIN + permissions per person. |
| Menu / services | Menu tab | Optional. Skip if you do not sell F&B or tours. |
| Guest FAQ | `/admin/bot-settings` | Check-in times, Wi-Fi, policies. Stored in `guest_faq_memory` and used verbatim by the concierge. |
| AI provider | Setup checklist | See below. |
| Backup | Setup → Export | ZIP of CSVs; import restores configuration on another install. |

## 7. Connect AI (optional but recommended)

The checklist's **AI provider** panel stores the runtime admin token for the
tab and saves the provider choice to the local runtime.

- **OpenRouter (free models available):** paste an OpenRouter key, choose a
  model ending in `:free` (for example
  `meta-llama/llama-3.3-70b-instruct:free`). Free models are rate limited.
- **Ollama (local):** start Ollama, pull a small model (`ollama pull
  qwen2.5:3b`) and use `http://127.0.0.1:11434`. One local inference at a time.

The key is encrypted at rest with `KAPWA_SETTINGS_ENCRYPTION_KEY` and never
returned to the browser (only a masked suffix). The runtime admin token is kept
in `sessionStorage` for the tab; re-enter it after closing the browser.

Changing the model later: **Admin → Agent → Agent Settings** (or the checklist
panel). Settings saved there are mirrored to the local runtime when a token is
present.

## 8. Test before inviting guests

1. Create a room and a booking; confirm it appears on Reception.
2. Open the **Guest Portal**, chat with TALA, ask a question covered by your
   FAQ, then ask something you did not configure — it must say it does not
   know rather than invent an answer.
3. Confirm the concierge uses **your** property name and address.
4. Place an order or request from the portal; confirm it reaches the right
   department.
5. Run **Resort Ops → Daily operator**; confirm a brief appears and that a
   misconfigured model reports an error instead of pretending.
6. Export a setup ZIP and confirm it downloads.

## 9. Channels / OTA (not live)

Booking.com, Agoda, Airbnb and Trip.com sync is a placeholder under
**Setup → Channels** and Resort Ops. The Sirvoy webhook implementation is
parked in `supabase/disabled/`; see `supabase/disabled/README.md` to reactivate
it once signature verification is agreed. Do not advertise channel sync as
available.

## 10. Troubleshooting

| Symptom | Check |
|---|---|
| Every edge function returns 401 before running | The function is missing from `supabase/config.toml`; keep it in sync with `src/lib/edgeFunctions.ts` (`npm test` enforces this). |
| Runtime calls return 401 | `KAPWA_ADMIN_TOKEN` on the server must match the token entered in the checklist. |
| Runtime calls return 503 | `KAPWA_ADMIN_TOKEN` is unset on the server, or the runtime is not running. |
| `runtime_url_missing` | `VITE_AGENT_RUNTIME_URL` is blank or missing `/api`; restart `npm run dev` after editing `.env`. |
| OpenRouter 401/402 | Key invalid or out of credit; free models still need a valid key. |
| AI answers as another resort | Property profile is empty or stale; save it in Setup and retry. |
| Telegram messages not delivered | Bot token / webhook secret not set on the functions. Delivery failure is reported in the response, not fatal. |
| PIN rejected after 8 tries | Wait 10 minutes; the throttle is per name + IP. |

## 11. Security notes

- Bind the runtime to loopback; the operator can write operational records.
- `guest-chat` is public by design. It resolves the guest's stay server-side
  from the booking id and reads FAQ answers from the database, not the request.
- Keep the service role key server-side only.
- Export backups contain business data. Store them accordingly.
- Before an internet-facing deployment, complete `docs/security/` (staff JWT,
  RLS, per-user isolation).
