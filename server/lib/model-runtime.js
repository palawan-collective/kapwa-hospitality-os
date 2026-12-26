import { createCipheriv, createDecipheriv, randomBytes } from 'crypto';

const DEFAULT_OLLAMA_URL = process.env.OLLAMA_URL || 'http://127.0.0.1:11434';
const DEFAULT_OLLAMA_MODEL = process.env.OLLAMA_MODEL || 'qwen2.5:3b';
const DEFAULT_OPENROUTER_MODEL = process.env.OPENROUTER_MODEL || 'openai/gpt-4o-mini';
const OPENROUTER_BASE_URL = 'https://openrouter.ai/api/v1';

function encryptionKey() {
  const raw = process.env.KAPWA_SETTINGS_ENCRYPTION_KEY || '';
  if (!raw) throw new Error('KAPWA_SETTINGS_ENCRYPTION_KEY is not configured.');
  const key = Buffer.from(raw, 'base64');
  if (key.length !== 32) throw new Error('KAPWA_SETTINGS_ENCRYPTION_KEY must be a base64-encoded 32-byte key.');
  return key;
}

export function encryptSecret(value) {
  if (!value) return '';
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', encryptionKey(), iv);
  const ciphertext = Buffer.concat([cipher.update(value, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return Buffer.concat([iv, tag, ciphertext]).toString('base64');
}

export function decryptSecret(value) {
  if (!value) return '';
  const payload = Buffer.from(value, 'base64');
  const iv = payload.subarray(0, 12);
  const tag = payload.subarray(12, 28);
  const ciphertext = payload.subarray(28);
  const decipher = createDecipheriv('aes-256-gcm', encryptionKey(), iv);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(ciphertext), decipher.final()]).toString('utf8');
}

export async function askOllama(settings, messages) {
  const baseUrl = String(settings.ollamaBaseUrl || DEFAULT_OLLAMA_URL).replace(/\/$/, '');
  const model = settings.ollamaModel || DEFAULT_OLLAMA_MODEL;
  const response = await fetch(`${baseUrl}/api/chat`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      model,
      messages,
      stream: false,
      keep_alive: '30m',
      options: { temperature: settings.temperature, num_predict: settings.maxTokens },
    }),
  });
  if (!response.ok) throw new Error(`Ollama ${model} returned ${response.status}: ${await response.text()}`);
  const data = await response.json();
  const reply = data?.message?.content?.trim();
  if (!reply) throw new Error(`Ollama ${model} returned an empty response.`);
  return { reply, provider: 'ollama', model };
}

export async function askOpenRouter(settings, messages) {
  const apiKey = decryptSecret(settings.openrouterKeyEncrypted);
  if (!apiKey) throw new Error('OpenRouter is not configured.');
  const model = settings.openrouterModel || DEFAULT_OPENROUTER_MODEL;
  const response = await fetch(`${OPENROUTER_BASE_URL}/chat/completions`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
      'HTTP-Referer': process.env.KAPWA_APP_URL || 'http://localhost:5173',
      'X-Title': 'KAPWA Hospitality OS',
    },
    body: JSON.stringify({ model, messages, temperature: settings.temperature, max_tokens: settings.maxTokens }),
  });
  if (!response.ok) throw new Error(`OpenRouter returned ${response.status}: ${await response.text()}`);
  const data = await response.json();
  const reply = data?.choices?.[0]?.message?.content?.trim();
  if (!reply) throw new Error(`OpenRouter ${model} returned an empty response.`);
  return { reply, provider: 'openrouter', model };
}

export async function askNvidia(settings, messages) {
  const apiKey = process.env.NVIDIA_API_KEY || '';
  if (!apiKey) throw new Error('NVIDIA_API_KEY is not configured.');
  const model = settings.nvidiaModel || 'meta/llama-3.3-70b-instruct';
  const response = await fetch('https://integrate.api.nvidia.com/v1/chat/completions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    body: JSON.stringify({ model, messages, temperature: settings.temperature, max_tokens: settings.maxTokens }),
  });
  if (!response.ok) throw new Error(`NVIDIA NIM ${response.status}: ${await response.text()}`);
  const data = await response.json();
  const reply = data?.choices?.[0]?.message?.content?.trim();
  if (!reply) throw new Error(`NVIDIA NIM ${model} returned an empty response.`);
  return { reply, provider: 'nvidia', model };
}

// Demo-mode agent for the local runtime: with KAPWA_DEMO_AGENT=true and no
// working provider key, answer resort basics instantly (mirrors the edge
// gateway's AGENT_DEMO_MODE). Replace by configuring a provider key.
function demoAgentReply(messages) {
  const lastUser = [...messages].reverse().find((m) => m.role === 'user')?.content || '';
  const t = String(lastUser).toLowerCase();
  const has = (...words) => words.some((w) => t.includes(w));
  if (has('check-out', 'checkout', 'late checkout', 'departure')) return 'Check-out is at 12:00 noon. Late check-out until 2:00 PM is free when available. (Demo agent reply)';
  if (has('breakfast')) return 'Breakfast is served 6:30 AM to 10:00 AM at the restaurant, or order to your room. (Demo agent reply)';
  if (has('wifi', 'internet', 'password')) return 'Connect to "KAPWA-Demo-Guest" — the password is on the card in your room. (Demo agent reply)';
  if (has('towel', 'pillow', 'blanket')) return 'Extra towels/pillows on the way — housekeeping has it. (Demo agent reply)';
  if (has('tour', 'boat', 'airport', 'van', 'kayak', 'rent')) return 'Tours, transfers, and rentals are under Experiences in the guest portal. (Demo agent reply)';
  if (has('bill', 'charge', 'balance', 'pay', 'gcash')) return 'Open My Bill in the portal for live charges; reception verifies payments before check-out. (Demo agent reply)';
  if (has('hello', 'hi', 'kumusta')) return 'Hello po! Welcome to KAPWA Demo Resort. How can I help? (Demo agent reply)';
  return 'I am running in demo mode (no AI key connected yet) and can answer resort basics. Add a free OpenRouter or NVIDIA key in Admin → Agent Settings for the full agent. (Demo agent reply)';
}

export async function runConfiguredModel(settings, messages) {
  if (!settings.enabled) throw new Error('The KAPWA agent runtime is disabled.');
  const provider = settings.mode === 'hermes' ? settings.hermesProvider : settings.mode;
  try {
    if (provider === 'openrouter') return await askOpenRouter(settings, messages);
    if (provider === 'ollama') return await askOllama(settings, messages);
    if (provider === 'nvidia') return await askNvidia(settings, messages);
    throw new Error(`Unsupported provider: ${provider}`);
  } catch (error) {
    if (process.env.KAPWA_DEMO_AGENT === 'true') {
      return { reply: demoAgentReply(messages), provider: 'demo', model: 'demo-agent' };
    }
    throw error;
  }
}
