-- Stage 16 — approval expiry and rejection reasons.
-- Isla Verde demo only; no production/customer data.

begin;

alter table public.approval_requests
  add column if not exists expires_at timestamptz;

create or replace function public.request_financial_approval(
  p_resort uuid,
  p_entity_type text,
  p_entity_id uuid,
  p_action text,
  p_amount numeric,
  p_currency char(3),
  p_requested_by uuid default null,
  p_expires_in interval default '24 hours'
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_id uuid;
begin
  insert into public.approval_requests
    (resort_id, entity_type, entity_id, action, amount, currency_code, requested_by, expires_at)
  values (
    p_resort, p_entity_type, p_entity_id, p_action, p_amount, p_currency, p_requested_by,
    now() + p_expires_in
  )
  returning id into v_id;

  insert into public.financial_audit_log
    (resort_id, action, entity_type, entity_id, actor, payload)
  values (p_resort, 'request_approval', p_entity_type, p_entity_id, p_requested_by,
          jsonb_build_object('action', p_action, 'amount', p_amount, 'currency', p_currency));
  return v_id;
end;
$$;

create or replace function public.decide_financial_approval(
  p_request uuid,
  p_decision text,
  p_reason text default null,
  p_decided_by uuid default null
)
returns text
language plpgsql
security invoker
set search_path = public
as $$
declare r public.approval_requests;
begin
  if p_decision not in ('approved','rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;

  if p_decision = 'rejected' and (p_reason is null or btrim(p_reason) = '') then
    raise exception 'Rejection requires a reason';
  end if;

  select * into r from public.approval_requests where id = p_request for update;
  if not found then raise exception 'Approval request not found'; end if;
  if r.status <> 'pending' then raise exception 'Approval request is not pending'; end if;
  if r.expires_at is not null and r.expires_at < now() then
    raise exception 'Approval request has expired';
  end if;

  update public.approval_requests
  set status = p_decision,
      approved_by = case when p_decision = 'approved' then p_decided_by else null end,
      approved_at = case when p_decision = 'approved' then now() else null end,
      rejection_reason = case when p_decision = 'rejected' then p_reason else null end
  where id = p_request;

  insert into public.financial_audit_log
    (resort_id, action, entity_type, entity_id, actor, payload)
  values (r.resort_id, p_decision || '_approval', r.entity_type, r.entity_id, p_decided_by,
          jsonb_build_object('reason', p_reason));
  return p_decision;
end;
$$;

grant execute on function public.request_financial_approval(uuid, text, uuid, text, numeric, char(3), uuid, interval) to authenticated;
grant execute on function public.decide_financial_approval(uuid, text, text, uuid) to authenticated;

commit;