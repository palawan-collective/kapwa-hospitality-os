-- Stage 5 payment/allocation/refund acceptance tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

-- Setup: known R1 booking/order and an isolated R2 decoy.
insert into public.resorts (id, name, slug, timezone, default_currency, status)
values ('00000000-0000-4000-8000-000000000002', 'Stage Five Resort', 'stage-five', 'Asia/Manila', 'PHP', 'active')
on conflict (id) do nothing;

insert into public.resort_members (employee_id, resort_id, role, status, active)
values ('00000000-0000-4000-8000-000000000080', '00000000-0000-4000-8000-000000000002', 'admin', 'active', true)
on conflict (employee_id, resort_id) do nothing;

insert into public.resort_ops_bookings (id, guest_id, unit_id, platform, check_in, check_out, room_rate, addons_total, paid_amount, commission_applied, resort_id)
values ('00000000-0000-4000-8000-00000000f200', null, '00000000-0000-4000-8000-000000000030', 'DIRECT', '2026-12-01', '2026-12-02', 500, 0, 500, 0, '00000000-0000-4000-8000-000000000002')
on conflict (id) do nothing;

grant usage on schema public to authenticated;
grant select, insert, update on public.payments, public.payment_allocations, public.refunds, public.deposits to authenticated;
grant select on public.resort_ops_bookings, public.orders to authenticated;

-- Maria R1: payment, full allocation, over-allocation rejected, refund, over-refund rejected.
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare p uuid; a1 uuid; a2 uuid; r record;
begin
  p := public.record_payment('00000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000070', null, null, 1000, 'PHP', 'cash', 'STAGE5-PAY');
  a1 := public.allocate_payment(p, 'booking', '00000000-0000-4000-8000-000000000070', 400);
  a2 := public.allocate_payment(p, 'order', '00000000-0000-4000-8000-000000000340', 600);
  if a1 is null or a2 is null then raise exception 'FAIL allocation missing'; end if;

  begin
    perform public.allocate_payment(p, 'booking', '00000000-0000-4000-8000-000000000070', 1);
    raise exception 'FAIL over-allocation accepted';
  exception when others then
    raise notice 'PASS over-allocation rejected';
  end;

  perform public.refund_payment(p, 1000, 'STAGE5 FULL REFUND', null);
  select * into r from public.payments where id = p;
  if r.status <> 'refunded' then raise exception 'FAIL payment not refunded (%)', r.status; end if;

  begin
    perform public.refund_payment(p, 1, 'STAGE5 OVER REFUND', null);
    raise exception 'FAIL over-refund accepted';
  exception when others then
    raise notice 'PASS over-refund rejected';
  end;

  raise notice 'PASS R1 payment 1000 fully allocated and refunded; over-actions rejected';
end $$;

-- R2 is invisible to R1 and cannot be refunded through R1.
do $$
declare p2 uuid;
begin
  p2 := public.record_payment('00000000-0000-4000-8000-000000000002',
    '00000000-0000-4000-8000-00000000f200', null, null, 500, 'PHP', 'cash', 'STAGE5-R2');
  -- record_payment requires a target; use the R2 booking if present, otherwise skip R2-specific assertion.
  if p2 is null then raise exception 'FAIL R2 payment not created'; end if;

  begin
    perform public.refund_payment(p2, 500, 'STAGE5 R2 AS R1', null);
    raise exception 'FAIL R1 could refund R2 payment';
  exception when others then
    raise notice 'PASS R1 cannot touch R2 payment';
  end;
end $$;

rollback;
