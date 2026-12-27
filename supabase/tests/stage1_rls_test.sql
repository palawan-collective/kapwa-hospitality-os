-- Stage 1 RLS acceptance tests (isolated test DB; all writes rolled back)
\set ON_ERROR_STOP on

-- Test-only grants: prove RLS denies, not missing table privileges.
grant usage on schema public to anon;
grant select, insert, update, delete on public.orders to anon;
grant select, insert, update, delete on public.guest_requests to anon;
grant select, insert, update, delete on public.guest_reviews to anon;
grant select, insert, update, delete on public.guest_payment_submissions to anon;
grant select, insert, update, delete on public.time_entries to anon;
grant select, insert, update, delete on public.expenses to anon;
grant select, insert, update, delete on public.guest_faq_memory to anon;
grant usage on schema public to authenticated;
grant usage on schema auth to authenticated, anon;
grant all on all tables in schema public to authenticated;

create or replace function public.stage1_test_expect_denied(label text, q text)
returns void language plpgsql as $$
declare n int;
begin
  begin
    execute q;
    get diagnostics n = row_count;
    if n <> 0 then
      raise exception 'FAIL %: % rows affected', label, n;
    end if;
    raise notice 'PASS % denied (0 rows)', label;
  exception when insufficient_privilege then
    raise notice 'PASS % denied (privilege revoked)', label;
  end;
end $$;

create or replace function public.stage1_test_expect_insert_denied(label text, q text)
returns void language plpgsql as $$
begin
  begin
    execute q;
    raise exception 'FAIL %: insert was allowed', label;
  exception when insufficient_privilege then
    raise notice 'PASS % denied (privilege/RLS)', label;
  end;
end $$;

BEGIN;
SET LOCAL ROLE anon;
SET LOCAL request.jwt.claims = '{"role":"anon"}';

select public.stage1_test_expect_denied('anon update expenses',
  'UPDATE public.expenses SET amount = amount WHERE id = (SELECT id FROM expenses LIMIT 1)');

select public.stage1_test_expect_denied('anon delete orders',
  'DELETE FROM public.orders WHERE id = (SELECT id FROM orders LIMIT 1)');

