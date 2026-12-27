-- Stage 5 — payment, allocation, refund and deposit records.
-- Add explicit payment ledgers while existing room_transactions remain in place.
-- Posting/refunds are admin-only; allocations are admin-only until role separation is tuned.

begin;

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete restrict,
  booking_id uuid references public.resort_ops_bookings(id) on delete set null,
  order_id uuid references public.orders(id) on delete set null,
  room_transaction_id uuid references public.room_transactions(id) on delete set null,
  amount numeric(14,2) not null check (amount > 0),
  currency_code char(3) not null references public.currencies(code),
  method text not null,
  status text not null default 'posted' check (status in ('pending','posted','failed','refunded')),
  reference text,
  paid_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (booking_id is not null or order_id is not null or room_transaction_id is not null)
);

create table if not exists public.payment_allocations (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id) on delete cascade,
  target_type text not null check (target_type in ('booking','order','room_transaction')),
  target_id uuid not null,
  amount numeric(14,2) not null check (amount > 0),
  created_at timestamptz not null default now(),
  unique (payment_id, target_type, target_id)
);

create table if not exists public.refunds (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete restrict,
  payment_id uuid not null references public.payments(id) on delete restrict,
  amount numeric(14,2) not null check (amount > 0),
  reason text not null,
  status text not null default 'approved' check (status in ('pending','approved','rejected','processed')),
  approved_by uuid,
  created_at timestamptz not null default now(),
  processed_at timestamptz
);

create table if not exists public.deposits (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete restrict,
  booking_id uuid references public.resort_ops_bookings(id) on delete set null,
  amount numeric(14,2) not null check (amount > 0),
  currency_code char(3) not null references public.currencies(code),
  status text not null default 'held' check (status in ('held','applied','refunded','cancelled')),
  due_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists payments_resort_idx on public.payments(resort_id);
create index if not exists payment_allocations_payment_idx on public.payment_allocations(payment_id);
create index if not exists refunds_resort_idx on public.refunds(resort_id);
create index if not exists deposits_resort_idx on public.deposits(resort_id);

do $$
declare t text;
begin
  foreach t in array array['payments','deposits'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_select', t);
    execute format('drop policy if exists %I on public.%I', t || '_admin_write', t);
    execute format('create policy %I on public.%I for select to authenticated using (resort_id = public.current_resort_id())', t || '_select', t);
    execute format('create policy %I on public.%I for all to authenticated using (is_admin()) with check (is_admin())', t || '_admin_write', t);
  end loop;
end $$;

alter table public.payment_allocations enable row level security;
alter table public.refunds enable row level security;

drop policy if exists payment_allocations_select on public.payment_allocations;
drop policy if exists payment_allocations_admin_write on public.payment_allocations;
drop policy if exists refunds_select on public.refunds;
drop policy if exists refunds_admin_write on public.refunds;

create policy payment_allocations_select on public.payment_allocations
  for select to authenticated
  using (exists (select 1 from public.payments p where p.id = payment_id and p.resort_id = public.current_resort_id()));

create policy payment_allocations_admin_write on public.payment_allocations
  for all to authenticated
  using (exists (select 1 from public.payments p where p.id = payment_id and p.resort_id = public.current_resort_id() and is_admin()))
  with check (exists (select 1 from public.payments p where p.id = payment_id and p.resort_id = public.current_resort_id() and is_admin()));

create policy refunds_select on public.refunds
  for select to authenticated
  using (resort_id = public.current_resort_id());

create policy refunds_admin_write on public.refunds
  for all to authenticated
  using (is_admin())
  with check (is_admin() and exists (select 1 from public.payments p where p.id = payment_id and p.resort_id = refunds.resort_id));

create or replace function public.record_payment(
  p_resort uuid,
  p_booking uuid,
  p_order uuid,
  p_room_transaction uuid,
  p_amount numeric,
  p_currency char(3),
  p_method text,
  p_reference text default null,
  p_paid_at timestamptz default now()
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_id uuid;
begin
  if p_amount <= 0 then raise exception 'Payment amount must be positive'; end if;
  insert into public.payments (resort_id, booking_id, order_id, room_transaction_id, amount, currency_code, method, reference, paid_at)
  values (p_resort, p_booking, p_order, p_room_transaction, p_amount, p_currency, p_method, p_reference, p_paid_at)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.allocate_payment(
  p_payment uuid,
  p_target_type text,
  p_target_id uuid,
  p_amount numeric
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_payment public.payments;
v_allocated numeric;
v_id uuid;
begin
  select * into v_payment from public.payments where id = p_payment;
  if not found then raise exception 'Payment not found'; end if;
  if p_amount <= 0 then raise exception 'Allocation amount must be positive'; end if;
  select coalesce(sum(amount), 0) into v_allocated from public.payment_allocations where payment_id = p_payment;
  if v_allocated + p_amount > v_payment.amount then
    raise exception 'Allocation exceeds remaining payment balance (% remaining)', v_payment.amount - v_allocated;
  end if;
  insert into public.payment_allocations (payment_id, target_type, target_id, amount)
  values (p_payment, p_target_type, p_target_id, p_amount)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.refund_payment(
  p_payment uuid,
  p_amount numeric,
  p_reason text,
  p_approved_by uuid default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_payment public.payments;
v_refunded numeric;
v_id uuid;
begin
  select * into v_payment from public.payments where id = p_payment;
  if not found then raise exception 'Payment not found'; end if;
  if p_amount <= 0 then raise exception 'Refund amount must be positive'; end if;
  select coalesce(sum(amount), 0) into v_refunded from public.refunds where payment_id = p_payment;
  if v_refunded + p_amount > v_payment.amount then
    raise exception 'Refund exceeds payment balance (% refunded)', v_refunded;
  end if;
  insert into public.refunds (resort_id, payment_id, amount, reason, status, approved_by)
  values (v_payment.resort_id, p_payment, p_amount, p_reason, 'approved', p_approved_by)
  returning id into v_id;
  if v_refunded + p_amount >= v_payment.amount then
    update public.payments set status = 'refunded', updated_at = now() where id = p_payment;
  end if;
  return v_id;
end;
$$;

commit;
