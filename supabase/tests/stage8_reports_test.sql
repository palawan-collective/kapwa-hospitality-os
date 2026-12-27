-- Stage 8 trial balance / GL P&L / balance sheet tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

insert into public.posting_periods (resort_id, period_start, period_end, status)
values ('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31', 'open')
on conflict (resort_id, period_start) do update set status = 'open';

grant usage on schema public to authenticated;
grant select, insert, update on public.journal_entries, public.journal_lines to authenticated;
grant select on public.accounts, public.posting_periods to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare e1 uuid; e2 uuid; period uuid; cash uuid; revenue uuid; utilities uuid;
        tb record; tb_debit numeric; tb_credit numeric; pnl record; bs record;
begin
  select id into period from public.posting_periods
   where resort_id = '00000000-0000-4000-8000-000000000001' and period_start = '2026-12-01';
  select id into cash from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '1000';
  select id into revenue from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '4000';
  select id into utilities from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '5100';

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-10', 'STAGE8 SALE', 'draft')
  returning id into e1;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e1, cash, 1, 500, 0), (e1, revenue, 2, 0, 500);
  perform public.post_journal_entry(e1);

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-11', 'STAGE8 UTILITY', 'draft')
  returning id into e2;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (e2, cash, 1, 0, 200), (e2, utilities, 2, 200, 0);
  perform public.post_journal_entry(e2);

  select * into tb from public.trial_balance('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31');
  select coalesce(sum(debit),0), coalesce(sum(credit),0) into tb_debit, tb_credit
  from public.trial_balance('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31');
  if tb_debit <> 700 or tb_credit <> 700 then
    raise exception 'FAIL trial balance (%) / (%)', tb_debit, tb_credit;
  end if;

  select * into pnl from public.pnl_gl_summary('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31');
  if round(pnl.revenue,2) <> 500 or round(pnl.expenses,2) <> 200 or round(pnl.net_profit,2) <> 300 then
    raise exception 'FAIL P&L revenue % expenses % net %', pnl.revenue, pnl.expenses, pnl.net_profit;
  end if;

  select * into bs from public.balance_sheet_summary('00000000-0000-4000-8000-000000000001', '2026-12-31');
  if round(bs.assets,2) <> 300 or round(bs.net_profit,2) <> 300 or round(bs.difference,2) <> 0 then
    raise exception 'FAIL balance sheet assets % net % diff %', bs.assets, bs.net_profit, bs.difference;
  end if;

  raise notice 'PASS trial balance 700/700, P&L 500/200/300, balance sheet difference 0';
end $$;

rollback;
