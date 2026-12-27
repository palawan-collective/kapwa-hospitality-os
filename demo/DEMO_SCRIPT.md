# Isla Verde demo — 10–15 minute script

Run this from a clean demo every time. Target 12 minutes; 15 minutes with questions.

## Prep (before the client arrives)

1. Reset the demo:

   ```powershell
   pwsh -File demo\reset-demo.ps1
   ```

2. Start the app if it is not already running:

   ```powershell
   npm run dev -- --mode demo
   ```

3. Open `http://localhost:8080`, click **Enter as Admin**.
4. Confirm the dashboard shows 10 rooms and the expected counts below.

## 0:00–1:30 — Property and dashboard

Open the admin dashboard.

Say: “This is the resort operations view. Ten rooms, one occupied, two to clean,
seven ready, about 10% occupancy for this low season, and four bookings.”

Look for:

- 10 rooms total.
- 1 occupied, 2 to clean, 7 ready.
- 10% occupancy.
- 4 bookings.
- 4 guest requests, 2 orders, 6 expenses in the data.

Do not read every number. Point at the rooms and the current guest.

**Navigation note:** the local admin build is a control tower. Use the dashboard
sections below; some sidebar labels may not switch routes in this build. If a
label does nothing, scroll the dashboard instead.

## 1:30–3:30 — Reception and the calendar

In the admin dashboard, use the **current guest / reception** section.

Say: “This is the front desk. The calendar shows the current week and the stays
that matter today.”

Point to:

- Current guest: B-201, Sofia Bennett, Dec 27–30, Booking.com.
- A-101: departed Dec 21, now to clean.
- Upcoming: A-102, Jan 2–4; C-301, Jan 10–12.

Use the **Booking Calendar** at the bottom of the dashboard. If it is on Week view,
switch to Month to show the January stays.

## 3:30–5:00 — Guest portal and TALA

Open **Guest Portal** (or use **Enter Guest Portal** on the landing page).

Say: “This is the guest side. The guest can check the bill, request services and
ask TALA.”

Show:

- The guest’s booking/bill summary.
- The TALA panel and the seeded FAQ memory.
- A guest request that staff can see.

Important: the live local TALA model is a 4B model on CPU and did not return in
the test window. Do not claim a live TALA answer. If the client asks, say the live
model needs a faster/cloud model and this build is showing the seeded knowledge
and request flow. If you need TALA live, switch the guest bot to a cloud model
before the demo.

## 5:00–7:00 — Room service and the kitchen/bar

Use the dashboard **Folio / Pending Room Charges** section and the order/kitchen
views. If the sidebar has a working Orders label, open that too.

Say: “This is POS. Orders go to the right station, and the cashier can settle them.”

Show the two demo orders:

- One closed order: ₱2,010 plus ₱150 service charge.
- One served order: ₱1,670.

The dashboard folio shows the pending room-service charge (2× Chicken Inasal and
2× Pandan Shake, ₱2,010). Open the kitchen/bar columns if available to show the
order moving. If a cashier settlement action is not ready, say it is the next
step; do not invent a payment.

## 7:00–8:30 — Housekeeping

Use the dashboard **Needs Cleaning** section (or the housekeeping view if the
sidebar works).

Say: “Housekeeping is a task board, not a note. Each room has a status and a task.”

Show:

- A-101: completed.
- B-205: in progress.
- B-203: pending.
- C-301: completed.

Click one task to show the notes and status.

## 8:30–11:00 — Resort Ops P&L

Scroll to the **Monthly P&L Report** at the bottom of the admin dashboard. If a
working Resort Ops/P&L route is available, open that instead.

Say: “This is the management report. Revenue, expenses and net profit for the
period.”

Expected with the current seed:

- Hotel accommodation: ₱49,400.
- Food and beverage: ₱3,530.
- Total revenue: ₱52,930.
- Total expenses: ₱31,250.
- Net profit: ₱21,680.

Say plainly: “The demo uses PHP only. The report currently treats a pending
expense as incurred, and the add-on line is zero in this seed. Those are audit
items; the production fix is the currency and accounting foundation.”

If the P&L numbers differ, stop and reconcile before the client demo. Do not
present a report you have not checked.

## 11:00–12:00 — Reset and repeat

Run the reset again, reload, and confirm the dashboard returns to the same counts.
This proves the demo is repeatable.

Then stop or leave the app running for questions.

## If something fails

- App will not load: check `.env.demo` points to `127.0.0.1:54321`; restart the
  dev server with `--mode demo`.
- Reset fails: confirm the local Supabase stack is running and the demo project
  path is correct.
- Data looks empty: run the reset again, then hard-reload the app.
- TALA is slow or errors: use the FAQ/request flow and say the live model is not
  wired in this local build.