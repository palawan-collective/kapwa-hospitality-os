-- Stage 11 — shared operating core: workflows, events, agent runs/actions, approvals.
-- Isla Verde demo only. No production/customer data.

begin;

-- ---------------------------------------------------------------------------
-- Canonical workflow records
-- ---------------------------------------------------------------------------

create table if not exists public.workflow_instances (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  workflow_type text not null check (workflow_type in ('room_service','checkout')),
  status text not null default 'queued'
    check (status in ('queued','running','waiting','completed','failed','cancelled')),
  source_type text not null,
  source_id uuid not null,
  idempotency_key text not null check (length(btrim(idempotency_key)) > 0),
  requested_by text,
  payload jsonb not null default '{}'::jsonb,
  current_step text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (resort_id, idempotency_key)
);

create table if not exists public.workflow_steps (
  id uuid primary key default gen_random_uuid(),
  workflow_id uuid not null references public.workflow_instances(id) on delete cascade,
  step_key text not null,
  status text not null default 'pending'
    check (status in ('pending','running','completed','skipped','failed')),
  attempt integer not null default 0,
  input jsonb not null default '{}'::jsonb,
  output jsonb,
  error text,
  started_at timestamptz,
  completed_at timestamptz,
  unique (workflow_id, step_key)
);

create table if not exists public.operational_events (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  event_type text not null,
  aggregate_type text not null,
  aggregate_id uuid not null,
  payload jsonb not null default '{}'::jsonb,
  idempotency_key text not null check (length(btrim(idempotency_key)) > 0),
  status text not null default 'pending'
    check (status in ('pending','processing','processed','failed')),
  attempts integer not null default 0,
  last_error text,
  occurred_at timestamptz not null default now(),
  processed_at timestamptz,
  unique (resort_id, idempotency_key)
);

create index if not exists operational_events_pending_idx
  on public.operational_events (resort_id, status, occurred_at);
create index if not exists workflow_instances_source_idx
  on public.workflow_instances (resort_id, source_type, source_id);

-- ---------------------------------------------------------------------------
-- Agent run/action history
-- ---------------------------------------------------------------------------

create table if not exists public.agent_runs (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  agent_name text not null,
  trigger_type text not null default 'manual',
  status text not null default 'queued'
    check (status in ('queued','running','completed','failed','waiting_approval')),
  idempotency_key text,
  input jsonb not null default '{}'::jsonb,
  output jsonb,
  error text,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  unique (resort_id, idempotency_key)
);

create table if not exists public.agent_actions (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null references public.agent_runs(id) on delete cascade,
  action_no integer not null,
  tool_name text not null,
  action_type text not null,
  target_type text,
  target_id uuid,
  status text not null default 'planned'
    check (status in ('planned','approved','rejected','executed','failed')),
  approval_id uuid,
  payload jsonb not null default '{}'::jsonb,
  result jsonb,
  error text,
  created_at timestamptz not null default now(),
  unique (run_id, action_no)
);

-- Extend the existing approval table with workflow/agent provenance.
alter table public.approval_requests
  add column if not exists workflow_id uuid references public.workflow_instances(id) on delete set null;
alter table public.approval_requests
  add column if not exists agent_name text;
alter table public.approval_requests
  add column if not exists request_type text;
alter table public.approval_requests
  add column if not exists idempotency_key text;

create unique index if not exists approval_requests_idempotency_idx
  on public.approval_requests (resort_id, idempotency_key)
  where idempotency_key is not null;

-- ---------------------------------------------------------------------------
-- Link operational records to workflows and idempotency keys
-- ---------------------------------------------------------------------------

alter table public.orders
  add column if not exists source_request_id uuid references public.guest_requests(id) on delete set null;
alter table public.orders
  add column if not exists workflow_id uuid references public.workflow_instances(id) on delete set null;
alter table public.orders
  add column if not exists idempotency_key text;

create unique index if not exists orders_idempotency_idx
  on public.orders (resort_id, idempotency_key)
  where idempotency_key is not null and resort_id is not null;

alter table public.guest_requests
  add column if not exists order_id uuid references public.orders(id) on delete set null;
alter table public.guest_requests
  add column if not exists workflow_id uuid references public.workflow_instances(id) on delete set null;

alter table public.housekeeping_orders
  add column if not exists booking_id uuid references public.resort_ops_bookings(id) on delete set null;
alter table public.housekeeping_orders
  add column if not exists workflow_id uuid references public.workflow_instances(id) on delete set null;
alter table public.housekeeping_orders
  add column if not exists idempotency_key text;
alter table public.housekeeping_orders
  add column if not exists inspection_required boolean not null default true;

create unique index if not exists housekeeping_orders_idempotency_idx
  on public.housekeeping_orders (resort_id, idempotency_key)
  where idempotency_key is not null and resort_id is not null;

-- ---------------------------------------------------------------------------
-- RLS + grants for the operating-core tables
-- ---------------------------------------------------------------------------

do $$
declare
  t text;
  v_policy text;
