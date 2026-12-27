-- Stage 4 — P&L reporting foundation.
-- Adds per-resort P&L settings and an explicit, testable accrual P&L function.
-- Revenue: booking room_rate + addons_total + order totals (no paid_amount double count).
-- Costs: non-pending expenses, optional COGS subset, commission, payroll.
-- Pending expenses are reported separately and excluded unless configured.

begin;

create table if not exists public.pnl_settings (
  resort_id uuid primary key references public.resorts(id) on delete cascade,
  basis text not null default 'accrual' check (basis in ('accrual','cash')),
  include_pending_expenses boolean not null default false,
  service_charge_treatment text not null default 'already_in_total'
    check (service_charge_treatment in ('already_in_total','separate')),
  cogs_categories text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.pnl_settings (resort_id)
select id from public.resorts where status = 'active'
on conflict (resort_id) do nothing;

alter table public.pnl_settings enable row level security;

drop policy if exists pnl_settings_select on public.pnl_settings;
drop policy if exists pnl_settings_admin_write on public.pnl_settings;

create policy pnl_settings_select on public.pnl_settings
  for select to authenticated
  using (resort_id = public.current_resort_id());

create policy pnl_settings_admin_write on public.pnl_settings
  for all to authenticated
  using (is_admin())
  with check (is_admin());

create or replace function public.pnl_summary(
  p_resort uuid,
  p_start date,
  p_end date
)
returns table (
  revenue numeric,
  direct_costs numeric,
  cogs numeric,
  commission numeric,
  payroll numeric,
  pending_expenses numeric,
  service_charge numeric,
  net_profit numeric
)
language sql
stable
security invoker
set search_path = public
as $$
with cfg as (
  select include_pending_expenses, service_charge_treatment, cogs_categories
  from public.pnl_settings
  where resort_id = p_resort
),
rev as (
  select
    coalesce((
      select sum(b.room_rate + coalesce(b.addons_total, 0))
      from public.resort_ops_bookings b
      where b.resort_id = p_resort
        and b.check_in between p_start and p_end
    ), 0) as accommodation,
    coalesce((
      select sum(o.total)
      from public.orders o
      where o.resort_id = p_resort
        and o.created_at::date between p_start and p_end
        and o.status not in ('cancelled','refunded')
    ), 0) as orders,
    coalesce((
      select sum(o.service_charge)
      from public.orders o
      where o.resort_id = p_resort
        and o.created_at::date between p_start and p_end
        and o.status not in ('cancelled','refunded')
    ), 0) as service_charge
),
op_exp as (
  select coalesce(sum(e.amount + coalesce(e.tax_amount, 0)), 0) as amount
  from public.expenses e, cfg
  where e.resort_id = p_resort
    and e.expense_date between p_start and p_end
    and e.status not in ('pending','cancelled')
    and e.deleted_at is null
),
pending_exp as (
  select coalesce(sum(e.amount + coalesce(e.tax_amount, 0)), 0) as amount
  from public.expenses e, cfg
  where e.resort_id = p_resort
    and e.expense_date between p_start and p_end
    and e.status = 'pending'
    and e.deleted_at is null
),
cogs_exp as (
  select coalesce(sum(e.amount + coalesce(e.tax_amount, 0)), 0) as amount
  from public.expenses e, cfg
  where e.resort_id = p_resort
    and e.expense_date between p_start and p_end
    and e.status not in ('pending','cancelled')
    and e.deleted_at is null
    and e.category = any(cfg.cogs_categories)
),
commission as (
  select coalesce(sum(b.commission_applied), 0) as amount
  from public.resort_ops_bookings b
  where b.resort_id = p_resort
    and b.check_in between p_start and p_end
),
payroll as (
  select coalesce(sum(p.amount), 0) as amount
  from public.payroll_payments p
  where p.resort_id = p_resort
    and coalesce(p.paid_at, p.created_at) between p_start::timestamptz and (p_end + 1)::timestamptz - interval '1 second'
),
calc as (
  select
    rev.accommodation + rev.orders as revenue,
    rev.service_charge as service_charge,
    op_exp.amount - cogs_exp.amount as direct_costs,
    cogs_exp.amount as cogs,
    commission.amount as commission,
    payroll.amount as payroll,
    pending_exp.amount as pending_expenses,
    rev.accommodation + rev.orders
      + case when cfg.service_charge_treatment = 'separate' then rev.service_charge else 0 end
      - (op_exp.amount - cogs_exp.amount)
      - cogs_exp.amount
      - commission.amount
      - payroll.amount
      - case when cfg.include_pending_expenses then pending_exp.amount else 0 end as net_profit
  from rev, cfg, op_exp, pending_exp, cogs_exp, commission, payroll
)
select revenue, direct_costs, cogs, commission, payroll, pending_expenses, service_charge,
       round(net_profit, 2)
from calc;
$$;

commit;
