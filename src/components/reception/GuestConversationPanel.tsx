import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';

type Conversation = {
  id: string;
  booking_id: string;
  guest_name: string;
  room_name: string;
  status: string;
  owner_type: 'agent' | 'staff';
  owner_name: string | null;
  updated_at: string;
};

const STATUS_LABEL: Record<string, string> = {
  agent_handling: 'Agent handling',
  takeover_requested: 'Takeover requested',
  assigned: 'Assigned to staff',
  human_handling: 'Human handling',
  returned_to_agent: 'Returned to TALA',
  resolved: 'Resolved',
};

const STATUS_TONE: Record<string, string> = {
  agent_handling: 'bg-secondary text-foreground',
  takeover_requested: 'bg-amber-100 text-amber-900',
  assigned: 'bg-blue-100 text-blue-900',
  human_handling: 'bg-rose-100 text-rose-900',
  returned_to_agent: 'bg-secondary text-foreground',
  resolved: 'bg-emerald-100 text-emerald-900',
};

export default function GuestConversationPanel() {
  const [items, setItems] = useState<Conversation[]>([]);
  const [loading, setLoading] = useState(false);
  const [message, setMessage] = useState('');
  const [employeeId, setEmployeeId] = useState<string | null>(null);
  const [employeeName, setEmployeeName] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const { data, error } = await supabase
        .from('guest_conversations')
        .select('id,booking_id,guest_name,room_name,status,owner_type,owner_name,updated_at')
        .neq('status', 'resolved')
        .order('updated_at', { ascending: false })
        .limit(50);
      if (error) throw error;
      setItems(data || []);
    } catch (error) {
      setMessage(error instanceof Error ? error.message : 'Could not load conversations.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    const empId = localStorage.getItem('emp_id');
    const empName = localStorage.getItem('emp_name') || '';
    setEmployeeId(empId);
    setEmployeeName(empName);
    load();
  }, [load]);

  const action = async (
    conversation: Conversation,
    actionType: 'assign' | 'release' | 'resolve' | 'request',
  ) => {
    if (!employeeId) {
      setMessage('Sign in as staff before managing conversations.');
      return;
    }
    const key = `${actionType}-${conversation.id}-${Date.now()}-${crypto.randomUUID()}`;
    setMessage('');
    try {
      if (actionType === 'assign') {
        const { error } = await supabase.rpc('conversation_assign', {
          p_conversation_id: conversation.id,
          p_employee_id: employeeId,
          p_idempotency_key: key,
        });
        if (error) throw error;
        setMessage(`${conversation.guest_name} assigned to ${employeeName || 'staff'}.`);
      } else if (actionType === 'release') {
        const { error } = await supabase.rpc('conversation_release', {
          p_conversation_id: conversation.id,
          p_employee_id: employeeId,
          p_idempotency_key: key,
        });
        if (error) throw error;
        setMessage(`Returned ${conversation.guest_name} to TALA.`);
      } else if (actionType === 'resolve') {
        const { error } = await supabase.rpc('conversation_resolve', {
          p_conversation_id: conversation.id,
          p_employee_id: employeeId,
          p_idempotency_key: key,
        });
        if (error) throw error;
        setMessage(`Resolved ${conversation.guest_name}.`);
      } else {
        const { error } = await supabase.rpc('conversation_takeover_request', {
          p_booking_id: conversation.booking_id,
          p_employee_id: employeeId,
          p_note: 'Staff requested takeover from Reception.',
        });
        if (error) throw error;
        setMessage(`Takeover requested for ${conversation.guest_name}.`);
      }
      await load();
    } catch (error: any) {
      setMessage(error?.message || 'Action failed.');
    }
  };

  return (
    <Card>
      <CardHeader className="flex flex-row items-center justify-between">
        <div>
          <CardTitle className="font-display text-base">Guest conversations</CardTitle>
          <p className="text-xs text-muted-foreground">One active staff owner per booking. TALA pauses when a human owns the chat.</p>
        </div>
        <Button size="sm" variant="outline" onClick={load} disabled={loading}>Refresh</Button>
      </CardHeader>
      <CardContent className="space-y-2">
        {message && <p className="text-xs text-muted-foreground">{message}</p>}
        {items.length === 0 && (
          <p className="text-sm text-muted-foreground">No active guest conversations.</p>
        )}
        {items.map((conversation) => (
          <div key={conversation.id} className="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-border p-3">
            <div className="min-w-0">
              <p className="text-sm font-medium">{conversation.guest_name || 'Guest'}</p>
              <p className="text-xs text-muted-foreground">
                {conversation.room_name || 'Room'} · {conversation.booking_id.slice(0, 8)}…
              </p>
              <p className="mt-1 text-xs">
                <Badge className={STATUS_TONE[conversation.status] || 'bg-secondary'}>{STATUS_LABEL[conversation.status] || conversation.status}</Badge>
                <span className="ml-2 text-muted-foreground">
                  {conversation.owner_type === 'staff' ? `Owner: ${conversation.owner_name || 'staff'}` : 'Owner: TALA'}
                </span>
              </p>
            </div>
            <div className="flex flex-wrap gap-2">
              {conversation.status === 'takeover_requested' && (
                <Button size="sm" onClick={() => action(conversation, 'assign')}>Accept</Button>
              )}
              {(conversation.status === 'assigned' || conversation.status === 'human_handling') && (
                <>
                  <Button size="sm" variant="outline" onClick={() => action(conversation, 'release')}>Release to TALA</Button>
                  <Button size="sm" variant="outline" onClick={() => action(conversation, 'resolve')}>Resolve</Button>
                </>
              )}
              {(conversation.status === 'agent_handling' || conversation.status === 'returned_to_agent') && (
                <Button size="sm" onClick={() => action(conversation, 'request')}>Request takeover</Button>
              )}
            </div>
          </div>
        ))}
      </CardContent>
    </Card>
  );
}