begin
  foreach t in array array[
    'workflow_instances','workflow_steps','operational_events','agent_runs','agent_actions'
  ] loop
    execute format('alter table public.%I enable row level security', t);

    if t in ('workflow_steps','agent_actions') then
      if t = 'workflow_steps' then
        v_policy := 'exists (select 1 from public.workflow_instances w where w.id = workflow_id and w.resort_id = public.current_resort_id())';
      else
        v_policy := 'exists (select 1 from public.agent_runs r where r.id = run_id and r.resort_id = public.current_resort_id())';
      end if;

      execute format('drop policy if exists %I_select on public.%I', t || '_select', t);
      execute format('drop policy if exists %I_write on public.%I', t || '_write', t);
      execute format(
        'create policy %I_select on public.%I for select to authenticated using (%s)',
        t || '_select', t, v_policy
      );
      execute format(
        'create policy %I_write on public.%I for all to authenticated using (%s) with check (%s)',
        t || '_write', t, v_policy, v_policy
      );
    else
      execute format('drop policy if exists %I_select on public.%I', t || '_select', t);
      execute format('drop policy if exists %I_write on public.%I', t || '_write', t);
      execute format(
        'create policy %I_select on public.%I for select to authenticated using (resort_id = public.current_resort_id())',
        t || '_select', t
      );
      execute format(
        'create policy %I_write on public.%I for all to authenticated using (resort_id = public.current_resort_id()) with check (resort_id = public.current_resort_id())',
        t || '_write', t
      );
    end if;

    execute format('grant select, insert, update on public.%I to authenticated', t);
  end loop;
end $$;

grant select on public.approval_requests to authenticated;

-- ---------------------------------------------------------------------------
-- Journal mappings for operational events
-- ---------------------------------------------------------------------------

insert into public.journal_mappings (resort_id, event_type, debit_account_code, credit_account_code, amount, active)
select r.id, 'order.closed', '1200', '4100', 1, true
from public.resorts r
on conflict (resort_id, event_type) do update
  set debit_account_code = excluded.debit_account_code,
      credit_account_code = excluded.credit_account_code,
      active = true;

insert into public.journal_mappings (resort_id, event_type, debit_account_code, credit_account_code, amount, active)
select r.id, 'payment.received', '1000', '1200', 1, true
from public.resorts r
on conflict (resort_id, event_type) do update
  set debit_account_code = excluded.debit_account_code,
      credit_account_code = excluded.credit_account_code,
      active = true;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.kapwa_normalize_items(p_items jsonb)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'name', coalesce(item->>'name', 'Item'),
        'quantity', coalesce((item->>'quantity')::numeric, 1),
        'price', coalesce((item->>'price')::numeric, 0)
      )
    ) filter (where item is not null),
    '[]'::jsonb
  )
  from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) as item;
$$;

create or replace function public.kapwa_items_total(p_items jsonb)
returns numeric
language sql
immutable
set search_path = public
as $$
  select coalesce(sum((i->>'quantity')::numeric * (i->>'price')::numeric), 0)
  from jsonb_array_elements(public.kapwa_normalize_items(p_items)) as i;
$$;

-- ---------------------------------------------------------------------------
-- Room-service workflow
-- ---------------------------------------------------------------------------

