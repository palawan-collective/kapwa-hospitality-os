-- Stage 2: multi-resort tenancy and per-resort RLS.
-- Creates resorts/resort_members, backfills the current resort, adds resort_id to tenant tables,
-- and replaces policies with per-resort policies. Run on a clone/test DB first.

begin;

create table if not exists public.resorts (
  id uuid primary key,
  name text not null,
  slug text unique,
  timezone text not null default 'Asia/Manila',
  default_currency char(3) not null default 'PHP',
  status text not null default 'active' check (status in ('active','archived','draft')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.resort_members (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null,
  resort_id uuid not null references public.resorts(id) on delete cascade,
  role text not null default 'staff' check (role in ('admin','manager','staff','viewer')),
  status text not null default 'active' check (status in ('active','inactive')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (employee_id, resort_id)
);

create index if not exists resort_members_resort_id_idx on public.resort_members(resort_id);

insert into public.resorts (id, name, slug, timezone, default_currency, status)
values ('00000000-0000-4000-8000-000000000001', 'Isla Verde Resort', 'isla-verde', 'Asia/Manila', 'PHP', 'active')
on conflict (id) do update
  set name = excluded.name,
      status = 'active',
      updated_at = now();

insert into public.resort_members (employee_id, resort_id, role, status, active)
select e.id,
       '00000000-0000-4000-8000-000000000001',
       case when exists (
         select 1 from public.employee_permissions ep
         where ep.employee_id = e.id and ep.permission = 'admin'
       ) then 'admin' else 'staff' end,
       'active',
       true
from public.employees e
on conflict (employee_id, resort_id) do update
  set active = true,
      role = excluded.role,
      updated_at = now();

create or replace function public.current_resort_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
select case
  when auth.jwt()->>'role' = 'anon' then
    case when (select count(*) from public.resorts where status = 'active') = 1 then
      (select id from public.resorts where status = 'active' limit 1)
    else null end
  when auth.jwt()->>'resort_id' is not null
   and coalesce(auth.jwt()->>'employee_id','') <> '' then
    case when exists (
      select 1 from public.resort_members rm
      where rm.employee_id = (auth.jwt()->>'employee_id')::uuid
        and rm.resort_id = (auth.jwt()->>'resort_id')::uuid
        and rm.active
    ) then (auth.jwt()->>'resort_id')::uuid else null end
  when coalesce(auth.jwt()->>'employee_id','') <> ''
   and (select count(*) from public.resorts where status = 'active') = 1 then
    (select id from public.resorts where status = 'active' limit 1)
  else null
end;
$$;

create or replace function public.set_resort_id()
returns trigger
language plpgsql
as $$
begin
  if new.resort_id is null then
    new.resort_id := public.current_resort_id();
  end if;
  return new;
end;
$$;

do $$
declare
  tenant_tables text[] := array['audit_log','bill_disputes','billing_config','cleaning_package_items','cleaning_packages','devices','dining_reservations','employee_bonuses','employee_shifts','employee_tasks','expense_history','expenses','guest_documents','guest_faq_memory','guest_notes','guest_payment_settings','guest_payment_submissions','guest_requests','guest_reviews','guest_tours','guest_vibe_records','housekeeping_checklists','housekeeping_orders','ingredients','interventions','inventory_logs','invoice_settings','it_notes','menu_categories','menu_items','ops_cases','order_types','orders','payment_methods','payroll_payments','payroll_settings','recipe_ingredients','rental_rates','request_categories','resort_ops_assets','resort_ops_bookings','resort_ops_expenses','resort_ops_guests','resort_ops_incoming_payments','resort_ops_tasks','resort_ops_units','resort_profile','resort_tables','review_settings','room_transactions','room_types','settings','tabs','task_comments','time_entries','tour_bookings','tours_config','transport_rates','units','vibe_updates','webhook_events','weekly_schedules'];
  guest_select_tables text[] := array['resort_ops_guests','resort_profile','resort_ops_bookings','guest_reviews','guest_payment_submissions','resort_ops_units','orders','guest_requests','menu_items','room_types','settings','order_types','resort_tables','guest_faq_memory','units'];
  guest_insert_tables text[] := array['guest_requests','guest_reviews','guest_payment_submissions','orders'];
  t text;
  resort_id uuid := '00000000-0000-4000-8000-000000000001';
  r record;
  insert_check text;
begin
  foreach t in array tenant_tables loop
    execute format('alter table public.%I add column if not exists resort_id uuid', t);
    execute format('update public.%I set resort_id = %L where resort_id is null', t, resort_id);
    execute format('alter table public.%I alter column resort_id set not null', t);
    execute format('alter table public.%I enable row level security', t);

    if not exists (
      select 1 from pg_constraint
      where conrelid = ('public.' || t)::regclass
        and conname = t || '_resort_id_fkey'
    ) then
      execute format('alter table public.%I add constraint %I foreign key (resort_id) references public.resorts(id) on delete restrict', t, t || '_resort_id_fkey');
    end if;

    execute format('create index if not exists %I on public.%I(resort_id)', 'idx_' || t || '_resort_id', t);

    execute format('drop trigger if exists %I on public.%I', t || '_set_resort_id', t);
    execute format('create trigger %I before insert or update on public.%I for each row execute function public.set_resort_id()', t || '_set_resort_id', t);

    for r in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', r.policyname, t);
    end loop;

    execute format('create policy tenant_select_%I on public.%I for select to authenticated using (resort_id = public.current_resort_id())', left(t, 40), t);
    execute format('create policy tenant_insert_%I on public.%I for insert to authenticated with check (resort_id = public.current_resort_id())', left(t, 40), t);
    execute format('create policy tenant_update_%I on public.%I for update to authenticated using (resort_id = public.current_resort_id()) with check (resort_id = public.current_resort_id())', left(t, 40), t);
    execute format('create policy tenant_delete_%I on public.%I for delete to authenticated using (resort_id = public.current_resort_id())', left(t, 40), t);

    if t in ('settings','resort_profile','billing_config','invoice_settings','payroll_settings') then
      execute format('drop policy if exists tenant_insert_%I on public.%I', left(t, 40), t);
      execute format('drop policy if exists tenant_update_%I on public.%I', left(t, 40), t);
      execute format('drop policy if exists tenant_delete_%I on public.%I', left(t, 40), t);
      execute format('create policy tenant_insert_%I on public.%I for insert to authenticated with check (is_admin())', left(t, 40), t);
      execute format('create policy tenant_update_%I on public.%I for update to authenticated using (resort_id = public.current_resort_id() and is_admin()) with check (is_admin())', left(t, 40), t);
      execute format('create policy tenant_delete_%I on public.%I for delete to authenticated using (resort_id = public.current_resort_id() and is_admin())', left(t, 40), t);
    end if;

    if t = any(guest_select_tables) then
      execute format('create policy anon_select_%I on public.%I for select to anon using (resort_id = public.current_resort_id())', left(t, 40), t);
    end if;

    if t = any(guest_insert_tables) then
      insert_check := case t
        when 'orders' then 'room_id is not null'
        when 'guest_requests' then 'booking_id is not null'
        when 'guest_reviews' then 'booking_id is not null'
        when 'guest_payment_submissions' then 'agreed_to_charges = true and amount > 0'
        else 'true'
      end;
      execute format('create policy anon_insert_%I on public.%I for insert to anon with check (resort_id = public.current_resort_id() and %s)', left(t, 40), t, insert_check);
    end if;
  end loop;
end $$;

alter table public.resorts enable row level security;
alter table public.resort_members enable row level security;

drop policy if exists resorts_staff_read on public.resorts;
drop policy if exists resorts_admin_all on public.resorts;
drop policy if exists resort_members_self_read on public.resort_members;
drop policy if exists resort_members_admin_all on public.resort_members;

create policy resorts_staff_read on public.resorts
  for select to authenticated
  using (
    status = 'active'
    and exists (
      select 1 from public.resort_members rm
      where rm.resort_id = resorts.id
        and rm.employee_id = (auth.jwt()->>'employee_id')::uuid
        and rm.active
    )
  );

create policy resorts_admin_all on public.resorts
  for all to authenticated
  using (is_admin())
  with check (is_admin());

create policy resort_members_self_read on public.resort_members
  for select to authenticated
  using (
    employee_id = (auth.jwt()->>'employee_id')::uuid
    or is_admin()
  );

create policy resort_members_admin_all on public.resort_members
  for all to authenticated
  using (is_admin())
  with check (is_admin());

commit;
