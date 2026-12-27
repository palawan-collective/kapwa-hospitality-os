-- Stage 9 — authorised approval gates, approved reversals, and audit trail.

begin;

create table if not exists public.approval_requests (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  entity_type text not null check (entity_type in ('journal_entry','payment','refund','adjustment')),
  entity_id uuid not null,
  action text not null check (action in ('post','refund','adjustment','reverse')),
  amount numeric(14,2),
  currency_code char(3) references public.currencies(code),
  requested_by uuid,
  status text not null default 'pending' check (status in ('pending','approved','rejected','processed')),
  approved_by uuid,
  approved_at timestamptz,
  rejection_reason text,
  created_at timestamptz not null default now(),
  check (action <> 'reverse' or amount is not null)
);

create table if not exists public.financial_audit_log (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  actor uuid,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists approval_requests_resort_idx
  on public.approval_requests(resort_id, status, created_at);
create index if not exists financial_audit_log_resort_idx
  on public.financial_audit_log(resort_id, created_at desc);

alter table public.approval_requests enable row level security;
alter table public.financial_audit_log enable row level security;

drop policy if exists approval_requests_select on public.approval_requests;
drop policy if exists approval_requests_admin_write on public.approval_requests;
drop policy if exists financial_audit_log_select on public.financial_audit_log;

create policy approval_requests_select on public.approval_requests
  for select to authenticated using (resort_id = public.current_resort_id());
create policy approval_requests_admin_write on public.approval_requests
  for all to authenticated using (is_admin()) with check (is_admin());

create policy financial_audit_log_select on public.financial_audit_log
  for select to authenticated using (resort_id = public.current_resort_id());

drop policy if exists financial_audit_log_admin_insert on public.financial_audit_log;
create policy financial_audit_log_admin_insert on public.financial_audit_log
  for insert to authenticated with check (is_admin());

create or replace function public.request_financial_approval(
  p_resort uuid,
  p_entity_type text,
  p_entity_id uuid,
  p_action text,
  p_amount numeric,
  p_currency char(3),
  p_requested_by uuid default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_id uuid;
begin
  insert into public.approval_requests
    (resort_id, entity_type, entity_id, action, amount, currency_code, requested_by)
  values (p_resort, p_entity_type, p_entity_id, p_action, p_amount, p_currency, p_requested_by)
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

  select * into r from public.approval_requests where id = p_request for update;
  if not found then raise exception 'Approval request not found'; end if;
  if r.status <> 'pending' then raise exception 'Approval request is not pending'; end if;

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

create or replace function public.reverse_journal_entry(
  p_entry uuid,
  p_reason text,
  p_approval_id uuid
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare e public.journal_entries;
a public.approval_requests;
period public.posting_periods;
new_entry uuid;
begin
  select * into e from public.journal_entries where id = p_entry for update;
  if not found then raise exception 'Journal entry not found'; end if;
  if e.status <> 'posted' then raise exception 'Only posted entries can be reversed'; end if;

  select * into a from public.approval_requests where id = p_approval_id;
  if not found or a.status <> 'approved' then raise exception 'Approved reversal request required'; end if;
  if a.entity_type <> 'journal_entry' or a.entity_id <> p_entry or a.action <> 'reverse' then
    raise exception 'Approval request does not match this reversal';
  end if;

  select * into period from public.posting_periods
  where resort_id = e.resort_id and status = 'open'
    and period_start <= current_date and current_date <= period_end
  order by period_start desc limit 1;
  if not found then raise exception 'No open posting period for current date'; end if;

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status, reversal_of)
  values (e.resort_id, period.id, current_date, 'Reversal: ' || p_reason, 'draft', p_entry)
  returning id into new_entry;

  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  select new_entry, l.account_id,
         row_number() over (order by l.line_no),
         l.credit, l.debit
  from public.journal_lines l
  where l.journal_entry_id = p_entry;

  perform public.post_journal_entry(new_entry);

  update public.journal_entries
  set status = 'reversed', reversal_of = new_entry
  where id = p_entry;

  insert into public.financial_audit_log
    (resort_id, action, entity_type, entity_id, actor, payload)
  values (e.resort_id, 'reverse_journal_entry', 'journal_entry', p_entry, null,
          jsonb_build_object('reversal_entry', new_entry, 'reason', p_reason, 'approval', p_approval_id));
  return new_entry;
end;
$$;

commit;
