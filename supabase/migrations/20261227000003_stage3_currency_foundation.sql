-- Stage 3: currency foundation.
-- Adds currencies/exchange rates, resort default currency, and currency_code on money tables.
-- Existing unknown rows stay NULL (not silently PHP); expenses is backfilled from its verified PHP currency column.
-- New inserts default to the resort's default currency via trigger.

begin;

create table if not exists public.currencies (
  code char(3) primary key,
  name text not null,
  minor_units smallint not null default 2 check (minor_units between 0 and 4),
  symbol text not null,
  locale text not null default 'en-PH',
  enabled boolean not null default true
);

insert into public.currencies (code, name, minor_units, symbol, locale, enabled)
values
  ('PHP','Philippine Peso',2,'₱','en-PH',true),
  ('USD','US Dollar',2,'$','en-US',true),
  ('EUR','Euro',2,'€','de-DE',true)
on conflict (code) do update
  set name = excluded.name,
      minor_units = excluded.minor_units,
      symbol = excluded.symbol,
      locale = excluded.locale,
      enabled = true;

alter table public.resorts
  add column if not exists default_currency char(3) not null default 'PHP';

alter table public.resorts
  drop constraint if exists resorts_default_currency_fkey;

alter table public.resorts
  add constraint resorts_default_currency_fkey
  foreign key (default_currency) references public.currencies(code);

create table if not exists public.exchange_rates (
  id uuid primary key default gen_random_uuid(),
  base_currency char(3) not null references public.currencies(code),
  quote_currency char(3) not null references public.currencies(code),
  rate numeric(20,10) not null check (rate > 0),
  rate_date date not null,
  source text not null default 'manual',
  created_at timestamptz not null default now(),
  unique (base_currency, quote_currency, rate_date),
  check (base_currency <> quote_currency)
);

create index if not exists exchange_rates_pair_date_idx
  on public.exchange_rates(base_currency, quote_currency, rate_date);

alter table public.currencies enable row level security;
alter table public.exchange_rates enable row level security;

drop policy if exists currencies_read on public.currencies;
drop policy if exists currencies_admin_write on public.currencies;
drop policy if exists exchange_rates_read on public.exchange_rates;
drop policy if exists exchange_rates_admin_write on public.exchange_rates;

create policy currencies_read on public.currencies
  for select to authenticated using (true);

create policy currencies_admin_write on public.currencies
  for all to authenticated using (is_admin()) with check (is_admin());

create policy exchange_rates_read on public.exchange_rates
  for select to authenticated using (true);

create policy exchange_rates_admin_write on public.exchange_rates
  for all to authenticated using (is_admin()) with check (is_admin());

create or replace function public.set_currency_code()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.currency_code is null then
    if (to_jsonb(new)->>'currency') is not null
       and upper((to_jsonb(new)->>'currency')) in ('PHP','USD','EUR') then
      new.currency_code := upper((to_jsonb(new)->>'currency'));
    else
      select coalesce(r.default_currency, 'PHP')
        into new.currency_code
      from public.resorts r
      where r.id = new.resort_id;
      if new.currency_code is null then
        new.currency_code := 'PHP';
      end if;
    end if;
  end if;
  return new;
end;
$$;

do $$
declare
  money_tables text[] := array['employee_bonuses','expenses','guest_payment_submissions','orders','payroll_payments','resort_ops_bookings','resort_ops_expenses','resort_ops_incoming_payments','room_transactions','time_entries'];
  t text;
  r record;
begin
  foreach t in array money_tables loop
    execute format('alter table public.%I add column if not exists currency_code char(3)', t);

    if not exists (
      select 1 from pg_constraint
      where conrelid = ('public.' || t)::regclass
        and conname = t || '_currency_code_fkey'
    ) then
      execute format('alter table public.%I add constraint %I foreign key (currency_code) references public.currencies(code)', t, t || '_currency_code_fkey');
    end if;

    execute format('create index if not exists %I on public.%I(currency_code)', 'idx_' || t || '_currency_code', t);

    execute format('drop trigger if exists %I on public.%I', t || '_set_currency_code', t);
    execute format('create trigger %I before insert or update on public.%I for each row execute function public.set_currency_code()', t || '_set_currency_code', t);

    for r in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', r.policyname, t);
    end loop;

    execute format('create policy tenant_select_%I on public.%I for select to authenticated using (resort_id = public.current_resort_id())', left(t, 40), t);
    execute format('create policy tenant_insert_%I on public.%I for insert to authenticated with check (resort_id = public.current_resort_id())', left(t, 40), t);
    execute format('create policy tenant_update_%I on public.%I for update to authenticated using (resort_id = public.current_resort_id()) with check (resort_id = public.current_resort_id())', left(t, 40), t);
    execute format('create policy tenant_delete_%I on public.%I for delete to authenticated using (resort_id = public.current_resort_id())', left(t, 40), t);

    if t in ('orders','guest_payment_submissions') then
      execute format('create policy anon_select_%I on public.%I for select to anon using (resort_id = public.current_resort_id())', left(t, 40), t);
      execute format('create policy anon_insert_%I on public.%I for insert to anon with check (resort_id = public.current_resort_id() and %s)', left(t, 40), t,
        case t when 'orders' then 'room_id is not null' else 'agreed_to_charges = true and amount > 0' end);
    end if;
  end loop;
end $$;

-- expenses.currency is the verified source for the existing demo rows; all are PHP.
update public.expenses
set currency_code = upper(currency)
where currency_code is null
  and upper(currency) in ('PHP','USD','EUR');

create or replace function public.sync_expenses_currency()
returns trigger
language plpgsql
as $$
begin
  if new.currency_code is not null then
    new.currency := new.currency_code;
  end if;
  return new;
end;
$$;

drop trigger if exists expenses_sync_currency on public.expenses;
create trigger expenses_sync_currency before insert or update on public.expenses
for each row execute function public.sync_expenses_currency();

update public.expenses
set currency = currency_code
where currency_code is not null
  and currency is distinct from currency_code;

commit;
