-- Stage 16 — approval expiry, rejection reason, duplicate decisions.
-- Isolated DB; rolled back.

\set ON_ERROR_STOP on

begin;

insert into public.workflow_instances (
  id, resort_id, workflow_type, status, source_type, source_id,
  idempotency_key, requested_by, payload
) values (
  '00000000-0000-4000-8000-0000000000bb', '00000000-0000-4000-8000-000000000001',
  'room_service', 'completed', 'guest_request',
  '00000000-0000-4000-8000-000000000193', 'stage16-approval-workflow', 'Reception',
  jsonb_build_object('test', true)
);

grant usage on schema public to authenticated;
grant select, update on public.approval_requests to authenticated;
grant select on public.financial_audit_log to authenticated;
grant execute on function public.request_financial_approval(uuid, text, uuid, text, numeric, char(3), uuid, interval) to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare
  v_req uuid;
  v_req2 uuid;
  v_req3 uuid;
  v_status text;
  v_by uuid;
  v_reason text;
  v_audit int;
  v_err text;
begin
  -- Valid request: admin approves and is recorded.
  v_req := public.request_financial_approval(
    '00000000-0000-4000-8000-000000000001',
    'journal_entry',
    '00000000-0000-4000-8000-000000000101',
    'post',
    120.50,
    'PHP',
    '00000000-0000-4000-8000-000000000080',
    interval '24 hours'
  );

  if public.decide_my_approval(v_req, 'approved') <> 'approved' then
    raise exception 'FAIL admin approve';
  end if;

  select status, approved_by, rejection_reason into v_status, v_by, v_reason
  from public.approval_requests where id = v_req;
  assert v_status = 'approved', 'FAIL approved status';
  assert v_by = '00000000-0000-4000-8000-000000000080'::uuid, 'FAIL approver identity';
  assert v_reason is null, 'FAIL approval should not carry a rejection reason';

  select count(*) into v_audit
  from public.financial_audit_log
  where entity_id = '00000000-0000-4000-8000-000000000101'
    and action = 'approved_approval';
  assert v_audit = 1, 'FAIL approved audit count (%)', v_audit;

  -- Duplicate decision is rejected because the request is no longer pending.
  begin
    perform public.decide_my_approval(v_req, 'approved');
    raise exception 'FAIL duplicate approval allowed';
  exception when others then
    v_err := SQLERRM;
  end;
  assert v_err like '%not pending%', 'FAIL duplicate decision error: ' || v_err;

  -- Rejection without a reason is rejected.
  v_req2 := public.request_financial_approval(
    '00000000-0000-4000-8000-000000000001',
    'journal_entry',
    '00000000-0000-4000-8000-000000000102',
    'post',
    75.00,
    'PHP',
    '00000000-0000-4000-8000-000000000080',
    interval '24 hours'
  );

  begin
    perform public.decide_my_approval(v_req2, 'rejected', null);
    raise exception 'FAIL rejection without reason allowed';
  exception when others then
    v_err := SQLERRM;
  end;
  assert v_err like '%Rejection requires a reason%', 'FAIL rejection reason error: ' || v_err;

  perform public.decide_my_approval(v_req2, 'rejected', 'Duplicate charge — void and reissue');

  select status, rejection_reason into v_status, v_reason
  from public.approval_requests where id = v_req2;
  assert v_status = 'rejected', 'FAIL rejected status';
  assert v_reason = 'Duplicate charge — void and reissue', 'FAIL rejection reason not stored';

  select count(*) into v_audit
  from public.financial_audit_log
  where entity_id = '00000000-0000-4000-8000-000000000102'
    and action = 'rejected_approval';
  assert v_audit = 1, 'FAIL rejected audit count (%)', v_audit;

  -- Expired request cannot be decided.
  v_req3 := public.request_financial_approval(
    '00000000-0000-4000-8000-000000000001',
    'journal_entry',
    '00000000-0000-4000-8000-000000000103',
    'post',
    40.00,
    'PHP',
    '00000000-0000-4000-8000-000000000080',
    interval '24 hours'
  );
  update public.approval_requests
  set expires_at = now() - interval '1 second'
  where id = v_req3;

  begin
    perform public.decide_my_approval(v_req3, 'approved');
    raise exception 'FAIL expired approval allowed';
  exception when others then
    v_err := SQLERRM;
  end;
  assert v_err like '%has expired%', 'FAIL expiry error: ' || v_err;

  raise notice 'PASS Stage 16: admin approve/reject, reason required, duplicate rejected, expiry enforced, audit complete';
end $$;

rollback;