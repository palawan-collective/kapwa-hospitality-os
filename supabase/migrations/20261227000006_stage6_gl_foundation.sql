-- Stage 6 — chart of accounts and double-entry journal ledger foundation.
-- Draft entries are editable; posting is a separate function that enforces a balanced,
-- open-period entry. Posted entries are immutable.

begin;

create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  code text not null,
  name text not null,
  type text not null check (type in ('asset','liability','equity','revenue','expense')),
  normal_balance text not null check (normal_balance in ('debit','credit')),
  parent_id uuid references public.accounts(id) on delete set null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (resort_id, code)
);

create table if not exists public.posting_periods (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  period_start date not null,
  period_end date not null,
  status text not null default 'open' check (status in ('open','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (period_start <= period_end),
  unique (resort_id, period_start)
);

create table if not exists public.journal_entries (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete restrict,
  period_id uuid not null references public.posting_periods(id) on delete restrict,
  entry_date date not null,
  memo text,
  status text not null default 'draft' check (status in ('draft','posted','reversed')),
  reversal_of uuid references public.journal_entries(id) on delete set null,
  created_by uuid,
  created_at timestamptz not null default now(),
  posted_at timestamptz,
  check (status <> 'posted' or posted_at is not null)
);

create table if not exists public.journal_lines (
  id uuid primary key default gen_random_uuid(),
  journal_entry_id uuid not null references public.journal_entries(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete restrict,
  line_no integer not null,
  debit numeric(14,2) not null default 0 check (debit >= 0),
  credit numeric(14,2) not null default 0 check (credit >= 0),
  created_at timestamptz not null default now(),
  unique (journal_entry_id, line_no),
  check (debit > 0 or credit > 0),
  check (debit = 0 or credit = 0)
);

create index if not exists accounts_resort_idx on public.accounts(resort_id);
create index if not exists posting_periods_resort_idx on public.posting_periods(resort_id);
create index if not exists journal_entries_resort_idx on public.journal_entries(resort_id);
create index if not exists journal_lines_entry_idx on public.journal_lines(journal_entry_id);

-- Seed the demo COA for the active resort (accounting roots, not transaction mappings).
insert into public.accounts (resort_id, code, name, type, normal_balance)
select r.id, v.code, v.name, v.type, v.normal_balance
from public.resorts r
cross join (values
  ('1000','Cash','asset','debit'),
  ('1010','Bank','asset','debit'),
  ('1200','Accounts Receivable','asset','debit'),
  ('2000','Accounts Payable','liability','credit'),
  ('2100','Service Charge Payable','liability','credit'),
  ('3000','Owner Equity','equity','credit'),
  ('4000','Room Revenue','revenue','credit'),
  ('4100','Order/F&B Revenue','revenue','credit'),
  ('5000','Food & Beverage Cost','expense','debit'),
  ('5100','Utilities','expense','debit'),
  ('5200','Payroll','expense','debit')
) as v(code, name, type, normal_balance)
on conflict (resort_id, code) do nothing;

insert into public.posting_periods (resort_id, period_start, period_end, status)
select r.id, date '2026-12-01', date '2026-12-31', 'open'
from public.resorts r
on conflict (resort_id, period_start) do nothing;

alter table public.accounts enable row level security;
alter table public.posting_periods enable row level security;
alter table public.journal_entries enable row level security;
alter table public.journal_lines enable row level security;

drop policy if exists accounts_select on public.accounts;
drop policy if exists accounts_admin_write on public.accounts;
drop policy if exists posting_periods_select on public.posting_periods;
drop policy if exists posting_periods_admin_write on public.posting_periods;
drop policy if exists journal_entries_select on public.journal_entries;
drop policy if exists journal_entries_admin_write on public.journal_entries;
drop policy if exists journal_lines_select on public.journal_lines;
drop policy if exists journal_lines_admin_write on public.journal_lines;

create policy accounts_select on public.accounts
  for select to authenticated using (resort_id = public.current_resort_id());
create policy accounts_admin_write on public.accounts
  for all to authenticated using (is_admin()) with check (is_admin());

create policy posting_periods_select on public.posting_periods
  for select to authenticated using (resort_id = public.current_resort_id());
create policy posting_periods_admin_write on public.posting_periods
  for all to authenticated using (is_admin()) with check (is_admin());

create policy journal_entries_select on public.journal_entries
  for select to authenticated using (resort_id = public.current_resort_id());
create policy journal_entries_admin_write on public.journal_entries
  for all to authenticated using (is_admin()) with check (is_admin());

create policy journal_lines_select on public.journal_lines
  for select to authenticated
  using (exists (select 1 from public.journal_entries e where e.id = journal_entry_id and e.resort_id = public.current_resort_id()));
create policy journal_lines_admin_write on public.journal_lines
  for all to authenticated
  using (exists (select 1 from public.journal_entries e where e.id = journal_entry_id and e.resort_id = public.current_resort_id() and is_admin()))
  with check (exists (select 1 from public.journal_entries e where e.id = journal_entry_id and e.resort_id = public.current_resort_id() and is_admin()));

-- Posted entries and their lines are immutable.
create or replace function public.guard_journal_entry_immutability()
returns trigger
language plpgsql
as $$
begin
  if old.status = 'posted' and new.status <> 'reversed' then
    raise exception 'Posted journal entries are immutable';
  end if;
  return new;
end;
$$;

drop trigger if exists journal_entries_guard_immutability on public.journal_entries;
create trigger journal_entries_guard_immutability
before update on public.journal_entries
for each row execute function public.guard_journal_entry_immutability();

create or replace function public.guard_journal_lines()
returns trigger
language plpgsql
as $$
declare e_status text;
begin
  select status into e_status from public.journal_entries where id = coalesce(new.journal_entry_id, old.journal_entry_id);
  if e_status is distinct from 'draft' then
    raise exception 'Journal lines are immutable once the entry is posted';
  end if;
  return coalesce(new, old);
end;
$$;

drop trigger if exists journal_lines_guard on public.journal_lines;
create trigger journal_lines_guard
before insert or update or delete on public.journal_lines
for each row execute function public.guard_journal_lines();

create or replace function public.post_journal_entry(p_entry uuid)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare e public.journal_entries;
period public.posting_periods;
debit numeric;
credit numeric;
begin
  select * into e from public.journal_entries where id = p_entry for update;
  if not found then raise exception 'Journal entry not found'; end if;
  if e.status <> 'draft' then raise exception 'Only draft entries can be posted'; end if;

  select * into period from public.posting_periods where id = e.period_id and status = 'open';
  if not found then raise exception 'Journal entry period is closed or missing'; end if;

  select coalesce(sum(jl.debit), 0), coalesce(sum(jl.credit), 0) into debit, credit
  from public.journal_lines jl where jl.journal_entry_id = p_entry;

  if debit <> credit then
    raise exception 'Journal entry does not balance (debits %, credits %)', debit, credit;
  end if;
  if debit <= 0 then
    raise exception 'Journal entry has no value';
  end if;

  update public.journal_entries
  set status = 'posted', posted_at = now()
  where id = p_entry;
  return p_entry;
end;
$$;

commit;
