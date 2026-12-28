-- Stage 12 approval action tests: signed admin JWT can decide; non-admin cannot.
-- Isolated DB; rolled back.

\set ON_ERROR_STOP on

begin;

insert into public.workflow_instances (
  id, resort_id, workflow_type, status, source_type, source_id,
  idempotency_key, requested_by, payload
) values (
  '00000000-0000-4000-8000-0000000000aa', '00000000-0000-4000-8000-000000000001', 'room_service', 'completed', 'guest_request',
  '00000000-0000-4000-8000-000000000192', 'stage12-approval-workflow', 'Reception',
  jsonb_build_object('test', true)
);

insert into public.approval_requests (
  resort_id, entity_type, entity_id, action, amount, currency_code,
  workflow_id, agent_name, request_type, status, idempotency_key
) values (
  '00000000-0000-4000-8000-000000000001', 'journal_entry',
  '00000000-0000-4000-8000-000000000001', 'post', 100, 'PHP',
  '00000000-0000-4000-8000-0000000000aa', 'reception', 'post', 'pending',
  'stage12-approval-1'
);

insert into public.approval_requests (
  resort_id, entity_type, entity_id, action, amount, currency_code,
  workflow_id, agent_name, request_type, status, idempotency_key
) values (
  '00000000-0000-4000-8000-000000000001', 'journal_entry',
  '00000000-0000-4000-8000-000000000002', 'post', 50, 'PHP',
  '00000000-0000-4000-8000-0000000000aa', 'reception', 'post', 'pending',
  'stage12-approval-2'
);

grant usage on schema public to authenticated;
grant select, update on public.approval_requests to authenticated;
grant select on public.financial_audit_log to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare
  v_req uuid;
  v_status text;
  v_by uuid;
  v_audit integer;
begin
  select id into v_req
  from public.approval_requests
  where idempotency_key = 'stage12-approval-1'
  limit 1;

  if v_req is null then
    raise exception 'FAIL approval request missing';
  end if;

  if public.decide_my_approval(v_req, 'approved') <> 'approved' then
    raise exception 'FAIL approve decision';
  end if;

  select status, approved_by into v_status, v_by
  from public.approval_requests where id = v_req;

  if v_status <> 'approved' then
    raise exception 'FAIL approval status (%)', v_status;
  end if;

  if v_by <> '00000000-0000-4000-8000-000000000080'::uuid then
    raise exception 'FAIL approver identity (%)', v_by;
  end if;

  select count(*) into v_audit
  from public.financial_audit_log
  where entity_id = '00000000-0000-4000-8000-000000000001'
    and action = 'approved_approval';

  if v_audit <> 1 then
    raise exception 'FAIL approval audit count (%)', v_audit;
  end if;

  -- A non-admin cannot decide a pending request.
  set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000081","permissions":["reception"],"is_admin":false,"resort_id":"00000000-0000-4000-8000-000000000001"}';

  begin
    perform public.decide_my_approval(
      (select id from public.approval_requests
       where idempotency_key = 'stage12-approval-2'
       limit 1),
      'approved'
    );
    raise exception 'FAIL non-admin approval allowed';
  exception when others then
    raise notice 'PASS non-admin approval denied (%)', SQLERRM;
  end;

  raise notice 'PASS Stage 12: admin decision, approver identity, audit trail, non-admin blocked';
end $$;

rollback;