import { useEffect, useMemo, useState, type FormEvent } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import { supabase } from '@/integrations/supabase/client';
import { formatMoney, type CurrencyCode } from '@/lib/money';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { Badge } from '@/components/ui/badge';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { toast } from 'sonner';
import {
  ArrowLeftRight, CheckCircle2, ClipboardCheck, Landmark,
  Plus, RefreshCw, WalletCards,
} from 'lucide-react';
import { LuxuryCard, LuxuryHeader } from '@/components/luxury';
import RequireAuth from '@/components/RequireAuth';

type Currency = CurrencyCode;
type Account = {
  id: string; resort_id: string; code: string; name: string; type: string;
  normal_balance: string; parent_id: string | null; active: boolean;
};
type JournalEntry = {
  id: string; resort_id: string; period_id: string; entry_date: string; memo: string | null;
  status: string; reversal_of: string | null; created_at: string; posted_at: string | null;
};
type JournalLine = {
  id: string; journal_entry_id: string; account_id: string; line_no: number;
  debit: number; credit: number;
};
type Approval = {
  id: string; resort_id: string; entity_type: string; entity_id: string; action: string;
  amount: number | null; currency_code: string | null; status: string;
  requested_by: string | null; approved_by: string | null; created_at: string;
};
type Payment = {
  id: string; resort_id: string; booking_id: string | null; order_id: string | null;
  room_transaction_id: string | null; amount: number; currency_code: string; method: string;
  status: string; reference: string | null; paid_at: string;
};
type Deposit = {
  id: string; resort_id: string; booking_id: string | null; amount: number;
  currency_code: string; status: string; due_date: string | null;
};
type Refund = {
  id: string; resort_id: string; payment_id: string; amount: number; reason: string;
  status: string; created_at: string;
};
type AuditRow = {
  id: string; resort_id: string; action: string; entity_type: string; entity_id: string | null;
  actor: string | null; payload: any; created_at: string;
};
type Period = {
  id: string; resort_id: string; period_start: string; period_end: string;
  status: string; closed_at: string | null; closed_reason: string | null;
};
type BankAccount = { id: string; resort_id: string; name: string; account_no: string | null; currency_code: string; opening_balance: number; status: string };
type BankTxn = { id: string; resort_id: string; bank_account_id: string; transaction_date: string; description: string; amount: number; direction: string; status: string; payment_id: string | null; payment_type: 'ar' | 'ap' | null; invoice_id: string | null; matched_amount: number | null; reconciliation_id: string | null; source_ref?: string | null };
type BankRecon = { id: string; resort_id: string; bank_account_id: string; statement_date: string; opening_balance: number; statement_balance: number; status: string; adjustment_total: number; matched_count: number; unmatched_count: number; approved_by: string | null; approved_at: string | null; notes: string | null; idempotency_key: string | null };

const money = (value: number | null | undefined, currency: string = 'PHP') =>
  formatMoney(Number(value || 0), (currency || 'PHP') as Currency);

const today = () => new Date().toISOString().slice(0, 10);
const monthStart = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-01`; };
const monthEnd = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()).padStart(2, '0')}`; };

