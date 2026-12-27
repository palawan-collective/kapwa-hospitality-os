-- Stage 4 P&L acceptance tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

insert into public.resorts (id, name, slug, timezone, default_currency, status)
values ('00000000-0000-4000-8000-000000000002', 'Stage Four Resort', 'stage-four', 'Asia/Manila', 'PHP', 'active')
on conflict (id) do nothing;

insert into public.resort_members (employee_id, resort_id, role, status, active)
values ('00000000-0000-4000-8000-000000000080', '00000000-0000-4000-8000-000000000002', 'admin', 'active', true)
on conflict (employee_id, resort_id) do nothing;

insert into public.resorts (id, name, slug, timezone, default_currency, status)
values ('00000000-0000-4000-8000-000000000004', 'Stage Four Test Resort 4', 'stage-four-test-4', 'Asia/Manila', 'PHP', 'active')
on conflict (id) do nothing;

insert into public.resort_members (employee_id, resort_id, role, status, active)
values ('00000000-0000-4000-8000-000000000080', '00000000-0000-4000-8000-000000000004', 'admin', 'active', true)
on conflict (employee_id, resort_id) do nothing;

insert into public.pnl_settings (resort_id) values ('00000000-0000-4000-8000-000000000004')
on conflict (resort_id) do nothing;

-- Fixture: one resort with known revenue/costs, plus a decoy in R2.
insert into public.resort_ops_bookings (id, guest_id, unit_id, platform, check_in, check_out, room_rate, addons_total, paid_amount, commission_applied, resort_id)
values
  ('00000000-0000-4000-8000-00000000f100', null, '00000000-0000-4000-8000-000000000030', 'DIRECT', '2026-12-01', '2026-12-02', 1000, 100, 1500, 50, '00000000-0000-4000-8000-000000000004'),
  ('00000000-0000-4000-8000-00000000f101', null, '00000000-0000-4000-8000-000000000030', 'DIRECT', '2026-12-01', '2026-12-02', 9000, 0, 9000, 0, '00000000-0000-4000-8000-000000000002');

insert into public.resorts (id, name, slug, timezone, default_currency, status)
values ('00000000-0000-4000-8000-000000000002', 'Stage Four Resort', 'stage-four', 'Asia/Manila', 'PHP', 'active')
on conflict (id) do nothing;

insert into public.resort_members (employee_id, resort_id, role, status, active)
values ('00000000-0000-4000-8000-000000000080', '00000000-0000-4000-8000-000000000002', 'admin', 'active', true)
on conflict (employee_id, resort_id) do nothing;

insert into public.orders (order_type, items, total, guest_name, room_id, staff_name, tax_details, service_charge, status, resort_id)
values
  ('WalkIn', '[]', 500, 'P&L Test', '00000000-0000-4000-8000-000000000040', 'Staff', '{}'::jsonb, 50, 'paid', '00000000-0000-4000-8000-000000000004'),
  ('WalkIn', '[]', 9000, 'P&L Decoy', '00000000-0000-4000-8000-000000000040', 'Staff', '{}'::jsonb, 0, 'paid', '00000000-0000-4000-8000-000000000002');

insert into public.expenses (status, vendor, expense_date, amount, tax_amount, category, resort_id, currency_code)
values
  ('paid','FOOD-COGS','2026-12-05',200,0,'food','00000000-0000-4000-8000-000000000004','PHP'),
  ('paid','UTILITIES','2026-12-06',300,0,'utilities','00000000-0000-4000-8000-000000000004','PHP'),
  ('pending','PENDING-TEST','2026-12-07',999,0,'utilities','00000000-0000-4000-8000-000000000004','PHP'),
  ('paid','DECOY-EXPENSE','2026-12-08',9999,0,'utilities','00000000-0000-4000-8000-000000000002','PHP');

insert into public.payroll_payments (employee_id, amount, payment_type, period_start, period_end, paid_at, resort_id, currency_code)
values
  ('00000000-0000-4000-8000-000000000080', 400, 'salary', '2026-12-01', '2026-12-31', '2026-12-31T10:00:00Z', '00000000-0000-4000-8000-000000000004', 'PHP'),
  ('00000000-0000-4000-8000-000000000081', 9999, 'salary', '2026-12-01', '2026-12-31', '2026-12-31T10:00:00Z', '00000000-0000-4000-8000-000000000002', 'PHP');

update public.pnl_settings
set cogs_categories = array['food'], include_pending_expenses = false
where resort_id = '00000000-0000-4000-8000-000000000004';

grant usage on schema public to authenticated;
grant select, update on public.pnl_settings to authenticated;
grant select on public.expenses, public.orders, public.resort_ops_bookings, public.payroll_payments to authenticated;

-- Maria R1: accrual P&L excludes pending, includes COGS subset, commission and payroll.
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000004"}';

do $$
declare r record;
begin
  select * into r from public.pnl_summary('00000000-0000-4000-8000-000000000004', '2026-12-01', '2026-12-31');
  if round(r.revenue,2) <> 1600 then raise exception 'FAIL revenue (%)', r.revenue; end if;
  if round(r.direct_costs,2) <> 300 then raise exception 'FAIL direct costs (%)', r.direct_costs; end if;
  if round(r.cogs,2) <> 200 then raise exception 'FAIL COGS (%)', r.cogs; end if;
  if round(r.commission,2) <> 50 then raise exception 'FAIL commission (%)', r.commission; end if;
  if round(r.payroll,2) <> 400 then raise exception 'FAIL payroll (%)', r.payroll; end if;
  if round(r.pending_expenses,2) <> 999 then raise exception 'FAIL pending (%)', r.pending_expenses; end if;
  if round(r.net_profit,2) <> 650 then raise exception 'FAIL net profit (%)', r.net_profit; end if;
  raise notice 'PASS R1 accrual P&L: revenue 1600, costs 950, net 650, pending 999 separate';
end $$;

-- Pending inclusion is explicit, not silent.
update public.pnl_settings set include_pending_expenses = true
where resort_id = '00000000-0000-4000-8000-000000000004';

do $$
declare r record;
begin
  select * into r from public.pnl_summary('00000000-0000-4000-8000-000000000004', '2026-12-01', '2026-12-31');
  if round(r.net_profit,2) <> -349 then raise exception 'FAIL net with pending (%)', r.net_profit; end if;
  raise notice 'PASS pending expenses included only when configured: net -349';
end $$;

rollback;
