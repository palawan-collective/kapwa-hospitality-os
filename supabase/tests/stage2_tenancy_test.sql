-- Stage 2 tenancy acceptance tests (isolated test DB; all writes rolled back)
\set ON_ERROR_STOP on

begin;

-- Setup: second active resort, memberships, and one row per resort.
insert into public.resorts (id, name, slug, timezone, default_currency, status)
values ('00000000-0000-4000-8000-000000000002', 'Stage Two Resort', 'stage-two', 'Asia/Manila', 'PHP', 'active')
on conflict (id) do update set status = 'active';

insert into public.resort_members (employee_id, resort_id, role, status, active)
values
  ('00000000-0000-4000-8000-000000000080', '00000000-0000-4000-8000-000000000002', 'admin', 'active', true),
  ('00000000-0000-4000-8000-000000000081', '00000000-0000-4000-8000-000000000002', 'staff', 'active', true)
on conflict (employee_id, resort_id) do update set active = true, role = excluded.role;

delete from public.expenses where vendor in ('STAGE2-R1','STAGE2-R2','STAGE2-TRIGGER');
delete from public.orders where guest_name in ('STAGE2 R2','STAGE2 TRIGGER');

insert into public.expenses (status, vendor, amount, resort_id)
values ('pending','STAGE2-R1',10.00,'00000000-0000-4000-8000-000000000001'),
       ('pending','STAGE2-R2',20.00,'00000000-0000-4000-8000-000000000002');

insert into public.orders (order_type, items, total, guest_name, room_id, staff_name, tax_details, resort_id)
values ('WalkIn','[]',0,'STAGE2 R2','00000000-0000-4000-8000-000000000040','Staff','{}'::jsonb,
        '00000000-0000-4000-8000-000000000002');

grant usage on schema public to authenticated, anon;
grant all on all tables in schema public to authenticated;
grant usage on schema auth to authenticated, anon;
grant select on public.settings to anon;
grant insert, update, delete on public.expenses to anon;
grant select on public.resort_members to authenticated;

-- Maria, resort 1
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare n int;
begin
  select count(*) into n from public.expenses where vendor = 'STAGE2-R1';
  if n <> 1 then raise exception 'FAIL R1 Maria cannot see R1 expense row (% )', n; end if;
  select count(*) into n from public.expenses where vendor = 'STAGE2-R2';
  if n <> 0 then raise exception 'FAIL R1 Maria can see R2 expense rows (%)', n; end if;
  raise notice 'PASS Maria R1 sees R1 only';
end $$;

do $$
declare n int;
begin
  update public.expenses set amount = amount where vendor = 'STAGE2-R2';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL Maria R1 updated R2 rows (%)', n; end if;
  raise notice 'PASS Maria R1 cannot update R2 rows';
end $$;

do $$
begin
  insert into public.expenses (status, vendor, amount, resort_id)
  values ('pending','STAGE2-WRONG',1,'00000000-0000-4000-8000-000000000002');
  raise exception 'FAIL Maria R1 could insert an R2 row';
exception when insufficient_privilege then
  raise notice 'PASS Maria R1 cannot insert an R2 row';
end $$;

do $$
DECLARE n int;
  v uuid;
BEGIN
  INSERT INTO public.expenses (status, vendor, amount)
  VALUES ('pending','STAGE2-TRIGGER',30.00);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL trigger insert failed (% rows)', n; END IF;
  select resort_id into v from public.expenses where vendor = 'STAGE2-TRIGGER';
  if v <> '00000000-0000-4000-8000-000000000001'::uuid then
    RAISE EXCEPTION 'FAIL trigger set wrong resort %', v;
  end if;
  RAISE NOTICE 'PASS trigger stamps R1 on insert without resort_id';
END $$;

-- Maria, resort 2
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000002"}';

do $$
declare n int;
begin
  select count(*) into n from public.expenses where vendor = 'STAGE2-R2';
  if n <> 1 then raise exception 'FAIL R2 Maria cannot see R2 expense row (%)', n; end if;
  select count(*) into n from public.expenses where vendor = 'STAGE2-R1';
  if n <> 0 then raise exception 'FAIL R2 Maria can see R1 rows (%)', n; end if;
  raise notice 'PASS Maria R2 sees R2 only';
end $$;

do $$
declare n int;
begin
  update public.expenses set amount = amount where vendor = 'STAGE2-R1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL Maria R2 updated R1 rows (%)', n; end if;
  raise notice 'PASS Maria R2 cannot update R1 rows';
end $$;

-- Jose, resort 2: non-admin, still scoped
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000081","permissions":["rooms","guest"],"is_admin":false,"resort_id":"00000000-0000-4000-8000-000000000002"}';

do $$
declare n int;
begin
  select count(*) into n from public.expenses where vendor = 'STAGE2-R2';
  if n <> 1 then raise exception 'FAIL Jose R2 cannot see R2 expense row (%)', n; end if;
  select count(*) into n from public.expenses where vendor = 'STAGE2-R1';
  if n <> 0 then raise exception 'FAIL Jose R2 can see R1 rows (%)', n; end if;
  raise notice 'PASS Jose R2 is scoped to R2';
end $$;

-- Anonymous with two active resorts has no fallback and no tenant context
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';

do $$
declare n int;
begin
  select count(*) into n from public.settings;
  if n <> 0 then raise exception 'FAIL anon with multi-resort could read settings (%)', n; end if;
  raise notice 'PASS anon multi-resort cannot read tenant settings';
end $$;

do $$
begin
  insert into public.expenses (status, vendor, amount)
  values ('pending','ANON-RESORT',1);
  raise exception 'FAIL anon could insert a tenant expense';
exception when insufficient_privilege then
  raise notice 'PASS anon multi-resort cannot insert tenant expense';
end $$;


-- Single-resort compatibility: old token without resort_id still resolves to the only resort.
reset role;
delete from public.expenses where vendor like 'STAGE2%';
delete from public.orders where guest_name like 'STAGE2%';
delete from public.resort_members where resort_id = '00000000-0000-4000-8000-000000000002';
delete from public.resorts where id = '00000000-0000-4000-8000-000000000002';

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true}';

do $$
declare n int;
begin
  select count(*) into n from public.expenses where resort_id = '00000000-0000-4000-8000-000000000001';
  if n < 1 then raise exception 'FAIL old token without resort_id cannot resolve single resort (%)', n; end if;
  raise notice 'PASS old token without resort_id falls back to the only resort';
end $$;

rollback;
