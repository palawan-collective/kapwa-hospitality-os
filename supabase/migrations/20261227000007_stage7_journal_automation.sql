-- Stage 7 — automated balanced draft journal entries via an outbox.
-- Events are queued idempotently; a processor creates a draft entry from an active
-- account mapping. Failures are visible with attempts/error and can be retried.

begin;

create table if not exists public.journal_mappings (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  event_type text not null,
  debit_account_code text not null,
  credit_account_code text not null,
  amount numeric(14,2) not null check (amount > 0),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (resort_id, event_type)
);

create table if not exists public.journal_event_outbox (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  event_type text not null,
  payload jsonb not null default '{}'::jsonb,
  idempotency_key text not null,
  status text not null default 'pending' check (status in ('pending','processing','done','failed')),
  attempts integer not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  processed_at timestamptz,
  unique (resort_id, idempotency_key)
);

create index if not exists journal_event_outbox_pending_idx
  on public.journal_event_outbox(resort_id, status, created_at);
create index if not exists journal_mappings_resort_idx
  on public.journal_mappings(resort_id);

alter table public.journal_mappings enable row level security;
alter table public.journal_event_outbox enable row level security;

drop policy if exists journal_mappings_select on public.journal_mappings;
drop policy if exists journal_mappings_admin_write on public.journal_mappings;
drop policy if exists journal_outbox_select on public.journal_event_outbox;
drop policy if exists journal_outbox_admin_write on public.journal_event_outbox;

create policy journal_mappings_select on public.journal_mappings
  for select to authenticated using (resort_id = public.current_resort_id());
create policy journal_mappings_admin_write on public.journal_mappings
  for all to authenticated using (is_admin()) with check (is_admin());

create policy journal_outbox_select on public.journal_event_outbox
  for select to authenticated using (resort_id = public.current_resort_id());
create policy journal_outbox_admin_write on public.journal_event_outbox
  for all to authenticated using (is_admin()) with check (is_admin());

create or replace function public.queue_journal_event(
  p_resort uuid,
  p_event_type text,
  p_payload jsonb,
  p_idempotency_key text
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare v_id uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;
  insert into public.journal_event_outbox (resort_id, event_type, payload, idempotency_key)
  values (p_resort, p_event_type, coalesce(p_payload, '{}'::jsonb), p_idempotency_key)
  on conflict (resort_id, idempotency_key) do nothing;

  select id into v_id from public.journal_event_outbox
  where resort_id = p_resort and idempotency_key = p_idempotency_key;
  return v_id;
end;
$$;

create or replace function public.process_next_journal_event(p_resort uuid)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  e public.journal_event_outbox;
  m public.journal_mappings;
  period public.posting_periods;
  debit_account uuid;
  credit_account uuid;
  amount numeric;
  entry uuid;
begin
  select * into e
  from public.journal_event_outbox
  where resort_id = p_resort and status = 'pending'
  order by created_at
  limit 1
  for update;

  if not found then return null; end if;

  update public.journal_event_outbox
  set status = 'processing', attempts = attempts + 1
  where id = e.id;

  select * into m from public.journal_mappings
  where resort_id = p_resort and event_type = e.event_type and active;

  if not found then
    update public.journal_event_outbox
    set status = 'failed', last_error = 'No active journal mapping', processed_at = now()
    where id = e.id;
    return e.id;
  end if;

  select id into debit_account from public.accounts
  where resort_id = p_resort and code = m.debit_account_code and active;
  select id into credit_account from public.accounts
  where resort_id = p_resort and code = m.credit_account_code and active;

  if debit_account is null or credit_account is null then
    update public.journal_event_outbox
    set status = 'failed', last_error = 'Mapping account not found or inactive', processed_at = now()
    where id = e.id;
    return e.id;
  end if;

  begin
    amount := coalesce((e.payload->>'amount')::numeric, m.amount);
    if amount <= 0 then raise exception 'Event amount must be positive'; end if;

    select * into period from public.posting_periods
    where resort_id = p_resort and status = 'open'
      and period_start <= current_date and current_date <= period_end
    order by period_start desc limit 1;

    if not found then
      raise exception 'No open posting period for current date';
    end if;

    insert into public.journal_entries (resort_id, period_id, entry_date, memo, status)
    values (p_resort, period.id, current_date, 'Auto: ' || e.event_type, 'draft')
    returning id into entry;

    insert into public.journal_lines (journal_entry_id, account_id, line_no, debit, credit)
    values (entry, debit_account, 1, amount, 0),
           (entry, credit_account, 2, 0, amount);

    update public.journal_event_outbox
    set status = 'done', last_error = null, processed_at = now()
    where id = e.id;
    return e.id;
  exception when others then
    update public.journal_event_outbox
    set status = 'failed', last_error = SQLERRM, processed_at = now()
    where id = e.id;
    return e.id;
  end;
end;
$$;

commit;
