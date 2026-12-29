-- Hotfix (2026-12-29), found by local-stack E2E verification of the guest room-service flow:
--
-- 1) guest_room_service_request mapped guest items to the key 'qty', but the internal
--    contract (kapwa_normalize_items / kapwa_items_total, stage 11) reads 'quantity'.
--    Every guest order therefore silently collapsed to quantity 1 and an under-total
--    (e.g. 2 x 650 PHP priced as 650). The mapping now emits 'quantity' and accepts
--    either 'qty' or 'quantity' on input. Validation uses the same coalesced value.
--
-- 2) room_service_request's idempotent-replay branch returned only
--    {workflow_id, status, idempotent_replay}. Clients that retry with the same key
--    could not confirm which order exists. The replay branch now also returns the
--    existing order_id and total (orders.workflow_id = the replayed workflow).
--
-- No data migration: existing orders keep their stored items/total. Behaviour of all
-- other paths is unchanged. Regression coverage: supabase/tests/stage13_guest_tokens_test.sql
-- now asserts quantity/total fidelity and the replay order_id.

begin;

create or replace function public.guest_room_service_request(
  p_token text,
  p_items jsonb,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_token public.guest_access_tokens%rowtype;
  v_booking public.resort_ops_bookings%rowtype;
  v_mapped jsonb;
  v_count integer;
  v_input_count integer;
  v_result jsonb;
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Guest session is required';
  end if;

  select * into v_token
  from public.guest_access_tokens
  where token = p_token
    and revoked_at is null
    and expires_at > now();

  if not found then
    raise exception 'Guest session is invalid or expired';
  end if;

  select * into v_booking
  from public.resort_ops_bookings
  where id = v_token.booking_id
    and resort_id = v_token.resort_id
    and checked_out_at is null
    and check_in <= current_date
    and check_out >= current_date;

  if not found then
    raise exception 'Guest is not checked in for this stay';
  end if;

  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'At least one menu item is required';
  end if;

  select jsonb_agg(
    jsonb_build_object(
      'id', mi.id,
      'name', mi.name,
      'quantity', coalesce((x.i->>'qty')::numeric, (x.i->>'quantity')::numeric),
      'price', mi.price,
      'department', coalesce(mi.department, 'kitchen')
    ) order by x.ord
  ) into v_mapped
  from jsonb_array_elements(p_items) with ordinality as x(i, ord)
  join public.menu_items mi on mi.id = (x.i->>'id')::uuid and mi.available = true;

  select jsonb_array_length(p_items) into v_input_count;
  select jsonb_array_length(v_mapped) into v_count;

  if v_count <> v_input_count then
    raise exception 'One or more menu items are unavailable or invalid';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(v_mapped) as x(i)
    where coalesce((x.i->>'quantity')::numeric, 0) <= 0
  ) then
    raise exception 'Quantities must be greater than zero';
  end if;

  v_result := public.room_service_request(
    v_token.resort_id,
    v_token.booking_id,
    v_token.room_id,
    v_mapped,
    'Guest',
    p_idempotency_key
  );

  perform public.process_operational_events(v_token.resort_id, 20);

  return v_result || jsonb_build_object(
    'guest_name', v_token.guest_name,
    'booking_id', v_token.booking_id,
    'room_id', v_token.room_id,
    'room_name', (select unit_name from public.units where id = v_token.room_id)
  );
end;
$$;

grant execute on function public.guest_room_service_request(text, jsonb, text) to anon;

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
      'order_id', (select o.id from public.orders o where o.workflow_id = v_workflow limit 1),
      'total', (select o.total from public.orders o where o.workflow_id = v_workflow limit 1),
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

commit;