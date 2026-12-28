-- ============================================================================
-- Stage 15: guest conversation ownership and human takeover
-- ============================================================================
-- One active staff owner per booking. TALA stops replying once a staff member
-- owns the conversation (assigned / human_handling). Every transition is
-- appended to an append-only event log.

create table if not exists public.guest_conversations (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  booking_id uuid not null references public.resort_ops_bookings(id) on delete cascade,
  guest_name text not null default '',
  room_name text not null default '',
  status text not null default 'agent_handling'
    check (status in ('agent_handling','takeover_requested','assigned','human_handling','returned_to_agent','resolved')),
  owner_type text not null default 'agent'
    check (owner_type in ('agent','staff')),
  owner_employee_id uuid references public.employees(id),
  owner_name text,
  takeover_requested_by uuid references public.employees(id),
  takeover_requested_at timestamptz,
  assigned_by uuid references public.employees(id),
  assigned_at timestamptz,
  released_by uuid references public.employees(id),
  released_at timestamptz,
  resolved_by uuid references public.employees(id),
  resolved_at timestamptz,
  last_agent_message_at timestamptz,
  last_human_message_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists guest_conversations_one_active_owner
  on public.guest_conversations (booking_id)
  where owner_type = 'staff' and status in ('assigned','human_handling');

create index if not exists guest_conversations_resort_status_idx
  on public.guest_conversations (resort_id, status, updated_at desc);

create table if not exists public.guest_conversation_events (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  conversation_id uuid not null references public.guest_conversations(id) on delete cascade,
  event_type text not null,
  from_type text not null check (from_type in ('agent','staff','system')),
  from_employee_id uuid references public.employees(id),
  to_type text not null check (to_type in ('agent','staff','system')),
  to_employee_id uuid references public.employees(id),
  note text,
  idempotency_key text,
  created_at timestamptz not null default now()
);

create unique index if not exists guest_conversation_events_idempotency_idx
  on public.guest_conversation_events (idempotency_key)
  where idempotency_key is not null;

create index if not exists guest_conversation_events_conversation_idx
  on public.guest_conversation_events (conversation_id, created_at desc);

alter table public.guest_conversations enable row level security;
alter table public.guest_conversation_events enable row level security;

drop policy if exists guest_conversations_select on public.guest_conversations;
create policy guest_conversations_select on public.guest_conversations
  for select to authenticated
  using (resort_id = public.current_resort_id());

drop policy if exists guest_conversations_write on public.guest_conversations;
create policy guest_conversations_write on public.guest_conversations
  for all to authenticated
  using (resort_id = public.current_resort_id())
  with check (resort_id = public.current_resort_id());

drop policy if exists guest_conversation_events_select on public.guest_conversation_events;
create policy guest_conversation_events_select on public.guest_conversation_events
  for select to authenticated
  using (resort_id = public.current_resort_id());

drop policy if exists guest_conversation_events_insert on public.guest_conversation_events;
create policy guest_conversation_events_insert on public.guest_conversation_events
  for insert to authenticated
  with check (resort_id = public.current_resort_id());

-- ----------------------------------------------------------------------------
-- Helpers
-- ----------------------------------------------------------------------------

create or replace function public.guest_conversation_active_owner(p_booking_id uuid)
returns public.guest_conversations
language sql stable
set search_path = public
as $$
  select *
  from public.guest_conversations
  where booking_id = p_booking_id
    and owner_type = 'staff'
    and status in ('assigned','human_handling')
  limit 1;
$$;

create or replace function public.guest_conversation_is_agent_allowed(p_booking_id uuid)
returns boolean
language sql stable
set search_path = public
as $$
  select not exists (
    select 1
    from public.guest_conversations
    where booking_id = p_booking_id
      and owner_type = 'staff'
      and status in ('assigned','human_handling')
  );
$$;

-- Ensure one agent_handling row exists for a booking. Guest chat uses this.
create or replace function public.guest_conversation_ensure(
  p_booking_id uuid,
  p_guest_name text default '',
  p_room_name text default ''
)
returns public.guest_conversations
language plpgsql
security definer
set search_path = public
as $$
declare
  v_booking public.resort_ops_bookings%rowtype;
  v_conv public.guest_conversations;
begin
  select * into v_booking from public.resort_ops_bookings where id = p_booking_id;
  if not found then
    raise exception 'Booking not found';
  end if;

  select * into v_conv
  from public.guest_conversations
  where booking_id = p_booking_id
  order by created_at desc
  limit 1;

  if found then
    return v_conv;
  end if;

  insert into public.guest_conversations (
    resort_id, booking_id, guest_name, room_name, status, owner_type
  ) values (
    v_booking.resort_id, p_booking_id, coalesce(p_guest_name, ''), coalesce(p_room_name, ''),
    'agent_handling', 'agent'
  )
  returning * into v_conv;

  insert into public.guest_conversation_events (
    resort_id, conversation_id, event_type, from_type, to_type
  ) values (
    v_conv.resort_id, v_conv.id, 'conversation.created', 'system', 'agent'
  );

  return v_conv;
end;
$$;

-- ----------------------------------------------------------------------------
-- Staff controls
-- ----------------------------------------------------------------------------

create or replace function public.conversation_takeover_request(
  p_booking_id uuid,
  p_employee_id uuid,
  p_note text default null
)
returns public.guest_conversations
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_conv public.guest_conversations;
  v_emp public.employees%rowtype;
begin
  if p_employee_id is null then
    raise exception 'Employee is required';
  end if;

  select * into v_emp from public.employees where id = p_employee_id and active;
  if not found then
    raise exception 'Employee not found or inactive';
  end if;

  select * into v_conv
  from public.guest_conversations
  where booking_id = p_booking_id
  order by created_at desc
  limit 1
  for update;

  if not found then
    insert into public.guest_conversations (
      resort_id, booking_id, guest_name, room_name, status, owner_type
    ) (
      select b.resort_id, b.id, coalesce(g.full_name, ''), coalesce(u.name, ''),
             'takeover_requested', 'agent'
      from public.resort_ops_bookings b
      left join public.resort_ops_guests g on g.id = b.guest_id
      left join public.resort_ops_units u on u.id = b.unit_id
      where b.id = p_booking_id
    )
    returning * into v_conv;
  else
    if v_conv.owner_type = 'staff' and v_conv.owner_employee_id is distinct from p_employee_id then
      raise exception 'Another staff member owns this conversation; ask them to release it first';
    end if;

    update public.guest_conversations
    set status = 'takeover_requested',
        owner_type = 'agent',
        owner_employee_id = null,
        owner_name = null,
        takeover_requested_by = p_employee_id,
        takeover_requested_at = now(),
        updated_at = now()
    where id = v_conv.id
    returning * into v_conv;
  end if;

  insert into public.guest_conversation_events (
    resort_id, conversation_id, event_type, from_type, from_employee_id,
    to_type, note
  ) values (
    v_conv.resort_id, v_conv.id, 'takeover.requested', 'staff', p_employee_id,
    'agent', p_note
  );

  return v_conv;
end;
$$;

create or replace function public.conversation_assign(
  p_conversation_id uuid,
  p_employee_id uuid,
  p_idempotency_key text
)
returns public.guest_conversations
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_conv public.guest_conversations;
  v_emp public.employees%rowtype;
  v_active public.guest_conversations;
  v_event_id uuid;
begin
  if p_employee_id is null then
    raise exception 'Employee is required';
  end if;
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  -- Replay the same decision.
  select conversation_id into v_event_id
  from public.guest_conversation_events
  where idempotency_key = p_idempotency_key
  limit 1;
  if found then
    if v_event_id <> p_conversation_id then
      raise exception 'Idempotency key was already used for another conversation';
    end if;
    select * into v_conv from public.guest_conversations where id = v_event_id;
    return v_conv;
  end if;

  select * into v_emp from public.employees where id = p_employee_id and active;
  if not found then
    raise exception 'Employee not found or inactive';
  end if;

  -- Serialize assignments per booking so two staff cannot both own it.
  perform pg_advisory_xact_lock(hashtextextended(p_conversation_id::text, 0));

  select * into v_conv
  from public.guest_conversations
  where id = p_conversation_id
  for update;
  if not found then
    raise exception 'Conversation not found';
  end if;

  if v_conv.owner_type = 'staff' and v_conv.owner_employee_id is distinct from p_employee_id then
    raise exception 'Another staff member already owns this conversation';
  end if;

  select * into v_active
  from public.guest_conversations
  where booking_id = v_conv.booking_id
    and id <> v_conv.id
    and owner_type = 'staff'
    and status in ('assigned','human_handling')
  limit 1;

  if found then
    raise exception 'Another staff member already owns this conversation';
  end if;

  update public.guest_conversations
  set status = 'human_handling',
      owner_type = 'staff',
      owner_employee_id = p_employee_id,
      owner_name = coalesce(nullif(v_emp.display_name, ''), v_emp.name),
      assigned_by = p_employee_id,
      assigned_at = now(),
      updated_at = now()
  where id = v_conv.id
  returning * into v_conv;

  insert into public.guest_conversation_events (
    resort_id, conversation_id, event_type, from_type, from_employee_id,
    to_type, to_employee_id, note, idempotency_key
  ) values (
    v_conv.resort_id, v_conv.id, 'conversation.assigned', 'agent', null,
    'staff', p_employee_id, 'Staff accepted the conversation', p_idempotency_key
  );

  return v_conv;
end;
$$;

create or replace function public.conversation_release(
  p_conversation_id uuid,
  p_employee_id uuid,
  p_idempotency_key text
)
returns public.guest_conversations
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_conv public.guest_conversations;
  v_event_id uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  select conversation_id into v_event_id
  from public.guest_conversation_events
  where idempotency_key = p_idempotency_key
  limit 1;
  if found then
    if v_event_id <> p_conversation_id then
      raise exception 'Idempotency key was already used for another conversation';
    end if;
    select * into v_conv from public.guest_conversations where id = v_event_id;
    return v_conv;
  end if;

  select * into v_conv
  from public.guest_conversations
  where id = p_conversation_id
  for update;
  if not found then
    raise exception 'Conversation not found';
  end if;

  if v_conv.owner_type <> 'staff' or v_conv.owner_employee_id is distinct from p_employee_id then
    raise exception 'Only the assigned staff member can release this conversation';
  end if;

  update public.guest_conversations
  set status = 'returned_to_agent',
      owner_type = 'agent',
      owner_employee_id = null,
      owner_name = null,
      released_by = p_employee_id,
      released_at = now(),
      updated_at = now()
  where id = v_conv.id
  returning * into v_conv;

  insert into public.guest_conversation_events (
    resort_id, conversation_id, event_type, from_type, from_employee_id,
    to_type, note, idempotency_key
  ) values (
    v_conv.resort_id, v_conv.id, 'conversation.released', 'staff', p_employee_id,
    'agent', 'Returned to TALA', p_idempotency_key
  );

  return v_conv;
end;
$$;

create or replace function public.conversation_resolve(
  p_conversation_id uuid,
  p_employee_id uuid,
  p_idempotency_key text
)
returns public.guest_conversations
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_conv public.guest_conversations;
  v_event_id uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  select conversation_id into v_event_id
  from public.guest_conversation_events
  where idempotency_key = p_idempotency_key
  limit 1;
  if found then
    if v_event_id <> p_conversation_id then
      raise exception 'Idempotency key was already used for another conversation';
    end if;
    select * into v_conv from public.guest_conversations where id = v_event_id;
    return v_conv;
  end if;

  select * into v_conv
  from public.guest_conversations
  where id = p_conversation_id
  for update;
  if not found then
    raise exception 'Conversation not found';
  end if;

  if v_conv.owner_type = 'staff' and v_conv.owner_employee_id is distinct from p_employee_id then
    raise exception 'Only the assigned staff member can resolve this conversation';
  end if;

  update public.guest_conversations
  set status = 'resolved',
      owner_type = 'agent',
      owner_employee_id = null,
      owner_name = null,
      resolved_by = p_employee_id,
      resolved_at = now(),
      updated_at = now()
  where id = v_conv.id
  returning * into v_conv;

  insert into public.guest_conversation_events (
    resort_id, conversation_id, event_type, from_type, from_employee_id,
    to_type, note, idempotency_key
  ) values (
    v_conv.resort_id, v_conv.id, 'conversation.resolved', 'staff', p_employee_id,
    'system', 'Conversation resolved', p_idempotency_key
  );

  return v_conv;
end;
$$;

grant execute on function public.guest_conversation_ensure(uuid, text, text) to authenticated, service_role;
grant execute on function public.conversation_takeover_request(uuid, uuid, text) to authenticated;
grant execute on function public.conversation_assign(uuid, uuid, text) to authenticated;
grant execute on function public.conversation_release(uuid, uuid, text) to authenticated;
grant execute on function public.conversation_resolve(uuid, uuid, text) to authenticated;