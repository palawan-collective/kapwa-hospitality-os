-- Stage 8 — trial balance and GL-based P&L / balance-sheet reporting.
-- Reports read posted journal entries only; drafts and failed/outbox records are excluded.

begin;

create or replace function public.trial_balance(
  p_resort uuid,
  p_start date,
  p_end date
)
returns table (
  account_code text,
  account_name text,
  account_type text,
  normal_balance text,
  debit numeric,
  credit numeric,
  balance numeric
)
language sql
stable
security invoker
set search_path = public
as $$
select a.code,
       a.name,
       a.type,
       a.normal_balance,
       coalesce(sum(l.debit), 0),
       coalesce(sum(l.credit), 0),
       coalesce(sum(l.debit), 0) - coalesce(sum(l.credit), 0)
from public.accounts a
left join public.journal_entries e
  on e.resort_id = a.resort_id
 and e.status = 'posted'
 and e.entry_date between p_start and p_end
left join public.journal_lines l
  on l.journal_entry_id = e.id
 and l.account_id = a.id
where a.resort_id = p_resort
group by a.id, a.code, a.name, a.type, a.normal_balance
order by a.code;
$$;

create or replace function public.pnl_gl_summary(
  p_resort uuid,
  p_start date,
  p_end date
)
returns table (
  revenue numeric,
  expenses numeric,
  net_profit numeric
)
language sql
stable
security invoker
set search_path = public
as $$
with lines as (
  select l.debit, l.credit, a.type
  from public.journal_entries e
  join public.journal_lines l on l.journal_entry_id = e.id
  join public.accounts a on a.id = l.account_id
  where e.resort_id = p_resort
    and e.status = 'posted'
    and e.entry_date between p_start and p_end
)
select
  coalesce(sum(case when type = 'revenue' then credit - debit else 0 end), 0),
  coalesce(sum(case when type = 'expense' then debit - credit else 0 end), 0),
  coalesce(sum(case when type = 'revenue' then credit - debit else 0 end), 0)
    - coalesce(sum(case when type = 'expense' then debit - credit else 0 end), 0)
from lines;
$$;

create or replace function public.balance_sheet_summary(
  p_resort uuid,
  p_as_of date
)
returns table (
  assets numeric,
  liabilities numeric,
  equity numeric,
  net_profit numeric,
  difference numeric
)
language sql
stable
security invoker
set search_path = public
as $$
with lines as (
  select l.debit, l.credit, a.type
  from public.journal_entries e
  join public.journal_lines l on l.journal_entry_id = e.id
  join public.accounts a on a.id = l.account_id
  where e.resort_id = p_resort
    and e.status = 'posted'
    and e.entry_date <= p_as_of
),
totals as (
  select
    coalesce(sum(case when type = 'asset' then debit - credit else 0 end), 0) as assets,
    coalesce(sum(case when type = 'liability' then credit - debit else 0 end), 0) as liabilities,
    coalesce(sum(case when type = 'equity' then credit - debit else 0 end), 0) as equity,
    coalesce(sum(case when type = 'revenue' then credit - debit else 0 end), 0)
      - coalesce(sum(case when type = 'expense' then debit - credit else 0 end), 0) as net_profit
  from lines
)
select assets, liabilities, equity, net_profit,
       assets - liabilities - equity - net_profit as difference
from totals;
$$;

commit;