create or replace function public.room_service_request(
  p_resort uuid,
  p_booking_id uuid,
  p_room_id uuid,
  p_items jsonb,
  p_requested_by text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_resort public.resorts%rowtype;
  v_request uuid;
  v_order uuid;
  v_workflow uuid;
  v_total numeric;
  v_currency text;
  v_run uuid;
  v_step uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  select * into v_resort from public.resorts where id = p_resort;
  if not found then raise exception 'Unknown resort'; end if;

  select id into v_workflow
  from public.workflow_instances
  where resort_id = p_resort and idempotency_key = p_idempotency_key;

  if found then
    return jsonb_build_object(
      'workflow_id', v_workflow,
      'status', (select status from public.workflow_instances where id = v_workflow),
      'idempotent_replay', true
    );
  end if;

  select id into v_request
  from public.guest_requests
  where booking_id = p_booking_id
    and room_id = p_room_id
    and request_type = 'Room service'
    and status in ('pending','confirmed','in_progress')
  order by created_at desc
  limit 1;

  if not found then
    insert into public.guest_requests (
      booking_id, room_id, guest_name, request_type, details, status, resort_id
    ) values (
      p_booking_id,
      p_room_id,
      (select g.full_name
       from public.resort_ops_guests g
       join public.resort_ops_bookings b on b.guest_id = g.id
       where b.id = p_booking_id),
      'Room service',
      'Guest room-service request',
      'in_progress',
      p_resort
    ) returning id into v_request;
  end if;

  v_total := public.kapwa_items_total(p_items);
  if v_total <= 0 then
    raise exception 'Room-service order total must be greater than zero';
  end if;

  v_currency := coalesce(v_resort.default_currency, 'PHP');

  insert into public.workflow_instances (
    resort_id, workflow_type, status, source_type, source_id,
    idempotency_key, requested_by, payload, current_step
  ) values (
    p_resort, 'room_service', 'running', 'guest_request', v_request,
    p_idempotency_key, p_requested_by,
    jsonb_build_object('booking_id', p_booking_id, 'room_id', p_room_id, 'items', public.kapwa_normalize_items(p_items)),
    'create_order'
  ) returning id into v_workflow;

  insert into public.workflow_steps (workflow_id, step_key, status, input, output)
  values (v_workflow, 'create_order', 'completed',
          jsonb_build_object('booking_id', p_booking_id, 'room_id', p_room_id),
          jsonb_build_object('total', v_total, 'currency', v_currency))
  returning id into v_step;

  insert into public.orders (
    order_type, location_detail, items, total, payment_type, status,
    kitchen_status, bar_status, guest_name, room_id, resort_id,
    currency_code, source_request_id, workflow_id, idempotency_key
  ) values (
    'room_service',
    'Guest room',
    public.kapwa_normalize_items(p_items),
    v_total,
    'Cash',
    'pending',
    'pending',
    'not_applicable',
    (select g.full_name
       from public.resort_ops_guests g
       join public.resort_ops_bookings b on b.guest_id = g.id
       where b.id = p_booking_id),
    p_room_id,
    p_resort,
    v_currency,
    v_request,
    v_workflow,
    p_idempotency_key
  ) returning id into v_order;

  update public.guest_requests
  set order_id = v_order, workflow_id = v_workflow, status = 'in_progress'
  where id = v_request;

  insert into public.operational_events (
    resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
  ) values (
    p_resort, 'order.created', 'order', v_order,
    jsonb_build_object(
      'order_id', v_order, 'workflow_id', v_workflow,
      'request_id', v_request, 'total', v_total, 'currency', v_currency,
      'items', public.kapwa_normalize_items(p_items)
    ),
    p_idempotency_key || ':order-created'
  );

  insert into public.agent_runs (
    resort_id, agent_name, trigger_type, status, idempotency_key, input, output
  ) values (
    p_resort, 'reception', 'manual', 'completed', p_idempotency_key || ':run',
    jsonb_build_object('booking_id', p_booking_id, 'room_id', p_room_id, 'items', p_items),
    jsonb_build_object('workflow_id', v_workflow, 'order_id', v_order, 'total', v_total)
  ) returning id into v_run;

  insert into public.agent_actions (
    run_id, action_no, tool_name, action_type, target_type, target_id, status, payload, result
  ) values (
    v_run, 1, 'create_room_service_order', 'create', 'order', v_order, 'executed',
    jsonb_build_object('request_id', v_request, 'total', v_total),
    jsonb_build_object('order_id', v_order, 'workflow_id', v_workflow)
  );

  update public.workflow_instances
  set status = 'running', current_step = 'awaiting_kitchen', updated_at = now()
  where id = v_workflow;

  return jsonb_build_object(
    'workflow_id', v_workflow,
    'order_id', v_order,
    'request_id', v_request,
    'status', 'pending',
    'total', v_total,
    'currency', v_currency,
    'idempotent_replay', false
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Service-order status / payment / journal event
-- ---------------------------------------------------------------------------

create or replace function public.update_service_order(
  p_order uuid,
  p_status text,
  p_kitchen_status text default null,
  p_payment_method text default null,
  p_payment_amount numeric default null,
  p_actor text default 'Staff',
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_workflow uuid;
  v_run uuid;
  v_payment uuid;
  v_amount numeric;
  v_event_key text;
begin
  if p_idempotency_key is not null and btrim(p_idempotency_key) <> '' then
    -- no-op; replay is decided after the order is locked
  end if;

  select * into v_order from public.orders where id = p_order for update;
  if not found then raise exception 'Order not found'; end if;

  if v_order.status in ('paid','closed') and p_idempotency_key is not null and btrim(p_idempotency_key) <> '' then
    select id into v_event_key
    from public.operational_events
    where aggregate_id = v_order.id
      and idempotency_key like p_idempotency_key || '%'
    limit 1;
    if found then
      return jsonb_build_object(
        'order_id', v_order.id,
        'status', v_order.status,
        'kitchen_status', v_order.kitchen_status,
        'idempotent_replay', true
      );
    end if;
    raise exception 'Paid/closed orders are immutable; use an approved reversal';
  end if;

  if v_order.status in ('paid','closed') and p_status not in ('paid','closed') then
    raise exception 'Paid/closed orders are immutable; use an approved reversal';
  end if;

  if p_status not in ('pending','preparing','served','paid','closed') then
    raise exception 'Invalid order status %', p_status;
  end if;

  update public.orders
  set
    status = p_status,
    kitchen_status = coalesce(p_kitchen_status, v_order.kitchen_status),
    closed_at = case when p_status in ('paid','closed') then coalesce(v_order.closed_at, now()) else null end,
    updated_at = now()
  where id = p_order
  returning * into v_order;

  v_workflow := v_order.workflow_id;

  if p_status in ('paid','closed') then
    v_amount := coalesce(p_payment_amount, v_order.total);

    if v_amount > 0 then
      insert into public.payments (
        resort_id, order_id, amount, currency_code, method, status, reference
      ) values (
        v_order.resort_id, v_order.id, v_amount, v_order.currency_code,
        coalesce(p_payment_method, 'Cash'), 'posted', p_idempotency_key
      ) returning id into v_payment;
    end if;

    insert into public.operational_events (
      resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
    ) values (
      v_order.resort_id, 'order.closed', 'order', v_order.id,
      jsonb_build_object(
        'order_id', v_order.id,
        'workflow_id', v_workflow,
        'total', v_order.total,
        'amount', v_amount,
        'paid_amount', v_amount,
        'currency', v_order.currency_code,
        'payment_id', v_payment,
        'payment_method', p_payment_method
      ),
      coalesce(p_idempotency_key, v_order.id::text || ':closed') || ':order-closed'
    );

    if v_payment is not null then
      insert into public.operational_events (
        resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
      ) values (
        v_order.resort_id, 'payment.received', 'payment', v_payment,
        jsonb_build_object(
          'payment_id', v_payment,
          'order_id', v_order.id,
          'amount', v_amount,
          'currency', v_order.currency_code,
          'method', p_payment_method
        ),
        coalesce(p_idempotency_key, v_order.id::text || ':payment') || ':payment'
      );
    end if;
  elsif p_status = 'served' or coalesce(p_kitchen_status, '') = 'served' then
    insert into public.operational_events (
      resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
    ) values (
      v_order.resort_id, 'order.served', 'order', v_order.id,
      jsonb_build_object('order_id', v_order.id, 'workflow_id', v_workflow),
      coalesce(p_idempotency_key, v_order.id::text || ':served') || ':served'
    );
  end if;

  if v_workflow is not null then
    update public.workflow_instances
    set
      status = case when p_status in ('paid','closed') then 'completed' else status end,
      current_step = case when p_status in ('paid','closed') then null else 'awaiting_kitchen' end,
      completed_at = case when p_status in ('paid','closed') then now() else completed_at end,
      updated_at = now()
    where id = v_workflow;

    update public.workflow_steps
    set status = 'completed', completed_at = now(), output = coalesce(output, '{}'::jsonb) || jsonb_build_object('order_status', p_status)
    where workflow_id = v_workflow and step_key = 'create_order';
  end if;

  insert into public.agent_runs (
    resort_id, agent_name, trigger_type, status, idempotency_key, input, output
  ) values (
    v_order.resort_id, 'restaurant', 'manual', 'completed',
    coalesce(p_idempotency_key, v_order.id::text || ':run'),
    jsonb_build_object('order_id', p_order, 'status', p_status),
    jsonb_build_object('workflow_id', v_workflow, 'payment_id', v_payment)
  ) returning id into v_run;

  insert into public.agent_actions (
    run_id, action_no, tool_name, action_type, target_type, target_id, status, payload, result
  ) values (
    v_run, 1, 'update_service_order', 'update', 'order', p_order, 'executed',
    jsonb_build_object('status', p_status, 'payment_amount', p_payment_amount),
    jsonb_build_object('order_status', p_status, 'payment_id', v_payment)
  );

  perform public.process_operational_events(v_order.resort_id, 10);

  return jsonb_build_object(
    'order_id', p_order,
    'workflow_id', v_workflow,
    'status', p_status,
    'payment_id', v_payment,
    'idempotent_replay', false
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Checkout workflow
-- ---------------------------------------------------------------------------

create or replace function public.checkout_workflow_start(
  p_resort uuid,
  p_booking_id uuid,
  p_unit_id uuid,
  p_housekeeper_id text,
  p_idempotency_key text,
  p_notes text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_booking public.resort_ops_bookings%rowtype;
  v_unit public.units%rowtype;
  v_hk public.housekeeping_orders%rowtype;
  v_workflow uuid;
  v_run uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  select * into v_booking from public.resort_ops_bookings where id = p_booking_id and resort_id = p_resort;
  if not found then raise exception 'Booking not found'; end if;

  select * into v_unit from public.units where id = p_unit_id and resort_id = p_resort;
  if not found then raise exception 'Unit not found'; end if;

  select id into v_workflow
  from public.workflow_instances
  where resort_id = p_resort and idempotency_key = p_idempotency_key;

  if found then
    return jsonb_build_object(
      'workflow_id', v_workflow,
      'status', (select status from public.workflow_instances where id = v_workflow),
      'idempotent_replay', true
    );
  end if;

  select * into v_hk
  from public.housekeeping_orders
  where resort_id = p_resort
    and unit_name = v_unit.unit_name
    and booking_id = p_booking_id
    and status not in ('completed','inspection_cleared')
  order by created_at desc
  limit 1;

  if not found then
    insert into public.workflow_instances (
      resort_id, workflow_type, status, source_type, source_id,
      idempotency_key, requested_by, payload, current_step
    ) values (
      p_resort, 'checkout', 'running', 'booking', p_booking_id,
      p_idempotency_key, 'Reception',
      jsonb_build_object('booking_id', p_booking_id, 'unit_id', p_unit_id, 'notes', p_notes),
      'create_housekeeping_task'
    ) returning id into v_workflow;

    insert into public.housekeeping_orders (
      unit_name, room_type_id, status, assigned_to, resort_id,
      booking_id, workflow_id, idempotency_key, inspection_required
    ) values (
      v_unit.unit_name, v_unit.room_type_id, 'pending_inspection',
      nullif(p_housekeeper_id, '')::uuid, p_resort,
      p_booking_id, v_workflow, p_idempotency_key, true
    ) returning id into v_hk.id;

    insert into public.workflow_steps (workflow_id, step_key, status, input, output)
    values (v_workflow, 'create_housekeeping_task', 'completed',
            jsonb_build_object('booking_id', p_booking_id, 'unit_id', p_unit_id),
            jsonb_build_object('housekeeping_order_id', v_hk.id));

    insert into public.operational_events (
      resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
    ) values (
      p_resort, 'housekeeping.task.created', 'housekeeping_order', v_hk.id,
      jsonb_build_object(
        'housekeeping_order_id', v_hk.id,
        'booking_id', p_booking_id,
        'unit_name', v_unit.unit_name,
        'workflow_id', v_workflow
      ),
      p_idempotency_key || ':hk-created'
    );
  else
    -- Reuse the active task; do not create a second cleaning task.
    insert into public.workflow_instances (
      resort_id, workflow_type, status, source_type, source_id,
      idempotency_key, requested_by, payload, current_step
    ) values (
      p_resort, 'checkout', 'running', 'booking', p_booking_id,
      p_idempotency_key, 'Reception',
      jsonb_build_object('booking_id', p_booking_id, 'unit_id', p_unit_id, 'notes', p_notes, 'reused_housekeeping_order', v_hk.id),
      'reuse_housekeeping_task'
    ) returning id into v_workflow;

    update public.housekeeping_orders
    set workflow_id = v_workflow
    where id = v_hk.id;
  end if;

  update public.units
  set status = 'to_clean'
  where id = p_unit_id and resort_id = p_resort;

  insert into public.agent_runs (
    resort_id, agent_name, trigger_type, status, idempotency_key, input, output
  ) values (
    p_resort, 'reception', 'manual', 'completed', p_idempotency_key || ':run',
    jsonb_build_object('booking_id', p_booking_id, 'unit_id', p_unit_id),
    jsonb_build_object('workflow_id', v_workflow, 'housekeeping_order_id', v_hk.id)
  ) returning id into v_run;

  insert into public.agent_actions (
    run_id, action_no, tool_name, action_type, target_type, target_id, status, payload, result
  ) values (
    v_run, 1, 'start_checkout_workflow', 'create', 'housekeeping_order', v_hk.id, 'executed',
    jsonb_build_object('booking_id', p_booking_id, 'unit_id', p_unit_id),
    jsonb_build_object('workflow_id', v_workflow, 'housekeeping_order_id', v_hk.id)
  );

  update public.workflow_instances
  set status = 'running', current_step = 'awaiting_housekeeping', updated_at = now()
  where id = v_workflow;

  return jsonb_build_object(
    'workflow_id', v_workflow,
    'housekeeping_order_id', v_hk.id,
    'unit_id', p_unit_id,
    'status', 'pending_inspection',
    'idempotent_replay', false
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Housekeeping completion -> room ready
-- ---------------------------------------------------------------------------

create or replace function public.housekeeping_complete(
  p_housekeeping_order uuid,
  p_employee_id text,
  p_employee_name text,
  p_cleaning_notes text default null,
  p_supplies jsonb default '[]'::jsonb,
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_hk public.housekeeping_orders%rowtype;
  v_unit public.units%rowtype;
  v_workflow uuid;
  v_run uuid;
  v_status text;
begin
  if p_idempotency_key is not null and btrim(p_idempotency_key) <> '' then
    select id into v_workflow
    from public.workflow_instances
    where payload->>'housekeeping_order_id' = p_housekeeping_order::text
    limit 1;
    if found then
      return jsonb_build_object(
        'housekeeping_order_id', p_housekeeping_order,
        'status', (select status from public.housekeeping_orders where id = p_housekeeping_order),
        'idempotent_replay', true
      );
    end if;
  end if;

  select * into v_hk from public.housekeeping_orders where id = p_housekeeping_order for update;
  if not found then raise exception 'Housekeeping order not found'; end if;
  if v_hk.status = 'completed' then
    return jsonb_build_object(
      'housekeeping_order_id', v_hk.id,
      'status', v_hk.status,
      'idempotent_replay', true
    );
  end if;

  update public.housekeeping_orders
  set
    status = 'completed',
    cleaning_notes = coalesce(p_cleaning_notes, v_hk.cleaning_notes),
    supplies_used = coalesce(p_supplies, v_hk.supplies_used),
    cleaning_completed_at = now(),
    cleaning_by_name = p_employee_name,
    completed_by_name = p_employee_name
  where id = p_housekeeping_order
  returning * into v_hk;

  select * into v_unit from public.units
  where unit_name = v_hk.unit_name and resort_id = v_hk.resort_id
  limit 1;

  if v_unit.id is not null then
    -- Cleaning alone does not make a room available for the next guest.
    -- Only inspection clears it (inspect_housekeeping).
    update public.units set status = 'to_clean' where id = v_unit.id and status in ('ready','occupied');
    select status into v_status from public.units where id = v_unit.id;
  end if;

  insert into public.operational_events (
    resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
  ) values (
    v_hk.resort_id, 'housekeeping.completed', 'housekeeping_order', v_hk.id,
    jsonb_build_object(
      'housekeeping_order_id', v_hk.id,
      'unit_name', v_hk.unit_name,
      'booking_id', v_hk.booking_id,
      'workflow_id', v_hk.workflow_id,
      'employee_id', p_employee_id,
      'employee_name', p_employee_name,
      'cleaning_notes', p_cleaning_notes,
      'supplies', p_supplies
    ),
    coalesce(p_idempotency_key, v_hk.id::text || ':completed')
  );

  v_workflow := v_hk.workflow_id;
  if v_workflow is not null then
    update public.workflow_instances
    set status = 'completed', current_step = null, completed_at = now(), updated_at = now()
    where id = v_workflow;

    update public.workflow_steps
    set status = 'completed', completed_at = now(), output = coalesce(output, '{}'::jsonb) || jsonb_build_object('housekeeping_order_id', v_hk.id)
    where workflow_id = v_workflow and step_key = 'create_housekeeping_task';
  end if;

  insert into public.agent_runs (
    resort_id, agent_name, trigger_type, status, idempotency_key, input, output
  ) values (
    v_hk.resort_id, 'housekeeping', 'manual', 'completed',
    coalesce(p_idempotency_key, v_hk.id::text || ':run'),
    jsonb_build_object('housekeeping_order_id', p_housekeeping_order, 'employee_id', p_employee_id),
    jsonb_build_object('workflow_id', v_workflow, 'unit_ready', v_unit.id is not null)
  ) returning id into v_run;

  insert into public.agent_actions (
    run_id, action_no, tool_name, action_type, target_type, target_id, status, payload, result
  ) values (
    v_run, 1, 'complete_housekeeping', 'update', 'housekeeping_order', p_housekeeping_order, 'executed',
    jsonb_build_object('employee_id', p_employee_id, 'notes', p_cleaning_notes),
    jsonb_build_object('unit_ready', v_unit.id is not null, 'workflow_id', v_workflow)
  );

  perform public.process_operational_events(v_hk.resort_id, 10);

  return jsonb_build_object(
    'housekeeping_order_id', v_hk.id,
    'workflow_id', v_workflow,
    'unit_id', v_unit.id,
    'unit_status', coalesce(v_status, 'ready'),
    'idempotent_replay', false
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Housekeeping inspection -> room ready
-- ---------------------------------------------------------------------------

create or replace function public.inspect_housekeeping(
  p_housekeeping_order uuid,
  p_employee_id text,
  p_employee_name text,
  p_notes text default null,
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_hk public.housekeeping_orders%rowtype;
  v_unit public.units%rowtype;
  v_workflow uuid;
  v_run uuid;
  v_status text;
begin
  if p_idempotency_key is not null and btrim(p_idempotency_key) <> '' then
    select id into v_workflow
    from public.workflow_instances
    where payload->>'housekeeping_order_id' = p_housekeeping_order::text
    limit 1;
    if found then
      return jsonb_build_object(
        'housekeeping_order_id', p_housekeeping_order,
        'status', (select status from public.housekeeping_orders where id = p_housekeeping_order),
        'idempotent_replay', true
      );
    end if;
  end if;

  select * into v_hk from public.housekeeping_orders where id = p_housekeeping_order for update;
  if not found then raise exception 'Housekeeping order not found'; end if;
  if v_hk.status not in ('completed','inspection_cleared') then
    raise exception 'Room must be cleaned before inspection';
  end if;
  if v_hk.status = 'inspection_cleared' then
    return jsonb_build_object(
      'housekeeping_order_id', v_hk.id,
      'status', v_hk.status,
      'idempotent_replay', true
    );
  end if;

  update public.housekeeping_orders
  set
    status = 'inspection_cleared',
    inspection_completed_at = now(),
    inspection_by_name = p_employee_name
  where id = p_housekeeping_order
  returning * into v_hk;

  select * into v_unit from public.units
  where unit_name = v_hk.unit_name and resort_id = v_hk.resort_id
  limit 1;

  if v_unit.id is not null then
    update public.units set status = 'ready' where id = v_unit.id;
  end if;

  insert into public.operational_events (
    resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
  ) values (
    v_hk.resort_id, 'housekeeping.inspected', 'housekeeping_order', v_hk.id,
    jsonb_build_object(
      'housekeeping_order_id', v_hk.id,
      'unit_name', v_hk.unit_name,
      'booking_id', v_hk.booking_id,
      'workflow_id', v_hk.workflow_id,
      'employee_id', p_employee_id,
      'employee_name', p_employee_name,
      'notes', p_notes
    ),
    coalesce(p_idempotency_key, v_hk.id::text || ':inspected')
  );

  v_workflow := v_hk.workflow_id;
  if v_workflow is not null then
    update public.workflow_instances
    set status = 'completed', current_step = null, completed_at = now(), updated_at = now()
    where id = v_workflow;
    update public.workflow_steps
    set status = 'completed', completed_at = now(), output = coalesce(output, '{}'::jsonb) || jsonb_build_object('inspection_cleared', true)
    where workflow_id = v_workflow and step_key = 'create_housekeeping_task';
  end if;

  insert into public.agent_runs (
    resort_id, agent_name, trigger_type, status, idempotency_key, input, output
  ) values (
    v_hk.resort_id, 'housekeeping', 'manual', 'completed',
    coalesce(p_idempotency_key, v_hk.id::text || ':inspect-run'),
    jsonb_build_object('housekeeping_order_id', p_housekeeping_order, 'employee_id', p_employee_id),
    jsonb_build_object('unit_id', v_unit.id, 'unit_status', 'ready')
  ) returning id into v_run;

  insert into public.agent_actions (
    run_id, action_no, tool_name, action_type, target_type, target_id, status, payload, result
  ) values (
    v_run, 1, 'inspect_housekeeping', 'update', 'housekeeping_order', p_housekeeping_order, 'executed',
    jsonb_build_object('employee_id', p_employee_id, 'notes', p_notes),
    jsonb_build_object('unit_status', 'ready', 'workflow_id', v_hk.workflow_id)
  );

  perform public.process_operational_events(v_hk.resort_id, 10);

  return jsonb_build_object(
    'housekeeping_order_id', v_hk.id,
    'workflow_id', v_hk.workflow_id,
    'unit_id', v_unit.id,
    'unit_status', 'ready',
    'idempotent_replay', false
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Checkout completion / final payment
-- ---------------------------------------------------------------------------

create or replace function public.checkout_complete(
  p_booking_id uuid,
  p_unit_id uuid,
  p_final_payment numeric,
  p_payment_method text,
  p_employee text,
  p_idempotency_key text,
  p_workflow_id uuid default null
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_booking public.resort_ops_bookings%rowtype;
  v_unit public.units%rowtype;
  v_workflow uuid;
  v_payment uuid;
  v_hk public.housekeeping_orders%rowtype;
  v_run uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  select * into v_booking from public.resort_ops_bookings where id = p_booking_id;
  if not found then raise exception 'Booking not found'; end if;

  select id into v_workflow
  from public.workflow_instances
  where resort_id = v_booking.resort_id
    and idempotency_key = p_idempotency_key;

  if found and v_booking.checked_out_at is not null
     and (select status from public.workflow_instances where id = v_workflow) = 'completed' then
    return jsonb_build_object(
      'workflow_id', v_workflow,
      'status', (select status from public.workflow_instances where id = v_workflow),
      'idempotent_replay', true
    );
  end if;

  if p_workflow_id is not null then
    select id into v_workflow
    from public.workflow_instances
    where id = p_workflow_id
      and resort_id = v_booking.resort_id;

    if found and v_booking.checked_out_at is not null
       and (select status from public.workflow_instances where id = p_workflow_id) = 'completed' then
      return jsonb_build_object(
        'workflow_id', v_workflow,
        'status', (select status from public.workflow_instances where id = v_workflow),
        'idempotent_replay', true
      );
    end if;
  end if;

  select * into v_unit from public.units where id = p_unit_id and resort_id = v_booking.resort_id;
  if not found then raise exception 'Unit not found'; end if;

  v_workflow := p_workflow_id;
  if v_workflow is null then
    select id into v_workflow
    from public.workflow_instances
    where resort_id = v_booking.resort_id
      and workflow_type = 'checkout'
      and source_id = p_booking_id
    order by created_at desc
    limit 1;
  end if;

  if p_final_payment > 0 then
    insert into public.payments (
      resort_id, booking_id, amount, currency_code, method, status, reference
    ) values (
      v_booking.resort_id, p_booking_id, p_final_payment,
      coalesce(v_booking.currency_code, 'PHP'), p_payment_method, 'posted', p_idempotency_key
    ) returning id into v_payment;
  end if;

  update public.resort_ops_bookings
  set check_out = current_date, checked_out_at = now()
  where id = p_booking_id;

  if v_workflow is not null then
    update public.workflow_instances
    set status = 'completed', current_step = null, completed_at = now(), updated_at = now()
    where id = v_workflow;
  end if;

  select * into v_hk
  from public.housekeeping_orders
  where resort_id = v_booking.resort_id
    and booking_id = p_booking_id
    and status in ('completed','inspection_cleared')
  order by created_at desc
  limit 1;

  -- A completed checkout must close the housekeeping task too. Inspection
  -- clearance alone is not the end of the work order.
  if v_hk.id is not null and v_hk.status = 'inspection_cleared' then
    update public.housekeeping_orders
    set status = 'completed', cleaning_completed_at = now()
    where id = v_hk.id;
  end if;

  -- The room goes to cleaning unless inspection has already made it ready.
  if v_hk.id is null or v_hk.status = 'completed' then
    update public.units
    set status = 'to_clean'
    where id = p_unit_id and resort_id = v_booking.resort_id;
  end if;

  insert into public.operational_events (
    resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
  ) values (
    v_booking.resort_id, 'checkout.completed', 'booking', p_booking_id,
    jsonb_build_object(
      'booking_id', p_booking_id,
      'unit_id', p_unit_id,
      'unit_name', v_unit.unit_name,
      'workflow_id', v_workflow,
      'housekeeping_order_id', v_hk.id,
      'payment_id', v_payment,
      'payment_amount', p_final_payment,
      'payment_method', p_payment_method,
      'employee', p_employee
    ),
    p_idempotency_key || ':checkout-completed'
  );

  if v_payment is not null then
    insert into public.operational_events (
      resort_id, event_type, aggregate_type, aggregate_id, payload, idempotency_key
    ) values (
      v_booking.resort_id, 'payment.received', 'payment', v_payment,
      jsonb_build_object(
        'payment_id', v_payment,
        'booking_id', p_booking_id,
        'amount', p_final_payment,
        'currency', coalesce(v_booking.currency_code, 'PHP'),
        'method', p_payment_method
      ),
      p_idempotency_key || ':payment'
    );
  end if;

  insert into public.agent_runs (
    resort_id, agent_name, trigger_type, status, idempotency_key, input, output
  ) values (
    v_booking.resort_id, 'reception', 'manual', 'completed', p_idempotency_key || ':complete-run',
    jsonb_build_object('booking_id', p_booking_id, 'unit_id', p_unit_id, 'final_payment', p_final_payment),
    jsonb_build_object('workflow_id', v_workflow, 'payment_id', v_payment)
  ) returning id into v_run;

  insert into public.agent_actions (
    run_id, action_no, tool_name, action_type, target_type, target_id, status, payload, result
  ) values (
    v_run, 1, 'complete_checkout', 'update', 'booking', p_booking_id, 'executed',
    jsonb_build_object('final_payment', p_final_payment, 'method', p_payment_method),
    jsonb_build_object('workflow_id', v_workflow, 'payment_id', v_payment)
  );

  perform public.process_operational_events(v_booking.resort_id, 20);

  return jsonb_build_object(
    'booking_id', p_booking_id,
    'workflow_id', v_workflow,
    'payment_id', v_payment,
    'housekeeping_order_id', v_hk.id,
    'status', 'checked_out',
    'idempotent_replay', false
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Event outbox processor and manual retry
-- ---------------------------------------------------------------------------

create or replace function public.retry_operational_event(p_event uuid)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  e public.operational_events%rowtype;
begin
  select * into e from public.operational_events where id = p_event for update;
  if not found then
    raise exception 'Operational event not found';
  end if;

  if e.status not in ('pending','failed') then
    return jsonb_build_object(
      'event_id', e.id,
      'status', e.status,
      'idempotent_replay', true
    );
  end if;

  update public.operational_events
  set status = 'pending', attempts = 0, last_error = null
  where id = e.id;

  perform public.process_operational_events(e.resort_id, 10);

  return jsonb_build_object(
    'event_id', e.id,
    'status', (select status from public.operational_events where id = e.id),
    'idempotent_replay', false
  );
end;
$$;

create or replace function public.process_operational_events(
  p_resort uuid,
  p_limit integer default 20
)
returns integer
language plpgsql
security invoker
set search_path = public
as $$
declare
  e public.operational_events%rowtype;
  v_processed integer := 0;
begin
  for e in
    select * from public.operational_events
    where resort_id = p_resort and status = 'pending'
    order by occurred_at
    limit p_limit
    for update skip locked
  loop
    update public.operational_events
    set status = 'processing', attempts = attempts + 1
    where id = e.id;

    begin
      if e.event_type = 'order.closed' then
        perform public.queue_journal_event(
          p_resort, 'order.closed', e.payload, e.idempotency_key || ':journal'
        );
        perform public.process_next_journal_event(p_resort);
      elsif e.event_type = 'payment.received' then
        perform public.queue_journal_event(
          p_resort, 'payment.received', e.payload, e.idempotency_key || ':journal'
        );
        perform public.process_next_journal_event(p_resort);
      end if;

      update public.operational_events
      set status = 'processed', processed_at = now(), last_error = null
      where id = e.id;
      v_processed := v_processed + 1;
    exception when others then
      update public.operational_events
      set status = 'failed', last_error = SQLERRM, processed_at = now()
      where id = e.id;
    end;
  end loop;

  return v_processed;
end;
$$;

commit;