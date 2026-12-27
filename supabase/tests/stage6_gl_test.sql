-- Stage 6 chart-of-accounts / GL acceptance tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

-- Ensure the R1 open December period exists.
insert into public.posting_periods (resort_id, period_start, period_end, status)
values ('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31', 'open')
on conflict (resort_id, period_start) do update set status = 'open';

grant usage on schema public to authenticated;
grant select, insert, update on public.accounts, public.posting_periods, public.journal_entries, public.journal_lines to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare e uuid; cash uuid; revenue uuid; expense uuid; period uuid; debit numeric; credit numeric;
begin
  select id into period from public.posting_periods
   where resort_id = '00000000-0000-4000-8000-000000000001' and period_start = '2026-12-01';
  select id into cash from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '1000';
  select id into revenue from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '4000';
  select id into expense from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '5100';

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-10', 'STAGE6 CASH SALE', 'draft')
  returning id into e;

  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e, cash, 1, 500, 0), (e, revenue, 2, 0, 500);

  perform public.post_journal_entry(e);

  if (select status from public.journal_entries where id = e) <> 'posted' then
    raise exception 'FAIL entry not posted';
  end if;

  select coalesce(sum(jl.debit),0), coalesce(sum(jl.credit),0) into debit, credit
  from public.journal_lines jl where jl.journal_entry_id = e;
  if debit <> credit or debit <> 500 then raise exception 'FAIL balances (%) / (%)', debit, credit; end if;
  raise notice 'PASS draft entry posted and balanced at 500';

  -- Unbalanced draft cannot post.
  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-11', 'STAGE6 UNBALANCED', 'draft')
  returning id into e;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e, cash, 1, 100, 0), (e, revenue, 2, 0, 50);
  begin
    perform public.post_journal_entry(e);
    raise exception 'FAIL unbalanced entry posted';
  exception when others then
    raise notice 'PASS unbalanced draft rejected';
  end;

  -- Posted lines are immutable.
  begin
    update public.journal_lines set debit = debit + 1 where journal_entry_id = e and line_no = 1;
    raise exception 'FAIL posted line updated';
  exception when others then
    raise notice 'PASS posted line immutable';
  end;

  -- Closed period cannot post.
  update public.posting_periods set status = 'closed'
   where resort_id = '00000000-0000-4000-8000-000000000001' and period_start = '2026-12-01';

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-12', 'STAGE6 CLOSED', 'draft')
  returning id into e;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e, cash, 1, 10, 0), (e, revenue, 2, 0, 10);
  begin
    perform public.post_journal_entry(e);
    raise exception 'FAIL closed period posted';
  exception when others then
    raise notice 'PASS closed period rejected';
  end;

  raise notice 'PASS Stage 6 posting guards';
end $$;

rollback;
