import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '@/integrations/supabase/client';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { Badge } from '@/components/ui/badge';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { AlertTriangle, RefreshCw, RotateCcw, ShieldCheck, Workflow } from 'lucide-react';
import { toast } from 'sonner';
import RequireAuth from '@/components/RequireAuth';

type Workflow = {
  id: string; resort_id: string; workflow_type: string; status: string;
  source_type: string; source_id: string; idempotency_key: string;
  current_step: string | null; created_at: string; completed_at: string | null;
  payload: any;
};
type AgentRun = {
  id: string; resort_id: string; agent_name: string; trigger_type: string;
  status: string; idempotency_key: string | null; error: string | null;
  started_at: string; finished_at: string | null; input: any; output: any;
};
type AgentAction = {
  id: string; run_id: string; action_no: number; tool_name: string;
  action_type: string; target_type: string | null; target_id: string | null;
  status: string; approval_id: string | null; error: string | null; created_at: string;
};
type Approval = {
  id: string; resort_id: string; entity_type: string; entity_id: string; action: string;
  amount: number | null; currency_code: string | null; status: string;
  requested_by: string | null; approved_by: string | null; created_at: string;
  workflow_id: string | null; agent_name: string | null; request_type: string | null;
};
type Event = {
  id: string; resort_id: string; event_type: string; aggregate_type: string;
  aggregate_id: string; status: string; attempts: number; last_error: string | null;
  occurred_at: string; processed_at: string | null;
};

const short = (value: string | null | undefined) => (value ? value.slice(0, 8) : '—');
const time = (value: string | null | undefined) =>
  value ? new Date(value).toLocaleString() : '—';

