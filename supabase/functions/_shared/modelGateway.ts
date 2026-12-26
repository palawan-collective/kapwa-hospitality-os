// ─────────────────────────────────────────────────────────────────────────────
// Single server-side model gateway.
//
// Before this module there were four independent OpenRouter configurations:
//   guest-chat            → settings.openrouter_api_key / settings.openrouter_model
//   resort-operator       → OPENROUTER_API_KEY / OPERATOR_MODEL secrets
//   ops-coordinator       → OPENROUTER_API_KEY / OPS_COORDINATOR_MODEL secrets
//   server/ local runtime → an encrypted local file / OPENROUTER_MODEL
//
// So picking a model in Admin → Agent Settings configured exactly one of them,
// while the others silently fell back to deterministic output or reported the
// model as unavailable.
//
// Resolution order, highest priority first:
//   1. the `settings` row (what Admin → Agent Settings actually writes)
//   2. the role's model-override secret (OPERATOR_MODEL, OPS_COORDINATOR_MODEL…)
//   3. OPENROUTER_API_KEY / a built-in default model
//
// Admin therefore becomes the source of truth, and the secrets remain as a
// deployment-level fallback for functions that run before any settings row
// exists (or when a specific agent is deliberately pinned to another model).
// ─────────────────────────────────────────────────────────────────────────────

export type AgentRole = "guest" | "operator" | "ops-coordinator" | "reservations" | "concierge";

/** Per-role model-override secret, and the default when nothing is configured. */
const ROLE_DEFAULTS: Record<AgentRole, { envKey: string; fallbackModel: string }> = {
  guest: { envKey: "GUEST_MODEL", fallbackModel: "openai/gpt-4o-mini" },
  operator: { envKey: "OPERATOR_MODEL", fallbackModel: "anthropic/claude-haiku-4-5" },
  "ops-coordinator": { envKey: "OPS_COORDINATOR_MODEL", fallbackModel: "anthropic/claude-haiku-4-5" },
  reservations: { envKey: "RESERVATIONS_MODEL", fallbackModel: "anthropic/claude-haiku-4-5" },
  concierge: { envKey: "CONCIERGE_MODEL", fallbackModel: "anthropic/claude-haiku-4-5" },
};

export interface ModelConfig {
  provider: "openrouter" | "ollama" | "nvidia";
  apiKey: string | null;
  model: string;
  baseUrl: string;
  temperature: number;
  maxTokens: number;
  /** Where the model name came from — surfaced in responses for debugging. */
  source: "settings" | "secret" | "default";
}

