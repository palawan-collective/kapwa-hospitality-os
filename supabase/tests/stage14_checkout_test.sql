-- Stage 14: reception checkout ordering, idempotency and financial recording.
-- Runs inside an isolated transaction; all fixture data is rolled back.

begin;

do $$
declare
  v_booking uuid;
  v_workflow uuid;
  v_hk uuid;
  v_start jsonb;
  v_clean jsonb;
  v_inspect jsonb;
  v_checkout jsonb;
  v_replay jsonb;
  v_unit public.units%rowtype;
  v_hk_row public.housekeeping_orders%rowtype;
  v_bk public.resort_ops_bookings%rowtype;
  v_pay public.payments%rowtype;
  v_journal public.journal_entries%rowtype;
  v_hk_count integer;
  v_pay_count integer;
begin
  insert into resort_ops_bookings
    (guest_id, unit_id, check_in, check_out, room_rate, addons_total, paid_amount, currency_code, resort_id, source, notes)
  values
    ('00000000-0000-4000-8000-000000000061',
     '00000000-0000-4000-8000-000000000031',
     current_date, current_date + 1, 10000, 0, 0, 'PHP',
     '00000000-0000-4000-8000-000000000001', 'walkin', 'stage14-checkout-test')
  returning id into v_booking;

  -- A room cannot be inspected before it is cleaned.
  begin
    perform public.inspect_housekeeping(
      '00000000-0000-4000-8000-000000000000', '', 'Housekeeping', null, 'early');
    raise exception 'FAIL: inspection was allowed before cleaning';
  exception when others then
    if sqlerrm = 'inspection was allowed before cleaning' then
      raise;
    end if;
  end;

  v_start := public.checkout_workflow_start(
    '00000000-0000-4000-8000-000000000001',
    v_booking,
    '00000000-0000-4000-8000-000000000041',
    '',
    'stage14-checkout-test'
  );
  v_workflow := (v_start->>'workflow_id')::uuid;
  v_hk := (v_start->>'housekeeping_order_id')::uuid;

  select * into v_unit from units where id = '00000000-0000-4000-8000-000000000041';
  if v_unit.status <> 'to_clean' then
    raise exception 'FAIL: room not set to cleaning after checkout start (got %)', v_unit.status;
  end if;

  -- Cleaning alone must not make the room available.
  v_clean := public.housekeeping_complete(
    v_hk, '', 'Housekeeping', 'cleaning', '[]', 'stage14-clean-test'
  );
  select * into v_unit from units where id = '00000000-0000-4000-8000-000000000041';
  select * into v_hk_row from housekeeping_orders where id = v_hk;
  if v_unit.status <> 'to_clean' then
    raise exception 'FAIL: room became ready before inspection (got %)', v_unit.status;
  end if;
  if v_hk_row.status <> 'completed' then
    raise exception 'FAIL: housekeeping not completed (got %)', v_hk_row.status;
  end if;

  -- Inspection makes the room ready and clears the task.
  v_inspect := public.inspect_housekeeping(
    v_hk, '', 'Housekeeping', 'pass', 'stage14-inspect-test'
  );
  select * into v_unit from units where id = '00000000-0000-4000-8000-000000000041';
  select * into v_hk_row from housekeeping_orders where id = v_hk;
  if v_unit.status <> 'ready' then
    raise exception 'FAIL: room not ready after inspection (got %)', v_unit.status;
  end if;
  if v_hk_row.status <> 'inspection_cleared' then
    raise exception 'FAIL: housekeeping not inspection cleared (got %)', v_hk_row.status;
  end if;

  -- Checkout records the final payment and closes the booking.
  v_checkout := public.checkout_complete(
    v_booking,
    '00000000-0000-4000-8000-000000000041',
    10000,
    'Cash',
    'Reception',
    'stage14-checkout-test',
    v_workflow
  );
  if (v_checkout->>'idempotent_replay')::boolean then
    raise exception 'FAIL: first checkout returned a replay';
  end if;
  if v_checkout->>'payment_id' is null then
    raise exception 'FAIL: checkout created no payment';
  end if;

  -- Duplicate checkout must replay, not post a second payment/journal.
  v_replay := public.checkout_complete(
    v_booking,
    '00000000-0000-4000-8000-000000000041',
    10000,
    'Cash',
    'Reception',
    'stage14-checkout-test',
    v_workflow
  );
  if not (v_replay->>'idempotent_replay')::boolean then
    raise exception 'FAIL: duplicate checkout was not idempotent';
  end if;

  select * into v_bk from resort_ops_bookings where id = v_booking;
  select * into v_pay from payments where booking_id = v_booking order by created_at desc limit 1;
  select * into v_journal from journal_entries order by created_at desc limit 1;

  if v_bk.checked_out_at is null then
    raise exception 'FAIL: booking was not checked out';
  end if;
  if v_pay.amount <> 10000 then
    raise exception 'FAIL: unexpected payment amount (%)', v_pay.amount;
  end if;
  if v_journal.id is null then
    raise exception 'FAIL: checkout created no journal entry';
  end if;

  select count(*) into v_pay_count from payments where booking_id = v_booking;
  select count(*) into v_hk_count from housekeeping_orders where booking_id = v_booking;
  if v_pay_count <> 1 then
    raise exception 'FAIL: expected 1 payment, found %', v_pay_count;
  end if;
  if v_hk_count <> 1 then
    raise exception 'FAIL: expected 1 housekeeping task, found %', v_hk_count;
  end if;

  raise notice 'PASS Stage 14: checkout ordering, cleaning-before-inspection, idempotency, one payment/journal';
end $$;

rollback;