const AgentControlCentreContent = () => {
  const qc = useQueryClient();
  const [tab, setTab] = useState('workflows');

  const workflowsQuery = useQuery({
    queryKey: ['ac-workflows'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('workflow_instances')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(100);
      if (error) throw error;
      return (data || []) as Workflow[];
    },
  });

  const runsQuery = useQuery({
    queryKey: ['ac-runs'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('agent_runs')
        .select('*')
        .order('started_at', { ascending: false })
        .limit(100);
      if (error) throw error;
      return (data || []) as AgentRun[];
    },
  });

  const actionsQuery = useQuery({
    queryKey: ['ac-actions'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('agent_actions')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(200);
      if (error) throw error;
      return (data || []) as AgentAction[];
    },
  });

  const approvalsQuery = useQuery({
    queryKey: ['ac-approvals'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('approval_requests')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(100);
      if (error) throw error;
      return (data || []) as Approval[];
    },
  });

  const eventsQuery = useQuery({
    queryKey: ['ac-events'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('operational_events')
        .select('*')
        .order('occurred_at', { ascending: false })
        .limit(200);
      if (error) throw error;
      return (data || []) as Event[];
    },
  });

  const retry = async (eventId: string) => {
    try {
      const { data, error } = await supabase.rpc('retry_operational_event', { p_event: eventId });
      if (error) throw error;
      toast.success(`Event ${short(eventId)} retried`);
      await qc.invalidateQueries({ queryKey: ['ac-events'] });
      await qc.invalidateQueries({ queryKey: ['ac-workflows'] });
    } catch (error: any) {
      toast.error(error?.message || 'Retry failed');
    }
  };

  const decide = async (approval: Approval, decision: 'approved' | 'rejected') => {
    let reason: string | null = null;
    if (decision === 'rejected') {
      reason = window.prompt('Rejection reason', '');
      if (reason === null) return;
    }
    try {
      const { data, error } = await supabase.rpc('decide_my_approval', {
        p_request: approval.id,
        p_decision: decision,
        p_reason: reason,
      });
      if (error) throw error;
      toast.success(`Approval ${decision}`);
      await qc.invalidateQueries({ queryKey: ['ac-approvals'] });
    } catch (error: any) {
      toast.error(error?.message || 'Decision failed');
    }
  };

  const pendingApprovals = (approvalsQuery.data || []).filter((a) => a.status === 'pending');
  const failedEvents = (eventsQuery.data || []).filter((e) => e.status === 'failed');
  const failedRuns = (runsQuery.data || []).filter((r) => r.status === 'failed');
  const waitingRuns = (runsQuery.data || []).filter((r) => r.status === 'waiting_approval');

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <p className="font-display text-[10px] tracking-widest text-muted-foreground uppercase">Agent Control</p>
          <h1 className="font-display text-2xl md:text-3xl">Agent Control Centre</h1>
          <p className="text-sm text-muted-foreground mt-1">
            Workflow history, retries, errors, approvals and human escalation. Every row is read from the live database.
          </p>
        </div>
        <Button
          size="sm"
          variant="outline"
          onClick={() => qc.invalidateQueries()}
          className="gap-2 font-display text-xs tracking-wider"
        >
          <RefreshCw className="w-4 h-4" /> Refresh
        </Button>
      </div>

      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <Card>
          <CardHeader className="pb-2"><CardTitle className="text-sm">Workflows</CardTitle></CardHeader>
          <CardContent className="text-2xl font-display">{workflowsQuery.data?.length || 0}</CardContent>
        </Card>
        <Card>
          <CardHeader className="pb-2"><CardTitle className="text-sm">Agent runs</CardTitle></CardHeader>
          <CardContent className="text-2xl font-display">{runsQuery.data?.length || 0}</CardContent>
        </Card>
        <Card>
          <CardHeader className="pb-2"><CardTitle className="text-sm">Pending approvals</CardTitle></CardHeader>
          <CardContent className="text-2xl font-display">{pendingApprovals.length}</CardContent>
        </Card>
        <Card>
          <CardHeader className="pb-2"><CardTitle className="text-sm">Failed / waiting</CardTitle></CardHeader>
          <CardContent className="text-2xl font-display">{failedEvents.length + failedRuns.length + waitingRuns.length}</CardContent>
        </Card>
      </div>

      {(failedEvents.length > 0 || failedRuns.length > 0 || waitingRuns.length > 0) && (
        <Card className="border-destructive/40">
          <CardHeader className="pb-2">
            <CardTitle className="text-sm flex items-center gap-2">
              <AlertTriangle className="w-4 h-4 text-destructive" /> Needs human attention
            </CardTitle>
          </CardHeader>
          <CardContent className="text-sm space-y-1">
            {failedEvents.map((e) => (
              <div key={e.id} className="flex flex-wrap items-center justify-between gap-2">
                <span>{e.event_type} — <span className="font-mono text-xs">{short(e.aggregate_id)}</span></span>
                <span className="text-destructive">{e.last_error || 'Failed'}</span>
                <Button size="sm" variant="outline" onClick={() => retry(e.id)} className="gap-1">
                  <RotateCcw className="w-3 h-3" /> Retry
                </Button>
              </div>
            ))}
            {failedRuns.map((r) => (
              <div key={r.id} className="flex justify-between gap-2">
                <span>{r.agent_name} run — {r.error || 'Failed'}</span>
              </div>
            ))}
            {waitingRuns.map((r) => (
              <div key={r.id} className="flex justify-between gap-2">
                <span>{r.agent_name} run is waiting for approval</span>
              </div>
            ))}
            <p className="text-muted-foreground pt-1">
              Human takeover is manual: resolve the failing event with Retry, or approve/reject in the approvals list.
            </p>
          </CardContent>
        </Card>
      )}

      <Tabs value={tab} onValueChange={setTab}>
        <TabsList className="flex flex-wrap">
          <TabsTrigger value="workflows"><Workflow className="w-3.5 h-3.5 mr-1" /> Workflows</TabsTrigger>
          <TabsTrigger value="runs">Agent runs</TabsTrigger>
          <TabsTrigger value="actions">Actions</TabsTrigger>
          <TabsTrigger value="approvals">Approvals</TabsTrigger>
          <TabsTrigger value="events">Events</TabsTrigger>
        </TabsList>

        <TabsContent value="workflows" className="pt-3">
          <Card>
            <CardHeader className="pb-2"><CardTitle className="text-sm">Workflow instances</CardTitle></CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>ID</TableHead>
                    <TableHead>Type</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead>Current step</TableHead>
                    <TableHead>Source</TableHead>
                    <TableHead>Created</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(workflowsQuery.data || []).map((w) => (
                    <TableRow key={w.id}>
                      <TableCell className="font-mono text-xs">{short(w.id)}</TableCell>
                      <TableCell className="capitalize">{w.workflow_type.replace('_', ' ')}</TableCell>
                      <TableCell><Badge variant={w.status === 'completed' ? 'secondary' : 'destructive'}>{w.status}</Badge></TableCell>
                      <TableCell>{w.current_step || '—'}</TableCell>
                      <TableCell className="text-xs">{w.source_type} / {short(w.source_id)}</TableCell>
                      <TableCell className="text-xs">{time(w.created_at)}</TableCell>
                    </TableRow>
                  ))}
                  {!(workflowsQuery.data || []).length && (
                    <TableRow><TableCell colSpan={6} className="text-center text-muted-foreground py-6">No workflows yet.</TableCell></TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="runs" className="pt-3">
          <Card>
            <CardHeader className="pb-2"><CardTitle className="text-sm">Agent runs</CardTitle></CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Agent</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead>Trigger</TableHead>
                    <TableHead>Started</TableHead>
                    <TableHead>Error</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(runsQuery.data || []).map((r) => (
                    <TableRow key={r.id}>
                      <TableCell className="capitalize">{r.agent_name}</TableCell>
                      <TableCell><Badge>{r.status}</Badge></TableCell>
                      <TableCell className="text-xs">{r.trigger_type}</TableCell>
                      <TableCell className="text-xs">{time(r.started_at)}</TableCell>
                      <TableCell className="text-xs text-destructive">{r.error || '—'}</TableCell>
                    </TableRow>
                  ))}
                  {!(runsQuery.data || []).length && (
                    <TableRow><TableCell colSpan={5} className="text-center text-muted-foreground py-6">No agent runs yet.</TableCell></TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="actions" className="pt-3">
          <Card>
            <CardHeader className="pb-2"><CardTitle className="text-sm">Agent actions</CardTitle></CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Tool</TableHead>
                    <TableHead>Action</TableHead>
                    <TableHead>Target</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead>Error</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(actionsQuery.data || []).map((a) => (
                    <TableRow key={a.id}>
                      <TableCell className="font-mono text-xs">{a.tool_name}</TableCell>
                      <TableCell>{a.action_type}</TableCell>
                      <TableCell className="text-xs">{a.target_type || '—'} / {short(a.target_id)}</TableCell>
                      <TableCell><Badge>{a.status}</Badge></TableCell>
                      <TableCell className="text-xs text-destructive">{a.error || '—'}</TableCell>
                    </TableRow>
                  ))}
                  {!(actionsQuery.data || []).length && (
                    <TableRow><TableCell colSpan={5} className="text-center text-muted-foreground py-6">No agent actions yet.</TableCell></TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="approvals" className="pt-3">
          <Card>
            <CardHeader className="pb-2">
              <CardTitle className="text-sm flex items-center gap-2"><ShieldCheck className="w-4 h-4" /> Approval queue</CardTitle>
            </CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Action</TableHead>
                    <TableHead>Entity</TableHead>
                    <TableHead>Amount</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead>Agent</TableHead>
                    <TableHead>Decision</TableHead>
                    <TableHead>Created</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(approvalsQuery.data || []).map((a) => (
                    <TableRow key={a.id}>
                      <TableCell>{a.action}</TableCell>
                      <TableCell className="text-xs">{a.entity_type} / {short(a.entity_id)}</TableCell>
                      <TableCell>{a.amount ?? '—'} {a.currency_code || ''}</TableCell>
                      <TableCell><Badge variant={a.status === 'pending' ? 'secondary' : 'destructive'}>{a.status}</Badge></TableCell>
                      <TableCell className="text-xs">{a.agent_name || '—'}</TableCell>
                      <TableCell>
                        {a.status === 'pending' && (
                          <div className="flex gap-1">
                            <Button size="sm" variant="outline" onClick={() => decide(a, 'approved')}>Approve</Button>
                            <Button size="sm" variant="ghost" onClick={() => decide(a, 'rejected')}>Reject</Button>
                          </div>
                        )}
                      </TableCell>
                      <TableCell className="text-xs">{time(a.created_at)}</TableCell>
                    </TableRow>
                  ))}
                  {!(approvalsQuery.data || []).length && (
                    <TableRow><TableCell colSpan={7} className="text-center text-muted-foreground py-6">No approval requests.</TableCell></TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="events" className="pt-3">
          <Card>
            <CardHeader className="pb-2"><CardTitle className="text-sm">Operational event outbox</CardTitle></CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Event</TableHead>
                    <TableHead>Aggregate</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead>Attempts</TableHead>
                    <TableHead>Error</TableHead>
                    <TableHead>Occurred</TableHead>
                    <TableHead><span className="sr-only">Retry</span></TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(eventsQuery.data || []).map((e) => (
                    <TableRow key={e.id}>
                      <TableCell className="font-mono text-xs">{e.event_type}</TableCell>
                      <TableCell className="text-xs">{e.aggregate_type} / {short(e.aggregate_id)}</TableCell>
                      <TableCell><Badge variant={e.status === 'processed' ? 'secondary' : e.status === 'failed' ? 'destructive' : 'default'}>{e.status}</Badge></TableCell>
                      <TableCell>{e.attempts}</TableCell>
                      <TableCell className="text-xs text-destructive max-w-[280px]">{e.last_error || '—'}</TableCell>
                      <TableCell className="text-xs">{time(e.occurred_at)}</TableCell>
                      <TableCell>
                        {(e.status === 'pending' || e.status === 'failed') && (
                          <Button size="sm" variant="ghost" onClick={() => retry(e.id)}>
                            <RotateCcw className="w-3.5 h-3.5" />
                          </Button>
                        )}
                      </TableCell>
                    </TableRow>
                  ))}
                  {!(eventsQuery.data || []).length && (
                    <TableRow><TableCell colSpan={7} className="text-center text-muted-foreground py-6">No operational events yet.</TableCell></TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>
      </Tabs>
    </div>
  );
};

const AgentControlCentre = () => (
  <RequireAuth adminOnly>
    <div className="mx-auto max-w-7xl px-4 py-6">
      <AgentControlCentreContent />
    </div>
  </RequireAuth>
);

export default AgentControlCentre;