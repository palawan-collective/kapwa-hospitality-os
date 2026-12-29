-- Stage 17 — AR invoices/payments, AP bills/payments, bank matching and reconciliation.
-- Isla Verde demo only; no production/customer data.

begin;

alter table public.ar_invoices add column if not exists idempotency_key text;
create unique index if not exists ar_invoices_idempotency_idx
  on public.ar_invoices (resort_id, idempotency_key)
  where idempotency_key is not null;

alter table public.ap_invoices add column if not exists idempotency_key text;
create unique index if not exists ap_invoices_idempotency_idx
  on public.ap_invoices (resort_id, idempotency_key)
  where idempotency_key is not null;

alter table public.bank_transactions
  add column if not exists payment_id uuid,
  add column if not exists payment_type text check (payment_type in ('ar','ap')),
  add column if not exists invoice_id uuid,
  add column if not exists matched_amount numeric(14,2) check (matched_amount is null or matched_amount > 0);

alter table public.bank_reconciliations
  add column if not exists adjustment_total numeric(14,2) not null default 0,
  add column if not exists matched_count integer not null default 0,
  add column if not exists unmatched_count integer not null default 0,
  add column if not exists approved_by uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists notes text,
  add column if not exists idempotency_key text;

create table if not exists public.ar_payments (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  ar_invoice_id uuid not null references public.ar_invoices(id) on delete cascade,
  amount numeric(14,2) not null check (amount > 0),
  currency_code char(3) not null references public.currencies(code),
  method text not null,
  reference text,
  paid_at timestamptz not null default now(),
  status text not null default 'posted' check (status in ('posted','failed','refunded')),
  idempotency_key text,
  created_at timestamptz not null default now(),
  unique (resort_id, idempotency_key)
);

create table if not exists public.ap_payments (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  ap_invoice_id uuid not null references public.ap_invoices(id) on delete cascade,
  amount numeric(14,2) not null check (amount > 0),
  currency_code char(3) not null references public.currencies(code),
  method text not null,
  reference text,
  paid_at timestamptz not null default now(),
  status text not null default 'posted' check (status in ('posted','failed','refunded')),
  idempotency_key text,
  created_at timestamptz not null default now(),
  unique (resort_id, idempotency_key)
);

create table if not exists public.bank_reconciliation_adjustments (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  reconciliation_id uuid not null references public.bank_reconciliations(id) on delete cascade,
  amount numeric(14,2) not null check (amount <> 0),
  reason text not null,
  journal_entry_id uuid not null references public.journal_entries(id),
  approved_by uuid,
  created_at timestamptz not null default now()
);

create unique index if not exists bank_transactions_one_match
  on public.bank_transactions (payment_id)
  where payment_id is not null and status = 'matched';

alter table public.ar_payments enable row level security;
alter table public.ap_payments enable row level security;
alter table public.bank_reconciliation_adjustments enable row level security;

drop policy if exists ar_payments_select on public.ar_payments;
create policy ar_payments_select on public.ar_payments
  for select to authenticated using (resort_id = public.current_resort_id());
drop policy if exists ar_payments_admin_write on public.ar_payments;
create policy ar_payments_admin_write on public.ar_payments
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists ap_payments_select on public.ap_payments;
create policy ap_payments_select on public.ap_payments
  for select to authenticated using (resort_id = public.current_resort_id());
drop policy if exists ap_payments_admin_write on public.ap_payments;
create policy ap_payments_admin_write on public.ap_payments
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists bank_recon_adjustments_select on public.bank_reconciliation_adjustments;
create policy bank_recon_adjustments_select on public.bank_reconciliation_adjustments
  for select to authenticated using (resort_id = public.current_resort_id());
drop policy if exists bank_recon_adjustments_admin_write on public.bank_reconciliation_adjustments;
create policy bank_recon_adjustments_admin_write on public.bank_reconciliation_adjustments
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

grant select, insert, update on public.ar_payments, public.ap_payments, public.bank_reconciliation_adjustments to authenticated;

-- ----------------------------------------------------------------------------
-- Helpers
-- ----------------------------------------------------------------------------