const FinancialConsoleContent = () => {
  const qc = useQueryClient();
  const [tab, setTab] = useState('overview');
  const [start, setStart] = useState(monthStart());
  const [end, setEnd] = useState(monthEnd());
  const [detailEntry, setDetailEntry] = useState<JournalEntry | null>(null);
  const [detailLines, setDetailLines] = useState<JournalLine[]>([]);

  const { data: resorts } = useQuery({
    queryKey: ['finance-resorts'],
    queryFn: async () => {
      const { data, error } = await supabase.from('resorts').select('id,name').order('name');
      if (error) throw error;
      return data || [];
    },
  });
  const resortId = resorts?.[0]?.id as string | undefined;

  const { data: accounts = [], isLoading: accountsLoading } = useQuery({
    queryKey: ['finance-accounts', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('accounts').select('*').order('code');
      if (error) throw error;
      return (data || []) as Account[];
    },
  });

  const { data: periods = [] } = useQuery({
    queryKey: ['finance-periods', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('posting_periods').select('*').order('period_start');
      if (error) throw error;
      return (data || []) as Period[];
    },
  });

  const { data: entries = [] } = useQuery({
    queryKey: ['finance-entries', resortId, start, end],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('journal_entries')
        .select('*').gte('entry_date', start).lte('entry_date', end).order('entry_date', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as JournalEntry[];
    },
  });

  const { data: approvals = [] } = useQuery({
    queryKey: ['finance-approvals', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('approval_requests').select('*').order('created_at', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as Approval[];
    },
  });

  const { data: payments = [] } = useQuery({
    queryKey: ['finance-payments', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('payments').select('*').order('paid_at', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as Payment[];
    },
  });

  const { data: deposits = [] } = useQuery({
    queryKey: ['finance-deposits', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('deposits').select('*').order('created_at', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as Deposit[];
    },
  });

  const { data: refunds = [] } = useQuery({
    queryKey: ['finance-refunds', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('refunds').select('*').order('created_at', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as Refund[];
    },
  });

  const { data: audit = [] } = useQuery({
    queryKey: ['finance-audit', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('financial_audit_log').select('*').order('created_at', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as AuditRow[];
    },
  });

  const { data: bankAccounts = [] } = useQuery({
    queryKey: ['finance-banks', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('bank_accounts').select('*').order('name');
      if (error) throw error;
      return (data || []) as BankAccount[];
    },
  });

  const { data: bankTxns = [] } = useQuery({
    queryKey: ['finance-bank-txns', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('bank_transactions').select('*').order('transaction_date', { ascending: false }).limit(200);
      if (error) throw error;
      return (data || []) as BankTxn[];
    },
  });

  const { data: bankRecons = [] } = useQuery({
    queryKey: ['finance-bank-recons', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('bank_reconciliations').select('*').order('statement_date', { ascending: false }).limit(100);
      if (error) throw error;
      return (data || []) as BankRecon[];
    },
  });

  const { data: arInvoices = [] } = useQuery({
    queryKey: ['finance-ar-invoices', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('ar_invoices').select('*').order('issue_date', { ascending: false }).limit(100);
      if (error) throw error;
      return data || [];
    },
  });

  const { data: apInvoices = [] } = useQuery({
    queryKey: ['finance-ap-invoices', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('ap_invoices').select('*').order('issue_date', { ascending: false }).limit(100);
      if (error) throw error;
      return data || [];
    },
  });

  const { data: arPayments = [] } = useQuery({
    queryKey: ['finance-ar-payments', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('ar_payments').select('*').order('paid_at', { ascending: false }).limit(200);
      if (error) throw error;
      return data || [];
    },
  });

  const { data: apPayments = [] } = useQuery({
    queryKey: ['finance-ap-payments', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('ap_payments').select('*').order('paid_at', { ascending: false }).limit(200);
      if (error) throw error;
      return data || [];
    },
  });

  const { data: customers = [] } = useQuery({
    queryKey: ['finance-customers', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('customers').select('*').order('name');
      if (error) throw error;
      return data || [];
    },
  });

  const { data: suppliers = [] } = useQuery({
    queryKey: ['finance-suppliers', resortId],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.from('suppliers').select('*').order('name');
      if (error) throw error;
      return data || [];
    },
  });

  const pnl = useQuery({
    queryKey: ['finance-pnl', resortId, start, end],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('pnl_gl_summary', { p_resort: resortId, p_start: start, p_end: end });
      if (error) throw error;
      return Array.isArray(data) ? data[0] : data;
    },
  });

  const balanceSheet = useQuery({
    queryKey: ['finance-bs', resortId, end],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('balance_sheet_summary', { p_resort: resortId, p_as_of: end });
      if (error) throw error;
      return Array.isArray(data) ? data[0] : data;
    },
  });

  const cashFlow = useQuery({
    queryKey: ['finance-cashflow', resortId, start, end],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('cash_flow_statement', { p_resort: resortId, p_start: start, p_end: end });
      if (error) throw error;
      return (data || []) as { category: string; amount: number }[];
    },
  });

  const arAging = useQuery({
    queryKey: ['finance-ar', resortId, end],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('ar_aging', { p_resort: resortId, p_as_of: end });
      if (error) throw error;
      return (data || []) as any[];
    },
  });

  const apAging = useQuery({
    queryKey: ['finance-ap', resortId, end],
    enabled: !!resortId,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('ap_aging', { p_resort: resortId, p_as_of: end });
      if (error) throw error;
      return (data || []) as any[];
    },
  });

  const accountsByName = useMemo(() => new Map(accounts.map((a) => [a.id, a])), [accounts]);

  const openPeriod = useMemo(
    () => periods.find((p) => p.status === 'open' && p.period_start <= today() && today() <= p.period_end),
    [periods],
  );

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: ['finance-accounts'] });
    qc.invalidateQueries({ queryKey: ['finance-entries'] });
    qc.invalidateQueries({ queryKey: ['finance-approvals'] });
    qc.invalidateQueries({ queryKey: ['finance-pnl'] });
    qc.invalidateQueries({ queryKey: ['finance-bs'] });
    qc.invalidateQueries({ queryKey: ['finance-cashflow'] });
    qc.invalidateQueries({ queryKey: ['finance-ar'] });
    qc.invalidateQueries({ queryKey: ['finance-ap'] });
    qc.invalidateQueries({ queryKey: ['finance-ar-invoices'] });
    qc.invalidateQueries({ queryKey: ['finance-ap-invoices'] });
    qc.invalidateQueries({ queryKey: ['finance-ar-payments'] });
    qc.invalidateQueries({ queryKey: ['finance-ap-payments'] });
    qc.invalidateQueries({ queryKey: ['finance-bank-txns'] });
    qc.invalidateQueries({ queryKey: ['finance-bank-recons'] });
    qc.invalidateQueries({ queryKey: ['finance-periods'] });
  };

  const createAccount = async (form: { code: string; name: string; type: string; normal_balance: string }) => {
    if (!resortId) return;
    const { error } = await supabase.from('accounts').insert({
      resort_id: resortId, code: form.code, name: form.name, type: form.type,
      normal_balance: form.normal_balance,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Account created'); invalidate();
  };

  const setAccountActive = async (account: Account, active: boolean) => {
    const { error } = await supabase.from('accounts').update({ active }).eq('id', account.id);
    if (error) { toast.error(error.message); return; }
    toast.success(active ? 'Account activated' : 'Account deactivated'); invalidate();
  };

  const decideApproval = async (approval: Approval, decision: 'approved' | 'rejected') => {
    const { error } = await supabase.rpc('decide_financial_approval', {
      p_request: approval.id, p_decision: decision,
      p_reason: decision === 'rejected' ? 'Rejected from the finance console' : null,
      p_decided_by: null,
    });
    if (error) { toast.error(error.message); return; }
    toast.success(`Approval ${decision}`); invalidate();
  };

  const createJournal = async (form: { memo: string; lines: { account_id: string; debit: number; credit: number }[] }) => {
    if (!resortId || !openPeriod) { toast.error('No open posting period for today'); return; }
    if (form.lines.length < 2) { toast.error('Add at least two lines'); return; }
    const debit = form.lines.reduce((s, l) => s + (Number(l.debit) || 0), 0);
    const credit = form.lines.reduce((s, l) => s + (Number(l.credit) || 0), 0);
    if (debit !== credit) { toast.error(`Entry does not balance (debits ${debit}, credits ${credit})`); return; }
    if (debit <= 0) { toast.error('Entry must have value'); return; }

    const { data: entry, error: entryError } = await supabase.from('journal_entries').insert({
      resort_id: resortId, period_id: openPeriod.id, entry_date: today(), memo: form.memo, status: 'draft',
    }).select('id').single();
    if (entryError || !entry) { toast.error(entryError?.message || 'Could not create entry'); return; }

    const rows = form.lines.map((l, idx) => ({
      journal_entry_id: entry.id, account_id: l.account_id, line_no: idx + 1,
      debit: Number(l.debit) || 0, credit: Number(l.credit) || 0,
    }));
    const { error: linesError } = await supabase.from('journal_lines').insert(rows);
    if (linesError) { toast.error(linesError.message); return; }
    toast.success('Draft journal entry created'); setTab('journals'); invalidate();
  };

  const postEntry = async (entry: JournalEntry) => {
    const { error } = await supabase.rpc('post_journal_entry', { p_entry: entry.id });
    if (error) { toast.error(error.message); return; }
    toast.success('Journal entry posted'); invalidate();
  };

  const closePeriod = async (period: Period) => {
    const reason = window.prompt('Reason for closing this period:', 'Month-end close');
    if (!reason) return;
    const { error } = await supabase.rpc('close_posting_period', { p_period: period.id, p_reason: reason });
    if (error) { toast.error(error.message); return; }
    toast.success('Period closed'); invalidate();
  };

  const createPayment = async (form: { target_type: 'booking' | 'order' | 'room_transaction'; target_id: string; amount: number; currency: string; method: string; reference: string }) => {
    if (!resortId) return;
    let bookingId: string | null = null;
    let orderId: string | null = null;
    let roomTxnId: string | null = null;
    if (form.target_type === 'booking') bookingId = form.target_id;
    if (form.target_type === 'order') orderId = form.target_id;
    if (form.target_type === 'room_transaction') roomTxnId = form.target_id;

    const { data: paymentId, error } = await supabase.rpc('record_payment', {
      p_resort: resortId, p_booking: bookingId, p_order: orderId, p_room_transaction: roomTxnId,
      p_amount: form.amount, p_currency: form.currency, p_method: form.method, p_reference: form.reference,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Payment recorded');
    if (bookingId || orderId || roomTxnId) {
      await supabase.rpc('allocate_payment', {
        p_payment: paymentId,
        p_target_type: form.target_type,
        p_target_id: form.target_id,
        p_amount: form.amount,
      });
    }
    invalidate();
  };

  const createRefund = async (form: { payment_id: string; amount: number; reason: string }) => {
    const { error } = await supabase.rpc('refund_payment', {
      p_payment: form.payment_id, p_amount: form.amount, p_reason: form.reason, p_approved_by: null,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Refund recorded'); invalidate();
  };

  const createBankTxn = async (form: { bank_account_id: string; transaction_date: string; description: string; amount: number; direction: 'debit' | 'credit' }) => {
    if (!resortId) return;
    const { error } = await supabase.from('bank_transactions').insert({
      resort_id: resortId, bank_account_id: form.bank_account_id, transaction_date: form.transaction_date,
      description: form.description, amount: form.amount, direction: form.direction, status: 'unreconciled',
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank transaction recorded'); invalidate();
  };

  const createBankAccount = async (form: { name: string; account_no: string; currency: string; opening_balance: number }) => {
    if (!resortId) return;
    const { error } = await supabase.from('bank_accounts').insert({
      resort_id: resortId, name: form.name, account_no: form.account_no || null,
      currency_code: form.currency, opening_balance: Number(form.opening_balance) || 0,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank account created'); invalidate();
  };

  const employeeId = typeof localStorage !== 'undefined' ? localStorage.getItem('emp_id') : null;

  const createArInvoice = async (form: { customer_id: string; invoice_no: string; total: number; currency: string; issue_date: string; due_date: string; revenue_account_code: string; source_ref: string }) => {
    if (!resortId) return;
    const { data, error } = await supabase.rpc('create_ar_invoice', {
      p_resort: resortId, p_customer_id: form.customer_id, p_invoice_no: form.invoice_no,
      p_total: form.total, p_currency: form.currency, p_issue_date: form.issue_date,
      p_due_date: form.due_date || null, p_revenue_account_code: form.revenue_account_code,
      p_source_ref: form.source_ref || null,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('AR invoice created'); invalidate();
  };

  const createApBill = async (form: { supplier_id: string; invoice_no: string; total: number; currency: string; issue_date: string; due_date: string; expense_account_code: string; source_ref: string }) => {
    if (!resortId) return;
    const { data, error } = await supabase.rpc('create_ap_bill', {
      p_resort: resortId, p_supplier_id: form.supplier_id, p_invoice_no: form.invoice_no,
      p_total: form.total, p_currency: form.currency, p_issue_date: form.issue_date,
      p_due_date: form.due_date || null, p_expense_account_code: form.expense_account_code,
      p_source_ref: form.source_ref || null,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('AP bill created'); invalidate();
  };

  const recordArPayment = async (invoiceId: string, form: { amount: number; method: string; reference: string; bank_account_id: string | null }) => {
    if (!resortId) return;
    const { data, error } = await supabase.rpc('record_ar_payment', {
      p_invoice_id: invoiceId, p_amount: form.amount, p_method: form.method,
      p_reference: form.reference || null, p_bank_account_id: form.bank_account_id,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('AR payment recorded'); invalidate();
  };

  const recordApPayment = async (invoiceId: string, form: { amount: number; method: string; reference: string; bank_account_id: string | null }) => {
    if (!resortId) return;
    const { data, error } = await supabase.rpc('record_ap_payment', {
      p_invoice_id: invoiceId, p_amount: form.amount, p_method: form.method,
      p_reference: form.reference || null, p_bank_account_id: form.bank_account_id,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('AP payment recorded'); invalidate();
  };

  const matchBank = async (txnId: string, paymentId: string, invoiceId: string, amount: number) => {
    const { data, error } = await supabase.rpc('match_bank_transaction', {
      p_transaction_id: txnId, p_payment_id: paymentId, p_invoice_id: invoiceId, p_amount: amount,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank transaction matched'); invalidate();
    qc.invalidateQueries({ queryKey: ['finance-recon-detail'] });
  };

  const ignoreTxn = async (txnId: string, reason: string) => {
    if (!employeeId) { toast.error('Sign in as staff first'); return; }
    const { error } = await supabase.rpc('ignore_bank_transaction', {
      p_transaction_id: txnId, p_reason: reason, p_approver: employeeId,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank transaction ignored'); invalidate();
    qc.invalidateQueries({ queryKey: ['finance-recon-detail'] });
  };

  const adjustRecon = async (reconId: string, reason: string) => {
    if (!employeeId) { toast.error('Sign in as staff first'); return; }
    const { data, error } = await supabase.rpc('adjust_bank_reconciliation', {
      p_reconciliation_id: reconId, p_reason: reason, p_approver: employeeId,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank adjustment posted'); invalidate();
    qc.invalidateQueries({ queryKey: ['finance-recon-detail'] });
  };

  const approveRecon = async (reconId: string) => {
    if (!employeeId) { toast.error('Sign in as staff first'); return; }
    const { data, error } = await supabase.rpc('approve_bank_reconciliation', {
      p_reconciliation_id: reconId, p_approver: employeeId,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank reconciliation approved'); invalidate();
    qc.invalidateQueries({ queryKey: ['finance-recon-detail'] });
  };

  const createRecon = async (form: { bank_account_id: string; statement_date: string; statement_balance: number }) => {
    if (!resortId) return;
    const { data, error } = await supabase.rpc('create_bank_reconciliation', {
      p_resort: resortId, p_bank_account: form.bank_account_id,
      p_statement_date: form.statement_date, p_statement_balance: form.statement_balance,
    });
    if (error) { toast.error(error.message); return; }
    toast.success('Bank reconciliation created'); invalidate();
  };

  const arTotal = (arAging.data || []).reduce((s, r) => s + Number(r.balance || 0), 0);
  const apTotal = (apAging.data || []).reduce((s, r) => s + Number(r.balance || 0), 0);
  const pendingApprovals = (approvals || []).filter((a) => a.status === 'pending').length;
  const draftEntries = (entries || []).filter((e) => e.status === 'draft').length;

  const openEntry = async (entry: JournalEntry) => {
    setDetailEntry(entry);
    const { data, error } = await supabase.from('journal_lines').select('*').eq('journal_entry_id', entry.id).order('line_no');
    if (error) { toast.error(error.message); setDetailLines([]); return; }
    setDetailLines((data || []) as JournalLine[]);
  };

  return (
    <div className="min-h-screen bg-background">
      <header className="border-b border-border/60 bg-card/40 backdrop-blur sticky top-0 z-30">
        <div className="max-w-7xl mx-auto px-4 py-3 flex items-center justify-between gap-3">
          <div className="flex items-center gap-3 min-w-0">
            <Link to="/admin" className="inline-flex items-center gap-2 text-muted-foreground hover:text-foreground">
              <ArrowLeftRight className="w-4 h-4" />
              <span className="font-display text-xs tracking-wider hidden sm:inline">Admin</span>
            </Link>
            <div className="h-6 w-px bg-border" />
            <Landmark className="w-5 h-5 text-gold" />
            <div className="min-w-0">
              <p className="font-display text-sm tracking-wider leading-tight">Financial Console</p>
              <p className="font-body text-[11px] text-muted-foreground truncate">Isla Verde Resort · live accounting engine</p>
            </div>
          </div>
          <div className="flex items-center gap-2">
            <Badge variant="outline" className="font-body text-[10px] tracking-wider">{resortId ? 'RESORT LINKED' : 'NO RESORT'}</Badge>
            <Badge variant="secondary" className="font-body text-[10px] tracking-wider">ACCOUNTING ENGINE</Badge>
          </div>
        </div>
      </header>

      <main className="max-w-7xl mx-auto px-4 py-6 space-y-6">
        <LuxuryHeader
          eyebrow="Financial overview"
          greeting="Books that reconcile."
          meta="Posted journal entries only. Drafts, pending approvals and unreconciled bank items are shown separately."
          right={
            <div className="flex flex-wrap items-center gap-2">
              <Input type="date" value={start} onChange={(e) => setStart(e.target.value)} className="w-[150px]" aria-label="Report start date" />
              <Input type="date" value={end} onChange={(e) => setEnd(e.target.value)} className="w-[150px]" aria-label="Report end date" />
              <Button size="sm" variant="outline" onClick={() => { setStart(monthStart()); setEnd(monthEnd()); }}>
                <RefreshCw className="w-4 h-4" /> This month
              </Button>
            </div>
          }
        />

        <Tabs value={tab} onValueChange={setTab} className="w-full">
          <TabsList className="flex flex-wrap gap-1 h-auto bg-transparent p-0">
            {[
              ['overview', 'Overview'], ['accounts', 'Chart of Accounts'], ['ledger', 'General Ledger'],
              ['journals', 'Journal Entries'], ['approvals', 'Approvals'], ['payments', 'Payments'],
              ['ar-ap', 'AR / AP'], ['bank', 'Bank'], ['periods', 'Periods'], ['audit', 'Audit'],
            ].map(([value, label]) => (
              <TabsTrigger key={value as string} value={value as string} className="font-display text-[11px] tracking-wider min-h-[40px]">
                {label}
              </TabsTrigger>
            ))}
          </TabsList>

          <TabsContent value="overview" className="space-y-4 mt-4">
            <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              <LuxuryCard className="p-4">
                <p className="font-body text-[10px] tracking-[0.2em] uppercase text-muted-foreground">Revenue (GL)</p>
                <p className="font-serif-display text-2xl mt-2 tabular-nums">{money(pnl.data?.revenue, 'PHP')}</p>
                <p className="font-body text-[11px] text-muted-foreground mt-1">Posted revenue, {start} to {end}</p>
              </LuxuryCard>
              <LuxuryCard className="p-4">
                <p className="font-body text-[10px] tracking-[0.2em] uppercase text-muted-foreground">Expenses (GL)</p>
                <p className="font-serif-display text-2xl mt-2 tabular-nums">{money(pnl.data?.expenses, 'PHP')}</p>
                <p className="font-body text-[11px] text-muted-foreground mt-1">Posted expenses, same period</p>
              </LuxuryCard>
              <LuxuryCard className="p-4">
                <p className="font-body text-[10px] tracking-[0.2em] uppercase text-muted-foreground">Net profit</p>
                <p className={`font-serif-display text-2xl mt-2 tabular-nums ${(pnl.data?.net_profit || 0) >= 0 ? 'text-emerald' : 'text-destructive'}`}>
                  {money(pnl.data?.net_profit, 'PHP')}
                </p>
                <p className="font-body text-[11px] text-muted-foreground mt-1">After GL expenses</p>
              </LuxuryCard>
              <LuxuryCard className="p-4">
                <p className="font-body text-[10px] tracking-[0.2em] uppercase text-muted-foreground">Trial balance</p>
                <p className="font-serif-display text-2xl mt-2 tabular-nums">{money(balanceSheet.data?.assets, 'PHP')}</p>
                <p className="font-body text-[11px] text-muted-foreground mt-1">Assets at {end} · diff {money(balanceSheet.data?.difference, 'PHP')}</p>
              </LuxuryCard>
            </div>

            <div className="grid gap-4 lg:grid-cols-3">
              <LuxuryCard className="p-4 lg:col-span-2">
                <CardHeader className="p-0 pb-3">
                  <CardTitle className="font-display text-sm tracking-wider">P&L from posted journal</CardTitle>
                </CardHeader>
                <CardContent className="p-0 space-y-2 font-body text-sm">
                  <Row label="Revenue" value={money(pnl.data?.revenue, 'PHP')} />
                  <Row label="Expenses" value={money(pnl.data?.expenses, 'PHP')} />
                  <Row label="Net profit" value={money(pnl.data?.net_profit, 'PHP')} strong />
                  <p className="text-[11px] text-muted-foreground pt-2">This is the GL-backed P&L. It excludes drafts and pending events.</p>
                </CardContent>
              </LuxuryCard>

              <LuxuryCard className="p-4">
                <CardHeader className="p-0 pb-3">
                  <CardTitle className="font-display text-sm tracking-wider">Working controls</CardTitle>
                </CardHeader>
                <CardContent className="p-0 space-y-3 font-body text-sm">
                  <Mini label="Draft entries" value={String(draftEntries)} />
                  <Mini label="Pending approvals" value={String(pendingApprovals)} />
                  <Mini label="AR open balance" value={money(arTotal, 'PHP')} />
                  <Mini label="AP open balance" value={money(apTotal, 'PHP')} />
                  <div className="flex flex-wrap gap-2 pt-1">
                    <Button size="sm" variant="outline" onClick={() => setTab('approvals')}><ClipboardCheck className="w-4 h-4" /> Review</Button>
                    <Button size="sm" variant="outline" onClick={() => setTab('journals')}><Plus className="w-4 h-4" /> New entry</Button>
                  </div>
                </CardContent>
              </LuxuryCard>
            </div>

            <div className="grid gap-4 lg:grid-cols-2">
              <LuxuryCard className="p-4">
                <CardHeader className="p-0 pb-3 flex flex-row items-center justify-between">
                  <CardTitle className="font-display text-sm tracking-wider">Cash flow</CardTitle>
                  <Badge variant="outline" className="font-body text-[10px]">{start} → {end}</Badge>
                </CardHeader>
                <CardContent className="p-0 space-y-2 font-body text-sm">
                  {(cashFlow.data || []).map((r) => <Row key={r.category} label={r.category} value={money(r.amount, 'PHP')} />)}
                </CardContent>
              </LuxuryCard>

              <LuxuryCard className="p-4">
                <CardHeader className="p-0 pb-3">
                  <CardTitle className="font-display text-sm tracking-wider">Recent journal entries</CardTitle>
                </CardHeader>
                <CardContent className="p-0">
                  <Table>
                    <TableHeader><TableRow><TableHead>Date</TableHead><TableHead>Memo</TableHead><TableHead>Status</TableHead></TableRow></TableHeader>
                    <TableBody>
                      {(entries || []).slice(0, 8).map((e) => (
                        <TableRow key={e.id}>
                          <TableCell className="font-body text-xs">{e.entry_date}</TableCell>
                          <TableCell className="font-body text-xs">{e.memo || '—'}</TableCell>
                          <TableCell><StatusBadge status={e.status} /></TableCell>
                        </TableRow>
                      ))}
                      {(entries || []).length === 0 && <TableRow><TableCell colSpan={3} className="font-body text-xs text-muted-foreground">No entries in this range.</TableCell></TableRow>}
                    </TableBody>
                  </Table>
                </CardContent>
              </LuxuryCard>
            </div>
          </TabsContent>

          <TabsContent value="accounts" className="space-y-4 mt-4">
            <AccountForm onSubmit={createAccount} />
            <LuxuryCard className="p-4">
              <CardHeader className="p-0 pb-3 flex flex-row items-center justify-between">
                <CardTitle className="font-display text-sm tracking-wider">Chart of accounts</CardTitle>
                <Badge variant="outline" className="font-body text-[10px]">{accounts.length} accounts</Badge>
              </CardHeader>
              <div className="overflow-x-auto">
                <Table>
                  <TableHeader><TableRow><TableHead>Code</TableHead><TableHead>Name</TableHead><TableHead>Type</TableHead><TableHead>Normal</TableHead><TableHead>Status</TableHead><TableHead><span className="sr-only">Actions</span></TableHead></TableRow></TableHeader>
                  <TableBody>
                    {accounts.map((a) => (
                      <TableRow key={a.id}>
                        <TableCell className="font-body text-xs">{a.code}</TableCell>
                        <TableCell className="font-body text-xs">{a.name}</TableCell>
                        <TableCell className="font-body text-xs capitalize">{a.type}</TableCell>
                        <TableCell className="font-body text-xs capitalize">{a.normal_balance}</TableCell>
                        <TableCell><Badge variant={a.active ? 'secondary' : 'outline'} className="font-body text-[10px]">{a.active ? 'Active' : 'Inactive'}</Badge></TableCell>
                        <TableCell><Button size="sm" variant="ghost" onClick={() => setAccountActive(a, !a.active)}>{a.active ? 'Deactivate' : 'Activate'}</Button></TableCell>
                      </TableRow>
                    ))}
                    {accountsLoading && <TableRow><TableCell colSpan={6} className="font-body text-xs text-muted-foreground">Loading…</TableCell></TableRow>}
                  </TableBody>
                </Table>
              </div>
            </LuxuryCard>
          </TabsContent>

          <TabsContent value="ledger" className="space-y-4 mt-4">
            <LuxuryCard className="p-4">
              <CardHeader className="p-0 pb-3 flex flex-row items-center justify-between">
                <CardTitle className="font-display text-sm tracking-wider">General Ledger</CardTitle>
                <Badge variant="outline" className="font-body text-[10px]">{entries.length} entries</Badge>
              </CardHeader>
              <div className="overflow-x-auto">
                <Table>
                  <TableHeader><TableRow><TableHead>Date</TableHead><TableHead>Memo</TableHead><TableHead>Status</TableHead><TableHead>Action</TableHead></TableRow></TableHeader>
                  <TableBody>
                    {(entries || []).map((e) => (
                      <TableRow key={e.id}>
                        <TableCell className="font-body text-xs">{e.entry_date}</TableCell>
                        <TableCell className="font-body text-xs">{e.memo || '—'}</TableCell>
                        <TableCell><StatusBadge status={e.status} /></TableCell>
                        <TableCell><Button size="sm" variant="ghost" onClick={() => openEntry(e)}>View lines</Button></TableCell>
                      </TableRow>
                    ))}
                    {entries.length === 0 && <TableRow><TableCell colSpan={4} className="font-body text-xs text-muted-foreground">No entries in this range.</TableCell></TableRow>}
                  </TableBody>
                </Table>
              </div>
            </LuxuryCard>
            {detailEntry && (
              <LuxuryCard className="p-4">
                <CardHeader className="p-0 pb-3 flex flex-row items-center justify-between">
                  <div>
                    <CardTitle className="font-display text-sm tracking-wider">{detailEntry.memo || 'Journal entry'}</CardTitle>
                    <p className="font-body text-[11px] text-muted-foreground">{detailEntry.entry_date} · {detailEntry.status}</p>
                  </div>
                  <Button size="sm" variant="outline" onClick={() => setDetailEntry(null)}>Close</Button>
                </CardHeader>
                <EntryLines lines={detailLines} accountsByName={accountsByName} />
              </LuxuryCard>
            )}
          </TabsContent>

          <TabsContent value="journals" className="space-y-4 mt-4">
            <JournalForm accounts={accounts} onSubmit={createJournal} />
            <LuxuryCard className="p-4">
              <CardHeader className="p-0 pb-3">
                <CardTitle className="font-display text-sm tracking-wider">Journal entries</CardTitle>
              </CardHeader>
              <div className="overflow-x-auto">
                <Table>
                  <TableHeader><TableRow><TableHead>Date</TableHead><TableHead>Memo</TableHead><TableHead>Status</TableHead><TableHead><span className="sr-only">Action</span></TableHead></TableRow></TableHeader>
                  <TableBody>
                    {(entries || []).map((e) => (
                      <TableRow key={e.id}>
                        <TableCell className="font-body text-xs">{e.entry_date}</TableCell>
                        <TableCell className="font-body text-xs">{e.memo || '—'}</TableCell>
                        <TableCell><StatusBadge status={e.status} /></TableCell>
                        <TableCell>
                          {e.status === 'draft' ? (
                            <Button size="sm" onClick={() => postEntry(e)}><CheckCircle2 className="w-4 h-4" /> Post</Button>
                          ) : <span className="font-body text-[11px] text-muted-foreground">Posted</span>}
                        </TableCell>
                      </TableRow>
                    ))}
                  </TableBody>
                </Table>
              </div>
            </LuxuryCard>
          </TabsContent>

          <TabsContent value="approvals" className="space-y-4 mt-4">
            <LuxuryCard className="p-4">
              <CardHeader className="p-0 pb-3">
                <CardTitle className="font-display text-sm tracking-wider">Approval inbox</CardTitle>
                <p className="font-body text-[11px] text-muted-foreground">Only an admin can decide. Agents can prepare entries but cannot approve or post.</p>
              </CardHeader>
              <div className="overflow-x-auto">
                <Table>
                  <TableHeader><TableRow><TableHead>Date</TableHead><TableHead>Type</TableHead><TableHead>Action</TableHead><TableHead>Amount</TableHead><TableHead>Status</TableHead><TableHead><span className="sr-only">Decision</span></TableHead></TableRow></TableHeader>
                  <TableBody>
                    {(approvals || []).map((a) => (
                      <TableRow key={a.id}>
                        <TableCell className="font-body text-xs">{new Date(a.created_at).toLocaleString()}</TableCell>
                        <TableCell className="font-body text-xs">{a.entity_type}</TableCell>
                        <TableCell className="font-body text-xs capitalize">{a.action}</TableCell>
                        <TableCell className="font-body text-xs">{money(a.amount, a.currency_code || 'PHP')}</TableCell>
                        <TableCell><StatusBadge status={a.status} /></TableCell>
                        <TableCell>
                          {a.status === 'pending' && (
                            <div className="flex gap-1">
                              <Button size="sm" onClick={() => decideApproval(a, 'approved')}>Approve</Button>
                              <Button size="sm" variant="outline" onClick={() => decideApproval(a, 'rejected')}>Reject</Button>
                            </div>
                          )}
                        </TableCell>
                      </TableRow>
                    ))}
                    {approvals.length === 0 && <TableRow><TableCell colSpan={6} className="font-body text-xs text-muted-foreground">No approval requests.</TableCell></TableRow>}
                  </TableBody>
                </Table>
              </div>
            </LuxuryCard>
          </TabsContent>

          <TabsContent value="payments" className="space-y-4 mt-4">
            <PaymentForm onSubmit={createPayment} onRefund={createRefund} />
            <div className="grid gap-4 lg:grid-cols-2">
              <SimpleTable title="Payments" rows={payments.map((p) => ({ Date: p.paid_at?.slice(0, 10), Reference: p.reference || '—', Amount: money(p.amount, p.currency_code), Status: p.status }))} />
              <SimpleTable title="Deposits" rows={deposits.map((d) => ({ Date: '—', Reference: d.booking_id || '—', Amount: money(d.amount, d.currency_code), Status: d.status }))} />
            </div>
            <SimpleTable title="Refunds" rows={refunds.map((r) => ({ Date: r.created_at.slice(0, 10), Payment: r.payment_id, Amount: money(r.amount, 'PHP'), Status: r.status, Reason: r.reason }))} />
          </TabsContent>

          <TabsContent value="ar-ap" className="space-y-4 mt-4">
            <div className="grid gap-4 lg:grid-cols-2">
              <LuxuryCard className="p-4">
                <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">AR aging</CardTitle></CardHeader>
                <AgingTable rows={arAging.data || []} />
              </LuxuryCard>
              <LuxuryCard className="p-4">
                <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">AP aging</CardTitle></CardHeader>
                <AgingTable rows={apAging.data || []} />
              </LuxuryCard>
            </div>
            <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              <LuxuryCard className="p-4"><Mini label="AR total" value={money(arTotal, 'PHP')} /></LuxuryCard>
              <LuxuryCard className="p-4"><Mini label="AP total" value={money(apTotal, 'PHP')} /></LuxuryCard>
              <LuxuryCard className="p-4"><Mini label="AR invoices" value={String((arAging.data || []).length)} /></LuxuryCard>
              <LuxuryCard className="p-4"><Mini label="AP invoices" value={String((apAging.data || []).length)} /></LuxuryCard>
            </div>
            <div className="grid gap-4 lg:grid-cols-2">
              <ArInvoiceForm customers={customers} accounts={accounts} onSubmit={createArInvoice} />
              <ApInvoiceForm suppliers={suppliers} accounts={accounts} onSubmit={createApBill} />
            </div>
            <ArInvoiceTable invoices={arInvoices} customers={customers} bankAccounts={bankAccounts} onPayment={recordArPayment} />
            <ApInvoiceTable invoices={apInvoices} suppliers={suppliers} bankAccounts={bankAccounts} onPayment={recordApPayment} />
          </TabsContent>

          <TabsContent value="bank" className="space-y-4 mt-4">
            <div className="grid gap-4 lg:grid-cols-2">
              <BankAccountForm onSubmit={createBankAccount} />
              <BankTxnForm accounts={bankAccounts} onSubmit={createBankTxn} />
            </div>
            <BankReconPanel recons={bankRecons} txns={bankTxns} accounts={bankAccounts} arPayments={arPayments} apPayments={apPayments} arInvoices={arInvoices} apInvoices={apInvoices} onMatch={matchBank} onIgnore={ignoreTxn} onAdjust={adjustRecon} onApprove={approveRecon} onCreate={createRecon} />
            <SimpleTable title="Bank accounts" rows={bankAccounts.map((b) => ({ Name: b.name, Number: b.account_no || '—', Currency: b.currency_code, Opening: money(b.opening_balance, b.currency_code), Status: b.status }))} />
            <SimpleTable title="Bank transactions" rows={bankTxns.map((t) => ({ Date: t.transaction_date, Description: t.description, Amount: money(t.amount, 'PHP'), Direction: t.direction, Status: t.status }))} />
          </TabsContent>

          <TabsContent value="periods" className="space-y-4 mt-4">
            <LuxuryCard className="p-4">
              <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Accounting periods</CardTitle></CardHeader>
              <div className="overflow-x-auto">
                <Table>
                  <TableHeader><TableRow><TableHead>Start</TableHead><TableHead>End</TableHead><TableHead>Status</TableHead><TableHead>Closed</TableHead><TableHead><span className="sr-only">Action</span></TableHead></TableRow></TableHeader>
                  <TableBody>
                    {periods.map((p) => (
                      <TableRow key={p.id}>
                        <TableCell className="font-body text-xs">{p.period_start}</TableCell>
                        <TableCell className="font-body text-xs">{p.period_end}</TableCell>
                        <TableCell><StatusBadge status={p.status} /></TableCell>
                        <TableCell className="font-body text-xs">{p.closed_at ? new Date(p.closed_at).toLocaleString() : '—'}</TableCell>
                        <TableCell>{p.status === 'open' && <Button size="sm" variant="outline" onClick={() => closePeriod(p)}>Close period</Button>}</TableCell>
                      </TableRow>
                    ))}
                  </TableBody>
                </Table>
              </div>
              <p className="font-body text-[11px] text-muted-foreground mt-3">Closing blocks new posting into the period. Draft entries in the period must be posted or removed first.</p>
            </LuxuryCard>
          </TabsContent>

          <TabsContent value="audit" className="space-y-4 mt-4">
            <LuxuryCard className="p-4">
              <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Financial audit history</CardTitle></CardHeader>
              <div className="overflow-x-auto">
                <Table>
                  <TableHeader><TableRow><TableHead>When</TableHead><TableHead>Action</TableHead><TableHead>Entity</TableHead><TableHead>Actor</TableHead><TableHead>Payload</TableHead></TableRow></TableHeader>
                  <TableBody>
                    {audit.map((a) => (
                      <TableRow key={a.id}>
                        <TableCell className="font-body text-xs">{new Date(a.created_at).toLocaleString()}</TableCell>
                        <TableCell className="font-body text-xs">{a.action}</TableCell>
                        <TableCell className="font-body text-xs">{a.entity_type}{a.entity_id ? ` · ${a.entity_id.slice(0, 8)}` : ''}</TableCell>
                        <TableCell className="font-body text-xs">{a.actor || '—'}</TableCell>
                        <TableCell className="font-body text-[10px] text-muted-foreground">{JSON.stringify(a.payload || {}).slice(0, 180)}</TableCell>
                      </TableRow>
                    ))}
                    {audit.length === 0 && <TableRow><TableCell colSpan={5} className="font-body text-xs text-muted-foreground">No audit events.</TableCell></TableRow>}
                  </TableBody>
                </Table>
              </div>
            </LuxuryCard>
          </TabsContent>
        </Tabs>
      </main>
    </div>
  );
};

const FinancialConsole = () => (
  <RequireAuth>
    <FinancialConsoleContent />
  </RequireAuth>
);

export default FinancialConsole;

const Row = ({ label, value, strong }: { label: string; value: string; strong?: boolean }) => (
  <div className="flex items-center justify-between gap-3">
    <span className="text-muted-foreground">{label}</span>
    <span className={`tabular-nums ${strong ? 'font-semibold text-foreground' : ''}`}>{value}</span>
  </div>
);

const Mini = ({ label, value }: { label: string; value: string }) => (
  <div>
    <p className="font-body text-[10px] tracking-[0.18em] uppercase text-muted-foreground">{label}</p>
    <p className="font-serif-display text-xl mt-1 tabular-nums">{value}</p>
  </div>
);

const StatusBadge = ({ status }: { status: string }) => {
  const s = (status || '').toLowerCase();
  const variant = s === 'posted' || s === 'approved' || s === 'paid' || s === 'active' || s === 'matched' || s === 'reviewed' || s === 'processed'
    ? 'default'
    : s === 'draft' || s === 'pending' || s === 'partial' || s === 'unreconciled' || s === 'open'
    ? 'secondary'
    : s === 'reversed' || s === 'rejected' || s === 'void' || s === 'failed'
    ? 'destructive'
    : 'outline';
  return <Badge variant={variant as any} className="font-body text-[10px]">{status}</Badge>;
};

const EntryLines = ({ lines, accountsByName }: { lines: JournalLine[]; accountsByName: Map<string, Account> }) => (
  <div className="overflow-x-auto">
    <Table>
      <TableHeader><TableRow><TableHead>Line</TableHead><TableHead>Account</TableHead><TableHead className="text-right">Debit</TableHead><TableHead className="text-right">Credit</TableHead></TableRow></TableHeader>
      <TableBody>
        {lines.map((l) => {
          const a = accountsByName.get(l.account_id);
          return (
            <TableRow key={l.id}>
              <TableCell className="font-body text-xs">{l.line_no}</TableCell>
              <TableCell className="font-body text-xs">{a ? `${a.code} — ${a.name}` : 'Unknown account'}</TableCell>
              <TableCell className="font-body text-xs text-right tabular-nums">{money(l.debit)}</TableCell>
              <TableCell className="font-body text-xs text-right tabular-nums">{money(l.credit)}</TableCell>
            </TableRow>
          );
        })}
      </TableBody>
    </Table>
  </div>
);

const AccountForm = ({ onSubmit }: { onSubmit: (form: { code: string; name: string; type: string; normal_balance: string }) => void }) => {
  const [form, setForm] = useState({ code: '', name: '', type: 'asset', normal_balance: 'debit' });
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Add account</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); onSubmit(form); setForm({ code: '', name: '', type: 'asset', normal_balance: 'debit' }); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Code</Label><Input value={form.code} onChange={(e) => setForm({ ...form, code: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Name</Label><Input value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Type</Label>
          <Select value={form.type} onValueChange={(v) => setForm({ ...form, type: v })}><SelectTrigger className="h-9"><SelectValue /></SelectTrigger><SelectContent>
            <SelectItem value="asset">Asset</SelectItem><SelectItem value="liability">Liability</SelectItem><SelectItem value="equity">Equity</SelectItem>
            <SelectItem value="revenue">Revenue</SelectItem><SelectItem value="expense">Expense</SelectItem>
          </SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Normal balance</Label>
          <Select value={form.normal_balance} onValueChange={(v) => setForm({ ...form, normal_balance: v })}><SelectTrigger className="h-9"><SelectValue /></SelectTrigger><SelectContent>
            <SelectItem value="debit">Debit</SelectItem><SelectItem value="credit">Credit</SelectItem>
          </SelectContent></Select>
        </div>
        <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Add</Button>
      </form>
    </LuxuryCard>
  );
};

const JournalForm = ({ accounts, onSubmit }: {
  accounts: Account[]; onSubmit: (form: { memo: string; lines: { account_id: string; debit: number; credit: number }[] }) => void;
}) => {
  const [memo, setMemo] = useState('');
  const [lines, setLines] = useState([{ account_id: accounts[0]?.id || '', debit: 0, credit: 0 }, { account_id: accounts[0]?.id || '', debit: 0, credit: 0 }]);
  const updateLine = (idx: number, patch: Partial<{ account_id: string; debit: number; credit: number }>) => {
    setLines((prev) => prev.map((l, i) => i === idx ? { ...l, ...patch } : l));
  };
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">New journal entry (draft)</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); onSubmit({ memo, lines }); setMemo(''); setLines([{ account_id: accounts[0]?.id || '', debit: 0, credit: 0 }, { account_id: accounts[0]?.id || '', debit: 0, credit: 0 }]); }} className="space-y-3">
        <div className="space-y-1"><Label className="font-body text-[10px]">Memo</Label><Input value={memo} onChange={(e) => setMemo(e.target.value)} required className="h-9" /></div>
        <div className="overflow-x-auto">
          <Table>
            <TableHeader><TableRow><TableHead>Account</TableHead><TableHead className="w-[140px]">Debit</TableHead><TableHead className="w-[140px]">Credit</TableHead></TableRow></TableHeader>
            <TableBody>
              {lines.map((l, i) => (
                <TableRow key={i}>
                  <TableCell>
                    <Select value={l.account_id} onValueChange={(v) => updateLine(i, { account_id: v })}>
                      <SelectTrigger className="h-9 w-[320px]"><SelectValue placeholder="Select account" /></SelectTrigger>
                      <SelectContent>{accounts.map((a) => <SelectItem key={a.id} value={a.id}>{a.code} — {a.name}</SelectItem>)}</SelectContent>
                    </Select>
                  </TableCell>
                  <TableCell><Input type="number" min="0" step="0.01" value={l.debit || ''} onChange={(e) => updateLine(i, { debit: Number(e.target.value) })} className="h-9" /></TableCell>
                  <TableCell><Input type="number" min="0" step="0.01" value={l.credit || ''} onChange={(e) => updateLine(i, { credit: Number(e.target.value) })} className="h-9" /></TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </div>
        <div className="flex flex-wrap gap-2">
          <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Create draft</Button>
          <Button type="button" size="sm" variant="outline" onClick={() => setLines((p) => [...p, { account_id: accounts[0]?.id || '', debit: 0, credit: 0 }])}>Add line</Button>
          <p className="font-body text-[11px] text-muted-foreground self-center">Posting is a separate action; drafts remain visible in General Ledger.</p>
        </div>
      </form>
    </LuxuryCard>
  );
};

const PaymentForm = ({ onSubmit, onRefund }: {
  onSubmit: (form: any) => Promise<void>; onRefund: (form: any) => Promise<void>;
}) => {
  const [targetType, setTargetType] = useState<'booking' | 'order' | 'room_transaction'>('booking');
  const [targetId, setTargetId] = useState('');
  const [amount, setAmount] = useState('');
  const [currency, setCurrency] = useState<Currency>('PHP');
  const [method, setMethod] = useState('cash');
  const [reference, setReference] = useState('');
  const [refundPayment, setRefundPayment] = useState('');
  const [refundAmount, setRefundAmount] = useState('');
  const [refundReason, setRefundReason] = useState('');
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Record payment / refund</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); void onSubmit({ target_type: targetType, target_id: targetId, amount: Number(amount), currency, method, reference }); setAmount(''); setReference(''); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Target</Label>
          <Select value={targetType} onValueChange={(v) => setTargetType(v as any)}><SelectTrigger className="h-9 w-[180px]"><SelectValue /></SelectTrigger><SelectContent>
            <SelectItem value="booking">Booking</SelectItem><SelectItem value="order">Order</SelectItem><SelectItem value="room_transaction">Room transaction</SelectItem>
          </SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Target ID</Label><Input value={targetId} onChange={(e) => setTargetId(e.target.value)} required className="h-9" placeholder="UUID" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Amount</Label><Input type="number" min="0.01" step="0.01" value={amount} onChange={(e) => setAmount(e.target.value)} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Currency</Label>
          <Select value={currency} onValueChange={(v) => setCurrency(v as Currency)}><SelectTrigger className="h-9 w-[120px]"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="PHP">PHP</SelectItem><SelectItem value="USD">USD</SelectItem><SelectItem value="EUR">EUR</SelectItem></SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Method</Label><Input value={method} onChange={(e) => setMethod(e.target.value)} className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Reference</Label><Input value={reference} onChange={(e) => setReference(e.target.value)} className="h-9" /></div>
        <Button type="submit" size="sm"><WalletCards className="w-4 h-4" /> Record</Button>
      </form>
      <div className="mt-4 border-t border-border/60 pt-4 grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Refund payment ID</Label><Input value={refundPayment} onChange={(e) => setRefundPayment(e.target.value)} className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Refund amount</Label><Input type="number" min="0.01" step="0.01" value={refundAmount} onChange={(e) => setRefundAmount(e.target.value)} className="h-9" /></div>
        <div className="space-y-1 lg:w-[280px]"><Label className="font-body text-[10px]">Reason</Label><Input value={refundReason} onChange={(e) => setRefundReason(e.target.value)} className="h-9" /></div>
        <Button type="button" size="sm" variant="outline" onClick={() => void onRefund({ payment_id: refundPayment, amount: Number(refundAmount), reason: refundReason })}>Refund</Button>
      </div>
      <p className="font-body text-[11px] text-muted-foreground mt-3">Payment/refund target IDs must exist in the linked operational table. Use the receipts screens for booking/order pickers if needed.</p>
    </LuxuryCard>
  );
};

const BankAccountForm = ({ onSubmit }: { onSubmit: (form: { name: string; account_no: string; currency: string; opening_balance: number }) => void }) => {
  const [form, setForm] = useState({ name: '', account_no: '', currency: 'PHP', opening_balance: 0 });
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Add bank account</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); onSubmit(form); setForm({ name: '', account_no: '', currency: 'PHP', opening_balance: 0 }); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Name</Label><Input value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Account no.</Label><Input value={form.account_no} onChange={(e) => setForm({ ...form, account_no: e.target.value })} className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Currency</Label>
          <Select value={form.currency} onValueChange={(v) => setForm({ ...form, currency: v })}><SelectTrigger className="h-9 w-[120px]"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="PHP">PHP</SelectItem><SelectItem value="USD">USD</SelectItem><SelectItem value="EUR">EUR</SelectItem></SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Opening balance</Label><Input type="number" min="0" step="0.01" value={form.opening_balance || ''} onChange={(e) => setForm({ ...form, opening_balance: Number(e.target.value) })} className="h-9" /></div>
        <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Add</Button>
      </form>
    </LuxuryCard>
  );
};

const BankTxnForm = ({ accounts, onSubmit }: { accounts: BankAccount[]; onSubmit: (form: any) => Promise<void> }) => {
  const [form, setForm] = useState({ bank_account_id: accounts[0]?.id || '', transaction_date: today(), description: '', amount: 0, direction: 'credit' as 'debit' | 'credit' });
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Record bank transaction</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); void onSubmit(form); setForm({ bank_account_id: accounts[0]?.id || '', transaction_date: today(), description: '', amount: 0, direction: 'credit' }); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Account</Label>
          <Select value={form.bank_account_id} onValueChange={(v) => setForm({ ...form, bank_account_id: v })}><SelectTrigger className="h-9 w-[220px]"><SelectValue /></SelectTrigger><SelectContent>{accounts.map((a) => <SelectItem key={a.id} value={a.id}>{a.name}</SelectItem>)}</SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Date</Label><Input type="date" value={form.transaction_date} onChange={(e) => setForm({ ...form, transaction_date: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1 lg:col-span-2"><Label className="font-body text-[10px]">Description</Label><Input value={form.description} onChange={(e) => setForm({ ...form, description: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Amount</Label><Input type="number" min="0.01" step="0.01" value={form.amount || ''} onChange={(e) => setForm({ ...form, amount: Number(e.target.value) })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Direction</Label>
          <Select value={form.direction} onValueChange={(v) => setForm({ ...form, direction: v as 'debit' | 'credit' })}><SelectTrigger className="h-9 w-[140px]"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="credit">Credit</SelectItem><SelectItem value="debit">Debit</SelectItem></SelectContent></Select>
        </div>
        <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Record</Button>
      </form>
    </LuxuryCard>
  );
};

const ArInvoiceForm = ({ customers, accounts, onSubmit }: {
  customers: any[]; accounts: Account[]; onSubmit: (form: any) => void;
}) => {
  const [form, setForm] = useState({
    customer_id: customers[0]?.id || '', invoice_no: '', total: 0,
    issue_date: today(), due_date: '', revenue_account_code: '4000', source_ref: '',
  });
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Create AR invoice</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); onSubmit(form); setForm({ customer_id: customers[0]?.id || '', invoice_no: '', total: 0, issue_date: today(), due_date: '', revenue_account_code: '4000', source_ref: '' }); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Customer</Label>
          <Select value={form.customer_id} onValueChange={(v) => setForm({ ...form, customer_id: v })}><SelectTrigger className="h-9 w-[240px]"><SelectValue /></SelectTrigger><SelectContent>{customers.map((c) => <SelectItem key={c.id} value={c.id}>{c.name}</SelectItem>)}</SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Invoice no</Label><Input value={form.invoice_no} onChange={(e) => setForm({ ...form, invoice_no: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Total</Label><Input type="number" min="0.01" step="0.01" value={form.total || ''} onChange={(e) => setForm({ ...form, total: Number(e.target.value) })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Issue date</Label><Input type="date" value={form.issue_date} onChange={(e) => setForm({ ...form, issue_date: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Due date</Label><Input type="date" value={form.due_date} onChange={(e) => setForm({ ...form, due_date: e.target.value })} className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Revenue account</Label>
          <Select value={form.revenue_account_code} onValueChange={(v) => setForm({ ...form, revenue_account_code: v })}><SelectTrigger className="h-9 w-[180px]"><SelectValue /></SelectTrigger><SelectContent>{accounts.filter((a) => a.type === 'revenue').map((a) => <SelectItem key={a.id} value={a.code}>{a.code} — {a.name}</SelectItem>)}</SelectContent></Select>
        </div>
        <div className="space-y-1 lg:col-span-2"><Label className="font-body text-[10px]">Source ref</Label><Input value={form.source_ref} onChange={(e) => setForm({ ...form, source_ref: e.target.value })} className="h-9" /></div>
        <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Create invoice</Button>
      </form>
    </LuxuryCard>
  );
};

const ApInvoiceForm = ({ suppliers, accounts, onSubmit }: {
  suppliers: any[]; accounts: Account[]; onSubmit: (form: any) => void;
}) => {
  const [form, setForm] = useState({
    supplier_id: suppliers[0]?.id || '', invoice_no: '', total: 0,
    issue_date: today(), due_date: '', expense_account_code: '5100', source_ref: '',
  });
  return (
    <LuxuryCard className="p-4">
      <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Create AP bill</CardTitle></CardHeader>
      <form onSubmit={(e) => { e.preventDefault(); onSubmit(form); setForm({ supplier_id: suppliers[0]?.id || '', invoice_no: '', total: 0, issue_date: today(), due_date: '', expense_account_code: '5100', source_ref: '' }); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
        <div className="space-y-1"><Label className="font-body text-[10px]">Supplier</Label>
          <Select value={form.supplier_id} onValueChange={(v) => setForm({ ...form, supplier_id: v })}><SelectTrigger className="h-9 w-[240px]"><SelectValue /></SelectTrigger><SelectContent>{suppliers.map((s) => <SelectItem key={s.id} value={s.id}>{s.name}</SelectItem>)}</SelectContent></Select>
        </div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Bill no</Label><Input value={form.invoice_no} onChange={(e) => setForm({ ...form, invoice_no: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Total</Label><Input type="number" min="0.01" step="0.01" value={form.total || ''} onChange={(e) => setForm({ ...form, total: Number(e.target.value) })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Issue date</Label><Input type="date" value={form.issue_date} onChange={(e) => setForm({ ...form, issue_date: e.target.value })} required className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Due date</Label><Input type="date" value={form.due_date} onChange={(e) => setForm({ ...form, due_date: e.target.value })} className="h-9" /></div>
        <div className="space-y-1"><Label className="font-body text-[10px]">Expense account</Label>
          <Select value={form.expense_account_code} onValueChange={(v) => setForm({ ...form, expense_account_code: v })}><SelectTrigger className="h-9 w-[180px]"><SelectValue /></SelectTrigger><SelectContent>{accounts.filter((a) => a.type === 'expense').map((a) => <SelectItem key={a.id} value={a.code}>{a.code} — {a.name}</SelectItem>)}</SelectContent></Select>
        </div>
        <div className="space-y-1 lg:col-span-2"><Label className="font-body text-[10px]">Source ref</Label><Input value={form.source_ref} onChange={(e) => setForm({ ...form, source_ref: e.target.value })} className="h-9" /></div>
        <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Create bill</Button>
      </form>
    </LuxuryCard>
  );
};

const ArInvoiceTable = ({ invoices, customers, bankAccounts, onPayment }: {
  invoices: any[]; customers: any[]; bankAccounts: BankAccount[]; onPayment: (invoiceId: string, form: any) => Promise<void>;
}) => {
  const [invoiceId, setInvoiceId] = useState('');
  const [amount, setAmount] = useState('');
  const [method, setMethod] = useState('bank');
  const [reference, setReference] = useState('');
  const [bankAccountId, setBankAccountId] = useState(bankAccounts[0]?.id || '');
  const outstanding = invoices.filter((i) => Number(i.total) - Number(i.amount_paid) > 0.001);
  const submit = async (e: FormEvent) => {
    e.preventDefault();
    await onPayment(invoiceId, { amount: Number(amount), method, reference, bank_account_id: bankAccountId || null });
    setAmount(''); setReference('');
  };
  return (
    <div className="space-y-3">
      <LuxuryCard className="p-4">
        <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Record AR payment</CardTitle></CardHeader>
        <form onSubmit={submit} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
          <div className="space-y-1"><Label className="font-body text-[10px]">Invoice</Label>
            <Select value={invoiceId} onValueChange={setInvoiceId}><SelectTrigger className="h-9 w-[260px]"><SelectValue placeholder="Select invoice" /></SelectTrigger><SelectContent>{outstanding.map((i) => <SelectItem key={i.id} value={i.id}>{i.invoice_no} — balance {money(Number(i.total) - Number(i.amount_paid), i.currency_code)}</SelectItem>)}</SelectContent></Select>
          </div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Amount</Label><Input type="number" min="0.01" step="0.01" value={amount} onChange={(e) => setAmount(e.target.value)} required className="h-9" /></div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Method</Label>
            <Select value={method} onValueChange={setMethod}><SelectTrigger className="h-9 w-[160px]"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="bank">Bank</SelectItem><SelectItem value="cash">Cash</SelectItem><SelectItem value="card">Card</SelectItem></SelectContent></Select>
          </div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Reference</Label><Input value={reference} onChange={(e) => setReference(e.target.value)} className="h-9" /></div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Bank account</Label>
            <Select value={bankAccountId} onValueChange={setBankAccountId}><SelectTrigger className="h-9 w-[220px]"><SelectValue /></SelectTrigger><SelectContent>{bankAccounts.map((b) => <SelectItem key={b.id} value={b.id}>{b.name}</SelectItem>)}</SelectContent></Select>
          </div>
          <Button type="submit" size="sm" disabled={!invoiceId || !amount}>Record payment</Button>
        </form>
      </LuxuryCard>
      <SimpleTable title="AR invoices" rows={invoices.map((i) => {
        const c = customers.find((x) => x.id === i.customer_id);
        return { Invoice: i.invoice_no, Customer: c?.name || '—', Total: money(i.total, i.currency_code), Paid: money(i.amount_paid, i.currency_code), Balance: money(Number(i.total) - Number(i.amount_paid), i.currency_code), Status: i.status };
      })} />
    </div>
  );
};

const ApInvoiceTable = ({ invoices, suppliers, bankAccounts, onPayment }: {
  invoices: any[]; suppliers: any[]; bankAccounts: BankAccount[]; onPayment: (invoiceId: string, form: any) => Promise<void>;
}) => {
  const [invoiceId, setInvoiceId] = useState('');
  const [amount, setAmount] = useState('');
  const [method, setMethod] = useState('bank');
  const [reference, setReference] = useState('');
  const [bankAccountId, setBankAccountId] = useState(bankAccounts[0]?.id || '');
  const outstanding = invoices.filter((i) => Number(i.total) - Number(i.amount_paid) > 0.001);
  const submit = async (e: FormEvent) => {
    e.preventDefault();
    await onPayment(invoiceId, { amount: Number(amount), method, reference, bank_account_id: bankAccountId || null });
    setAmount(''); setReference('');
  };
  return (
    <div className="space-y-3">
      <LuxuryCard className="p-4">
        <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Record AP payment</CardTitle></CardHeader>
        <form onSubmit={submit} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
          <div className="space-y-1"><Label className="font-body text-[10px]">Bill</Label>
            <Select value={invoiceId} onValueChange={setInvoiceId}><SelectTrigger className="h-9 w-[260px]"><SelectValue placeholder="Select bill" /></SelectTrigger><SelectContent>{outstanding.map((i) => <SelectItem key={i.id} value={i.id}>{i.invoice_no} — balance {money(Number(i.total) - Number(i.amount_paid), i.currency_code)}</SelectItem>)}</SelectContent></Select>
          </div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Amount</Label><Input type="number" min="0.01" step="0.01" value={amount} onChange={(e) => setAmount(e.target.value)} required className="h-9" /></div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Method</Label>
            <Select value={method} onValueChange={setMethod}><SelectTrigger className="h-9 w-[160px]"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="bank">Bank</SelectItem><SelectItem value="cash">Cash</SelectItem><SelectItem value="card">Card</SelectItem></SelectContent></Select>
          </div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Reference</Label><Input value={reference} onChange={(e) => setReference(e.target.value)} className="h-9" /></div>
          <div className="space-y-1"><Label className="font-body text-[10px]">Bank account</Label>
            <Select value={bankAccountId} onValueChange={setBankAccountId}><SelectTrigger className="h-9 w-[220px]"><SelectValue /></SelectTrigger><SelectContent>{bankAccounts.map((b) => <SelectItem key={b.id} value={b.id}>{b.name}</SelectItem>)}</SelectContent></Select>
          </div>
          <Button type="submit" size="sm" disabled={!invoiceId || !amount}>Record payment</Button>
        </form>
      </LuxuryCard>
      <SimpleTable title="AP bills" rows={invoices.map((i) => {
        const s = suppliers.find((x) => x.id === i.supplier_id);
        return { Bill: i.invoice_no, Supplier: s?.name || '—', Total: money(i.total, i.currency_code), Paid: money(i.amount_paid, i.currency_code), Balance: money(Number(i.total) - Number(i.amount_paid), i.currency_code), Status: i.status };
      })} />
    </div>
  );
};

const BankReconPanel = ({ recons, txns, accounts, arPayments, apPayments, arInvoices, apInvoices, onMatch, onIgnore, onAdjust, onApprove, onCreate }: {
  recons: BankRecon[]; txns: BankTxn[]; accounts: BankAccount[]; arPayments: any[]; apPayments: any[];
  arInvoices: any[]; apInvoices: any[];
  onMatch: (txnId: string, paymentId: string, invoiceId: string, amount: number) => Promise<void>;
  onIgnore: (txnId: string, reason: string) => Promise<void>;
  onAdjust: (reconId: string, reason: string) => Promise<void>;
  onApprove: (reconId: string) => Promise<void>;
  onCreate: (form: any) => Promise<void>;
}) => {
  const [selectedId, setSelectedId] = useState('');
  const active = recons.find((r) => r.id === selectedId) || recons[0];
  const [txnId, setTxnId] = useState('');
  const [paymentId, setPaymentId] = useState('');
  const [invoiceId, setInvoiceId] = useState('');
  const [amount, setAmount] = useState(0);

  const { data: detail } = useQuery({
    queryKey: ['finance-recon-detail', active?.id],
    enabled: !!active?.id,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('bank_reconciliation_detail', { p_reconciliation_id: active.id });
      if (error) throw error;
      return (data || [])[0];
    },
  });

  useEffect(() => { if (!selectedId && recons[0]) setSelectedId(recons[0].id); }, [recons, selectedId]);
  useEffect(() => { if (active) { setTxnId(''); setPaymentId(''); setInvoiceId(''); setAmount(0); } }, [active?.id]);

  const account = accounts.find((a) => a.id === active?.bank_account_id);
  const reconTxns = txns.filter((t) => t.bank_account_id === active?.bank_account_id && (!active || t.transaction_date <= active.statement_date));
  const selectedTxn = txns.find((t) => t.id === txnId);
  const arLabel = new Map(arInvoices.map((i) => [i.id, i.invoice_no]));
  const apLabel = new Map(apInvoices.map((i) => [i.id, i.invoice_no]));
  const paymentOptions = [
    ...arPayments.map((p) => ({ id: p.id, label: `AR ${arLabel.get(p.ar_invoice_id)?.slice(0, 20) || 'invoice'} — ${money(p.amount, p.currency_code)}` })),
    ...apPayments.map((p) => ({ id: p.id, label: `AP ${apLabel.get(p.ap_invoice_id)?.slice(0, 20) || 'bill'} — ${money(p.amount, p.currency_code)}` })),
  ];

  return (
    <div className="space-y-4">
      <div className="grid gap-4 lg:grid-cols-2">
        <LuxuryCard className="p-4">
          <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">New reconciliation</CardTitle></CardHeader>
          <form onSubmit={(e) => { e.preventDefault(); void onCreate({ bank_account_id: accounts[0]?.id, statement_date: today(), statement_balance: Number((e.target as any).statement_balance.value) }); }} className="grid gap-2 sm:grid-cols-2 lg:flex lg:items-end">
            <div className="space-y-1"><Label className="font-body text-[10px]">Account</Label>
              <Select value={accounts[0]?.id || ''} onValueChange={() => {}}><SelectTrigger className="h-9 w-[240px]"><SelectValue /></SelectTrigger><SelectContent>{accounts.map((a) => <SelectItem key={a.id} value={a.id}>{a.name}</SelectItem>)}</SelectContent></Select>
            </div>
            <div className="space-y-1"><Label className="font-body text-[10px]">Statement date</Label><Input type="date" name="statement_date" value={today()} onChange={() => {}} className="h-9" /></div>
            <div className="space-y-1"><Label className="font-body text-[10px]">Statement balance</Label><Input name="statement_balance" type="number" step="0.01" defaultValue={0} className="h-9" /></div>
            <Button type="submit" size="sm"><Plus className="w-4 h-4" /> Create</Button>
          </form>
        </LuxuryCard>
        <LuxuryCard className="p-4">
          <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">Reconciliation detail</CardTitle></CardHeader>
          {active ? (
            <div className="grid grid-cols-2 gap-2 font-body text-xs">
              <div className="text-muted-foreground">Account / statement</div><div>{account?.name || '—'} / {active.statement_date}</div>
              <div className="text-muted-foreground">Opening</div><div className="tabular-nums">{money(active.opening_balance)}</div>
              <div className="text-muted-foreground">Debits / credits (GL 1010)</div><div className="tabular-nums">{money(detail?.debit_total)} / {money(detail?.credit_total)}</div>
              <div className="text-muted-foreground">Adjustment</div><div className="tabular-nums">{money(detail?.adjustment_total)}</div>
              <div className="text-muted-foreground">Computed / statement</div><div className="tabular-nums">{money(detail?.computed_balance)} / {money(active.statement_balance)}</div>
              <div className="text-muted-foreground">Difference</div><div className="tabular-nums font-semibold">{money(detail?.difference)}</div>
              <div className="text-muted-foreground">Matched / unmatched</div><div>{detail?.matched_count ?? active.matched_count} / {detail?.unmatched_count ?? active.unmatched_count}</div>
              <div className="text-muted-foreground">Status</div><div><StatusBadge status={active.status} /></div>
            </div>
          ) : <p className="text-sm text-muted-foreground">No reconciliation yet.</p>}
          <div className="mt-3 flex flex-wrap gap-2">
            <Button size="sm" variant="outline" onClick={() => { const reason = window.prompt('Adjustment reason:'); if (reason && active) void onAdjust(active.id, reason); }}>Post adjustment</Button>
            <Button size="sm" variant="outline" onClick={() => { if (active) void onApprove(active.id); }}>Approve</Button>
          </div>
        </LuxuryCard>
      </div>

      <LuxuryCard className="p-4">
        <CardHeader className="p-0 pb-3 flex flex-row items-center justify-between">
          <CardTitle className="font-display text-sm tracking-wider">Bank transactions</CardTitle>
          <Select value={active?.id || ''} onValueChange={setSelectedId}><SelectTrigger className="h-9 w-[260px]"><SelectValue placeholder="Select reconciliation" /></SelectTrigger><SelectContent>{recons.map((r) => <SelectItem key={r.id} value={r.id}>{r.bank_account_id?.slice(0, 8)} · {r.statement_date} · {r.status}</SelectItem>)}</SelectContent></Select>
        </CardHeader>
        <div className="overflow-x-auto">
          <Table>
            <TableHeader><TableRow><TableHead>Date</TableHead><TableHead>Description</TableHead><TableHead className="text-right">Amount</TableHead><TableHead>Match payment</TableHead><TableHead>Invoice</TableHead><TableHead>Status</TableHead><TableHead><span className="sr-only">Actions</span></TableHead></TableRow></TableHeader>
            <TableBody>
              {reconTxns.map((t) => (
                <TableRow key={t.id}>
                  <TableCell className="font-body text-xs">{t.transaction_date}</TableCell>
                  <TableCell className="font-body text-xs">{t.description}</TableCell>
                  <TableCell className="font-body text-xs text-right tabular-nums">{money(t.amount, 'PHP')}</TableCell>
                  <TableCell>
                    {t.status === 'matched' || t.status === 'ignored' ? <span className="font-body text-[11px] text-muted-foreground">{t.payment_type === 'ar' ? 'AR' : t.payment_type === 'ap' ? 'AP' : '—'}</span> : (
                      <div className="flex gap-1">
                        <Select value={txnId === t.id ? paymentId : ''} onValueChange={(v) => { setTxnId(t.id); setPaymentId(v); const p = [...arPayments, ...apPayments].find((x) => x.id === v); setInvoiceId(p?.ar_invoice_id || p?.ap_invoice_id || ''); setAmount(t.amount); }}>
                          <SelectTrigger className="h-8 w-[240px]"><SelectValue placeholder="Select payment" /></SelectTrigger><SelectContent>{paymentOptions.map((p) => <SelectItem key={p.id} value={p.id}>{p.label}</SelectItem>)}</SelectContent></Select>
                      </div>
                    )}
                  </TableCell>
                  <TableCell>
                    <Select value={txnId === t.id ? invoiceId : ''} onValueChange={setInvoiceId}><SelectTrigger className="h-8 w-[180px]"><SelectValue placeholder="Invoice" /></SelectTrigger><SelectContent>{[...arInvoices, ...apInvoices].map((i) => <SelectItem key={i.id} value={i.id}>{i.invoice_no}</SelectItem>)}</SelectContent></Select>
                  </TableCell>
                  <TableCell><StatusBadge status={t.status} /></TableCell>
                  <TableCell className="flex gap-1">
                    {t.status === 'unreconciled' && <Button size="sm" disabled={!txnId || !paymentId || !invoiceId || Number(amount) !== t.amount} onClick={() => onMatch(t.id, paymentId, invoiceId, Number(amount))}>Match</Button>}
                    {t.status !== 'matched' && t.status !== 'ignored' && <Button size="sm" variant="outline" onClick={() => { const reason = window.prompt('Ignore reason:'); if (reason) void onIgnore(t.id, reason); }}>Ignore</Button>}
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </div>
      </LuxuryCard>
    </div>
  );
};

const SimpleTable = ({ title, rows }: { title: string; rows: Record<string, string | number>[] }) => (
  <LuxuryCard className="p-4">
    <CardHeader className="p-0 pb-3"><CardTitle className="font-display text-sm tracking-wider">{title}</CardTitle></CardHeader>
    <div className="overflow-x-auto">
      <Table>
        <TableHeader><TableRow>{Object.keys(rows[0] || {}).map((k) => <TableHead key={k}>{k}</TableHead>)}</TableRow></TableHeader>
        <TableBody>{rows.map((r, i) => <TableRow key={i}>{Object.values(r).map((v, j) => <TableCell key={j} className="font-body text-xs">{v}</TableCell>)}</TableRow>)}</TableBody>
      </Table>
    </div>
  </LuxuryCard>
);

const AgingTable = ({ rows }: { rows: any[] }) => (
  <div className="overflow-x-auto">
    <Table>
      <TableHeader><TableRow><TableHead>Invoice</TableHead><TableHead>Customer/Supplier</TableHead><TableHead>Due</TableHead><TableHead>Bucket</TableHead><TableHead className="text-right">Balance</TableHead></TableRow></TableHeader>
      <TableBody>
        {rows.map((r, i) => (
          <TableRow key={r.invoice_id || i}>
            <TableCell className="font-body text-xs">{r.invoice_no}</TableCell>
            <TableCell className="font-body text-xs">{r.customer_name || r.supplier_name}</TableCell>
            <TableCell className="font-body text-xs">{r.due_date || '—'}</TableCell>
            <TableCell className="font-body text-xs">{r.bucket}</TableCell>
            <TableCell className="font-body text-xs text-right tabular-nums">{money(r.balance)}</TableCell>
          </TableRow>
        ))}
        {rows.length === 0 && <TableRow><TableCell colSpan={5} className="font-body text-xs text-muted-foreground">No open balances.</TableCell></TableRow>}
      </TableBody>
    </Table>
  </div>
);
