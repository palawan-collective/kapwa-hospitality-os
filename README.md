# KAPWA Hospitality OS

An open-source, AI-powered resort management platform built for boutique properties in the Philippines.

**Live Demo:** https://kapwa-resort-webapp.vercel.app

## What is KAPWA?

KAPWA is a full-stack resort operations system with:

- **AI Resort Operator** - Autonomous agent that monitors operations, detects issues, and proposes actions
- **TALA Guest Concierge** - AI chatbot for guest requests (text + voice)
- **Reception & Reservations** - Calendar view, booking management (OTA/channel-manager sync via webhooks is on the roadmap — see Admin → Resort Ops → Channels)
- **Housekeeping & Maintenance** - Task boards, inspection checklists, performance tracking
- **F&B Operations** - Menu management, order taking, kitchen display, cashier
- **Staff Management** - Scheduling, timesheets, payroll, role-based access
- **Guest Portal** - Self-service portal for guests to check bills, make requests, order food
- **Financial Reporting** - P&L reports, expense tracking, accounting export

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Frontend | Vite + React 18 + TypeScript |
| UI | shadcn/ui + Tailwind CSS |
| State | Zustand + TanStack React Query |
| Backend | Supabase (PostgreSQL + Edge Functions) |
| AI/LLM | OpenRouter (multi-provider) |
| Voice | Python + LiveKit |
| Hosting | Vercel (frontend) + Supabase Cloud (backend) |

## Quick Start

```sh
# Clone
git clone https://github.com/sanvicpalawan/kapwa-hospitality-os.git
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
kapwa-resort-webapp/
├── src/                    # React frontend
│   ├── pages/              # Route pages (25)
│   ├── components/         # UI components by domain
│   │   ├── admin/          # Admin dashboard components
│   │   ├── reception/      # Reception & calendar
│   │   ├── rooms/          # Room management & billing
│   │   ├── service/        # F&B, cashier, tours
│   │   ├── employee/       # Employee portal
│   │   ├── guest/          # Guest portal & TALA chat
│   │   └── ui/             # shadcn/ui primitives
│   ├── hooks/              # Custom React hooks
│   └── lib/                # Business logic & utilities
├── server/                 # Node.js agent runtime
│   ├── index.js            # Express API server
│   ├── agent/              # Resort operator agent
│   └── lib/                # LLM model runtime
├── supabase/               # Supabase backend
│   ├── functions/          # 25 Edge Functions
│   └── migrations/         # 65 SQL migrations
├── voice-agent/            # Python voice AI (LiveKit)
└── docs/                   # Architecture documentation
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
