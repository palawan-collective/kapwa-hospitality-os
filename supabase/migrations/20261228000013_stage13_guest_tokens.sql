-- Stage 13 — guest booking tokens and token-scoped guest operations.
-- Isla Verde demo only; no production/customer data.

begin;

create table if not exists public.guest_access_tokens (
  id uuid primary key default gen_random_uuid(),
  resort_id uuid not null references public.resorts(id) on delete cascade,
  booking_id uuid not null references public.resort_ops_bookings(id) on delete cascade,
  room_id uuid not null references public.units(id) on delete cascade,
  ops_unit_id uuid,
  guest_name text not null,
  token text not null unique,
  expires_at timestamptz not null,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_guest_access_tokens_booking
  on public.guest_access_tokens (booking_id, revoked_at);

alter table public.guest_access_tokens enable row level security;
revoke all on public.guest_access_tokens from anon, authenticated;

create or replace function public.guest_create_session(
  p_room_name text,
  p_last_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_resort uuid;
  v_room public.units%rowtype;
  v_ops_unit public.resort_ops_units%rowtype;
  v_booking public.resort_ops_bookings%rowtype;
  v_guest public.resort_ops_guests%rowtype;
  v_token text;
  v_expires timestamptz;
begin
  if p_room_name is null or btrim(p_room_name) = '' or p_last_name is null or btrim(p_last_name) = '' then
    raise exception 'Room and last name are required';
  end if;

  select id into v_resort from public.resorts where id = public.current_resort_id();
  if v_resort is null then raise exception 'No active resort'; end if;

  select * into v_room
  from public.units
  where lower(unit_name) = lower(btrim(p_room_name))
    and resort_id = v_resort
    and active = true
  limit 1;

  if not found then raise exception 'Room not found'; end if;

  select * into v_ops_unit
  from public.resort_ops_units
  where lower(name) = lower(btrim(p_room_name))
    and resort_id = v_resort
  limit 1;

  if not found then raise exception 'Room not found'; end if;

  select b.*, g.full_name, g.id as guest_row_id
  into v_booking
  from public.resort_ops_bookings b
  join public.resort_ops_guests g on g.id = b.guest_id
  where b.unit_id = v_ops_unit.id
    and b.resort_id = v_resort
    and b.check_in <= current_date
    and b.check_out >= current_date
    and b.checked_out_at is null
    and lower(split_part(g.full_name, ' ', -1)) = lower(btrim(p_last_name))
  order by b.check_in desc
  limit 1;

  if not found then raise exception 'No active booking found for this room and last name'; end if;

  select g.full_name into v_guest.full_name
  from public.resort_ops_guests g
  where g.id = v_booking.guest_id;

  v_expires := (v_booking.check_out + time '23:59:59')::timestamptz;

  loop
    v_token := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
    exit when not exists (select 1 from public.guest_access_tokens where token = v_token);
  end loop;

  insert into public.guest_access_tokens (
    resort_id, booking_id, room_id, ops_unit_id, guest_name, token, expires_at
  ) values (
    v_resort, v_booking.id, v_room.id, v_ops_unit.id, v_guest.full_name, v_token, v_expires
  );

  update public.resort_ops_bookings
  set last_guest_login = now(),
      guest_login_count = coalesce(guest_login_count, 0) + 1
  where id = v_booking.id;

  return jsonb_build_object(
    'token', v_token,
    'booking_id', v_booking.id,
    'room_id', v_room.id,
    'ops_unit_id', v_ops_unit.id,
    'room_name', v_room.unit_name,
    'guest_name', v_guest.full_name,
    'check_in', v_booking.check_in,
    'check_out', v_booking.check_out,
    'expires_at', v_expires
  );
end;
$$;

grant execute on function public.guest_create_session(text, text) to anon;

create or replace function public.guest_room_service_request(
  p_token text,
  p_items jsonb,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_token public.guest_access_tokens%rowtype;
  v_booking public.resort_ops_bookings%rowtype;
  v_mapped jsonb;
  v_count integer;
  v_input_count integer;
  v_result jsonb;
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Guest session is required';
  end if;

  select * into v_token
  from public.guest_access_tokens
  where token = p_token
    and revoked_at is null
    and expires_at > now();

  if not found then
    raise exception 'Guest session is invalid or expired';
  end if;

  select * into v_booking
  from public.resort_ops_bookings
  where id = v_token.booking_id
    and resort_id = v_token.resort_id
    and checked_out_at is null
    and check_in <= current_date
    and check_out >= current_date;

  if not found then
    raise exception 'Guest is not checked in for this stay';
  end if;

  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'Idempotency key is required';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'At least one menu item is required';
  end if;

  select jsonb_agg(
    jsonb_build_object(
      'id', mi.id,
      'name', mi.name,
      'qty', (x.i->>'qty')::numeric,
      'price', mi.price,
      'department', coalesce(mi.department, 'kitchen')
    ) order by x.ord
  ) into v_mapped
  from jsonb_array_elements(p_items) with ordinality as x(i, ord)
  join public.menu_items mi on mi.id = (x.i->>'id')::uuid and mi.available = true;

  select jsonb_array_length(p_items) into v_input_count;
  select jsonb_array_length(v_mapped) into v_count;

  if v_count <> v_input_count then
    raise exception 'One or more menu items are unavailable or invalid';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(v_mapped) as x(i)
    where (x.i->>'qty')::numeric <= 0
  ) then
    raise exception 'Quantities must be greater than zero';
  end if;

  v_result := public.room_service_request(
    v_token.resort_id,
    v_token.booking_id,
    v_token.room_id,
    v_mapped,
    'Guest',
    p_idempotency_key
  );

  perform public.process_operational_events(v_token.resort_id, 20);

  return v_result || jsonb_build_object(
    'guest_name', v_token.guest_name,
    'booking_id', v_token.booking_id,
    'room_id', v_token.room_id,
    'room_name', (select unit_name from public.units where id = v_token.room_id)
  );
end;
$$;

grant execute on function public.guest_room_service_request(text, jsonb, text) to anon;

create or replace function public.guest_get_orders(p_token text)
returns setof public.orders
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Guest session is required';
  end if;

  return query
  select o.*
  from public.orders o
  join public.guest_access_tokens t
    on t.token = p_token
   and t.revoked_at is null
   and t.expires_at > now()
  where o.resort_id = t.resort_id
    and o.room_id = t.room_id
  order by o.created_at desc;
end;
$$;

grant execute on function public.guest_get_orders(text) to anon;

create or replace function public.guest_get_requests(p_token text)
returns setof public.guest_requests
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Guest session is required';
  end if;

  return query
  select r.*
  from public.guest_requests r
  join public.guest_access_tokens t
    on t.token = p_token
   and t.revoked_at is null
   and t.expires_at > now()
  where r.resort_id = t.resort_id
    and r.booking_id = t.booking_id
    and r.room_id = t.room_id
  order by r.created_at desc;
end;
$$;

grant execute on function public.guest_get_requests(text) to anon;

create or replace function public.guest_get_bill(p_token text)
returns table (
  id uuid,
  booking_id uuid,
  unit_id uuid,
  transaction_type text,
  amount numeric,
  tax_amount numeric,
  service_charge_amount numeric,
  total_amount numeric,
  payment_method text,
  notes text,
  created_at timestamptz,
  order_id uuid
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Guest session is required';
  end if;

  return query
  select t.id, t.booking_id, t.unit_id, t.transaction_type, t.amount, t.tax_amount,
         t.service_charge_amount, t.total_amount, t.payment_method, t.notes, t.created_at, t.order_id
  from public.room_transactions t
  join public.guest_access_tokens tok
    on tok.token = p_token
   and tok.revoked_at is null
   and tok.expires_at > now()
  where (t.booking_id = tok.booking_id or (t.unit_id = tok.room_id and t.booking_id is null))
  order by t.created_at desc;
end;
$$;

grant execute on function public.guest_get_bill(text) to anon;

create or replace function public.guest_create_request(
  p_token text,
  p_request_type text,
  p_details text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_token public.guest_access_tokens%rowtype;
  v_id uuid;
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Guest session is required';
  end if;

  select * into v_token
  from public.guest_access_tokens
  where token = p_token
    and revoked_at is null
    and expires_at > now();

  if not found then
    raise exception 'Guest session is invalid or expired';
  end if;

  if p_request_type is null or btrim(p_request_type) = '' then
    raise exception 'Request type is required';
  end if;

  insert into public.guest_requests (
    booking_id, room_id, guest_name, request_type, details, status, resort_id
  ) values (
    v_token.booking_id,
    v_token.room_id,
    v_token.guest_name,
    p_request_type,
    coalesce(p_details, ''),
    'pending',
    v_token.resort_id
  ) returning id into v_id;

  return jsonb_build_object('request_id', v_id);
end;
$$;

grant execute on function public.guest_create_request(text, text, text) to anon;

commit;