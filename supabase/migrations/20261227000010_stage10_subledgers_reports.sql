-- Stage 10 — AR/AP subledgers, bank accounts/reconciliation, cash flow, period close.

begin;

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  name text not null,
  email text,
  phone text,
  created_at timestamptz not null default now(),
  unique (resort_id, id)
);

create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  name text not null,
  email text,
  phone text,
  tin text,
  created_at timestamptz not null default now(),
  unique (resort_id, id)
);

create table if not exists public.ar_invoices (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  customer_id uuid not null references public.customers(id) on delete restrict,
  invoice_no text not null,
  issue_date date not null default current_date,
  due_date date,
  total numeric(14,2) not null check (total >= 0),
  amount_paid numeric(14,2) not null default 0 check (amount_paid >= 0),
  status text not null default 'open' check (status in ('open','partial','paid','void')),
  currency_code char(3) not null references public.currencies(code),
  booking_id uuid references public.resort_ops_bookings(id) on delete set null,
  order_id uuid references public.orders(id) on delete set null,
  source_ref text,
  created_at timestamptz not null default now(),
  unique (resort_id, invoice_no),
  check (amount_paid <= total)
);

create table if not exists public.ap_invoices (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  supplier_id uuid not null references public.suppliers(id) on delete restrict,
  invoice_no text not null,
  issue_date date not null default current_date,
  due_date date,
  total numeric(14,2) not null check (total >= 0),
  amount_paid numeric(14,2) not null default 0 check (amount_paid >= 0),
  status text not null default 'open' check (status in ('open','partial','paid','void')),
  currency_code char(3) not null references public.currencies(code),
  expense_id uuid references public.expenses(id) on delete set null,
  source_ref text,
  created_at timestamptz not null default now(),
  unique (resort_id, invoice_no),
  check (amount_paid <= total)
);

create table if not exists public.bank_accounts (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  name text not null,
  account_no text,
  currency_code char(3) not null references public.currencies(code),
  opening_balance numeric(14,2) not null default 0 check (opening_balance >= 0),
  status text not null default 'active' check (status in ('active','closed')),
  created_at timestamptz not null default now()
);

create table if not exists public.bank_transactions (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  bank_account_id uuid not null references public.bank_accounts(id) on delete cascade,
  transaction_date date not null,
  description text not null,
  amount numeric(14,2) not null check (amount > 0),
  direction text not null check (direction in ('debit','credit')),
  status text not null default 'unreconciled' check (status in ('unreconciled','matched','ignored')),
  reconciliation_id uuid,
  source_ref text,
  created_at timestamptz not null default now()
);

create table if not exists public.bank_reconciliations (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  bank_account_id uuid not null references public.bank_accounts(id) on delete cascade,
  statement_date date not null,
  opening_balance numeric(14,2) not null default 0,
  statement_balance numeric(14,2) not null,
  status text not null default 'draft' check (status in ('draft','reviewed','approved')),
  created_by uuid,
  created_at timestamptz not null default now(),
  unique (bank_account_id, statement_date)
);

create index if not exists ar_invoices_resort_idx on public.ar_invoices(resort_id, issue_date);
create index if not exists ap_invoices_resort_idx on public.ap_invoices(resort_id, issue_date);
create index if not exists bank_transactions_resort_idx on public.bank_transactions(resort_id, transaction_date);
create index if not exists bank_reconciliations_resort_idx on public.bank_reconciliations(resort_id, statement_date);

alter table public.posting_periods add column if not exists closed_at timestamptz;
alter table public.posting_periods add column if not exists closed_reason text;
alter table public.posting_periods add column if not exists closed_by uuid;

alter table public.accounts enable row level security;
alter table public.customers enable row level security;
alter table public.suppliers enable row level security;
alter table public.ar_invoices enable row level security;
alter table public.ap_invoices enable row level security;
alter table public.bank_accounts enable row level security;
alter table public.bank_transactions enable row level security;
alter table public.bank_reconciliations enable row level security;

do $$
declare t text;
begin
  foreach t in array array['customers','suppliers','ar_invoices','ap_invoices','bank_accounts','bank_transactions','bank_reconciliations'] loop
    execute format('drop policy if exists %I on public.%I', t || '_select', t);
    execute format('drop policy if exists %I on public.%I', t || '_admin_write', t);
    execute format('create policy %I on public.%I for select to authenticated using (resort_id = public.current_resort_id())', t || '_select', t);
    execute format('create policy %I on public.%I for all to authenticated using (is_admin()) with check (is_admin())', t || '_admin_write', t);
  end loop;
end $$;

drop policy if exists posting_periods_admin_write on public.posting_periods;
drop policy if exists posting_periods_select on public.posting_periods;
create policy posting_periods_select on public.posting_periods
  for select to authenticated using (resort_id = public.current_resort_id());
create policy posting_periods_admin_write on public.posting_periods
  for all to authenticated using (is_admin()) with check (is_admin());

grant usage on schema public to authenticated;
grant select, insert, update on public.customers, public.suppliers, public.ar_invoices, public.ap_invoices, public.bank_accounts, public.bank_transactions, public.bank_reconciliations, public.posting_periods to authenticated;
grant select on public.accounts to authenticated;

