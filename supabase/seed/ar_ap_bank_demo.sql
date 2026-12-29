-- Isla Verde demo seed: realistic AR/AP/bank records for the Financial Console.
-- Run once on the clean local demo. All records are fictional.

begin;

insert into public.customers (resort_id, name, email)
select '00000000-0000-4000-8000-000000000001', v.name, v.email
from (values
  ('Isla Verde Corporate Suites', 'ap@ivcorporate.example'),
  ('Palawan Dive Resort', 'reservations@palawan-dive.example'),
  ('Bonifacio Events', 'hello@bonifacioevents.example')
) as v(name, email)
where not exists (select 1 from public.customers c where c.resort_id = '00000000-0000-4000-8000-000000000001' and c.name = v.name);

insert into public.suppliers (resort_id, name, tin)
select '00000000-0000-4000-8000-000000000001', v.name, v.tin
from (values
  ('Palawan Power & Utilities', '000-000-000-000'),
  ('Island Seafood Supply', '000-000-000-001'),
  ('Sunrise Laundry', '000-000-000-002')
) as v(name, tin)
where not exists (select 1 from public.suppliers s where s.resort_id = '00000000-0000-4000-8000-000000000001' and s.name = v.name);

insert into public.bank_accounts (resort_id, name, account_no, currency_code, opening_balance)
select '00000000-0000-4000-8000-000000000001', v.name, v.account_no, 'PHP', v.balance
from (values
  ('MB Bank Isla Verde', '1234567890', 50000)
) as v(name, account_no, balance)
where not exists (select 1 from public.bank_accounts b where b.resort_id = '00000000-0000-4000-8000-000000000001' and b.name = v.name);

do $$
declare
  v_corporate uuid;
  v_dive uuid;
  v_events uuid;
  v_power uuid;
  v_seafood uuid;
  v_laundry uuid;
  v_bank uuid;
  v_ar uuid;
  v_ap uuid;
  v_ar_payment uuid;
  v_ap_payment uuid;
begin
  select id into v_corporate from public.customers where name = 'Isla Verde Corporate Suites';
  select id into v_dive from public.customers where name = 'Palawan Dive Resort';
  select id into v_events from public.customers where name = 'Bonifacio Events';
  select id into v_power from public.suppliers where name = 'Palawan Power & Utilities';
  select id into v_seafood from public.suppliers where name = 'Island Seafood Supply';
  select id into v_laundry from public.suppliers where name = 'Sunrise Laundry';
  select id into v_bank from public.bank_accounts where name = 'MB Bank Isla Verde';

  if not exists (select 1 from public.ar_invoices where invoice_no = 'AR-2026-12-001') then
    v_ar := public.create_ar_invoice(
      '00000000-0000-4000-8000-000000000001', v_corporate, 'AR-2026-12-001', 10000, 'PHP',
      date '2026-12-01', date '2026-12-15', '4000', null, null, 'SEED AR corporate suite', 'seed-ar-001'
    );
    v_ar_payment := public.record_ar_payment(
      v_ar, 4000, 'bank', 'AR-001', v_bank, 'seed-ar-pay-001'
    );
  end if;

  if not exists (select 1 from public.ar_invoices where invoice_no = 'AR-2026-12-002') then
    v_ar := public.create_ar_invoice(
      '00000000-0000-4000-8000-000000000001', v_dive, 'AR-2026-12-002', 5000, 'PHP',
      date '2026-12-05', date '2026-12-20', '4100', null, null, 'SEED AR dive resort', 'seed-ar-002'
    );
    v_ar_payment := public.record_ar_payment(
      v_ar, 5000, 'bank', 'AR-002', v_bank, 'seed-ar-pay-002'
    );
  end if;

  if not exists (select 1 from public.ap_invoices where invoice_no = 'AP-2026-12-001') then
    v_ap := public.create_ap_bill(
      '00000000-0000-4000-8000-000000000001', v_power, 'AP-2026-12-001', 8000, 'PHP',
      date '2026-12-02', date '2026-12-17', '5100', null, 'SEED AP power utility', 'seed-ap-001'
    );
    v_ap_payment := public.record_ap_payment(
      v_ap, 3000, 'bank', 'AP-001', v_bank, 'seed-ap-pay-001'
    );
  end if;

  if not exists (select 1 from public.ap_invoices where invoice_no = 'AP-2026-12-002') then
    v_ap := public.create_ap_bill(
      '00000000-0000-4000-8000-000000000001', v_seafood, 'AP-2026-12-002', 4500, 'PHP',
      date '2026-12-08', date '2026-12-23', '5000', null, 'SEED AP seafood', 'seed-ap-002'
    );
    v_ap_payment := public.record_ap_payment(
      v_ap, 4500, 'cash', 'AP-002', null, 'seed-ap-pay-002'
    );
  end if;

  if not exists (select 1 from public.bank_transactions where source_ref = 'SEED-BANK-AR-001') then
    insert into public.bank_transactions (resort_id, bank_account_id, transaction_date, description, amount, direction, source_ref)
    values ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'AR payment AR-001', 4000, 'credit', 'SEED-BANK-AR-001');
  end if;

  if not exists (select 1 from public.bank_transactions where source_ref = 'SEED-BANK-AP-001') then
    insert into public.bank_transactions (resort_id, bank_account_id, transaction_date, description, amount, direction, source_ref)
    values ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'AP payment AP-001', 3000, 'debit', 'SEED-BANK-AP-001');
  end if;

  if not exists (select 1 from public.bank_transactions where source_ref = 'SEED-BANK-AR-002') then
    insert into public.bank_transactions (resort_id, bank_account_id, transaction_date, description, amount, direction, source_ref)
    values ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'AR payment AR-002', 5000, 'credit', 'SEED-BANK-AR-002');
  end if;

  if not exists (select 1 from public.journal_entries where memo = 'Bank maintenance fee' and entry_date = current_date) then
    perform public._post_journal(
      '00000000-0000-4000-8000-000000000001',
      'Bank maintenance fee',
      jsonb_build_array(
        jsonb_build_object('account_id', public._account_id('00000000-0000-4000-8000-000000000001','5100'), 'debit', 100, 'credit', 0),
        jsonb_build_object('account_id', public._account_id('00000000-0000-4000-8000-000000000001','1010'), 'debit', 0, 'credit', 100)
      ),
      current_date
    );
  end if;

  if not exists (select 1 from public.bank_transactions where source_ref = 'SEED-BANK-FEE-001') then
    insert into public.bank_transactions (resort_id, bank_account_id, transaction_date, description, amount, direction, source_ref)
    values ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'Bank maintenance fee', 100, 'debit', 'SEED-BANK-FEE-001');
  end if;

  if not exists (select 1 from public.bank_reconciliations where bank_account_id = v_bank and statement_date = current_date) then
    perform public.create_bank_reconciliation(
      '00000000-0000-4000-8000-000000000001', v_bank, current_date, 55900, 'seed-recon-001'
    );
  end if;
end $$;

commit;