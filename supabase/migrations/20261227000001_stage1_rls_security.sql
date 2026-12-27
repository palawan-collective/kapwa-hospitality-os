-- Stage 1: close public financial writes and enable RLS on time/HR tables.
-- Additive-safe: drops narrow policies, adds authenticated policies, preserves guest intake INSERT.
-- Run on a clone/test database first. No production apply without approval.

begin;

-- ---------------------------------------------------------------------------
-- 1. RLS for tables that had it disabled
-- ---------------------------------------------------------------------------
alter table public.time_entries enable row level security;
alter table public.weekly_schedules enable row level security;

-- ---------------------------------------------------------------------------
-- 2. Drop public/anon and stale authenticated write policies on the target set
-- ---------------------------------------------------------------------------
do $$
declare
  target text[] := array[
    'resort_ops_bookings','resort_ops_units','resort_ops_guests',
    'resort_ops_incoming_payments','resort_ops_expenses',
    'expenses','orders','room_transactions','tabs','guest_payment_submissions',
    'guest_requests','guest_reviews','guest_faq_memory',
    'resort_profile','settings','invoice_settings','payroll_settings',
    'guest_payment_settings','units','room_types','menu_items','order_types',
    'payment_methods','rental_rates','tours_config','transport_rates',
    'time_entries','weekly_schedules'
  ];
  r record;
