-- Stage 11 operating-core tests: workflow idempotency, events, agent history and journal integration.
-- Isolated DB; rolled back.

\set ON_ERROR_STOP on

begin;

insert into public.posting_periods (resort_id, period_start, period_end, status)
values
  ('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31', 'open'),
  ('00000000-0000-4000-8000-000000000001', '2027-01-01', '2027-01-31', 'open')
on conflict (resort_id, period_start) do update set status = 'open';

grant usage on schema public to authenticated;
grant select, insert, update on public.workflow_instances, public.workflow_steps,
  public.operational_events, public.agent_runs, public.agent_actions to authenticated;
grant select on public.orders, public.guest_requests, public.housekeeping_orders,
  public.resort_ops_bookings, public.units, public.payments to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare
  v_room jsonb;
  v_room2 jsonb;
  v_order uuid;
  v_workflow uuid;
  v_payment uuid;
  v_hk uuid;
  v_checkout_workflow uuid;
  v_checkout_payment uuid;
  v_journal record;
  v_count integer;
begin
  -- Room-service request, twice with the same idempotency key.
  v_room := public.room_service_request(
    '00000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    '[{"name":"Grilled fish","quantity":1,"price":650},{"name":"Bottled water","quantity":2,"price":120}]'::jsonb,
    'Sofia Bennett',
    'stage11-room-001'
  );
  v_order := (v_room->>'order_id')::uuid;
  v_workflow := (v_room->>'workflow_id')::uuid;

  if (v_room->>'total')::numeric <> 890 then
    raise exception 'FAIL room-service total (%)', v_room->>'total';
  end if;

  v_room2 := public.room_service_request(
    '00000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    '[{"name":"Grilled fish","quantity":1,"price":650},{"name":"Bottled water","quantity":2,"price":120}]'::jsonb,
    'Sofia Bennett',
    'stage11-room-001'
  );

  if (v_room2->>'idempotent_replay')::boolean is not true
     or (v_room2->>'workflow_id')::uuid <> v_workflow then
    raise exception 'FAIL room-service idempotency replay';
  end if;

  select count(*) into v_count
  from public.orders
  where workflow_id = v_workflow and idempotency_key = 'stage11-room-001';
  if v_count <> 1 then
    raise exception 'FAIL duplicate room-service orders (%)', v_count;
  end if;

  -- Kitchen serves; no revenue journal yet.
  perform public.update_service_order(v_order, 'served', 'served', null, null, 'Kitchen', 'stage11-room-001:served');
  select count(*) into v_count
  from public.journal_entries
  where memo like 'Auto: order.closed';
  if v_count <> 0 then
    raise exception 'FAIL served order created revenue journal';
  end if;

  -- Cashier posts; payment and closed-order journals must be 890, not the mapping default.
  perform public.update_service_order(
    v_order, 'paid', null, 'Card', 890, 'Sofia Bennett', 'stage11-room-001:paid'
  );

  select count(*) into v_count
  from public.payments
  where order_id = v_order and status = 'posted';
  if v_count <> 1 then
    raise exception 'FAIL room-service payment count (%)', v_count;
  end if;

  -- Replay the paid call with the same key; must not duplicate the payment.
  perform public.update_service_order(
    v_order, 'paid', null, 'Card', 890, 'Sofia Bennett', 'stage11-room-001:paid'
  );
  select count(*) into v_count
  from public.payments
  where order_id = v_order and status = 'posted';
  if v_count <> 1 then
    raise exception 'FAIL duplicate room-service payments (%)', v_count;
  end if;

  select * into v_journal
  from public.journal_entries
  where memo = 'Auto: order.closed'
  order by created_at desc
  limit 1;

  if v_journal.id is null then
    raise exception 'FAIL order.closed journal missing';
  end if;

  if (select sum(debit) - sum(credit) from public.journal_lines where journal_entry_id = v_journal.id) <> 0 then
    raise exception 'FAIL order.closed journal is not balanced';
  end if;

  if (select sum(debit) from public.journal_lines jl
      join public.accounts a on a.id = jl.account_id
      where jl.journal_entry_id = v_journal.id and a.code = '1200') <> 890 then
    raise exception 'FAIL order.closed AR debit is not 890';
  end if;

  if (select sum(credit) from public.journal_lines jl
      join public.accounts a on a.id = jl.account_id
      where jl.journal_entry_id = v_journal.id and a.code = '4100') <> 890 then
    raise exception 'FAIL order.closed revenue credit is not 890';
  end if;

  -- Checkout start, twice with the same key; no second housekeeping task.
  v_checkout_workflow := public.checkout_workflow_start(
    '00000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    '00000000-0000-4000-8000-000000000084',
    'stage11-checkout-001',
    'Test checkout'
  )->>'workflow_id';

  select id into v_hk
  from public.housekeeping_orders
  where workflow_id = v_checkout_workflow::uuid
  order by created_at desc
  limit 1;

  if v_hk is null then
    raise exception 'FAIL checkout housekeeping order missing';
  end if;

  perform public.checkout_workflow_start(
    '00000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    '00000000-0000-4000-8000-000000000084',
    'stage11-checkout-001',
    'Test checkout'
  );

  select count(*) into v_count
  from public.housekeeping_orders
  where booking_id = '00000000-0000-4000-8000-000000000071'
    and workflow_id = v_checkout_workflow::uuid;
  if v_count <> 1 then
    raise exception 'FAIL duplicate checkout housekeeping tasks (%)', v_count;
  end if;

  -- Housekeeping completes and makes the room ready.
  perform public.housekeeping_complete(
    v_hk,
    '00000000-0000-4000-8000-000000000084',
    'Carla Diaz',
    'Cleaned and inspected',
    '[]'::jsonb,
    'stage11-checkout-001:hk'
  );

  perform public.housekeeping_complete(
    v_hk,
    '00000000-0000-4000-8000-000000000084',
    'Carla Diaz',
    'Cleaned and inspected',
    '[]'::jsonb,
    'stage11-checkout-001:hk'
  );

  select count(*) into v_count
  from public.housekeeping_orders
  where workflow_id = v_checkout_workflow::uuid and status = 'completed';
  if v_count <> 1 then
    raise exception 'FAIL duplicate completed housekeeping tasks (%)', v_count;
  end if;

  -- Checkout with final payment, then replay with the same workflow id.
  v_checkout_payment := public.checkout_complete(
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    1000,
    'Cash',
    'Reception',
    'stage11-checkout-001:complete',
    v_checkout_workflow::uuid
  )->>'payment_id';

  if v_checkout_payment is null then
    raise exception 'FAIL checkout payment missing';
  end if;

  perform public.checkout_complete(
    '00000000-0000-4000-8000-000000000071',
    '00000000-0000-4000-8000-000000000044',
    1000,
    'Cash',
    'Reception',
    'stage11-checkout-001:complete',
    v_checkout_workflow::uuid
  );

  select count(*) into v_count
  from public.payments
  where booking_id = '00000000-0000-4000-8000-000000000071'
    and amount = 1000
    and status = 'posted';
  if v_count <> 1 then
    raise exception 'FAIL duplicate checkout payments (%)', v_count;
  end if;

  -- Agent history and event processing must be complete.
  select count(*) into v_count
  from public.operational_events
  where aggregate_id = v_order
    and status = 'pending';
  if v_count <> 0 then
    raise exception 'FAIL room-service events still pending (%)', v_count;
  end if;

  select count(*) into v_count
  from public.agent_runs
  where resort_id = '00000000-0000-4000-8000-000000000001'
    and agent_name in ('reception','restaurant','housekeeping');
  if v_count < 3 then
    raise exception 'FAIL agent run history count (%)', v_count;
  end if;

  select count(*) into v_count
  from public.agent_actions
  where status = 'executed';
  if v_count < 3 then
    raise exception 'FAIL agent action history count (%)', v_count;
  end if;

  raise notice 'PASS Stage 11: idempotent room service/checkout, journal 890/1000, no duplicate payments or housekeeping tasks, agent history';
end $$;

rollback;