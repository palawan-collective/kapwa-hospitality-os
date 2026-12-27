# Isla Verde Resort — local demo

Fictional demo data only. This folder is for rehearsing the KAPWA Hospitality OS
app and for the read-only financial audit. It is not production data and must
never be pointed at the hosted Supabase project.

## One-command reset and seed

From the repository root:

```powershell
pwsh -File demo\reset-demo.ps1
```

If `pwsh` is not installed:

```powershell
powershell -ExecutionPolicy Bypass -File demo\reset-demo.ps1
```

The script:

1. Resets the isolated local demo Supabase database.
2. Applies the demo schema migration.
3. Copies and loads `demo\seed.sql`.
4. Prints the demo counts (10 rooms, 5 staff, 4 bookings, 4 requests, 2 orders, 6 expenses).

It uses the local demo project/container only. It does not read or write production.

If the local demo stack is stopped, start it first from the demo project folder:

```powershell
cd C:\Users\growp\AppData\Local\hermes\cache\scratch\kapwa-demo-supabase
npx supabase start
```

You can override the paths:

```powershell
pwsh -File demo\reset-demo.ps1 -SupabaseProject "C:\path\to\kapwa-demo-supabase"
```

## Run the app

The demo env file is `.env.demo` (local only, gitignored). Start the UI:

```powershell
npm run dev -- --mode demo
```

Open `http://localhost:8080`.

Click **Enter as Admin** for the staff area without a login prompt. For a staff
login, use demo PIN `1234` (for example `Maria Santos` / `1234`).

The demo app uses local Supabase at `127.0.0.1:54321` and the local agent runtime
at `127.0.0.1:3000` if it is running. The core screens do not need the agent runtime.

## What the seed contains

- Isla Verde Resort, 10 rooms, 5 staff, 4 bookings.
- 4 guest requests, 2 room-service orders, 6 expenses plus a 6-row Resort Ops
  expense mirror used by the P&L report.
- 4 housekeeping tasks (one completed, one in progress, one pending, one completed).
- PHP only. No USD/EUR rows; that is the next approved stage.
- Add-on totals are zero in the bookings so the P&L demo is not inflated by the
  known add-on double-count. The code bug is still documented in the audit.

## TALA note

The seed includes TALA FAQ memory and guest requests. The live local model call
uses a 4B model on CPU and was too slow for a 10-minute demo (it did not return
inside the test window). Do not present a live TALA answer as a guaranteed demo
beat. Either switch the guest bot to a faster/cloud model before the client demo,
or use the FAQ memory and request flow and say the live model is not wired in
this local build.

## Safety

- Run the reset only against the local demo project.
- Keep `.env.demo` local and uncommitted.
- Do not paste production keys into this folder.
- Re-run the reset before each rehearsal; the seed is idempotent and truncates
  the demo tables it owns.