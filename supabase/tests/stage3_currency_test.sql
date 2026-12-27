-- Stage 3 currency acceptance tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

-- Setup: seed check and baseline
do $$
declare n int;
begin
  select count(*) into n from public.currencies where code in ('PHP','USD','EUR');
  if n <> 3 then raise exception 'FAIL currencies not seeded (%)', n; end if;
  select count(*) into n from public.expenses where currency_code is null;
  if n <> 0 then raise exception 'FAIL existing expenses have null currency_code (%)', n; end if;
  select count(*) into n from public.expenses where currency_code <> 'PHP';
  if n <> 0 then raise exception 'FAIL existing expenses not PHP (%)', n; end if;
  raise notice 'PASS currencies seeded and existing expenses explicitly PHP';
end $$;

-- Maria R1: explicit USD, default PHP when omitted, invalid code rejected
begin;
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare v char(3);
begin
  insert into public.expenses (status, vendor, amount, currency_code)
  values ('pending','STAGE3-USD',12.34,'USD');
  select currency_code into v from public.expenses where vendor = 'STAGE3-USD';
  if v <> 'USD' then raise exception 'FAIL explicit currency not kept (%)', v; end if;

  insert into public.expenses (status, vendor, amount)
  values ('pending','STAGE3-DEFAULT',5.00);
  select currency_code into v from public.expenses where vendor = 'STAGE3-DEFAULT';
  if v <> 'PHP' then raise exception 'FAIL trigger default not PHP (%)', v; end if;

  insert into public.expenses (status, vendor, amount, currency)
  values ('pending','STAGE3-LEGACY',7.00,'USD');
  select currency_code into v from public.expenses where vendor = 'STAGE3-LEGACY';
  if v <> 'USD' then raise exception 'FAIL legacy currency not preserved (%)', v; end if;

  begin
    insert into public.expenses (status, vendor, amount, currency_code)
    values ('pending','STAGE3-BAD',1.00,'GBP');
    raise exception 'FAIL invalid currency accepted';
  exception when foreign_key_violation then
    raise notice 'PASS invalid currency rejected';
  end;

  raise notice 'PASS explicit USD kept and omitted currency defaults PHP';
end $$;

-- Exchange rates: valid insert, duplicate date rejected, non-positive rejected
begin;
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare n int;
begin
  insert into public.exchange_rates (base_currency, quote_currency, rate, rate_date, source)
  values ('USD','PHP',56.5000000000,'2026-12-27','test');
  select count(*) into n from public.exchange_rates where base_currency='USD' and quote_currency='PHP' and rate_date='2026-12-27';
  if n <> 1 then raise exception 'FAIL rate insert (%)', n; end if;

  begin
    insert into public.exchange_rates (base_currency, quote_currency, rate, rate_date, source)
    values ('USD','PHP',57.0000000000,'2026-12-27','test');
    raise exception 'FAIL duplicate rate date accepted';
  exception when unique_violation then
    raise notice 'PASS duplicate rate date rejected';
  end;

  begin
    insert into public.exchange_rates (base_currency, quote_currency, rate, rate_date, source)
    values ('USD','PHP',0,'2026-12-28','test');
    raise exception 'FAIL zero rate accepted';
  exception when check_violation then
    raise notice 'PASS non-positive rate rejected';
  end;

  raise notice 'PASS exchange rate insert and validation';
end $$;

rollback;