function num(value: unknown, fallback: number): number {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

/**
 * Resolve the effective model configuration for an agent role.
 * Never throws — a failed settings read degrades to the secret/default path.
 */
export async function resolveModelConfig(
  supabase: { from: (t: string) => any },
  role: AgentRole,
  overrides: { maxTokens?: number; temperature?: number } = {},
): Promise<ModelConfig> {
  const { envKey, fallbackModel } = ROLE_DEFAULTS[role];

  let row: Record<string, unknown> | null = null;
  try {
    const { data } = await supabase
      .from("settings")
      .select(
        "openrouter_api_key, openrouter_model, bot_provider, bot_base_url, bot_model, bot_temperature, bot_max_tokens",
      )
      .limit(1)
      .maybeSingle();
    row = data ?? null;
  } catch (error) {
    console.error("[modelGateway] settings read failed, using secrets", error);
  }

  // The guest concierge is the one role that may deliberately run on a local
  // Ollama box (bot_provider), so it honours the bot_* columns.
  const isOllama = role === "guest" && row?.bot_provider === "ollama";
  if (isOllama) {
    return {
      provider: "ollama",
      apiKey: null,
      model: String(row?.bot_model || "qwen2.5:3b"),
      baseUrl: String(row?.bot_base_url || "http://127.0.0.1:11434"),
      temperature: overrides.temperature ?? num(row?.bot_temperature, 0.2),
      maxTokens: overrides.maxTokens ?? num(row?.bot_max_tokens, 500),
      source: "settings",
    };
  }

  // NVIDIA NIM (OpenAI-compatible endpoint) when Admin → Agent Settings
  // selects it. The key is a deployment secret (NVIDIA_API_KEY) — never the
  // settings row, which the browser can read. Model precedence mirrors the
  // OpenRouter path below: role secret, then the saved bot_model, then
  // openrouter_model, then the NIM default.
  if (row?.bot_provider === "nvidia") {
    const nvidiaSecretModel = (Deno.env.get(envKey) ?? "").trim();
    const nvidiaModel = nvidiaSecretModel
      || String(row?.bot_model || "").trim()
      || String(row?.openrouter_model || "").trim()
      || "meta/llama-3.3-70b-instruct";
    return {
      provider: "nvidia",
      apiKey: (Deno.env.get("NVIDIA_API_KEY") ?? "").trim() || null,
      model: nvidiaModel,
      baseUrl: "https://integrate.api.nvidia.com/v1",
      temperature: overrides.temperature ?? num(row?.bot_temperature, 0.2),
      maxTokens: overrides.maxTokens ?? num(row?.bot_max_tokens, 700),
      source: nvidiaSecretModel ? "secret" : "settings",
    };
  }

  const settingsKey = String(row?.openrouter_api_key || "").trim();
  const settingsModel = String(row?.openrouter_model || "").trim();
  const secretModel = (Deno.env.get(envKey) ?? "").trim();

  let model = fallbackModel;
  let source: ModelConfig["source"] = "default";
  if (settingsModel) {
    model = settingsModel;
    source = "settings";
  } else if (secretModel) {
    model = secretModel;
    source = "secret";
  }

  return {
    provider: "openrouter",
    apiKey: settingsKey || (Deno.env.get("OPENROUTER_API_KEY") ?? "").trim() || null,
    model,
    baseUrl: "https://openrouter.ai/api/v1",
    temperature: overrides.temperature ?? num(row?.bot_temperature, 0.2),
    maxTokens: overrides.maxTokens ?? num(row?.bot_max_tokens, 700),
    source,
  };
}

// ── Demo-mode agent ─────────────────────────────────────────────────────────
// While the site is an unreleased demo, AGENT_DEMO_MODE=true lets every agent
// answer instantly from built-in demo knowledge (seeded FAQ facts) with NO
// provider key at all — no OpenRouter/NVIDIA bill, no Ollama box. It only
// engages when no key is configured for the resolved provider, and is clearly
// labelled in its replies. Replace it by adding a free provider key
// (OpenRouter free model or NVIDIA NIM) and unsetting AGENT_DEMO_MODE.

export function demoModeEnabled(): boolean {
  return (Deno.env.get("AGENT_DEMO_MODE") ?? "").trim().toLowerCase() === "true";
}

export function demoAgentReply(messages: Array<{ role: string; content: string }>): string {
  const lastUser = [...messages].reverse().find((m) => m.role === "user")?.content || "";
  const t = lastUser.toLowerCase();
  const has = (...words: string[]) => words.some((w) => t.includes(w));
  if (has("check-out", "checkout", "late checkout", "departure")) {
    return "Check-out is at 12:00 noon. Late check-out until 2:00 PM is free when available — just ask reception. (Demo agent reply)";
  }
  if (has("breakfast")) {
    return "Breakfast is served at the restaurant from 6:30 AM to 10:00 AM. You can also order to your room from the Food menu. (Demo agent reply)";
  }
  if (has("wifi", "wi-fi", "internet", "password")) {
    return "Connect to \"KAPWA-Demo-Guest\" — the password is on the card in your room. (Demo agent reply)";
  }
  if (has("towel", "pillow", "blanket")) {
    return "Of course — tap Towels & Amenities in your portal or tell me here as a request, and housekeeping will bring them right over. (Demo agent reply)";
  }
  if (has("tour", "boat", "island hopping", "firefly", "transport", "van", "airport", "kayak", "motorcycle", "rent")) {
    return "You can book tours, transfers, and rentals under Experiences in your portal — island hopping leaves 9:00 AM daily. Tell me dates and pax and I can start the booking. (Demo agent reply)";
  }
  if (has("bill", "charge", "balance", "pay", "gcash")) {
    return "Open My Bill in your portal to see your live charges. GCash and counter payments are verified by reception before check-out. (Demo agent reply)";
  }
  if (has("hello", "hi", "kumusta", "good morning", "good afternoon", "good evening")) {
    return "Hello po! Welcome to KAPWA Demo Resort. I can help with food orders, tours, requests, and your bill — what would you like? (Demo agent reply)";
  }
  return "I'm running in demo mode right now (no AI key connected yet), so I can answer the resort basics — check-out, breakfast, WiFi, tours, towels, and payments. Add a free OpenRouter or NVIDIA key in Admin → Agent Settings and I can do everything, including live orders and bookings. (Demo agent reply)";
}

export class ModelUnavailableError extends Error {
  constructor(message = "model_unavailable") {
    super(message);
    this.name = "ModelUnavailableError";
  }
}

/**
 * Send a chat completion through the resolved provider.
 * Throws ModelUnavailableError when no key/endpoint is configured, so callers
 * can fall back to their deterministic summaries.
 */
export async function callModel(
  config: ModelConfig,
  messages: Array<{ role: string; content: string }>,
): Promise<string> {
  if (config.provider === "ollama") {
    const response = await fetch(`${config.baseUrl.replace(/\/$/, "")}/api/chat`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        model: config.model,
        messages,
        stream: false,
        options: { temperature: config.temperature, num_predict: config.maxTokens },
      }),
    });
    if (!response.ok) throw new Error(`Ollama ${response.status}: ${await response.text()}`);
    const data = await response.json();
    const reply = data?.message?.content?.trim();
    if (!reply) throw new ModelUnavailableError("empty_response");
    return reply;
  }

  if (!config.apiKey) {
    if (demoModeEnabled()) return demoAgentReply(messages);
    throw new ModelUnavailableError();
  }

  const response = await fetch(`${config.baseUrl}/chat/completions`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${config.apiKey}`,
      "Content-Type": "application/json",
      "HTTP-Referer": Deno.env.get("APP_URL") ?? "https://kapwa.local",
      "X-Title": "KAPWA Hospitality OS",
    },
    body: JSON.stringify({
      model: config.model,
      messages,
      max_tokens: config.maxTokens,
      temperature: config.temperature,
    }),
  });

  if (!response.ok) {
    const label = config.provider === "nvidia" ? "NVIDIA NIM" : "OpenRouter";
    throw new Error(`${label} ${response.status}: ${(await response.text()).slice(0, 300)}`);
  }
  const data = await response.json();
  const reply = data?.choices?.[0]?.message?.content?.trim();
  if (!reply) throw new ModelUnavailableError("empty_response");
  return reply;
}

// ─────────────────────────────────────────────────────────────────────────────
// Tool-calling variant.
//
// Returns the raw assistant message so callers can run a tool loop. OpenRouter
// passes OpenAI-style `tools` / `tool_calls` straight through. Ollama's /api/chat
// has no equivalent here, so it returns no tool calls and the caller falls back
// to keyword intent detection.
// ─────────────────────────────────────────────────────────────────────────────

export interface ToolCall {
  id: string;
  type: "function";
  function: { name: string; arguments: string };
}

export interface ModelTurn {
  content: string;
  tool_calls: ToolCall[];
  /** False when the provider/model can't do native tool calling. */
  supportsTools: boolean;
}

export async function callModelWithTools(
  config: ModelConfig,
  messages: Array<Record<string, unknown>>,
  tools: unknown[],
): Promise<ModelTurn> {
  if (config.provider === "ollama") {
    const content = await callModel(config, messages as Array<{ role: string; content: string }>);
    return { content, tool_calls: [], supportsTools: false };
  }

  if (!config.apiKey) {
    // Demo mode: answer in text and report no native tools, so callers take
    // their keyword path and land on the same demo reply via callModel.
    if (demoModeEnabled()) return { content: demoAgentReply(messages as Array<{ role: string; content: string }>), tool_calls: [], supportsTools: false };
    throw new ModelUnavailableError();
  }

  const response = await fetch(`${config.baseUrl}/chat/completions`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${config.apiKey}`,
      "Content-Type": "application/json",
      "HTTP-Referer": Deno.env.get("APP_URL") ?? "https://kapwa.local",
      "X-Title": "KAPWA Hospitality OS",
    },
    body: JSON.stringify({
      model: config.model,
      messages,
      tools,
      tool_choice: "auto",
      max_tokens: config.maxTokens,
      temperature: config.temperature,
    }),
  });

  if (!response.ok) {
    const text = (await response.text()).slice(0, 400);
    // Model doesn't accept tools — let the caller degrade to keyword mode.
    if (response.status === 400 && /tool|function/i.test(text)) {
      return { content: "", tool_calls: [], supportsTools: false };
    }
    throw new Error(`OpenRouter ${response.status}: ${text}`);
  }

  const data = await response.json();
  const message = data?.choices?.[0]?.message ?? {};
  return {
    content: typeof message.content === "string" ? message.content.trim() : "",
    tool_calls: Array.isArray(message.tool_calls) ? message.tool_calls : [],
    supportsTools: true,
  };
}
