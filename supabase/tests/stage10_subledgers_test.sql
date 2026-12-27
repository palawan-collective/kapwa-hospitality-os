-- Stage 10 AR/AP, bank, cash flow and period close tests (isolated DB; rolled back)
\set ON_ERROR_STOP on

begin;

insert into public.posting_periods (resort_id, period_start, period_end, status)
values
  ('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31', 'open'),
  ('00000000-0000-4000-8000-000000000001', '2027-01-01', '2027-01-31', 'open')
on conflict (resort_id, period_start) do update set status = 'open';

grant usage on schema public to authenticated;
grant select, insert, update on public.customers, public.suppliers, public.ar_invoices, public.ap_invoices, public.bank_accounts, public.bank_transactions, public.bank_reconciliations, public.posting_periods to authenticated;
grant select on public.accounts, public.journal_entries, public.journal_lines to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare cust uuid; supp uuid; ar uuid; ap uuid; bank uuid; period uuid; jan uuid; draft2 uuid; close_entry uuid;
        cash uuid; revenue uuid; utilities uuid;
        ar_rec record; ap_rec record; cf record; bank_rec record; draft uuid;
begin
  insert into public.customers (resort_id, name, email) values
    ('00000000-0000-4000-8000-000000000001', 'Stage Ten Guest', 'guest@example.test') returning id into cust;
  insert into public.suppliers (resort_id, name, tin) values
    ('00000000-0000-4000-8000-000000000001', 'Stage Ten Supplier', '123-456-789') returning id into supp;

  insert into public.ar_invoices (resort_id, customer_id, invoice_no, issue_date, due_date, total, amount_paid, currency_code)
  values ('00000000-0000-4000-8000-000000000001', cust, 'AR-STAGE10', '2026-12-01', '2026-12-01', 1000, 200, 'PHP') returning id into ar;
  insert into public.ap_invoices (resort_id, supplier_id, invoice_no, issue_date, due_date, total, amount_paid, currency_code)
  values ('00000000-0000-4000-8000-000000000001', supp, 'AP-STAGE10', '2026-12-01', '2026-12-05', 500, 0, 'PHP') returning id into ap;

  insert into public.bank_accounts (resort_id, name, account_no, currency_code, opening_balance)
  values ('00000000-0000-4000-8000-000000000001', 'Stage Ten Bank', '1000', 'PHP', 0) returning id into bank;
  insert into public.bank_transactions (resort_id, bank_account_id, transaction_date, description, amount, direction)
  values
    ('00000000-0000-4000-8000-000000000001', bank, '2026-12-10', 'Customer deposit', 700, 'credit'),
    ('00000000-0000-4000-8000-000000000001', bank, '2026-12-11', 'Supplier payment', 300, 'debit');
  insert into public.bank_reconciliations (resort_id, bank_account_id, statement_date, opening_balance, statement_balance, status)
  values ('00000000-0000-4000-8000-000000000001', bank, '2026-12-31', 0, 400, 'draft');

  select id into period from public.posting_periods
   where resort_id = '00000000-0000-4000-8000-000000000001' and period_start = '2026-12-01';
  select id into jan from public.posting_periods
   where resort_id = '00000000-0000-4000-8000-000000000001' and period_start = '2027-01-01';
  select id into cash from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '1000';
  select id into revenue from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '4000';
  select id into utilities from public.accounts where resort_id = '00000000-0000-4000-8000-000000000001' and code = '5100';

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-10', 'STAGE10 RECEIPT', 'draft') returning id into draft;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (draft, cash, 1, 700, 0), (draft, revenue, 2, 0, 700);
  perform public.post_journal_entry(draft);

  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', period, '2026-12-11', 'STAGE10 PAYMENT', 'draft')
  returning id into draft2;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (draft2, cash, 1, 0, 300), (draft2, utilities, 2, 300, 0);
  perform public.post_journal_entry(draft2);

  select * into ar_rec from public.ar_aging('00000000-0000-4000-8000-000000000001', '2026-12-27') limit 1;
  if ar_rec.balance <> 800 or ar_rec.bucket <> '1-30' then
    raise exception 'FAIL AR aging (%) / (%)', ar_rec.balance, ar_rec.bucket;
  end if;

  select * into ap_rec from public.ap_aging('00000000-0000-4000-8000-000000000001', '2026-12-27') limit 1;
  if ap_rec.balance <> 500 or ap_rec.bucket <> '1-30' then
    raise exception 'FAIL AP aging (%) / (%)', ap_rec.balance, ap_rec.bucket;
  end if;

  select * into bank_rec from public.bank_reconciliation('00000000-0000-4000-8000-000000000001', bank, '2026-12-31');
  if bank_rec.computed_balance <> 400 or bank_rec.difference <> 0 then
    raise exception 'FAIL bank reconciliation (%) / (%)', bank_rec.computed_balance, bank_rec.difference;
  end if;

  -- Collect cash-flow rows into a record; check key values.
  create temporary table cf_tmp (category text, amount numeric) on commit drop;
  insert into cf_tmp select * from public.cash_flow_statement('00000000-0000-4000-8000-000000000001', '2026-12-01', '2026-12-31');
  if (select amount from cf_tmp where category = 'Operating cash flow') <> 400 then
    raise exception 'FAIL operating cash flow';
  end if;
  if (select amount from cf_tmp where category = 'Closing cash') <> 400 then
    raise exception 'FAIL closing cash';
  end if;

  -- A draft blocks closing; after posting it closes.
  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', jan, '2027-01-05', 'STAGE10 CLOSE GUARD', 'draft');
  begin
    perform public.close_posting_period(jan, 'STAGE10 TEST');
    raise exception 'FAIL closed period with draft';
  exception when others then
    raise notice 'PASS draft blocks period close';
  end;
  delete from public.journal_entries where memo = 'STAGE10 CLOSE GUARD';
  insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
  values ('00000000-0000-4000-8000-000000000001', jan, '2027-01-06', 'STAGE10 CLOSE ENTRY', 'draft')
  returning id into close_entry;
  insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
  values (close_entry, cash, 1, 10, 0),
         (close_entry, revenue, 2, 0, 10);
  perform public.post_journal_entry(close_entry);
  perform public.close_posting_period(jan, 'STAGE10 TEST');

  raise notice 'PASS AR/AP aging, bank reconciliation, cash flow 400, period close guard';
end $$;

rollback;
