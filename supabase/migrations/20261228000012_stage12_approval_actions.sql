-- Stage 12 — authorised approval decisions from the admin/signed staff JWT.
-- Isla Verde demo only; no production/customer data.

begin;

create or replace function public.decide_my_approval(
  p_request uuid,
  p_decision text,
  p_reason text default null
)
returns text
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_employee uuid;
begin
  if p_decision not in ('approved','rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;

  v_employee := nullif(auth.jwt() ->> 'employee_id', '')::uuid;
  if v_employee is null then
    raise exception 'Signed staff JWT has no employee_id';
  end if;

  if not public.is_admin() then
    raise exception 'Only an administrator can decide financial approvals';
  end if;

  return public.decide_financial_approval(p_request, p_decision, p_reason, v_employee);
end;
$$;

grant execute on function public.decide_my_approval(uuid, text, text) to authenticated;

commit;