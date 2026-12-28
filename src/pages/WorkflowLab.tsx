import { useMemo, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '@/integrations/supabase/client';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { Badge } from '@/components/ui/badge';
import { ChefHat, Play, ReceiptText, Sparkles, WalletCards } from 'lucide-react';
import { toast } from 'sonner';
import RequireAuth from '@/components/RequireAuth';

type Booking = {
  id: string;
  guest_id: string;
  unit_id: string;
  check_in: string;
  check_out: string;
  room_rate: number;
  paid_amount: number;
  currency_code: string | null;
  resort_id: string;
};
type Unit = { id: string; unit_name: string; status: string; resort_id: string };
type Guest = { id: string; full_name: string };
type Order = {
  id: string; order_type: string; status: string; kitchen_status: string | null;
  total: number; room_id: string; workflow_id: string | null; created_at: string;
};
type Workflow = {
  id: string; workflow_type: string; status: string; source_id: string;
  current_step: string | null; created_at: string;
};

const short = (value: string | null | undefined) => (value ? value.slice(0, 8) : '—');

const WorkflowLabContent = () => {
  const qc = useQueryClient();
  const [bookingId, setBookingId] = useState('');
  const [unitId, setUnitId] = useState('');
  const [itemName, setItemName] = useState('Grilled fish');
  const [itemQty, setItemQty] = useState('1');
  const [itemPrice, setItemPrice] = useState('650');
  const [finalPayment, setFinalPayment] = useState('1000');
  const [checkoutBooking, setCheckoutBooking] = useState('');
  const [checkoutUnit, setCheckoutUnit] = useState('');
  const [busy, setBusy] = useState(false);

  const bookingsQuery = useQuery({
    queryKey: ['wl-bookings'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('resort_ops_bookings')
        .select('id,guest_id,unit_id,check_in,check_out,room_rate,paid_amount,currency_code,resort_id')
        .order('check_in', { ascending: false })
        .limit(100);
      if (error) throw error;
      return (data || []) as Booking[];
    },
  });

  const unitsQuery = useQuery({
    queryKey: ['wl-units'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('units')
        .select('id,unit_name,status,resort_id')
        .order('unit_name');
      if (error) throw error;
      return (data || []) as Unit[];
    },
  });

  const guestsQuery = useQuery({
    queryKey: ['wl-guests'],
    queryFn: async () => {
      const { data, error } = await supabase.from('resort_ops_guests').select('id,full_name').limit(200);
      if (error) throw error;
      return (data || []) as Guest[];
    },
  });

  const ordersQuery = useQuery({
    queryKey: ['wl-orders'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('orders')
        .select('id,order_type,status,kitchen_status,total,room_id,workflow_id,created_at')
        .order('created_at', { ascending: false })
        .limit(50);
      if (error) throw error;
      return (data || []) as Order[];
    },
  });

  const workflowsQuery = useQuery({
    queryKey: ['wl-workflows'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('workflow_instances')
        .select('id,workflow_type,status,source_id,current_step,created_at')
        .order('created_at', { ascending: false })
        .limit(50);
      if (error) throw error;
      return (data || []) as Workflow[];
    },
  });

  const hkOrdersQuery = useQuery({
    queryKey: ['wl-hk-orders'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('housekeeping_orders')
        .select('id,unit_name,booking_id,status,workflow_id,created_at')
        .order('created_at', { ascending: false })
        .limit(50);
      if (error) throw error;
      return (data || []) as any[];
    },
  });

  const guests = useMemo(() => guestsQuery.data || [], [guestsQuery.data]);
  const guestName = (bookingId: string) =>
    guests.find((g) => g.id === (bookingsQuery.data || []).find((b) => b.id === bookingId)?.guest_id)?.full_name || 'Guest';

  const refresh = () => {
    qc.invalidateQueries({ queryKey: ['wl-orders'] });
    qc.invalidateQueries({ queryKey: ['wl-workflows'] });
    qc.invalidateQueries({ queryKey: ['wl-bookings'] });
    qc.invalidateQueries({ queryKey: ['wl-units'] });
    qc.invalidateQueries({ queryKey: ['wl-hk-orders'] });
  };

  const createRoomService = async () => {
    if (!bookingId || !unitId) return toast.error('Select a booking and room');
    setBusy(true);
    try {
      const { data, error } = await supabase.rpc('room_service_request', {
        p_resort: (bookingsQuery.data || []).find((b) => b.id === bookingId)?.resort_id,
        p_booking_id: bookingId,
        p_room_id: unitId,
        p_items: [{ name: itemName, quantity: Number(itemQty) || 1, price: Number(itemPrice) || 0 }],
        p_requested_by: guestName(bookingId),
        p_idempotency_key: `wl-${crypto.randomUUID()}`,
      });
      if (error) throw error;
      toast.success(`Room service created: ${data?.order_id ? 'order ' + short(data.order_id) : 'replay'}`);
      refresh();
    } catch (error: any) {
      toast.error(error?.message || 'Could not create room service');
    } finally {
      setBusy(false);
    }
  };

  const serveOrder = async (orderId: string) => {
    setBusy(true);
    try {
      const { error } = await supabase.rpc('update_service_order', {
        p_order: orderId,
        p_status: 'served',
        p_kitchen_status: 'served',
        p_actor: 'Kitchen',
        p_idempotency_key: `wl-serve-${crypto.randomUUID()}`,
      });
      if (error) throw error;
      toast.success('Order served');
      refresh();
    } catch (error: any) {
      toast.error(error?.message || 'Could not serve order');
    } finally {
      setBusy(false);
    }
  };

  const payOrder = async (order: Order) => {
    setBusy(true);
    try {
      const { error } = await supabase.rpc('update_service_order', {
        p_order: order.id,
        p_status: 'paid',
        p_payment_method: 'Cash',
        p_payment_amount: order.total,
        p_actor: 'Cashier',
        p_idempotency_key: `wl-pay-${crypto.randomUUID()}`,
      });
      if (error) throw error;
      toast.success('Order paid and journal drafted');
      refresh();
    } catch (error: any) {
      toast.error(error?.message || 'Could not post payment');
    } finally {
      setBusy(false);
    }
  };

  const startCheckout = async () => {
    if (!checkoutBooking || !checkoutUnit) return toast.error('Select a booking and room');
    setBusy(true);
    try {
      const { data, error } = await supabase.rpc('checkout_workflow_start', {
        p_resort: (bookingsQuery.data || []).find((b) => b.id === checkoutBooking)?.resort_id,
        p_booking_id: checkoutBooking,
        p_unit_id: checkoutUnit,
        p_housekeeper_id: '00000000-0000-4000-8000-000000000084',
        p_idempotency_key: `wl-checkout-${crypto.randomUUID()}`,
      });
      if (error) throw error;
      toast.success(`Checkout started: HK ${short(data?.housekeeping_order_id)}`);
      refresh();
    } catch (error: any) {
      toast.error(error?.message || 'Could not start checkout');
    } finally {
      setBusy(false);
    }
  };

  const completeHousekeeping = async () => {
    const hk = (hkOrdersQuery.data || []).find(
      (h) => h.booking_id === checkoutBooking && h.unit_name === (unitsQuery.data || []).find((u) => u.id === checkoutUnit)?.unit_name
    ) || (hkOrdersQuery.data || [])[0];
    if (!hk) return toast.error('No housekeeping order found');
    setBusy(true);
    try {
      const { error } = await supabase.rpc('housekeeping_complete', {
        p_housekeeping_order: hk.id,
        p_employee_id: '00000000-0000-4000-8000-000000000084',
        p_employee_name: 'Carla Diaz',
        p_cleaning_notes: 'Cleaned and inspected',
        p_supplies: [],
        p_idempotency_key: `wl-hk-${crypto.randomUUID()}`,
      });
      if (error) throw error;
      toast.success('Housekeeping complete; room ready');
      refresh();
    } catch (error: any) {
      toast.error(error?.message || 'Could not complete housekeeping');
    } finally {
      setBusy(false);
    }
  };

  const completeCheckout = async () => {
    if (!checkoutBooking || !checkoutUnit) return toast.error('Select a booking and room');
    setBusy(true);
    try {
      const { error } = await supabase.rpc('checkout_complete', {
        p_booking_id: checkoutBooking,
        p_unit_id: checkoutUnit,
        p_final_payment: Number(finalPayment) || 0,
        p_payment_method: 'Cash',
        p_employee: 'Reception',
        p_idempotency_key: `wl-complete-${crypto.randomUUID()}`,
        p_workflow_id: (workflowsQuery.data || []).find(
          (w) => w.workflow_type === 'checkout' && w.source_id === checkoutBooking
        )?.id || null,
      });
      if (error) throw error;
      toast.success('Checkout completed; payment/journal processed');
      refresh();
    } catch (error: any) {
      toast.error(error?.message || 'Could not complete checkout');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-4">
      <div>
        <p className="font-display text-[10px] tracking-widest text-muted-foreground uppercase">Operations</p>
        <h1 className="font-display text-2xl md:text-3xl">Workflow Lab</h1>
        <p className="text-sm text-muted-foreground mt-1">
          Drive the room-service and checkout workflows through their real server-side functions. Every action writes an auditable event and a journal draft.
        </p>
      </div>

      <div className="grid gap-3 lg:grid-cols-2">
        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-sm flex items-center gap-2"><ChefHat className="w-4 h-4" /> Room service</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div className="grid gap-2 sm:grid-cols-2">
              <div className="space-y-1">
                <Label>Booking</Label>
                <Select value={bookingId} onValueChange={setBookingId}>
                  <SelectTrigger className="min-h-[44px]"><SelectValue placeholder="Select booking" /></SelectTrigger>
                  <SelectContent>
                    {(bookingsQuery.data || []).map((b) => (
                      <SelectItem key={b.id} value={b.id}>{guestName(b.id)} · {b.check_in} → {b.check_out}</SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
              <div className="space-y-1">
                <Label>Room</Label>
                <Select value={unitId} onValueChange={setUnitId}>
                  <SelectTrigger className="min-h-[44px]"><SelectValue placeholder="Select room" /></SelectTrigger>
                  <SelectContent>
                    {(unitsQuery.data || []).map((u) => (
                      <SelectItem key={u.id} value={u.id}>{u.unit_name} · {u.status}</SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
            </div>
            <div className="grid gap-2 sm:grid-cols-3">
              <div className="space-y-1"><Label>Item</Label><Input value={itemName} onChange={(e) => setItemName(e.target.value)} /></div>
              <div className="space-y-1"><Label>Qty</Label><Input inputMode="numeric" value={itemQty} onChange={(e) => setItemQty(e.target.value)} /></div>
              <div className="space-y-1"><Label>Price</Label><Input inputMode="decimal" value={itemPrice} onChange={(e) => setItemPrice(e.target.value)} /></div>
            </div>
            <Button onClick={createRoomService} disabled={busy} className="w-full gap-2 font-display text-xs tracking-wider">
              <Play className="w-4 h-4" /> Create room-service order
            </Button>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-sm flex items-center gap-2"><ReceiptText className="w-4 h-4" /> Checkout</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div className="grid gap-2 sm:grid-cols-2">
              <div className="space-y-1">
                <Label>Booking</Label>
                <Select value={checkoutBooking} onValueChange={setCheckoutBooking}>
                  <SelectTrigger className="min-h-[44px]"><SelectValue placeholder="Select booking" /></SelectTrigger>
                  <SelectContent>
                    {(bookingsQuery.data || []).map((b) => (
                      <SelectItem key={b.id} value={b.id}>{guestName(b.id)} · {b.check_in} → {b.check_out}</SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
              <div className="space-y-1">
                <Label>Room</Label>
                <Select value={checkoutUnit} onValueChange={setCheckoutUnit}>
                  <SelectTrigger className="min-h-[44px]"><SelectValue placeholder="Select room" /></SelectTrigger>
                  <SelectContent>
                    {(unitsQuery.data || []).map((u) => (
                      <SelectItem key={u.id} value={u.id}>{u.unit_name} · {u.status}</SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
            </div>
            <div className="space-y-1">
              <Label>Final payment</Label>
              <Input inputMode="decimal" value={finalPayment} onChange={(e) => setFinalPayment(e.target.value)} />
            </div>
            <div className="grid gap-2 sm:grid-cols-3">
              <Button onClick={startCheckout} disabled={busy} className="gap-2 font-display text-xs tracking-wider">
                <Sparkles className="w-4 h-4" /> Start HK
              </Button>
              <Button onClick={completeHousekeeping} disabled={busy} variant="outline" className="gap-2 font-display text-xs tracking-wider">
                <ChefHat className="w-4 h-4" /> Complete HK
              </Button>
              <Button onClick={completeCheckout} disabled={busy} className="gap-2 font-display text-xs tracking-wider">
                <WalletCards className="w-4 h-4" /> Complete checkout
              </Button>
            </div>
          </CardContent>
        </Card>
      </div>

      <div className="grid gap-3 lg:grid-cols-2">
        <Card>
          <CardHeader className="pb-2"><CardTitle className="text-sm">Recent orders</CardTitle></CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Order</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead>Total</TableHead>
                  <TableHead><span className="sr-only">Actions</span></TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {(ordersQuery.data || []).map((o) => (
                  <TableRow key={o.id}>
                    <TableCell className="font-mono text-xs">{short(o.id)} · {o.order_type}</TableCell>
                    <TableCell><Badge>{o.status}</Badge></TableCell>
                    <TableCell>{Number(o.total || 0).toFixed(2)}</TableCell>
                    <TableCell className="text-right">
                      {o.status === 'pending' && (
                        <Button size="sm" variant="outline" onClick={() => serveOrder(o.id)} disabled={busy}>Serve</Button>
                      )}
                      {o.status === 'served' && (
                        <Button size="sm" onClick={() => payOrder(o)} disabled={busy}>Pay</Button>
                      )}
                    </TableCell>
                  </TableRow>
                ))}
                {!(ordersQuery.data || []).length && (
                  <TableRow><TableCell colSpan={4} className="text-center text-muted-foreground py-6">No orders yet.</TableCell></TableRow>
                )}
              </TableBody>
            </Table>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2"><CardTitle className="text-sm">Recent workflows</CardTitle></CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Type</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead>Step</TableHead>
                  <TableHead>Created</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {(workflowsQuery.data || []).map((w) => (
                  <TableRow key={w.id}>
                    <TableCell className="capitalize">{w.workflow_type.replace('_', ' ')}</TableCell>
                    <TableCell><Badge>{w.status}</Badge></TableCell>
                    <TableCell className="text-xs">{w.current_step || '—'}</TableCell>
                    <TableCell className="text-xs">{new Date(w.created_at).toLocaleString()}</TableCell>
                  </TableRow>
                ))}
                {!(workflowsQuery.data || []).length && (
                  <TableRow><TableCell colSpan={4} className="text-center text-muted-foreground py-6">No workflows yet.</TableCell></TableRow>
                )}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      </div>
    </div>
  );
};

const WorkflowLab = () => (
  <RequireAuth adminOnly>
    <div className="mx-auto max-w-7xl px-4 py-6">
      <WorkflowLabContent />
    </div>
  </RequireAuth>
);

export default WorkflowLab;