create or replace function public.ar_aging(p_resort uuid, p_as_of date default current_date)
returns table (
  invoice_id uuid,
  invoice_no text,
  customer_name text,
  issue_date date,
  due_date date,
  days_overdue integer,
  bucket text,
  total numeric,
  amount_paid numeric,
  balance numeric
)
language sql
stable
security invoker
set search_path = public
as $$
select i.id, i.invoice_no, c.name, i.issue_date, i.due_date,
       greatest(0, (p_as_of - coalesce(i.due_date, i.issue_date))::integer),
       case
         when i.amount_paid >= i.total then 'Paid'
         when i.due_date is null or i.due_date >= p_as_of then 'Not due'
         when p_as_of - i.due_date <= 30 then '1-30'
         when p_as_of - i.due_date <= 60 then '31-60'
         else '60+'
       end,
       i.total, i.amount_paid, i.total - i.amount_paid
from public.ar_invoices i
join public.customers c on c.id = i.customer_id
where i.resort_id = p_resort
  and i.status <> 'void'
  and i.total > i.amount_paid
order by i.due_date nulls last, i.id;
$$;

create or replace function public.ap_aging(p_resort uuid, p_as_of date default current_date)
returns table (
  invoice_id uuid,
  invoice_no text,
  supplier_name text,
  issue_date date,
  due_date date,
  days_overdue integer,
  bucket text,
  total numeric,
  amount_paid numeric,
  balance numeric
)
language sql
stable
security invoker
set search_path = public
as $$
select i.id, i.invoice_no, s.name, i.issue_date, i.due_date,
       greatest(0, (p_as_of - coalesce(i.due_date, i.issue_date))::integer),
       case
         when i.amount_paid >= i.total then 'Paid'
         when i.due_date is null or i.due_date >= p_as_of then 'Not due'
         when p_as_of - i.due_date <= 30 then '1-30'
         when p_as_of - i.due_date <= 60 then '31-60'
         else '60+'
       end,
       i.total, i.amount_paid, i.total - i.amount_paid
from public.ap_invoices i
join public.suppliers s on s.id = i.supplier_id
where i.resort_id = p_resort
  and i.status <> 'void'
  and i.total > i.amount_paid
order by i.due_date nulls last, i.id;
$$;

create or replace function public.cash_flow_statement(
  p_resort uuid,
  p_start date,
  p_end date
)
returns table (
  category text,
  amount numeric
)
language sql
stable
security invoker
set search_path = public
as $$
with lines as (
  select l.debit, l.credit, a.code, a.name, a.type
  from public.journal_entries e
  join public.journal_lines l on l.journal_entry_id = e.id
  join public.accounts a on a.id = l.account_id
  where e.resort_id = p_resort
    and e.status = 'posted'
    and e.entry_date between p_start and p_end
),
cash as (
  select * from lines where code in ('1000','1010')
),
opening as (
  select coalesce(sum(l.debit - l.credit), 0) as amount
  from public.journal_entries e
  join public.journal_lines l on l.journal_entry_id = e.id
  join public.accounts a on a.id = l.account_id
  where e.resort_id = p_resort and e.status = 'posted' and e.entry_date < p_start
    and a.code in ('1000','1010')
),
closing as (
  select coalesce(sum(l.debit - l.credit), 0) as amount
  from public.journal_entries e
  join public.journal_lines l on l.journal_entry_id = e.id
  join public.accounts a on a.id = l.account_id
  where e.resort_id = p_resort and e.status = 'posted' and e.entry_date <= p_end
    and a.code in ('1000','1010')
)
select 'Opening cash', amount from opening
union all
select 'Operating cash flow', coalesce(sum(case when type = 'asset' then debit - credit else 0 end), 0)
  from cash
union all
select 'Net change in cash', (select amount from closing) - (select amount from opening)
union all
select 'Closing cash', (select amount from closing);
$$;

create or replace function public.bank_reconciliation(
  p_resort uuid,
  p_bank_account uuid,
  p_statement_date date
)
returns table (
  opening_balance numeric,
  debit_total numeric,
  credit_total numeric,
  computed_balance numeric,
  statement_balance numeric,
  difference numeric
)
language sql
stable
security invoker
set search_path = public
as $$
with opening as (
  select coalesce(ba.opening_balance, 0) as amount
  from public.bank_accounts ba
  where ba.id = p_bank_account and ba.resort_id = p_resort
),
txns as (
  select
    coalesce(sum(case when direction = 'debit' then amount else 0 end), 0) as debits,
    coalesce(sum(case when direction = 'credit' then amount else 0 end), 0) as credits
  from public.bank_transactions
  where bank_account_id = p_bank_account
    and resort_id = p_resort
    and transaction_date <= p_statement_date
    and status <> 'ignored'
),
stmt as (
  select statement_balance
  from public.bank_reconciliations
  where bank_account_id = p_bank_account
    and resort_id = p_resort
    and statement_date = p_statement_date
)
select o.amount, t.debits, t.credits, o.amount + t.credits - t.debits,
       coalesce((select statement_balance from stmt), o.amount + t.credits - t.debits),
       coalesce((select statement_balance from stmt), o.amount + t.credits - t.debits)
         - (o.amount + t.credits - t.debits)
from opening o cross join txns t;
$$;

create or replace function public.close_posting_period(
  p_period uuid,
  p_reason text
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare p public.posting_periods;
begin
  select * into p from public.posting_periods where id = p_period for update;
  if not found then raise exception 'Posting period not found'; end if;
  if exists (select 1 from public.journal_entries where period_id = p_period and status = 'draft') then
    raise exception 'Cannot close: draft journal entries remain in this period';
  end if;
  if p.status = 'closed' then raise exception 'Period is already closed'; end if;

  update public.posting_periods
  set status = 'closed', closed_at = now(), closed_reason = p_reason, closed_by = auth.uid(), updated_at = now()
  where id = p_period;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (p.resort_id, 'close_posting_period', 'posting_period', p_period, auth.uid(),
          jsonb_build_object('reason', p_reason));
end;
$$;

commit;
