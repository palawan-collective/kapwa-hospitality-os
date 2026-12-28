-- ============================================================================
-- Stage 15: guest conversation ownership, takeover, one active owner, idempotency
-- ============================================================================
begin;

-- Isolate the test conversation from any prior fixture state.
delete from public.guest_conversations where booking_id = '00000000-0000-4000-8000-000000000072';

do $$
declare
  v_conv public.guest_conversations;
  v_conflict text;
begin
  select * into v_conv from public.guest_conversation_ensure(
    '00000000-0000-4000-8000-000000000072',
    'Stage 15 Guest',
    'A-103'
  );
  assert v_conv.status = 'agent_handling', 'expected agent_handling conversation';
  assert public.guest_conversation_is_agent_allowed('00000000-0000-4000-8000-000000000072'), 'agent should be allowed before takeover';

  -- Reception requests takeover.
  select * into v_conv from public.conversation_takeover_request(
    '00000000-0000-4000-8000-000000000072',
    '00000000-0000-4000-8000-000000000080',
    'Stage 15 takeover'
  );
  assert v_conv.status = 'takeover_requested', 'expected takeover_requested';
  assert v_conv.owner_type = 'agent', 'expected no human owner on request';

  -- Ana accepts; Maria must not be able to take over while Ana owns it.
  select * into v_conv from public.conversation_assign(
    v_conv.id,
    '00000000-0000-4000-8000-000000000082',
    'stage15-assign-ana'
  );
  assert v_conv.status = 'human_handling', 'expected human_handling';
  assert v_conv.owner_employee_id = '00000000-0000-4000-8000-000000000082', 'expected Ana owner';
  assert not public.guest_conversation_is_agent_allowed('00000000-0000-4000-8000-000000000072'), 'TALA must be blocked while human-owned';

  begin
    perform public.conversation_assign(
      v_conv.id,
      '00000000-0000-4000-8000-000000000080',
      'stage15-assign-maria-conflict'
    );
    raise exception 'expected conflict assignment to fail';
  exception when others then
    v_conflict := sqlerrm;
  end;
  assert v_conflict like '%Another staff member already owns%', 'expected ownership conflict: ' || v_conflict;

  begin
    perform public.conversation_takeover_request(
      '00000000-0000-4000-8000-000000000072',
      '00000000-0000-4000-8000-000000000080',
      'stage15-maria-takeover-conflict'
    );
    raise exception 'expected conflict takeover to fail';
  exception when others then
    v_conflict := sqlerrm;
  end;
  assert v_conflict like '%Another staff member owns%', 'expected takeover ownership conflict: ' || v_conflict;

  -- Replay is idempotent and must not change owner or add a second event.
  declare
    v_before int;
    v_after int;
  begin
    select count(*) into v_before from public.guest_conversation_events
      where conversation_id = v_conv.id and event_type = 'conversation.assigned';
    perform public.conversation_assign(
      v_conv.id,
      '00000000-0000-4000-8000-000000000082',
      'stage15-assign-ana'
    );
    select count(*) into v_after from public.guest_conversation_events
      where conversation_id = v_conv.id and event_type = 'conversation.assigned';
    assert v_before = v_after, 'idempotent replay added an event';
  end;

  -- Only the owner can release.
  begin
    perform public.conversation_release(
      v_conv.id,
      '00000000-0000-4000-8000-000000000080',
      'stage15-release-maria'
    );
    raise exception 'expected Maria release to fail';
  exception when others then
    v_conflict := sqlerrm;
  end;
  assert v_conflict like '%Only the assigned staff member%', 'expected release permission error: ' || v_conflict;

  -- Ana releases to TALA, then TALA replies are allowed again.
  select * into v_conv from public.conversation_release(
    v_conv.id,
    '00000000-0000-4000-8000-000000000082',
    'stage15-release-ana'
  );
  assert v_conv.status = 'returned_to_agent', 'expected returned_to_agent';
  assert public.guest_conversation_is_agent_allowed('00000000-0000-4000-8000-000000000072'), 'agent allowed after release';

  -- Resolve.
  select * into v_conv from public.conversation_resolve(
    v_conv.id,
    '00000000-0000-4000-8000-000000000082',
    'stage15-resolve-ana'
  );
  assert v_conv.status = 'resolved', 'expected resolved';

  raise notice 'PASS Stage 15: takeover, one active owner, idempotency, permissions, release, resolve';
end $$;

rollback;