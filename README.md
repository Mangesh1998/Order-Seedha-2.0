# Order Seedha 2.0 (ऑर्डर सीधा)

> **Merchant-First Digital Grocery Ordering and Kirana Operations Platform**  
> Designed for traditional Indian neighborhood kirana stores, piloted across 40 shops in Nagpur.

---

## 1. Project Overview

Order Seedha 2.0 bridges the operational divide between traditional neighborhood kirana stores and digital customer ordering. 

### The Real Problem Identified in the Nagpur Pilot:
During a 6-week pilot across 40 Nagpur kiranas, order volume collapsed from 1,240 to 410 orders, with individual shops like **Shree Ganesh Kirana (Dharampeth)** plummeting from 61 to 9 orders per week. The case study interview with Ramesh-ji revealed:
- **38% of orders auto-cancelled** because shopkeepers missed quiet, English text notifications while serving in-store walk-in customers.
- Managing 1,800 SKUs manually created out-of-stock friction, leading to cancellations and customer disappointment.
- Kirana inventory comprises both **packaged items** (piece/pack) and **loose commodities** (dal, rice, sugar sold in kg/g), which standard e-commerce carts fail to model accurately.

### The Solution:
- **High-Urgency Audio Alerts:** In-app audio chimes and native Web Speech Hindi voice alerts (*"नया ऑर्डर आया है! कृपया पंद्रह मिनट में स्वीकार करें।"*).
- **1-Tap Order Management:** Instant Accept or Reject with mandatory rejection reason capture.
- **15-Minute Expiry Engine:** Automated, server-side cancellation of unaccepted orders to prevent prolonged customer uncertainty.
- **Dual-Unit Stock Engine:** Accurate metric conversions for weight-based loose goods alongside piece-based packaged goods.
- **Concurrency-Safe Stock Reservations:** Stock reserved upon acceptance, released on cancellation, and finalized upon completion or walk-in POS counter billing.

---

## 2. Technology Stack

- **Full-Stack Framework:** [Next.js 14+ (App Router)](https://nextjs.org/)
- **UI Library:** [React 18](https://react.dev/)
- **Programming Language:** [TypeScript 5](https://www.typescriptlang.org/)
- **Styling & Design System:** [Tailwind CSS 3](https://tailwindcss.com/)
- **Icons:** [Lucide React](https://lucide.dev/)
- **Backend Database:** [Supabase](https://supabase.com/) (Cloud-hosted PostgreSQL with Row Level Security)
- **Authentication:** [Supabase Auth](https://supabase.com/docs/guides/auth)
- **Realtime Updates:** [Supabase Realtime](https://supabase.com/docs/guides/realtime) (PostgreSQL CDC WebSockets)
- **Version Control:** [GitHub](https://github.com/Mangesh1998)
- **Hosting & CI/CD:** [Vercel](https://vercel.com/)

---

## 3. Directory Structure

```
TCC_Project/
├── .env.example                     # Environment template
├── .env.local                       # Local environment secrets (gitignored)
├── next.config.mjs                  # Next.js runtime configuration
├── package.json                     # Project dependencies & scripts
├── postcss.config.mjs               # PostCSS & Tailwind integration
├── tailwind.config.ts               # Custom Kirana color palette & theme
├── tsconfig.json                    # Strict TypeScript compiler options
├── README.md                        # Documentation & setup guide
├── src/
│   ├── app/
│   │   ├── globals.css              # Global styles & design tokens
│   │   ├── layout.tsx               # Root application shell
│   │   └── page.tsx                 # Landing page & persona dashboard
│   ├── lib/
│   │   └── supabase/
│   │       ├── client.ts            # Client-side Supabase browser client
│   │       └── server.ts            # Server-side Supabase cookie client
│   └── types/
│       └── database.types.ts        # Typed schema definitions for PostgreSQL
└── (Reference PDFs)
    ├── PROJECT CASE STUDY.pdf
    └── Order_Seedha_2_0_Product_and_Technical_Blueprint.pdf
```

---

## 4. Getting Started

### Prerequisites:
- **Node.js**: v18.0.0 or later (Tested on Node.js v26 LTS)
- **Git**

### Installation:
```bash
# Clone the repository
git clone https://github.com/Mangesh1998/Order-Seedha-2.0.git
cd Order-Seedha-2.0

# Install dependencies
npm install

# Configure environment variables
cp .env.example .env.local

# Run development server
npm run dev
```

Open [http://localhost:3000](http://localhost:3000) with your browser.

---

## 5. Security & Environment Configuration

| Variable | Scope | Description |
| :--- | :--- | :--- |
| `NEXT_PUBLIC_SUPABASE_URL` | Client & Server | Hosted Supabase project URL |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Client & Server | Public anonymous API key (secured via RLS) |
| `SUPABASE_SERVICE_ROLE_KEY` | Server-Only | Privileged admin key for migrations & triggers |
| `DEMO_RESET_SECRET` | Server-Only | Secret key to authorize database reseed / resets |
| `NEXT_PUBLIC_APP_URL` | Client & Server | Canonical deployment URL |

---

## 6. Implementation Roadmap

- [x] **Phase 0:** Requirements Analysis, Case Study Alignment & Architecture Approval
- [x] **Phase 1:** Project Scaffolding, TypeScript/Tailwind Setup, Supabase Client Wiring & Git/Vercel Scaffolding
- [ ] **Phase 2:** Database Migrations, RLS Policies, Stored Procedures & Pilot Seed Data
- [ ] **Phase 3:** Supabase Auth, Role-Aware Routing & 1-Click Demo Switcher
- [ ] **Phase 4:** Merchant Order Terminal, Audio Alerts, 15-Minute Expiry Engine & Counter POS
- [ ] **Phase 5:** Dual-Unit Inventory Management & Stock Adjustment Ledgers
- [ ] **Phase 6:** Customer Storefront, Cart, Simulated Payments & Live Order Tracker
- [ ] **Phase 7:** Admin Governance Dashboard & Pilot KPI Analytics
- [ ] **Phase 8:** Concurrency Validation, Multi-Device QA & Live Deployment
