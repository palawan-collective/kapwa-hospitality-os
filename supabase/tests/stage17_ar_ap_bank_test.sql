-- Stage 17 — AR invoice/payment, AP bill/payment, bank matching, adjustment, approval.
-- Isolated DB; rolled back.

\set ON_ERROR_STOP on

begin;

insert into public.customers (resort_id, name, email) values
  ('00000000-0000-4000-8000-000000000001', 'Isla Verde Corporate Suites', 'ap@ivcorporate.example');

insert into public.suppliers (resort_id, name, tin) values
  ('00000000-0000-4000-8000-000000000001', 'Palawan Power & Utilities', '000-000-000-000');

insert into public.bank_accounts (resort_id, name, account_no, currency_code, opening_balance) values
  ('00000000-0000-4000-8000-000000000001', 'MB Bank Isla Verde', '1234567890', 'PHP', 50000);

grant usage on schema public to authenticated;
grant select, insert, update on public.ar_invoices, public.ap_invoices, public.bank_accounts, public.bank_transactions, public.bank_reconciliations to authenticated;
grant select on public.ar_payments, public.ap_payments, public.bank_reconciliation_adjustments to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true,"resort_id":"00000000-0000-4000-8000-000000000001"}';

do $$
declare
  v_customer uuid;
  v_supplier uuid;
  v_bank uuid;
  v_ar uuid;
  v_ap uuid;
  v_ar_payment uuid;
  v_ap_payment uuid;
  v_txn_ar uuid;
  v_txn_ap uuid;
  v_txn_fee uuid;
  v_recon uuid;
  d record;
begin
  select id into v_customer from public.customers where name = 'Isla Verde Corporate Suites';
  select id into v_supplier from public.suppliers where name = 'Palawan Power & Utilities';
  select id into v_bank from public.bank_accounts where name = 'MB Bank Isla Verde';

  v_ar := public.create_ar_invoice(
    '00000000-0000-4000-8000-000000000001', v_customer, 'AR-2026-12-001', 10000, 'PHP',
    current_date, current_date + 14, '4000', null, null, 'demo AR invoice', 'stage17-ar-invoice'
  );

  v_ar_payment := public.record_ar_payment(
    v_ar, 4000, 'bank', 'AR-001', v_bank, 'stage17-ar-payment'
  );

  v_ap := public.create_ap_bill(
    '00000000-0000-4000-8000-000000000001', v_supplier, 'AP-2026-12-001', 8000, 'PHP',
    current_date, current_date + 15, '5100', null, 'demo AP bill', 'stage17-ap-bill'
  );

  v_ap_payment := public.record_ap_payment(
    v_ap, 3000, 'bank', 'AP-001', v_bank, 'stage17-ap-payment'
  );

  insert into public.bank_transactions (resort_id, bank_account_id, transaction_date, description, amount, direction, source_ref) values
    ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'AR payment AR-001', 4000, 'credit', 'stage17-txn-ar'),
    ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'AP payment AP-001', 3000, 'debit', 'stage17-txn-ap'),
    ('00000000-0000-4000-8000-000000000001', v_bank, current_date, 'Bank maintenance fee', 100, 'debit', 'stage17-txn-fee');

  select id into v_txn_ar from public.bank_transactions where source_ref = 'stage17-txn-ar';
  select id into v_txn_ap from public.bank_transactions where source_ref = 'stage17-txn-ap';
  select id into v_txn_fee from public.bank_transactions where source_ref = 'stage17-txn-fee';

  v_recon := public.create_bank_reconciliation(
    '00000000-0000-4000-8000-000000000001', v_bank, current_date, 50900, 'stage17-recon'
  );

  select * into d from public.bank_reconciliation_detail(v_recon);
  assert abs(d.difference - (-100)) < 0.005, 'expected bank difference -100, got ' || d.difference;
  assert d.unmatched_count = 3, 'expected 3 unmatched before matching, got ' || d.unmatched_count;

  perform public.match_bank_transaction(v_txn_ar, v_ar_payment, v_ar, 4000);
  perform public.match_bank_transaction(v_txn_ap, v_ap_payment, v_ap, 3000);

  select * into d from public.bank_reconciliation_detail(v_recon);
  assert d.difference = -100, 'expected difference -100 after matches';
  assert d.matched_count = 2, 'expected 2 matched, got ' || d.matched_count;
  assert d.unmatched_count = 1, 'expected 1 unmatched fee, got ' || d.unmatched_count;

  -- The bank fee is unrecorded in the GL; post an approved adjustment and ignore the item.
  perform public.adjust_bank_reconciliation(v_recon, 'Bank maintenance fee not yet recorded in GL', '00000000-0000-4000-8000-000000000080');
  perform public.ignore_bank_transaction(v_txn_fee, 'Unrecorded bank fee covered by approved adjustment', '00000000-0000-4000-8000-000000000080');

  select * into d from public.bank_reconciliation_detail(v_recon);
  assert abs(d.difference) < 0.005, 'expected reconciled difference 0, got ' || d.difference;
  assert d.unmatched_count = 0, 'expected 0 unmatched after ignore';
  assert d.matched_count = 2, 'expected 2 matched after ignore';

  perform public.approve_bank_reconciliation(v_recon, '00000000-0000-4000-8000-000000000080');

  -- AR/AP aging and ledger proof.
  assert (select balance from public.ar_aging('00000000-0000-4000-8000-000000000001', current_date) where invoice_id = v_ar) = 6000, 'AR aging should be 6000';
  assert (select balance from public.ap_aging('00000000-0000-4000-8000-000000000001', current_date) where invoice_id = v_ap) = 5000, 'AP aging should be 5000';
  assert abs((select coalesce(sum(balance), 0) from public.trial_balance('00000000-0000-4000-8000-000000000001', current_date - 30, current_date)) ) < 0.01, 'trial balance must balance';

  raise notice 'PASS Stage 17: AR invoice/payment, AP bill/payment, bank matching, adjustment, approval, trial balance';
end $$;

rollback;