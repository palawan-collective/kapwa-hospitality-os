import { useCallback, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { supabase } from '@/integrations/supabase/client';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { Badge } from '@/components/ui/badge';
import { Progress } from '@/components/ui/progress';
import { Separator } from '@/components/ui/separator';
import {
  ArrowRight,
  Bot,
  CheckCircle2,
  ChevronRight,
  Circle,
  Database,
  Download,
  Loader2,
  MessageCircle,
  RefreshCw,
  Send,
  Sparkles,
  Users,
  UtensilsCrossed,
  Wifi,
  WifiOff,
} from 'lucide-react';
import { toast } from 'sonner';
import {
  askOnboardingGuide,
  getRuntimeSettings,
  hasAdminToken,
  isRuntimeConfigured,
  runtimeHealth,
  saveAdminToken,
  saveRuntimeSettings,
} from '@/lib/agentRuntime';

/**
 * First-run setup checklist for a new property.
 *
 * Everything is detected from the database where possible, so an existing
 * install just shows green ticks. Manual ticks (localStorage) cover steps we
 * cannot infer, like "I exported a backup".
 */

const STORAGE_KEY = 'kapwa_onboarding_v1';

type ProviderMode = 'openrouter' | 'ollama';

interface ManualState {
  done: Record<string, boolean>;
  dismissed: boolean;
}

interface ChatMessage {
  role: 'user' | 'guide';
  content: string;
}

interface Counts {
  profileName: string | null;
  units: number;
  staff: number;
  menu: number;
  faq: number;
}

const EMPTY_COUNTS: Counts = { profileName: null, units: 0, staff: 0, menu: 0, faq: 0 };

const loadManual = (): ManualState => {
  try {
    const raw = JSON.parse(localStorage.getItem(STORAGE_KEY) || '{}');
    return { done: raw.done || {}, dismissed: Boolean(raw.dismissed) };
  } catch {
    return { done: {}, dismissed: false };
  }
};

const saveManual = (state: ManualState) => {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    /* storage unavailable */
  }
};

const countRows = async (table: string, filter?: (q: any) => any): Promise<number> => {
  try {
    let q = (supabase.from(table as any) as any).select('*', { count: 'exact', head: true });
    if (filter) q = filter(q);
    const { count } = await q;
    return count ?? 0;
  } catch {
    return 0;
  }
};

export interface OnboardingWizardProps {
  onGoToTab?: (tab: string) => void;
}

