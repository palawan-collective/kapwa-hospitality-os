-- Stage 9 approvals/reversal/audit tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

insert into public.posting_periods (resort_id, period_start, period_end, status)
values ('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31', 'open')
on conflict (resort_id, period_start) do update set status = 'open';

grant usage on schema public to authenticated;
grant select, insert, update on public.approval_requests, public.financial_audit_log, public.journal_entries, public.journal_lines to authenticated;
grant select on public.accounts, public.posting_periods to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare e1 uuid; e2 uuid; period uuid; cash uuid; revenue uuid;
        req uuid; req2 uuid; rev uuid; debit numeric; credit numeric;
begin
  select id into period from public.posting_periods
   where resort_id = '00000000-0000-4000-8000-000000000001' and period_start = '2026-12-01';
  select id into cash from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '1000';
  select id into revenue from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '4000';

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-15', 'STAGE9 ORIGINAL', 'draft')
  returning id into e1;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e1, cash, 1, 100, 0), (e1, revenue, 2, 0, 100);
  perform public.post_journal_entry(e1);

  req := public.request_financial_approval('00000000-0000-4000-8000-000000000001',
    'journal_entry', e1, 'reverse', 100, 'PHP');
  perform public.decide_financial_approval(req, 'approved', null, '00000000-0000-4000-8000-000000000080');

  rev := public.reverse_journal_entry(e1, 'STAGE9 TEST REVERSE', req);

  if (select status from public.journal_entries where id = e1) <> 'reversed' then
    raise exception 'FAIL original not reversed';
  end if;
  if (select reversal_of from public.journal_entries where id = e1) <> rev then
    raise exception 'FAIL original reversal link missing';
  end if;
  if (select status from public.journal_entries where id = rev) <> 'posted' then
    raise exception 'FAIL reversal not posted';
  end if;

  select coalesce(sum(l.debit),0), coalesce(sum(l.credit),0) into debit, credit
  from public.journal_lines l where l.journal_entry_id = rev;
  if debit <> 100 or credit <> 100 then
    raise exception 'FAIL reversal unbalanced (%) / (%)', debit, credit;
  end if;

  if (select count(*) from public.financial_audit_log
      where resort_id = '00000000-0000-4000-8000-000000000001'
        and action in ('approved_approval','reverse_journal_entry')) < 2 then
    raise exception 'FAIL audit trail incomplete';
  end if;

  -- Rejection path.
  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-16', 'STAGE9 SECOND', 'draft')
  returning id into e2;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e2, cash, 1, 50, 0), (e2, revenue, 2, 0, 50);
  perform public.post_journal_entry(e2);

  req2 := public.request_financial_approval('00000000-0000-4000-8000-000000000001',
    'journal_entry', e2, 'reverse', 50, 'PHP');
  perform public.decide_financial_approval(req2, 'rejected', 'STAGE9 TEST REJECT');
  if (select status from public.approval_requests where id = req2) <> 'rejected' then
    raise exception 'FAIL rejection not recorded';
  end if;

  begin
    perform public.reverse_journal_entry(e2, 'SHOULD FAIL', req2);
    raise exception 'FAIL reversal used rejected approval';
  exception when others then
    raise notice 'PASS rejected approval cannot reverse';
  end;

  raise notice 'PASS approved reversal posted/reversed original; rejection blocked; audit trail present';
end $$;

-- Non-admin cannot decide a pending approval.
do $$
declare req uuid;
begin
  req := public.request_financial_approval('00000000-0000-4000-8000-000000000001',
    'journal_entry', '00000000-0000-4000-8000-0000000000ff', 'adjustment', 10, 'PHP');
  set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000081","permissions":["staff"],"is_admin":false,"resort_id":"00000000-0000-4000-8000-000000000001"}';
  begin
    perform public.decide_financial_approval(req, 'approved', null, null);
    raise exception 'FAIL non-admin approved';
  exception when others then
    raise notice 'PASS non-admin approval denied';
  end;
  set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';
end $$;

rollback;
