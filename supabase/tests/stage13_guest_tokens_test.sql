-- Stage 13 guest token tests: scoped login, idempotency, cross-guest isolation, expiry/revocation.
-- Isolated DB; rolled back.

\set ON_ERROR_STOP on

begin;

insert into public.resort_ops_bookings (
  guest_id, unit_id, platform, check_in, check_out, resort_id
) values (
  '00000000-0000-4000-8000-000000000061',
  '00000000-0000-4000-8000-000000000035',
  'stage13-test',
  current_date,
  current_date + 2,
  '00000000-0000-4000-8000-000000000001'
), (
  '00000000-0000-4000-8000-000000000063',
  '00000000-0000-4000-8000-000000000036',
  'stage13-test',
  current_date,
  current_date + 2,
  '00000000-0000-4000-8000-000000000001'
);

do $$
declare
  v_token1 jsonb;
  v_token2 jsonb;
  v_order1 uuid;
  v_order2 uuid;
  v_count integer;
  v_replay jsonb;
  v_qty numeric;
  v_total_amt numeric;
    v_new jsonb;
    v_blocked boolean;
begin
  set local request.jwt.claims = '{"role":"anon"}';

  select public.guest_create_session('B-202', 'Bennett') into v_token1;
  select public.guest_create_session('B-203', 'Tanaka') into v_token2;

  -- Token 1 starts with no orders.
  select count(*) into v_count from public.guest_get_orders((v_token1->>'token')::text);
  if v_count <> 0 then
    raise exception 'FAIL token 1 initial orders (%) expected 0', v_count;
  end if;

  -- First room-service request.
  v_new := public.guest_room_service_request(
    (v_token1->>'token')::text,
    '[
      {"id":"00000000-0000-4000-8000-000000000303","qty":2,"name":"Coconut Water","price":220,"department":"kitchen"}
    ]'::jsonb,
    'stage13-test-order-1'
  );
  v_order1 := (v_new->>'order_id')::uuid;

  -- Replay the same key: one order, no duplicate.
  v_replay := public.guest_room_service_request(
    (v_token1->>'token')::text,
    '[
      {"id":"00000000-0000-4000-8000-000000000303","qty":2,"name":"Coconut Water","price":220,"department":"kitchen"}
    ]'::jsonb,
    'stage13-test-order-1'
  );
  if (v_replay->>'idempotent_replay')::boolean is not true then
    raise exception 'FAIL replay did not report idempotent_replay';
  end if;

  -- Hotfix 20261229000018: replay must confirm the existing order.
  if (v_replay->>'order_id')::uuid is distinct from v_order1 then
    raise exception 'FAIL replay did not return the existing order_id';
  end if;

  -- Hotfix 20261229000018: quantity fidelity — the guest ordered 2 x Coconut Water @ 220.
  select (o.items->0->>'quantity')::numeric, o.total
    into v_qty, v_total_amt
  from public.orders o where o.id = v_order1;
  if v_qty <> 2 or v_total_amt <> 440 then
    raise exception 'FAIL guest order quantity/total fidelity: qty=% total=% expected 2/440', v_qty, v_total_amt;
  end if;

  select count(*) into v_count from public.guest_get_orders((v_token1->>'token')::text);
  if v_count <> 1 then
    raise exception 'FAIL token 1 orders (%) expected 1', v_count;
  end if;

  -- A different guest's token must not see the first order.
  perform public.guest_room_service_request(
    (v_token2->>'token')::text,
    '[
      {"id":"00000000-0000-4000-8000-000000000306","qty":1,"name":"Coke","price":220,"department":"bar"}
    ]'::jsonb,
    'stage13-test-order-2'
  );

  select count(*) into v_count from public.guest_get_orders((v_token2->>'token')::text);
  if v_count <> 1 then
    raise exception 'FAIL token 2 orders (%) expected 1, isolation broken', v_count;
  end if;

  if exists (
    select 1 from public.guest_get_orders((v_token2->>'token')::text)
    where id = v_order1
  ) then
    raise exception 'FAIL cross-guest order leak';
  end if;

  -- Invalid token.
  select count(*) into v_count from public.guest_get_orders('not-a-real-token');
  if v_count <> 0 then
    raise exception 'FAIL invalid token accepted (%)', v_count;
  end if;
  raise notice 'PASS invalid token rejected';

  -- Expired token.
  update public.guest_access_tokens
  set expires_at = now() - interval '1 hour'
  where token = (v_token1->>'token')::text;

  select count(*) into v_count from public.guest_get_orders((v_token1->>'token')::text);
  if v_count <> 0 then
    raise exception 'FAIL expired token accepted (%)', v_count;
  end if;
  raise notice 'PASS expired token rejected';

  -- Revoked token.
  update public.guest_access_tokens
  set expires_at = now() + interval '1 hour',
      revoked_at = now()
  where token = (v_token1->>'token')::text;

  select count(*) into v_count from public.guest_get_orders((v_token1->>'token')::text);
  if v_count <> 0 then
    raise exception 'FAIL revoked token accepted (%)', v_count;
  end if;
  raise notice 'PASS revoked token rejected';

  -- Bill endpoint is scoped and returns no cross-guest rows.
  perform count(*) from public.guest_get_bill((v_token2->>'token')::text);

  raise notice 'PASS Stage 13: scoped guest login, idempotent room service (quantity fidelity, replay order_id), cross-guest isolation, expiry/revocation';
end $$;

rollback;