begin
  for r in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname = 'public'
      and tablename = any(target)
      and (
        roles is null
        or roles @> array['public']::name[]
        or roles @> array['anon']::name[]
        or roles @> array['authenticated']::name[]
      )
  loop
    execute format('drop policy if exists %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 3. Authenticated staff/admin full access on operational financial tables
--    Stage 1 removes the public boundary; role-level refinement follows in Stage 2/5.
-- ---------------------------------------------------------------------------
do $$
declare
  r record;
  perms text := 'is_staff()';
begin
  for r in
    select * from (values
      ('resort_ops_bookings','is_staff()'),
      ('resort_ops_units','is_staff()'),
      ('resort_ops_guests','is_staff()'),
      ('resort_ops_incoming_payments','is_staff()'),
      ('resort_ops_expenses','is_staff()'),
      ('expenses','is_staff()'),
      ('orders','is_staff()'),
      ('room_transactions','is_staff()'),
      ('tabs','is_staff()'),
      ('guest_payment_submissions','is_staff()'),
      ('guest_requests','is_staff()'),
      ('guest_reviews','is_staff()'),
      ('guest_faq_memory','is_staff()'),
      ('units','is_staff()'),
      ('room_types','is_staff()'),
      ('menu_items','is_staff()'),
      ('order_types','is_staff()'),
      ('payment_methods','is_staff()'),
      ('rental_rates','is_staff()'),
      ('tours_config','is_staff()'),
      ('transport_rates','is_staff()')
    ) v(tbl, expr)
  loop
    execute format(
      'create policy staff_select_%I on public.%I for select to authenticated using (%s)',
      r.tbl, r.tbl, r.expr
    );
    execute format(
      'create policy staff_insert_%I on public.%I for insert to authenticated with check (%s)',
      r.tbl, r.tbl, r.expr
    );
    execute format(
      'create policy staff_update_%I on public.%I for update to authenticated using (%s) with check (%s)',
      r.tbl, r.tbl, r.expr, r.expr
    );
    execute format(
      'create policy staff_delete_%I on public.%I for delete to authenticated using (%s)',
      r.tbl, r.tbl, r.expr
    );
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Administrative-only configuration tables
-- ---------------------------------------------------------------------------
do $$
declare
  r record;
begin
  for r in
    select * from (values
      ('resort_profile'),
      ('settings'),
      ('invoice_settings'),
      ('payroll_settings'),
      ('guest_payment_settings')
    ) v(tbl)
  loop
    execute format(
      'create policy admin_select_%I on public.%I for select to authenticated using (is_admin())',
      r.tbl, r.tbl
    );
    execute format(
      'create policy admin_insert_%I on public.%I for insert to authenticated with check (is_admin())',
      r.tbl, r.tbl
    );
    execute format(
      'create policy admin_update_%I on public.%I for update to authenticated using (is_admin()) with check (is_admin())',
      r.tbl, r.tbl
    );
    execute format(
      'create policy admin_delete_%I on public.%I for delete to authenticated using (is_admin())',
      r.tbl, r.tbl
    );
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 5. Time entries and weekly schedules: payroll/admin/self for time entries
-- ---------------------------------------------------------------------------
create policy time_select on public.time_entries
  for select to authenticated
  using (
    is_admin()
    or has_permission('payroll')
    or employee_id = (auth.jwt()->>'employee_id')::uuid
  );

create policy time_insert on public.time_entries
  for insert to authenticated
  with check (
    is_admin()
    or has_permission('payroll')
    or employee_id = (auth.jwt()->>'employee_id')::uuid
  );

create policy time_update on public.time_entries
  for update to authenticated
  using (
    is_admin()
    or has_permission('payroll')
    or employee_id = (auth.jwt()->>'employee_id')::uuid
  )
  with check (
    is_admin()
    or has_permission('payroll')
    or employee_id = (auth.jwt()->>'employee_id')::uuid
  );

create policy time_delete on public.time_entries
  for delete to authenticated
  using (is_admin() or has_permission('payroll'));

create policy schedule_select on public.weekly_schedules
  for select to authenticated
  using (is_admin() or has_permission('payroll'));

create policy schedule_insert on public.weekly_schedules
  for insert to authenticated
  with check (is_admin() or has_permission('payroll'));

create policy schedule_update on public.weekly_schedules
  for update to authenticated
  using (is_admin() or has_permission('payroll'))
  with check (is_admin() or has_permission('payroll'));

create policy schedule_delete on public.weekly_schedules
  for delete to authenticated
  using (is_admin() or has_permission('payroll'));

-- ---------------------------------------------------------------------------
-- 6. Guest intake: keep only narrow public INSERT paths.
--    Staff paths are the authenticated policies above.
-- ---------------------------------------------------------------------------
create policy guest_read_settings on public.settings
  for select to anon
  using (true);

create policy guest_read_faq on public.guest_faq_memory
  for select to anon
  using (active = true);

create policy guest_order_insert_anon on public.orders
  for insert to anon
  with check (room_id is not null);

create policy guest_request_insert_anon on public.guest_requests
  for insert to anon
  with check (booking_id is not null);

create policy guest_review_insert_anon on public.guest_reviews
  for insert to anon
  with check (booking_id is not null);

create policy guest_payment_insert_anon on public.guest_payment_submissions
  for insert to anon
  with check (agreed_to_charges = true and amount > 0);

-- ---------------------------------------------------------------------------
-- 7. Revoke anonymous DML that has no public policy need.
--    orders/guest_requests/guest_reviews/guest_payment_submissions keep their
--    explicit public INSERT policies above; all other anon DML is removed.
-- ---------------------------------------------------------------------------
revoke insert, update, delete on public.resort_ops_bookings from anon;
revoke insert, update, delete on public.resort_ops_units from anon;
revoke insert, update, delete on public.resort_ops_guests from anon;
revoke insert, update, delete on public.resort_ops_incoming_payments from anon;
revoke insert, update, delete on public.resort_ops_expenses from anon;
revoke insert, update, delete on public.expenses from anon;
revoke update, delete on public.orders from anon;
revoke insert, update, delete on public.room_transactions from anon;
revoke insert, update, delete on public.tabs from anon;
revoke update, delete on public.guest_payment_submissions from anon;
revoke insert, update, delete on public.resort_profile from anon;
revoke insert, update, delete on public.settings from anon;
revoke insert, update, delete on public.invoice_settings from anon;
revoke insert, update, delete on public.payroll_settings from anon;
revoke insert, update, delete on public.guest_payment_settings from anon;
revoke insert, update, delete on public.units from anon;
revoke insert, update, delete on public.room_types from anon;
revoke insert, update, delete on public.menu_items from anon;
revoke insert, update, delete on public.order_types from anon;
revoke insert, update, delete on public.payment_methods from anon;
revoke insert, update, delete on public.rental_rates from anon;
revoke insert, update, delete on public.tours_config from anon;
revoke insert, update, delete on public.transport_rates from anon;
revoke insert, update, delete on public.time_entries from anon;
revoke insert, update, delete on public.weekly_schedules from anon;

revoke insert, update, delete on public.guest_faq_memory from anon;
revoke update, delete on public.guest_requests from anon;
revoke update, delete on public.guest_reviews from anon;
revoke select on public.settings from anon;
grant select (
  id, kitchen_whatsapp_number, breakfast_start_time, breakfast_end_time,
  created_at, updated_at, bot_enabled, bot_provider, bot_base_url, bot_model,
  bot_temperature, bot_max_tokens, openrouter_model, hermes_sub_provider
) on public.settings to anon;

commit;
