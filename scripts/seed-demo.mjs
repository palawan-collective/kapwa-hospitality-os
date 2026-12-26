#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
// KAPWA demo seed — step 2 (after supabase/seed.demo.sql).
//
//   1. Sets PBKDF2 PIN hashes for the demo staff (same format employee-auth
//      verifies: base64(salt16 || pbkdf2-sha256(pin, salt, 100k, 32))).
//   2. Optionally wires a FREE AI provider into Admin → Agent Settings:
//        npm run seed:demo -- --openrouter-key=sk-or-v1-... [--model=openrouter/free]
//        npm run seed:demo -- --nvidia [--model=meta/llama-3.3-70b-instruct]
//      OpenRouter: the key is saved in `settings` (what the edge gateway
//      reads first) — no other setup needed.
//      NVIDIA: the key must also exist as server env (never in the DB row):
//        supabase secrets set NVIDIA_API_KEY=...        (hosted edge fns)
//        NVIDIA_API_KEY=... in .env for the local runtime (server/)
//   3. Prints a verification summary + the demo login card.
//
// Env (or a .env file in the repo root with the same names):
//   SUPABASE_URL (or VITE_SUPABASE_URL) + SUPABASE_SERVICE_ROLE_KEY
//
// Run the SQL seed FIRST (supabase/seed.demo.sql) — this script only finds
// staff by name and updates their password_hash + the settings row.
// ─────────────────────────────────────────────────────────────────────────────

import { createClient } from '@supabase/supabase-js';
import { pbkdf2Sync, randomBytes } from 'node:crypto';
import { readFileSync, existsSync } from 'node:fs';

// Demo staff must match supabase/seed.demo.sql (names are the login identity).
const DEMO_STAFF = [
  { name: 'Ana Admin', pin: '1111', role: 'Admin' },
  { name: 'Marco Reyes', pin: '2222', role: 'Reception (+ orders)' },
  { name: 'Leo Cruz', pin: '3333', role: 'Kitchen' },
  { name: 'Nico Ramos', pin: '4444', role: 'Bar' },
  { name: 'Carla Diaz', pin: '5555', role: 'Waitstaff (+ orders)' },
  { name: 'Rosa Lim', pin: '6666', role: 'Housekeeping' },
  { name: 'Ben Torres', pin: '7777', role: 'Maintenance' },
  { name: 'Joy Aquino', pin: '8888', role: 'Cashier' },
  { name: 'Paolo Vega', pin: '9999', role: 'Tours / experiences' },
];

const args = process.argv.slice(2);
const argValue = (flag) => {
  const hit = args.find((a) => a.startsWith(`--${flag}=`));
  return hit ? hit.slice(flag.length + 3) : null;
};
const hasFlag = (flag) => args.includes(`--${flag}`);

function loadEnvFile() {
  if (!existsSync('.env')) return;
  for (const line of readFileSync('.env', 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z_][A-Z0-9_]*)\s*=\s*(.*)\s*$/);
    if (m && !process.env[m[1]]) process.env[m[1]] = m[2].replace(/^["']|["']$/g, '');
  }
}

function hashPin(pin) {
  const salt = randomBytes(16);
  const hash = pbkdf2Sync(pin, salt, 100000, 32, 'sha256');
  return Buffer.concat([salt, hash]).toString('base64');
}

async function main() {
  loadEnvFile();
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceKey) {
    console.error('Missing SUPABASE_URL/VITE_SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY.');
    console.error('Export them (service role = Supabase Dashboard → Settings → API), or put them in the repo-root .env. Never commit a real service key.');
    process.exit(1);
  }

  const supabase = createClient(url, serviceKey, { auth: { persistSession: false } });

  // ── 1. Staff PINs ──────────────────────────────────────────────────────────
  let missing = 0;
  for (const person of DEMO_STAFF) {
    const { data: emp } = await supabase
      .from('employees')
      .select('id, name')
      .eq('name', person.name)
      .maybeSingle();
    if (!emp) {
      missing++;
      console.warn(`  ! "${person.name}" not found — run supabase/seed.demo.sql first.`);
      continue;
    }
    const { error } = await supabase
      .from('employees')
      .update({ password_hash: hashPin(person.pin), active: true })
      .eq('id', emp.id);
    if (error) throw error;
    console.log(`  PIN set: ${person.name} (${person.role})`);
  }

  // ── 2. AI provider (optional; demo agent works keyless without this) ──────
  const openrouterKey = argValue('openrouter-key');
  const useNvidia = hasFlag('nvidia');
  if (openrouterKey || useNvidia) {
    const { data: settings } = await supabase
      .from('settings')
      .select('id')
      .limit(1)
      .maybeSingle();
    if (!settings?.id) {
      console.warn('  ! No settings row found — run supabase/seed.demo.sql first (it creates one).');
    } else if (useNvidia) {
      const model = argValue('model') || 'meta/llama-3.3-70b-instruct';
      const { error } = await supabase
        .from('settings')
        .update({ bot_provider: 'nvidia', bot_model: model, bot_enabled: true })
        .eq('id', settings.id);
      if (error) throw error;
      console.log(`  AI provider: NVIDIA NIM (${model})`);
      console.log('  Remember: set NVIDIA_API_KEY as an edge secret + in the local server env:');
      console.log('    supabase secrets set NVIDIA_API_KEY=nvapi-...');
    } else {
      const model = argValue('model') || 'openrouter/free';
      const { error } = await supabase
        .from('settings')
        .update({
          openrouter_api_key: openrouterKey,
          openrouter_model: model,
          bot_provider: 'openrouter',
          bot_model: model,
          bot_enabled: true,
        })
        .eq('id', settings.id);
      if (error) throw error;
      console.log(`  AI provider: OpenRouter (${model}) — free-tier key saved to settings.`);
    }
  } else {
    console.log('  AI: no key given — agents run in built-in DEMO MODE.');
    console.log('  For demo mode on the hosted site set the edge secret:  supabase secrets set AGENT_DEMO_MODE=true');
    console.log('  Later, add a free key:  npm run seed:demo -- --openrouter-key=sk-or-v1-...   (or --nvidia)');
  }

  // ── 3. Verification summary ────────────────────────────────────────────────
  const today = new Date().toISOString().slice(0, 10);
  const count = async (build) => {
    const { count: n } = await build;
    return n ?? 0;
  };
  const [ordersToday, staysToday, activeStaff] = await Promise.all([
    count(supabase.from('orders').select('id', { count: 'exact', head: true }).gte('created_at', `${today}T00:00:00`)),
    count(supabase.from('resort_ops_bookings').select('id', { count: 'exact', head: true }).lte('check_in', today).gte('check_out', today)),
    count(supabase.from('employees').select('id', { count: 'exact', head: true }).eq('active', true)),
  ]);
  console.log(`\nVerification: ${ordersToday} orders today · ${staysToday} stays covering today · ${activeStaff} active staff${missing ? ` · ${missing} staff NOT seeded (run the SQL)` : ''}`);

  console.log(`
Demo logins
  Staff (home → Staff/Admin → name + PIN):
${DEMO_STAFF.map((p) => `    ${p.name.padEnd(14)} PIN ${p.pin}  — ${p.role}`).join('\n')}
  Guest portal (room + surname):
    Villa Amihan  / Dela Cruz     (in-house, bill + orders)
    Garden Room 1 / Lim           (in-house)
    Garden Room 2 / Aquino        (departing today, balance due)
`);
}

main().catch((err) => {
  console.error('seed-demo failed:', err?.message || err);
  process.exit(1);
});