create or replace function public._account_id(p_resort uuid, p_code text)
returns uuid
language plpgsql
stable
set search_path = public
as $$
declare v_id uuid;
begin
  select id into v_id from public.accounts
  where resort_id = p_resort and code = p_code and active
  limit 1;
  if v_id is null then
    raise exception 'Account % not found or inactive for resort', p_code;
  end if;
  return v_id;
end;
$$;

create or replace function public._ensure_account(p_resort uuid, p_code text, p_name text, p_type text, p_normal text)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_id uuid;
begin
  select id into v_id from public.accounts
  where resort_id = p_resort and code = p_code and active
  limit 1;
  if v_id is null then
    insert into public.accounts (resort_id, code, name, type, normal_balance, active)
    values (p_resort, p_code, p_name, p_type, p_normal, true)
    returning id into v_id;
  end if;
  return v_id;
end;
$$;

create or replace function public._post_journal(
  p_resort uuid,
  p_memo text,
  p_lines jsonb,
  p_date date default current_date
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  e_id uuid;
  p public.posting_periods;
  d numeric;
  c numeric;
begin
  select * into p
  from public.posting_periods
  where resort_id = p_resort
    and status = 'open'
    and p_date between period_start and period_end
  order by period_start desc
  limit 1;

  if not found then
    raise exception 'No open posting period for %', p_date;
  end if;

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values (p_resort, p.id, p_date, p_memo, 'draft')
  returning id into e_id;

  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  select e_id,
         (l->>'account_id')::uuid,
         row_number() over (order by (l->>'account_id')::uuid),
         coalesce((l->>'debit')::numeric, 0),
         coalesce((l->>'credit')::numeric, 0)
  from jsonb_array_elements(p_lines) l;

  select coalesce(sum(debit), 0), coalesce(sum(credit), 0)
  into d, c
  from public.journal_lines
  where journal_entry_id = e_id;

  if d <> c then
    raise exception 'Journal does not balance (debits %, credits %)', d, c;
  end if;

  perform public.post_journal_entry(e_id);
  return e_id;
end;
$$;

-- ----------------------------------------------------------------------------
-- AR invoices and payments
-- ----------------------------------------------------------------------------

create or replace function public.create_ar_invoice(
  p_resort uuid,
  p_customer_id uuid,
  p_invoice_no text,
  p_total numeric,
  p_currency char(3),
  p_issue_date date default current_date,
  p_due_date date default null,
  p_revenue_account_code text default '4000',
  p_booking_id uuid default null,
  p_order_id uuid default null,
  p_source_ref text default null,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_ar uuid;
  v_revenue uuid;
  v_customer public.customers%rowtype;
begin
  if p_total <= 0 then raise exception 'Invoice total must be greater than zero'; end if;

  select * into v_customer from public.customers
  where id = p_customer_id and resort_id = p_resort;
  if not found then raise exception 'Customer not found in this resort'; end if;

  if p_idempotency_key is not null then
    select id into v_id from public.ar_invoices
    where resort_id = p_resort and idempotency_key = p_idempotency_key;
    if found then return v_id; end if;
  end if;

  v_ar := public._account_id(p_resort, '1200');
  v_revenue := public._account_id(p_resort, p_revenue_account_code);

  insert into public.ar_invoices (
    resort_id, customer_id, invoice_no, issue_date, due_date, total, amount_paid,
    status, currency_code, booking_id, order_id, source_ref, idempotency_key
  ) values (
    p_resort, p_customer_id, p_invoice_no, coalesce(p_issue_date, current_date), p_due_date,
    p_total, 0, 'open', p_currency, p_booking_id, p_order_id, p_source_ref, p_idempotency_key
  ) returning id into v_id;

  perform public._post_journal(
    p_resort,
    'AR invoice ' || p_invoice_no,
    jsonb_build_array(
      jsonb_build_object('account_id', v_ar, 'debit', p_total, 'credit', 0),
      jsonb_build_object('account_id', v_revenue, 'debit', 0, 'credit', p_total)
    ),
    coalesce(p_issue_date, current_date)
  );

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (p_resort, 'create_ar_invoice', 'ar_invoice', v_id, auth.uid(),
          jsonb_build_object('invoice_no', p_invoice_no, 'total', p_total, 'currency', p_currency));

  return v_id;
end;
$$;

create or replace function public.record_ar_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_method text,
  p_reference text default null,
  p_bank_account_id uuid default null,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_inv public.ar_invoices%rowtype;
  v_payment uuid;
  v_cash uuid;
  v_ar uuid;
  v_remaining numeric;
begin
  if p_amount <= 0 then raise exception 'Payment amount must be greater than zero'; end if;

  if p_idempotency_key is not null then
    select id into v_payment from public.ar_payments
    where resort_id = (select resort_id from public.ar_invoices where id = p_invoice_id)
      and idempotency_key = p_idempotency_key;
    if found then return v_payment; end if;
  end if;

  select * into v_inv from public.ar_invoices where id = p_invoice_id for update;
  if not found then raise exception 'AR invoice not found'; end if;
  if v_inv.status = 'void' then raise exception 'Cannot pay a void invoice'; end if;

  v_remaining := v_inv.total - v_inv.amount_paid;
  if p_amount > v_remaining then
    raise exception 'Payment exceeds outstanding balance (remaining %)', v_remaining;
  end if;

  v_cash := public._account_id(v_inv.resort_id, case when p_bank_account_id is null then '1000' else '1010' end);
  v_ar := public._account_id(v_inv.resort_id, '1200');

  insert into public.ar_payments (
    resort_id, ar_invoice_id, amount, currency_code, method, reference, idempotency_key
  ) values (
    v_inv.resort_id, v_inv.id, p_amount, v_inv.currency_code, p_method, p_reference, p_idempotency_key
  ) returning id into v_payment;

  update public.ar_invoices
  set amount_paid = amount_paid + p_amount,
      status = case when amount_paid + p_amount >= total then 'paid' else 'partial' end
  where id = v_inv.id;

  perform public._post_journal(
    v_inv.resort_id,
    'AR payment ' || coalesce(p_reference, v_payment::text),
    jsonb_build_array(
      jsonb_build_object('account_id', v_cash, 'debit', p_amount, 'credit', 0),
      jsonb_build_object('account_id', v_ar, 'debit', 0, 'credit', p_amount)
    ),
    current_date
  );

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (v_inv.resort_id, 'record_ar_payment', 'ar_invoice', v_inv.id, auth.uid(),
          jsonb_build_object('payment_id', v_payment, 'amount', p_amount, 'method', p_method));

  return v_payment;
end;
$$;

-- ----------------------------------------------------------------------------
-- AP bills and payments
-- ----------------------------------------------------------------------------

create or replace function public.create_ap_bill(
  p_resort uuid,
  p_supplier_id uuid,
  p_invoice_no text,
  p_total numeric,
  p_currency char(3),
  p_issue_date date default current_date,
  p_due_date date default null,
  p_expense_account_code text default '5100',
  p_expense_id uuid default null,
  p_source_ref text default null,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_ap uuid;
  v_expense uuid;
  v_supplier public.suppliers%rowtype;
begin
  if p_total <= 0 then raise exception 'Bill total must be greater than zero'; end if;

  select * into v_supplier from public.suppliers
  where id = p_supplier_id and resort_id = p_resort;
  if not found then raise exception 'Supplier not found in this resort'; end if;

  if p_idempotency_key is not null then
    select id into v_id from public.ap_invoices
    where resort_id = p_resort and idempotency_key = p_idempotency_key;
    if found then return v_id; end if;
  end if;

  if p_expense_id is not null then
    select id into v_expense from public.expenses
    where id = p_expense_id and resort_id = p_resort and amount = p_total;
    if not found then raise exception 'Expense not found or amount does not match bill'; end if;
  end if;

  v_ap := public._account_id(p_resort, '2000');
  v_expense := public._account_id(p_resort, p_expense_account_code);

  insert into public.ap_invoices (
    resort_id, supplier_id, invoice_no, issue_date, due_date, total, amount_paid,
    status, currency_code, expense_id, source_ref, idempotency_key
  ) values (
    p_resort, p_supplier_id, p_invoice_no, coalesce(p_issue_date, current_date), p_due_date,
    p_total, 0, 'open', p_currency, p_expense_id, p_source_ref, p_idempotency_key
  ) returning id into v_id;

  perform public._post_journal(
    p_resort,
    'AP bill ' || p_invoice_no,
    jsonb_build_array(
      jsonb_build_object('account_id', v_expense, 'debit', p_total, 'credit', 0),
      jsonb_build_object('account_id', v_ap, 'debit', 0, 'credit', p_total)
    ),
    coalesce(p_issue_date, current_date)
  );

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (p_resort, 'create_ap_bill', 'ap_invoice', v_id, auth.uid(),
          jsonb_build_object('invoice_no', p_invoice_no, 'total', p_total, 'currency', p_currency));

  return v_id;
end;
$$;

create or replace function public.record_ap_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_method text,
  p_reference text default null,
  p_bank_account_id uuid default null,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_inv public.ap_invoices%rowtype;
  v_payment uuid;
  v_cash uuid;
  v_ap uuid;
  v_remaining numeric;
begin
  if p_amount <= 0 then raise exception 'Payment amount must be greater than zero'; end if;

  if p_idempotency_key is not null then
    select id into v_payment from public.ap_payments
    where resort_id = (select resort_id from public.ap_invoices where id = p_invoice_id)
      and idempotency_key = p_idempotency_key;
    if found then return v_payment; end if;
  end if;

  select * into v_inv from public.ap_invoices where id = p_invoice_id for update;
  if not found then raise exception 'AP invoice not found'; end if;
  if v_inv.status = 'void' then raise exception 'Cannot pay a void bill'; end if;

  v_remaining := v_inv.total - v_inv.amount_paid;
  if p_amount > v_remaining then
    raise exception 'Payment exceeds outstanding balance (remaining %)', v_remaining;
  end if;

  v_cash := public._account_id(v_inv.resort_id, case when p_bank_account_id is null then '1000' else '1010' end);
  v_ap := public._account_id(v_inv.resort_id, '2000');

  insert into public.ap_payments (
    resort_id, ap_invoice_id, amount, currency_code, method, reference, idempotency_key
  ) values (
    v_inv.resort_id, v_inv.id, p_amount, v_inv.currency_code, p_method, p_reference, p_idempotency_key
  ) returning id into v_payment;

  update public.ap_invoices
  set amount_paid = amount_paid + p_amount,
      status = case when amount_paid + p_amount >= total then 'paid' else 'partial' end
  where id = v_inv.id;

  perform public._post_journal(
    v_inv.resort_id,
    'AP payment ' || coalesce(p_reference, v_payment::text),
    jsonb_build_array(
      jsonb_build_object('account_id', v_ap, 'debit', p_amount, 'credit', 0),
      jsonb_build_object('account_id', v_cash, 'debit', 0, 'credit', p_amount)
    ),
    current_date
  );

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (v_inv.resort_id, 'record_ap_payment', 'ap_invoice', v_inv.id, auth.uid(),
          jsonb_build_object('payment_id', v_payment, 'amount', p_amount, 'method', p_method));

  return v_payment;
end;
$$;

-- ----------------------------------------------------------------------------
-- Bank reconciliation
-- ----------------------------------------------------------------------------

create or replace function public.create_bank_reconciliation(
  p_resort uuid,
  p_bank_account uuid,
  p_statement_date date,
  p_statement_balance numeric,
  p_idempotency_key text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_id uuid;
  v_account public.bank_accounts%rowtype;
begin
  select * into v_account from public.bank_accounts
  where id = p_bank_account and resort_id = p_resort;
  if not found then raise exception 'Bank account not found in this resort'; end if;

  if p_idempotency_key is not null then
    select id into v_id from public.bank_reconciliations
    where resort_id = p_resort and idempotency_key = p_idempotency_key;
    if found then return v_id; end if;
  end if;

  insert into public.bank_reconciliations (
    resort_id, bank_account_id, statement_date, opening_balance, statement_balance, status, notes, idempotency_key
  ) values (
    p_resort, p_bank_account, p_statement_date, v_account.opening_balance, p_statement_balance, 'draft',
    'Prepared from bank statement', p_idempotency_key
  ) returning id into v_id;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (p_resort, 'create_bank_reconciliation', 'bank_reconciliation', v_id, auth.uid(),
          jsonb_build_object('statement_date', p_statement_date, 'statement_balance', p_statement_balance));

  return v_id;
end;
$$;

create or replace function public.bank_reconciliation_detail(p_reconciliation_id uuid)
returns table (
  opening_balance numeric,
  debit_total numeric,
  credit_total numeric,
  adjustment_total numeric,
  computed_balance numeric,
  statement_balance numeric,
  difference numeric,
  matched_count integer,
  unmatched_count integer
)
language sql
stable
security definer
set search_path = public
as $$
with r as (
  select * from public.bank_reconciliations where id = p_reconciliation_id
),
book as (
  select
    coalesce(sum(case when a.code = '1010' then l.debit else 0 end), 0) as debits,
    coalesce(sum(case when a.code = '1010' then l.credit else 0 end), 0) as credits
  from public.journal_entries e
  join public.journal_lines l on l.journal_entry_id = e.id
  join public.accounts a on a.id = l.account_id
  where e.resort_id = (select resort_id from r)
    and e.status = 'posted'
    and e.entry_date <= (select statement_date from r)
    and a.code = '1010'
),
txns as (
  select
    count(*) filter (where status = 'matched') as matched_count,
    count(*) filter (where status not in ('matched','ignored')) as unmatched_count
  from public.bank_transactions
  where bank_account_id = (select bank_account_id from r)
    and resort_id = (select resort_id from r)
    and transaction_date <= (select statement_date from r)
),
adj as (
  select coalesce(sum(amount), 0) as adjustment_total
  from public.bank_reconciliation_adjustments
  where reconciliation_id = p_reconciliation_id
)
select (select opening_balance from r),
       book.debits,
       book.credits,
       adj.adjustment_total,
       (select opening_balance from r) + book.debits - book.credits,
       (select statement_balance from r),
       (select statement_balance from r)
         - ((select opening_balance from r) + book.debits - book.credits),
       txns.matched_count,
       txns.unmatched_count
from book cross join txns cross join adj;
$$;

create or replace function public.ignore_bank_transaction(
  p_transaction_id uuid,
  p_reason text,
  p_approver uuid
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_txn public.bank_transactions%rowtype; v_actor uuid;
begin
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'Ignore reason is required';
  end if;
  if not public.is_admin() then
    raise exception 'Only an administrator can ignore a bank transaction';
  end if;

  v_actor := nullif(auth.jwt()->>'employee_id','')::uuid;
  if v_actor is null then v_actor := auth.uid(); end if;
  if p_approver is distinct from v_actor then
    raise exception 'Approver identity does not match signed-in administrator';
  end if;

  select * into v_txn from public.bank_transactions where id = p_transaction_id for update;
  if not found then raise exception 'Bank transaction not found'; end if;
  if v_txn.status = 'ignored' then raise exception 'Bank transaction already ignored'; end if;
  if v_txn.status = 'matched' then raise exception 'Matched transactions cannot be ignored'; end if;

  update public.bank_transactions
  set status = 'ignored'
  where id = p_transaction_id;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (v_txn.resort_id, 'ignore_bank_transaction', 'bank_transaction', p_transaction_id, p_approver,
          jsonb_build_object('reason', p_reason));

  return p_transaction_id;
end;
$$;

create or replace function public.match_bank_transaction(
  p_transaction_id uuid,
  p_payment_id uuid,
  p_invoice_id uuid,
  p_amount numeric
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_txn public.bank_transactions%rowtype;
  v_amount numeric;
  v_type text;
  v_recon uuid;
begin
  if p_amount <= 0 then raise exception 'Match amount must be greater than zero'; end if;

  select * into v_txn from public.bank_transactions where id = p_transaction_id for update;
  if not found then raise exception 'Bank transaction not found'; end if;
  if v_txn.status = 'matched' then raise exception 'Bank transaction already matched'; end if;

  if exists (select 1 from public.ar_payments where id = p_payment_id) then
    v_type := 'ar';
    select amount into v_amount from public.ar_payments where id = p_payment_id;
  elsif exists (select 1 from public.ap_payments where id = p_payment_id) then
    v_type := 'ap';
    select amount into v_amount from public.ap_payments where id = p_payment_id;
  else
    raise exception 'Bank transaction is not linked to an AR/AP payment';
  end if;

  if v_amount is null then raise exception 'Payment not found'; end if;
  if v_amount <> p_amount then raise exception 'Payment amount (%) does not match bank transaction (%)', v_amount, p_amount; end if;
  if p_amount <> v_txn.amount then raise exception 'Match amount does not match bank transaction'; end if;

  select id into v_recon
  from public.bank_reconciliations
  where resort_id = v_txn.resort_id
    and bank_account_id = v_txn.bank_account_id
    and statement_date >= v_txn.transaction_date
    and status in ('draft','reviewed','approved')
  order by statement_date desc
  limit 1;

  update public.bank_transactions
  set status = 'matched',
      payment_id = p_payment_id,
      payment_type = v_type,
      invoice_id = p_invoice_id,
      matched_amount = p_amount,
      reconciliation_id = v_recon
  where id = p_transaction_id;

  if v_recon is not null then
    update public.bank_reconciliations
    set matched_count = matched_count + 1
    where id = v_recon;
  end if;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (v_txn.resort_id, 'match_bank_transaction', 'bank_transaction', p_transaction_id, auth.uid(),
          jsonb_build_object('payment_id', p_payment_id, 'invoice_id', p_invoice_id, 'amount', p_amount));

  return p_transaction_id;
end;
$$;

create or replace function public.unmatch_bank_transaction(p_transaction_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_txn public.bank_transactions%rowtype;
begin
  select * into v_txn from public.bank_transactions where id = p_transaction_id for update;
  if not found then raise exception 'Bank transaction not found'; end if;
  if v_txn.status <> 'matched' then raise exception 'Bank transaction is not matched'; end if;

  update public.bank_transactions
  set status = 'unreconciled', payment_id = null, payment_type = null, invoice_id = null,
      matched_amount = null, reconciliation_id = null
  where id = p_transaction_id;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (v_txn.resort_id, 'unmatch_bank_transaction', 'bank_transaction', p_transaction_id, auth.uid(),
          jsonb_build_object('previous_payment_id', v_txn.payment_id));

  return p_transaction_id;
end;
$$;

create or replace function public.adjust_bank_reconciliation(
  p_reconciliation_id uuid,
  p_reason text,
  p_approver uuid
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  r public.bank_reconciliations%rowtype;
  d record;
  v_suspense uuid;
  v_bank uuid;
  v_journal uuid;
  v_amount numeric;
  v_actor uuid;
begin
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'Adjustment reason is required';
  end if;
  if not public.is_admin() then
    raise exception 'Only an administrator can adjust a bank reconciliation';
  end if;

  v_actor := nullif(auth.jwt()->>'employee_id','')::uuid;
  if v_actor is null then v_actor := auth.uid(); end if;
  if p_approver is distinct from v_actor then
    raise exception 'Approver identity does not match signed-in administrator';
  end if;

  select * into r from public.bank_reconciliations where id = p_reconciliation_id for update;
  if not found then raise exception 'Bank reconciliation not found'; end if;
  if r.status = 'approved' then raise exception 'Approved reconciliation cannot be adjusted'; end if;

  select * into d from public.bank_reconciliation_detail(p_reconciliation_id);
  v_amount := round(d.difference, 2);
  if v_amount = 0 then raise exception 'Reconciliation already balances'; end if;

  v_bank := public._account_id(r.resort_id, '1010');
  v_suspense := public._ensure_account(r.resort_id, '9999', 'Bank Reconciliation Suspense', 'asset', 'debit');

  if v_amount > 0 then
    v_journal := public._post_journal(r.resort_id, 'Bank adjustment: ' || p_reason, jsonb_build_array(
      jsonb_build_object('account_id', v_bank, 'debit', v_amount, 'credit', 0),
      jsonb_build_object('account_id', v_suspense, 'debit', 0, 'credit', v_amount)
    ), current_date);
  else
    v_journal := public._post_journal(r.resort_id, 'Bank adjustment: ' || p_reason, jsonb_build_array(
      jsonb_build_object('account_id', v_suspense, 'debit', -v_amount, 'credit', 0),
      jsonb_build_object('account_id', v_bank, 'debit', 0, 'credit', -v_amount)
    ), current_date);
  end if;

  insert into public.bank_reconciliation_adjustments (
    resort_id, reconciliation_id, amount, reason, journal_entry_id, approved_by
  ) values (
    r.resort_id, r.id, v_amount, p_reason, v_journal, p_approver
  );

  update public.bank_reconciliations
  set adjustment_total = adjustment_total + v_amount,
      status = case when status = 'draft' then 'reviewed' else status end
  where id = r.id;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (r.resort_id, 'adjust_bank_reconciliation', 'bank_reconciliation', r.id, p_approver,
          jsonb_build_object('amount', v_amount, 'reason', p_reason, 'journal_entry_id', v_journal));

  return v_journal;
end;
$$;

create or replace function public.approve_bank_reconciliation(
  p_reconciliation_id uuid,
  p_approver uuid
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  r public.bank_reconciliations%rowtype;
  d record;
  v_actor uuid;
begin
  if not public.is_admin() then
    raise exception 'Only an administrator can approve a bank reconciliation';
  end if;

  v_actor := nullif(auth.jwt()->>'employee_id','')::uuid;
  if v_actor is null then v_actor := auth.uid(); end if;
  if p_approver is distinct from v_actor then
    raise exception 'Approver identity does not match signed-in administrator';
  end if;

  select * into r from public.bank_reconciliations where id = p_reconciliation_id for update;
  if not found then raise exception 'Bank reconciliation not found'; end if;
  if r.status = 'approved' then raise exception 'Bank reconciliation already approved'; end if;

  select * into d from public.bank_reconciliation_detail(p_reconciliation_id);
  if abs(d.difference) > 0.005 then
    raise exception 'Reconciliation does not balance (difference %)', d.difference;
  end if;
  if d.unmatched_count > 0 then
    raise exception 'Unmatched bank transactions remain (%)', d.unmatched_count;
  end if;

  update public.bank_reconciliations
  set status = 'approved', approved_by = p_approver, approved_at = now()
  where id = r.id;

  insert into public.financial_audit_log (resort_id, action, entity_type, entity_id, actor, payload)
  values (r.resort_id, 'approve_bank_reconciliation', 'bank_reconciliation', r.id, p_approver,
          jsonb_build_object('statement_date', r.statement_date, 'statement_balance', r.statement_balance));

  return r.id;
end;
$$;

grant execute on function public.create_ar_invoice(uuid, uuid, text, numeric, char(3), date, date, text, uuid, uuid, text, text) to authenticated;
grant execute on function public.record_ar_payment(uuid, numeric, text, text, uuid, text) to authenticated;
grant execute on function public.create_ap_bill(uuid, uuid, text, numeric, char(3), date, date, text, uuid, text, text) to authenticated;
grant execute on function public.record_ap_payment(uuid, numeric, text, text, uuid, text) to authenticated;
grant execute on function public.create_bank_reconciliation(uuid, uuid, date, numeric, text) to authenticated;
grant execute on function public.bank_reconciliation_detail(uuid) to authenticated;
grant execute on function public.match_bank_transaction(uuid, uuid, uuid, numeric) to authenticated;
grant execute on function public.unmatch_bank_transaction(uuid) to authenticated;
grant execute on function public.adjust_bank_reconciliation(uuid, text, uuid) to authenticated;
grant execute on function public.approve_bank_reconciliation(uuid, uuid) to authenticated;
grant execute on function public.ignore_bank_transaction(uuid, text, uuid) to authenticated;

commit;