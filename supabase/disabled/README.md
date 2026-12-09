# Disabled edge functions

Functions in this directory are **not deployed** by `supabase functions deploy` and
must not be moved back without review. They are kept here so the code is not lost,
and so the reactivation path is documented.

## sirvoy-webhook

**Status:** disabled 2026-12-09. Unauthenticated endpoint (no signature or secret
verification) that accepted booking events from Sirvoy PMS and wrote them straight
into `resort_ops_bookings` / `resort_ops_guests` with the service-role key. Anyone on
the internet who found the URL could inject fake bookings.

**Why parked:** KAPWA has no active Sirvoy subscription yet, and the generic
`integration-webhook` + `process-webhook-queue` pipeline is the intended landing zone
for channel-manager traffic (Booking.com, Agoda, Airbnb, Trip.com via a channel
manager such as Sirvoy or Cloudbeds).

**To reactivate:**

1. Add a shared-secret check (e.g. `Authorization: Bearer $SIRVOY_WEBHOOK_SECRET` or
   an HMAC signature) as the first thing the handler does — mirror the fail-closed
   pattern in `functions/guest-requests-api/index.ts`.
2. Move the function back: `git mv supabase/disabled/sirvoy-webhook supabase/functions/sirvoy-webhook`
3. Re-add to `supabase/config.toml`:
   ```toml
   [functions.sirvoy-webhook]
   verify_jwt = false
   ```
4. Re-add a `webhook` entry in `src/lib/edgeFunctions.ts` (the sync test will fail otherwise).
5. `npm test` must be green, then `supabase functions deploy sirvoy-webhook`.
6. Configure the secret and set the webhook URL in Sirvoy → Settings → Booking event webhook.

The frontend intentionally shows these as "coming soon" under Admin → Resort Ops →
Webhook — see `src/components/admin/WebhookSettings.tsx`.