const OnboardingWizard = ({ onGoToTab }: OnboardingWizardProps) => {
  const navigate = useNavigate();
  const [manual, setManual] = useState<ManualState>(() => loadManual());
  const [counts, setCounts] = useState<Counts>(EMPTY_COUNTS);
  const [loadingCounts, setLoadingCounts] = useState(true);
  const [runtimeReady, setRuntimeReady] = useState(false);
  const [checkingRuntime, setCheckingRuntime] = useState(false);

  // AI provider form
  const [token, setToken] = useState('');
  const [mode, setMode] = useState<ProviderMode>('openrouter');
  const [openrouterModel, setOpenrouterModel] = useState('meta-llama/llama-3.3-70b-instruct:free');
  const [ollamaUrl, setOllamaUrl] = useState('http://127.0.0.1:11434');
  const [ollamaModel, setOllamaModel] = useState('qwen2.5:3b');
  const [savingAi, setSavingAi] = useState(false);
  const [aiLoaded, setAiLoaded] = useState(false);

  // Setup guide chat
  const [chatOpen, setChatOpen] = useState(false);
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [draft, setDraft] = useState('');
  const [sending, setSending] = useState(false);
  const chatEndRef = useRef<HTMLDivElement>(null);

  const refreshCounts = useCallback(async () => {
    setLoadingCounts(true);
    try {
      const [profile, units, staff, menu, faq] = await Promise.all([
        (supabase.from('resort_profile') as any).select('resort_name').limit(1).maybeSingle(),
        countRows('units'),
        countRows('employees'),
        countRows('menu_items'),
        countRows('guest_faq_memory'),
      ]);
      setCounts({
        profileName: (profile?.data?.resort_name || '').trim() || null,
        units,
        staff,
        menu,
        faq,
      });
    } finally {
      setLoadingCounts(false);
    }
  }, []);

  const refreshRuntime = useCallback(async () => {
    setCheckingRuntime(true);
    try {
      if (!isRuntimeConfigured() || !hasAdminToken()) {
        setRuntimeReady(false);
        return;
      }
      const health = await runtimeHealth();
      setRuntimeReady(health.ok);
    } finally {
      setCheckingRuntime(false);
    }
  }, []);

  const loadRuntime = useCallback(async () => {
    if (!isRuntimeConfigured() || !hasAdminToken()) return;
    const settings = await getRuntimeSettings();
    if (!settings) return;
    setMode(settings.mode === 'ollama' ? 'ollama' : 'openrouter');
    if (settings.openrouterModel) setOpenrouterModel(settings.openrouterModel);
    if (settings.ollamaBaseUrl) setOllamaUrl(settings.ollamaBaseUrl);
    if (settings.ollamaModel) setOllamaModel(settings.ollamaModel);
  }, []);

  useEffect(() => {
    void refreshCounts();
    void refreshRuntime();
    void loadRuntime().finally(() => setAiLoaded(true));
  }, [refreshCounts, refreshRuntime, loadRuntime]);

  useEffect(() => {
    chatEndRef.current?.scrollIntoView({ block: 'nearest' });
  }, [messages, chatOpen]);

  const updateManual = (next: ManualState) => {
    setManual(next);
    saveManual(next);
  };

  const markDone = (key: string, done: boolean) => {
    updateManual({ ...manual, done: { ...manual.done, [key]: done } });
  };

  const scrollTo = (id: string) => {
    document.getElementById(id)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  const saveAi = async () => {
    if (!isRuntimeConfigured()) {
      toast.error('Agent runtime URL is not configured. Set VITE_AGENT_RUNTIME_URL and restart the app.');
      return;
    }
    if (!token.trim() && !hasAdminToken()) {
      toast.error('Enter the admin token from your .env file (KAPWA_ADMIN_TOKEN).');
      return;
    }
    setSavingAi(true);
    try {
      if (token.trim()) saveAdminToken(token.trim());
      const result = await saveRuntimeSettings({
        enabled: true,
        mode,
        openrouterModel: openrouterModel.trim(),
        ollamaBaseUrl: ollamaUrl.trim(),
        ollamaModel: ollamaModel.trim(),
      });
      if (!result.ok) {
        toast.error(`Could not save AI settings: ${result.error || 'unknown error'}`);
        return;
      }
      setToken('');
      const health = await runtimeHealth();
      setRuntimeReady(health.ok);
      toast.success(health.ok ? 'AI provider saved and reachable' : 'Saved. Provider is set but not responding yet.');
    } finally {
      setSavingAi(false);
    }
  };

  const askGuide = async (text?: string) => {
    const message = (text ?? draft).trim();
    if (!message || sending) return;
    setMessages(current => [...current, { role: 'user', content: message }]);
    setDraft('');
    setSending(true);
    try {
      const reply = await askOnboardingGuide(message);
      if (reply.reply) {
        setMessages(current => [...current, { role: 'guide', content: reply.reply as string }]);
      } else {
        const reason = reply.error === 'admin_token_missing'
          ? 'The setup guide needs the runtime admin token. Add it in the AI provider step above.'
          : reply.error === 'runtime_url_missing'
            ? 'The agent runtime is not connected. Start it with "npm run dev:server" and set VITE_AGENT_RUNTIME_URL.'
            : reply.error || 'The guide could not answer right now.';
        setMessages(current => [...current, { role: 'guide', content: reason }]);
      }
    } finally {
      setSending(false);
    }
  };

  const steps = [
    {
      key: 'profile',
      title: 'Add your property profile',
      detail: 'Name, address, contact details and logo.',
      done: Boolean(counts.profileName),
      optional: false,
      icon: Sparkles,
      action: () => scrollTo('onboard-profile'),
      cta: 'Edit profile',
    },
    {
      key: 'rooms',
      title: 'Create rooms or units',
      detail: 'Add your rooms, then pick a standard resort room type for each (Single, Double, Suite, Villa…). Reception, housekeeping and the guest portal all read from this list.',
      done: counts.units > 0,
      optional: false,
      icon: Database,
      action: () => scrollTo('onboard-rooms'),
      cta: 'Manage units',
    },
    {
      key: 'staff',
      title: 'Invite staff and set roles',
      detail: 'Give each person a PIN and only the access they need.',
      done: counts.staff > 0,
      optional: false,
      icon: Users,
      action: () => scrollTo('onboard-staff'),
      cta: 'Add staff',
    },
    {
      key: 'menu',
      title: 'Add menu or services',
      detail: 'Skip this if you do not sell food, drinks or tours.',
      done: counts.menu > 0,
      optional: true,
      icon: UtensilsCrossed,
      action: () => onGoToTab?.('menu'),
      cta: 'Open menu',
    },
    {
      key: 'faq',
      title: 'Teach the concierge your answers',
      detail: 'Add check-in times, Wi-Fi, policies and common guest questions.',
      done: counts.faq > 0,
      optional: true,
      icon: MessageCircle,
      action: () => navigate('/admin/bot-settings'),
      cta: 'Edit guest FAQ',
    },
    {
      key: 'ai',
      title: 'Connect an AI provider',
      detail: 'OpenRouter (free models available) or your own local Ollama.',
      done: runtimeReady,
      optional: false,
      icon: Bot,
      action: () => scrollTo('onboard-ai'),
      cta: 'Connect AI',
    },
    {
      key: 'backup',
      title: 'Export a setup backup',
      detail: 'One ZIP of your configuration, safe to reuse on another property.',
      done: Boolean(manual.done.backup),
      optional: true,
      icon: Download,
      action: () => scrollTo('onboard-export'),
      cta: 'Export backup',
    },
  ];

  const doneCount = steps.filter(step => step.done).length;
  const progress = Math.round((doneCount / steps.length) * 100);
  const requiredLeft = steps.filter(step => !step.optional && !step.done).length;

  if (manual.dismissed && requiredLeft === 0) {
    return (
      <Card className="bg-card border-border">
        <CardContent className="py-4 flex items-center gap-3">
          <CheckCircle2 className="w-5 h-5 text-primary shrink-0" />
          <p className="font-body text-sm text-foreground flex-1">
            Setup complete. You can reopen the checklist any time.
          </p>
          <Button
            variant="outline"
            size="sm"
            className="font-display text-xs tracking-wider"
            onClick={() => updateManual({ ...manual, dismissed: false })}
          >
            Reopen
          </Button>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card className="bg-card border-border">
      <CardHeader className="pb-3">
        <div className="flex items-start justify-between gap-3">
          <div>
            <CardTitle className="font-display text-base flex items-center gap-2">
              <Sparkles className="w-4 h-4" />
              Finish setting up your property
            </CardTitle>
            <p className="font-body text-xs text-muted-foreground mt-1">
              {requiredLeft === 0
                ? 'All required steps are done. The optional ones can wait.'
                : `${requiredLeft} required step${requiredLeft === 1 ? '' : 's'} left, then you can invite guests.`}
            </p>
          </div>
          <div className="flex items-center gap-2 shrink-0">
            <Button
              variant="ghost"
              size="icon"
              className="h-7 w-7"
              title="Recheck setup"
              onClick={() => { void refreshCounts(); void refreshRuntime(); }}
            >
              <RefreshCw className={`w-3.5 h-3.5 ${loadingCounts ? 'animate-spin' : ''}`} />
            </Button>
            <Button
              variant="ghost"
              size="sm"
              className="font-body text-xs text-muted-foreground"
              onClick={() => updateManual({ ...manual, dismissed: true })}
            >
              Hide
            </Button>
          </div>
        </div>
        <div className="mt-3 space-y-1.5">
          <Progress value={progress} className="h-1.5" />
          <p className="font-body text-[10px] text-muted-foreground">
            {doneCount} of {steps.length} complete
          </p>
        </div>
      </CardHeader>

      <CardContent className="space-y-1">
        {steps.map(({ key, title, detail, done, optional, icon: Icon, action, cta }) => (
          <div
            key={key}
            className="flex items-start gap-3 rounded-md px-2 py-2.5 hover:bg-muted/40 transition-colors"
          >
            <button
              type="button"
              className="mt-0.5 shrink-0"
              title={done ? 'Mark as not done' : 'Mark as done'}
              onClick={() => markDone(key, !done)}
            >
              {done ? (
                <CheckCircle2 className="w-4 h-4 text-primary" />
              ) : (
                <Circle className="w-4 h-4 text-muted-foreground" />
              )}
            </button>
            <Icon className="w-4 h-4 text-muted-foreground mt-0.5 shrink-0" />
            <div className="min-w-0 flex-1">
              <p className={`font-body text-sm leading-tight ${done ? 'text-muted-foreground line-through' : 'text-foreground'}`}>
                {title}
                {optional && (
                  <span className="ml-2 text-[9px] uppercase tracking-wider text-muted-foreground no-underline">
                    optional
                  </span>
                )}
              </p>
              <p className="font-body text-[11px] text-muted-foreground leading-snug mt-0.5">{detail}</p>
            </div>
            <Button
              variant="ghost"
              size="sm"
              className="font-body text-xs text-primary hover:text-primary shrink-0 h-7 px-2"
              onClick={action}
            >
              {cta}
              <ChevronRight className="w-3 h-3 ml-0.5" />
            </Button>
          </div>
        ))}

        <Separator className="my-3" />

        {/* AI provider inline setup */}
        <div id="onboard-ai" className="rounded-md border border-border/70 bg-muted/20 p-3 space-y-3 scroll-mt-24">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2 min-w-0">
              <Bot className="w-4 h-4 text-muted-foreground shrink-0" />
              <p className="font-body text-sm text-foreground">AI provider</p>
            </div>
            <Badge variant="outline" className="text-[9px] uppercase tracking-wider shrink-0">
              {checkingRuntime ? (
                <Loader2 className="w-3 h-3 animate-spin" />
              ) : runtimeReady ? (
                <span className="flex items-center gap-1 text-primary"><Wifi className="w-3 h-3" /> connected</span>
              ) : (
                <span className="flex items-center gap-1"><WifiOff className="w-3 h-3" /> not connected</span>
              )}
            </Badge>
          </div>

          {!isRuntimeConfigured() ? (
            <p className="font-body text-xs text-muted-foreground leading-relaxed">
              The agent runtime is not configured for this build. Set
              <code className="mx-1 px-1 py-0.5 rounded bg-background text-[10px]">VITE_AGENT_RUNTIME_URL</code>
              (for example <code className="px-1 py-0.5 rounded bg-background text-[10px]">http://127.0.0.1:3000/api</code>),
              start it with <code className="mx-1 px-1 py-0.5 rounded bg-background text-[10px]">npm run dev:server</code>,
              and reload. The rest of KAPWA works without it; the AI guide needs it.
            </p>
          ) : (
            <>
              <div className="grid grid-cols-2 gap-2">
                <Button
                  type="button"
                  size="sm"
                  variant={mode === 'openrouter' ? 'default' : 'outline'}
                  className="font-display text-xs tracking-wider"
                  onClick={() => setMode('openrouter')}
                >
                  OpenRouter
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant={mode === 'ollama' ? 'default' : 'outline'}
                  className="font-display text-xs tracking-wider"
                  onClick={() => setMode('ollama')}
                >
                  Local Ollama
                </Button>
              </div>

              {mode === 'openrouter' ? (
                <div className="space-y-2">
                  <div>
                    <label className="font-body text-[10px] uppercase tracking-wider text-muted-foreground">
                      OpenRouter model
                    </label>
                    <Input
                      value={openrouterModel}
                      onChange={e => setOpenrouterModel(e.target.value)}
                      placeholder="meta-llama/llama-3.3-70b-instruct:free"
                      className="bg-secondary border-border text-foreground font-body mt-1 h-8 text-xs"
                    />
                    <p className="font-body text-[10px] text-muted-foreground mt-1">
                      Models ending in <code className="px-0.5 rounded bg-background">:free</code> cost nothing but are rate limited.
                      Change this whenever you want a different model.
                    </p>
                  </div>
                  <div>
                    <label className="font-body text-[10px] uppercase tracking-wider text-muted-foreground">
                      OpenRouter API key {aiLoaded && hasAdminToken() ? '(saved)' : ''}
                    </label>
                    <Input
                      type="password"
                      value={token}
                      onChange={e => setToken(e.target.value)}
                      placeholder="sk-or-v1-..."
                      autoComplete="off"
                      className="bg-secondary border-border text-foreground font-body mt-1 h-8 text-xs"
                    />
                  </div>
                </div>
              ) : (
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  <div>
                    <label className="font-body text-[10px] uppercase tracking-wider text-muted-foreground">
                      Ollama URL
                    </label>
                    <Input
                      value={ollamaUrl}
                      onChange={e => setOllamaUrl(e.target.value)}
                      placeholder="http://127.0.0.1:11434"
                      className="bg-secondary border-border text-foreground font-body mt-1 h-8 text-xs"
                    />
                  </div>
                  <div>
                    <label className="font-body text-[10px] uppercase tracking-wider text-muted-foreground">
                      Local model
                    </label>
                    <Input
                      value={ollamaModel}
                      onChange={e => setOllamaModel(e.target.value)}
                      placeholder="qwen2.5:3b"
                      className="bg-secondary border-border text-foreground font-body mt-1 h-8 text-xs"
                    />
                  </div>
                </div>
              )}

              <div>
                <label className="font-body text-[10px] uppercase tracking-wider text-muted-foreground">
                  Runtime admin token {hasAdminToken() ? '(already set)' : ''}
                </label>
                <Input
                  type="password"
                  value={token}
                  onChange={e => setToken(e.target.value)}
                  placeholder="Value of KAPWA_ADMIN_TOKEN in server/.env"
                  autoComplete="off"
                  className="bg-secondary border-border text-foreground font-body mt-1 h-8 text-xs"
                />
              </div>

              <Button
                onClick={saveAi}
                disabled={savingAi}
                size="sm"
                className="font-display text-xs tracking-wider w-full"
              >
                {savingAi ? <Loader2 className="w-3.5 h-3.5 mr-1.5 animate-spin" /> : <CheckCircle2 className="w-3.5 h-3.5 mr-1.5" />}
                Save and test connection
              </Button>
            </>
          )}
        </div>

        {/* Setup guide chat */}
        <div className="mt-3">
          <button
            type="button"
            onClick={() => setChatOpen(open => !open)}
            className="w-full flex items-center gap-2 px-2 py-2 rounded-md hover:bg-muted/40 transition-colors"
          >
            <MessageCircle className="w-4 h-4 text-muted-foreground" />
            <span className="font-body text-sm text-foreground">Ask the Setup Guide</span>
            <span className="font-body text-[11px] text-muted-foreground hidden sm:inline">
              plain-language help with any step
            </span>
            <ArrowRight className={`w-3.5 h-3.5 ml-auto text-muted-foreground transition-transform ${chatOpen ? 'rotate-90' : ''}`} />
          </button>

          {chatOpen && (
            <div className="mt-2 rounded-md border border-border/70 bg-background/40 p-3 space-y-3">
              {messages.length === 0 && (
                <div className="space-y-2">
                  <p className="font-body text-xs text-muted-foreground">
                    Ask anything about setup. The guide can see your checklist progress but not your data.
                  </p>
                  <div className="flex flex-wrap gap-1.5">
                    {['Where do I start?', 'How do I add staff?', 'Should I use Ollama or OpenRouter?'].map(prompt => (
                      <button
                        key={prompt}
                        type="button"
                        onClick={() => void askGuide(prompt)}
                        className="font-body text-[11px] text-primary border border-border rounded-full px-2.5 py-1 hover:bg-muted/60"
                      >
                        {prompt}
                      </button>
                    ))}
                  </div>
                </div>
              )}

              {messages.length > 0 && (
                <div className="max-h-64 overflow-y-auto space-y-2 pr-1">
                  {messages.map((message, index) => (
                    <div
                      key={index}
                      className={`rounded-md px-2.5 py-2 font-body text-xs leading-relaxed whitespace-pre-wrap ${
                        message.role === 'user'
                          ? 'bg-primary/10 text-foreground ml-6'
                          : 'bg-muted/50 text-foreground mr-4'
                      }`}
                    >
                      {message.content}
                    </div>
                  ))}
                  {sending && (
                    <div className="rounded-md bg-muted/50 px-2.5 py-2 mr-4 flex items-center gap-2">
                      <Loader2 className="w-3 h-3 animate-spin text-muted-foreground" />
                      <span className="font-body text-xs text-muted-foreground">Thinking…</span>
                    </div>
                  )}
                  <div ref={chatEndRef} />
                </div>
              )}

              <div className="flex gap-2">
                <Textarea
                  value={draft}
                  onChange={e => setDraft(e.target.value)}
                  onKeyDown={e => {
                    if (e.key === 'Enter' && !e.shiftKey) {
                      e.preventDefault();
                      void askGuide();
                    }
                  }}
                  rows={1}
                  placeholder="Type your question…"
                  className="bg-secondary border-border text-foreground font-body text-xs min-h-[32px] resize-none"
                />
                <Button
                  type="button"
                  size="icon"
                  className="h-8 w-8 shrink-0"
                  disabled={sending || !draft.trim()}
                  onClick={() => void askGuide()}
                >
                  <Send className="w-3.5 h-3.5" />
                </Button>
              </div>
            </div>
          )}
        </div>
      </CardContent>
    </Card>
  );
};

export default OnboardingWizard;
