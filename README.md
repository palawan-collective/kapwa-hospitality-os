# KAPWA Hospitality OS

An open-source hospitality operating system for boutique properties — reservations, guests, staff, F&B and reporting in one place, with agents doing the background work so owners can return to analog life. Built for island Philippines; running a real beachfront lodge in Palawan since 2023.

**Website:** [merqato.digital](https://merqato.digital) · **Product page:** [KAPWA Resort OS](https://merqato.digital/solutions/kapwa-resort-os/) · **Field note:** [the operating system that ran our resort](https://merqato.digital/stories/kapwa-your-own-operating-system) · **Live demo:** https://kapwa-resort-webapp.vercel.app

## What is KAPWA?

KAPWA is a full-stack resort operations system with two agents and the screens they support:

- **Resort Operator** (back office) — monitors operations, detects issues, and proposes actions with approval-gated writes
- **TALA** (guest concierge) — answers guest requests and handles them in the Guest Portal (text + voice); tuned on BAIA Beachfront Boutique Lodge in San Vicente, Palawan
- **Reception & Reservations** - Calendar view, booking management (OTA/channel-manager sync via webhooks is on the roadmap — see Admin → Resort Ops → Channels)
- **Housekeeping & Maintenance** - Task boards, inspection checklists, performance tracking
- **F&B Operations** - Menu management, order taking, kitchen display, cashier
- **Staff Management** - Scheduling, timesheets, payroll, role-based access
- **Guest Portal** - Self-service portal for guests to check bills, make requests, order food
- **Financial Reporting** - P&L reports, expense tracking, accounting export

## Who it's for

Independent resorts, guesthouses and boutique properties — roughly 5 to 40 rooms — with at least one technically comfortable person nearby: an owner who codes, a local developer, or a team that can host and adapt it. KAPWA is self-hosted software, not a subscription service; nobody should run guest records on infrastructure they cannot inspect.

If nobody in your orbit can run software, [talk to us](https://merqato.digital/solutions/kapwa-resort-os/) about running operations for you instead.

## Why open source

- **Sovereignty.** A resort's operations data is its memory — guests, bookings, money. Open source means the property can inspect, host and change the system that holds its memory, and leave whenever it wants.
- **Provenance.** KAPWA runs a real property, not a demo. It has run BAIA Beachfront Boutique Lodge in San Vicente, Palawan since 2023 — real guests, real staff, real island connectivity.
- **The alternative is worse.** Closed hospitality SaaS for small properties means subscription lock-in with enterprise-grade data practices. Open source is the arrangement where a ten-room resort owns its stack as completely as a ten-thousand-room chain.

## Honest maturity

KAPWA ran our own lodge for years, went quiet while other projects came first, and is back — being hardened to share, bugs and all. It is not a hosted service, has no SLA, and is not finished. Evaluate it with your eyes open: read the data model, test the morning report against how your desk actually runs, and follow [docs/ONBOARDING.md](docs/ONBOARDING.md) before committing guest records to it.

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Frontend | Vite + React 18 + TypeScript |
| UI | shadcn/ui (Radix) + Tailwind CSS |
| State | Zustand + TanStack React Query |
| Routing | React Router |
| Backend | Supabase (PostgreSQL + row-level security, 81 migration files) |
| Online helper functions | Supabase Edge Functions (24 in `supabase/functions/`) |
| Local helper program | Node.js + Express in `server/` — resort operator + guest guide (`npm run dev:server`, optional local Ollama) |
| Model access | OpenRouter (multi-provider) via Edge Functions and the local server; optional local Ollama |
| Voice | Python + LiveKit in `voice-agent/` (own Vite frontend + Docker) |
| Tests | Vitest |
| Hosting | Vercel (frontend) + Supabase Cloud (backend) |

## Quick Start

```sh
# Clone
git clone https://github.com/palawan-collective/kapwa-hospitality-os.git
cd kapwa-hospitality-os

# Install
npm install

# Set up environment
cp .env.example .env
# Edit .env with your Supabase credentials and generated secrets

# Run the UI
npm run dev

# In a second terminal: local agent runtime (AI guide, operator, Ollama)
npm run dev:server
```

New property? Follow [`docs/ONBOARDING.md`](docs/ONBOARDING.md) — env,
migrations, first admin, the Setup checklist, AI provider and guest-portal
test.

## Project Structure

```
kapwa-hospitality-os/
├── .github/
│   └── workflows/
│       └── ci.yml                  # Automated checks on every push
├── docs/                           # Guides and security scripts
│   ├── ONBOARDING.md               # New property setup, step by step
│   ├── RESORT_OPERATOR_RUNTIME.md  # How the operator helper runs
│   ├── RESORT_OPERATOR_SETUP.md
│   ├── GUEST_REQUEST_CLOSED_LOOP.md
│   ├── KAPWA-OS-COMMERCIAL-PILOT-PLAN.md
│   └── security/                   # Database lock-down (RLS) + rollback scripts
├── public/                         # Logos, favicon, robots.txt
├── server/                         # Local helper program (runs on your machine)
│   ├── index.js                    # Main local server
│   ├── agent/
│   │   └── resort-operator.js      # Resort operator helper
│   ├── lib/
│   │   └── model-runtime.js        # AI model connection (OpenRouter / Ollama)
│   ├── guest-concierge-system-prompt.md
│   └── package.json
├── src/                            # The resort screens (what staff and guests use)
│   ├── pages/                      # 25 screens: Admin, Reception, Guest Portal,
│   │                               # Kitchen, Bar, Housekeeper, Maintenance,
│   │                               # Resort Operator, employee and service pages
│   ├── components/                 # Reusable screen pieces, grouped by job
│   │   ├── admin/                  # Admin dashboard pieces (48 files)
│   │   ├── reception/              # Front desk and calendar
│   │   ├── rooms/                  # Rooms and billing
│   │   ├── service/                # F&B, tours, waitstaff
│   │   ├── employee/               # Employee portal pieces
│   │   ├── guest/                  # Guest portal and TALA chat pieces
│   │   ├── staff/                  # Shared staff navigation and tools
│   │   ├── cashier/                # Cashier pieces
│   │   ├── housekeeping/           # Housekeeping pieces
│   │   ├── integration/            # Channel / integration pieces
│   │   ├── luxury/                 # Premium presentation pieces
│   │   └── ui/                     # Shared buttons, menus, dialogs (shadcn/ui)
│   ├── hooks/                      # Shared helpers for screens (billing, rooms, permissions…)
│   ├── lib/                        # Shared business helpers (orders, invoices, Telegram,
│   │                               # permissions, image compression, audit log…) + tests
│   ├── integrations/
│   │   └── supabase/               # Connection to the online database
│   ├── test/                       # Test setup
│   ├── assets/                     # Menu reference image
│   ├── App.tsx                     # Main app — all routes
│   ├── main.tsx                    # App entry point
│   ├── index.css                   # Tailwind styles
│   └── vite-env.d.ts
├── supabase/                       # Online database + online helper functions
│   ├── migrations/                 # 81 dated database change files, applied in order
│   ├── ALL_MIGRATIONS_COMBINED.sql         # All migrations in one file
│   ├── ALL_MIGRATIONS_COMBINED.guarded.sql # Same, with safety checks (Dec 11)
│   ├── config.toml
│   ├── disabled/
│   │   └── sirvoy-webhook/         # Parked — not active
│   └── functions/                  # 24 online helper functions + _shared
│       ├── concierge-ai/           # TALA guest concierge (AI)
│       ├── guest-chat/             # Guest chat
│       ├── guest-whatsapp/         # Guest WhatsApp
│       ├── guest-requests-api/     # Guest requests
│       ├── resort-operator/        # Operator chat backend
│       ├── resort-operator-execute/# Operator actions
│       ├── resort-agent-loop/      # Operator background loop
│       ├── ops-coordinator/        # Operations coordination
│       ├── reservations-ai/        # Reservations helper
│       ├── employee-auth/          # Employee sign-in
│       ├── scan-receipt/           # Receipt scanning
│       ├── telegram-webhook/       # Telegram incoming messages
│       ├── send-telegram/          # Telegram outgoing messages
│       └── …                       # Plus: admin-summary, frontdesk-today, today-ops,
│                                   # orders-today, tours-today, housekeeping, forecast-7day,
│                                   # guest-search, integration-webhook, process-webhook-queue,
│                                   # configure-telegram-webhook, _shared
├── voice-agent/                    # TALA voice helper (Python + LiveKit)
│   ├── agent/
│   │   ├── livekit_agent.py        # Voice session entry point
│   │   ├── orchestrator.py         # Conversation flow
│   │   ├── persona.py              # TALA personality
│   │   ├── llm_client.py           # AI model connection
│   │   ├── token_server.py         # Voice sign-in tokens
│   │   ├── supabase_client.py      # Online database connection
│   │   ├── tool_registry.py        # Tools the voice agent may use
│   │   ├── config.py
│   │   ├── loops/                  # Planner → execution → repair → verification
│   │   ├── memory/
│   │   │   └── guest_memory.py     # Remembers guest details
│   │   └── tools/                  # Voice tools: booking, discovery, info, ops
│   ├── frontend/                   # Small voice screen (own Vite app)
│   │   └── src/                    # Mic button, voice hook, token client
│   ├── docker/                     # Dockerfile.agent, Dockerfile.frontend, nginx.conf
│   ├── docker-compose.yml
│   ├── supabase_migrations/
│   │   └── 0001_tala_memory_and_faq.sql
│   └── docs/
│       └── sample-conversations.md
├── migration-report.json           # Database check report (Dec 11)
├── index.html
├── vite.config.ts                  # Frontend build settings
├── tailwind.config.ts
├── postcss.config.js
├── tsconfig.json                   # TypeScript settings (x3 files)
├── vitest.config.ts                # Test settings
├── eslint.config.js                # Code style checks
├── components.json                 # shadcn/ui settings
├── vercel.json                     # Hosting settings
├── package.json                    # App settings + command list
├── package-lock.json
├── bun.lock / bun.lockb
├── .env.example                    # Settings template — copy to .env, never commit .env
├── .gitignore
├── LICENSE
└── README.md                       # This file
```

## Deployment

### Frontend (Vercel)
1. Connect your GitHub repo to Vercel
2. Set environment variables (see `.env.example`)
3. Deploy automatically on push to `main`

### Backend (Supabase)
1. Create a new Supabase project
2. Apply all migrations in `supabase/migrations/` (in filename order)
3. Deploy edge functions: `supabase functions deploy`
4. Set secrets in Supabase Dashboard → Settings → Edge Functions

### Agent Server (Optional)
The Node.js agent server provides the admin operator chat:

```sh
# Set environment variables
export KAPWA_ADMIN_TOKEN=your-admin-token
export KAPWA_SETTINGS_ENCRYPTION_KEY=your-base64-key
export VITE_SUPABASE_URL=your-supabase-url
export SUPABASE_SERVICE_ROLE_KEY=your-service-key
export INTERNAL_FN_SECRET=your-internal-secret

# Run
node server/index.js
```

## Environment Variables

See `.env.example` for the full list. Key variables:

| Variable | Purpose |
|----------|---------|
| `VITE_SUPABASE_URL` | Supabase project URL |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | Supabase anon key |
| `VITE_AGENT_RUNTIME_URL` | Local agent runtime, including `/api` |
| `KAPWA_ADMIN_TOKEN` | Admin token for the local runtime |
| `KAPWA_SETTINGS_ENCRYPTION_KEY` | Encrypts the stored OpenRouter key |
| `SUPABASE_SERVICE_ROLE_KEY` | Server-side operator access (never in the browser) |
| `INTERNAL_FN_SECRET` | Server-to-server edge function calls |
| `OPENROUTER_API_KEY` | Optional AI fallback when none is saved in Admin |
| `TELEGRAM_BOT_TOKEN` | Staff notifications |

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## License

MIT License - see [LICENSE](LICENSE) for details.

## Acknowledgments

Built with love for the Philippine hospitality industry.
