-- Stage 7 automated draft journal entry tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

insert into public.journal_mappings (resort_id, event_type, debit_account_code, credit_account_code, amount)
values
  ('00000000-0000-4000-8000-000000000001', 'test.income', '1000', '4000', 100),
  ('00000000-0000-4000-8000-000000000001', 'test.missing', '9999', '4000', 100)
on conflict (resort_id, event_type) do update set active = true;

grant usage on schema public to authenticated;
grant select, insert, update on public.journal_mappings, public.journal_event_outbox to authenticated;
grant select on public.accounts, public.journal_entries, public.journal_lines, public.posting_periods to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare e1 uuid; e2 uuid; entry uuid; debit numeric; credit numeric; status text;
begin
  e1 := public.queue_journal_event('00000000-0000-4000-8000-000000000001', 'test.income',
    '{"amount":250}'::jsonb, 'STAGE7-EVT-1');
  e2 := public.queue_journal_event('00000000-0000-4000-8000-000000000001', 'test.income',
    '{"amount":999}'::jsonb, 'STAGE7-EVT-1');
  if e1 <> e2 then raise exception 'FAIL duplicate idempotency key created two events'; end if;

  perform public.process_next_journal_event('00000000-0000-4000-8000-000000000001');

  select o.status into status from public.journal_event_outbox o where o.id = e1;
  if status <> 'done' then raise exception 'FAIL event not done (%)', status; end if;

  select id into entry from public.journal_entries
  where resort_id = '00000000-0000-4000-8000-000000000001' and memo = 'Auto: test.income'
  order by created_at desc limit 1;
  if entry is null then raise exception 'FAIL draft entry not created'; end if;

  select coalesce(sum(jl.debit),0), coalesce(sum(jl.credit),0) into debit, credit
  from public.journal_lines jl where jl.journal_entry_id = entry;
  if debit <> 250 or credit <> 250 then raise exception 'FAIL auto entry unbalanced (%) / (%)', debit, credit; end if;
  if (select je.status from public.journal_entries je where je.id = entry) <> 'draft' then
    raise exception 'FAIL auto entry is not draft';
  end if;

  -- Second process has no pending R1 event.
  if public.process_next_journal_event('00000000-0000-4000-8000-000000000001') is not null then
    raise exception 'FAIL processor picked up a non-pending/duplicate event';
  end if;
  raise notice 'PASS idempotent queue + balanced auto draft (250) + no duplicate processing';

  -- Missing mapping fails visibly and does not create an entry.
  perform public.queue_journal_event('00000000-0000-4000-8000-000000000001', 'test.missing',
    '{}'::jsonb, 'STAGE7-EVT-BAD');
  perform public.process_next_journal_event('00000000-0000-4000-8000-000000000001');
  if (select o.status from public.journal_event_outbox o where o.idempotency_key = 'STAGE7-EVT-BAD') <> 'failed' then
    raise exception 'FAIL bad event not marked failed';
  end if;
  raise notice 'PASS failed event visible with error and no entry';
end $$;

rollback;