select public.stage1_test_expect_insert_denied('anon insert time_entries',
  'INSERT INTO public.time_entries (employee_id, entry_date, clock_in, updated_at)
   VALUES (''00000000-0000-4000-8000-000000000080'', CURRENT_DATE, now(), now())');

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.guest_payment_submissions
    (booking_id, room_id, unit_name, guest_name, method, amount, reference, proof_image,
     agreed_to_charges, agreed_at, status)
  VALUES
    ('00000000-0000-4000-8000-000000000070','00000000-0000-4000-8000-000000000040',
     'A-101','Test Guest','cash',100,'TEST-PAY','data:image/png;base64,',
     true, now(), 'pending');
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: anon guest payment insert did not work (% rows)', n; END IF;

  PERFORM public.stage1_test_expect_denied('anon update guest payment submission',
    'UPDATE public.guest_payment_submissions SET amount = 1 WHERE booking_id = ''00000000-0000-4000-8000-000000000070''');
  RAISE NOTICE 'PASS anon guest payment insert allowed; update denied';
END $$;

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.orders (order_type, items, total, guest_name, room_id, staff_name, tax_details)
  VALUES ('WalkIn','[]',0,'Test Guest','00000000-0000-4000-8000-000000000040','Staff','{}'::jsonb);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: anon guest order insert did not work (% rows)', n; END IF;

  UPDATE public.orders SET total = 1 WHERE room_id = '00000000-0000-4000-8000-000000000040';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: anon could update orders (% rows)', n; END IF;

  DELETE FROM public.orders WHERE room_id = '00000000-0000-4000-8000-000000000040';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: anon could delete orders (% rows)', n; END IF;
  RAISE NOTICE 'PASS anon guest order insert allowed; update/delete denied';
END $$;

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.guest_requests (booking_id, guest_name, request_type, details)
  VALUES ('00000000-0000-4000-8000-000000000070','Test Guest','Cleaning','Test request');
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: anon guest request insert did not work (% rows)', n; END IF;

  UPDATE public.guest_requests SET status = 'completed'
  WHERE booking_id = '00000000-0000-4000-8000-000000000070';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: anon could update guest request (% rows)', n; END IF;
  RAISE NOTICE 'PASS anon guest request insert allowed; update denied';
END $$;

select public.stage1_test_expect_insert_denied('anon insert guest_faq_memory',
  'INSERT INTO public.guest_faq_memory (question, answer, active) VALUES (''Test question'',''Test answer'',true)');

select public.stage1_test_expect_denied('anon update guest_faq_memory',
  'UPDATE public.guest_faq_memory SET answer = ''changed'' WHERE question = ''Test question''');

select public.stage1_test_expect_denied('anon delete guest_faq_memory',
  'DELETE FROM public.guest_faq_memory WHERE question = ''Test question''');

ROLLBACK;

-- Authenticated role with no staff identity proves RLS (grants remain, policy denies).
BEGIN;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims = '{"role":"authenticated"}';

select public.stage1_test_expect_denied('authenticated no-staff update expenses',
  'UPDATE public.expenses SET amount = amount WHERE id = (SELECT id FROM expenses LIMIT 1)');

select public.stage1_test_expect_denied('authenticated no-staff delete orders',
  'DELETE FROM public.orders WHERE id = (SELECT id FROM orders LIMIT 1)');

ROLLBACK;

BEGIN;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000080","permissions":["admin"],"is_admin":true}';

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.time_entries (employee_id, entry_date, clock_in, updated_at)
  VALUES ('00000000-0000-4000-8000-000000000080', CURRENT_DATE, now(), now());
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: admin time insert failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS admin time insert allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  UPDATE public.expenses SET amount = amount WHERE id = (SELECT id FROM expenses LIMIT 1);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: admin expense update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS admin expense update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  UPDATE public.settings SET bot_enabled = true WHERE id = '00000000-0000-4000-8000-000000000010';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: admin settings update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS admin settings update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.guest_faq_memory (question, answer, active)
  VALUES ('Staff FAQ test','Staff answer',true);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: staff FAQ insert failed (% rows)', n; END IF;
  UPDATE public.guest_faq_memory SET answer = 'staff changed'
  WHERE question = 'Staff FAQ test';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: staff FAQ update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS staff FAQ insert/update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  UPDATE public.guest_requests SET status = 'staff_test'
  WHERE booking_id = '00000000-0000-4000-8000-000000000070';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: staff guest request update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS staff guest request update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  UPDATE public.orders SET total = total WHERE id = (SELECT id FROM orders LIMIT 1);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: staff order update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS staff order update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.guest_payment_submissions
    (booking_id, room_id, unit_name, guest_name, method, amount, reference, proof_image,
     agreed_to_charges, agreed_at, status)
  VALUES
    ('00000000-0000-4000-8000-000000000070','00000000-0000-4000-8000-000000000040',
     'A-101','Test Guest','cash',200,'STAFF-PAY','data:image/png;base64,',
     true, now(), 'pending');
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: staff payment insert failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS staff payment insert allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  UPDATE public.menu_items SET price = price WHERE id = (SELECT id FROM menu_items LIMIT 1);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: staff menu update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS staff menu update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  UPDATE public.units SET unit_name = unit_name WHERE id = (SELECT id FROM units LIMIT 1);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n < 1 THEN RAISE EXCEPTION 'FAIL: staff unit update failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS staff unit update allowed';
END $$;

DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.weekly_schedules (employee_id, schedule_date, time_in, time_out)
  VALUES ('00000000-0000-4000-8000-000000000080', CURRENT_DATE, '08:00', '16:00');
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: admin schedule insert failed (% rows)', n; END IF;
  RAISE NOTICE 'PASS admin schedule insert allowed';
END $$;

ROLLBACK;

BEGIN;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims = '{"role":"authenticated","employee_id":"00000000-0000-4000-8000-000000000081","permissions":["rooms","guest"],"is_admin":false}';

select public.stage1_test_expect_denied('non-admin update settings',
  'UPDATE public.settings SET bot_enabled = true WHERE id = ''00000000-0000-4000-8000-000000000010''');

ROLLBACK;

drop function if exists public.stage1_test_expect_denied(text,text);
drop function if exists public.stage1_test_expect_insert_denied(text,text);
