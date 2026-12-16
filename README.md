# FMCG Distribution Management System (Bolt-ready)

A multi-company FMCG distribution operations application built with React, TypeScript, Vite and Supabase. Designed to be opened directly in Bolt.new and extended through its AI coding workflow.

## Confirmed scope

- Multi-company platform with a Global Super Admin.
- Company Sub-admins and Salesmen, plus configurable company roles/user types.
- User groups and feature/action-level permission grants and denials.
- Company, branch, territory, route, beat, outlet and salesman mapping.
- Outlet geography, ordered outlet-to-beat mapping, weekly PJP and actual visit logs.
- Product/SKU and customer masters, MRP, customer/product price lists and discount schemes.
- Salesman order booking, Sub-admin approval and stock reservation.
- GST invoice posting with invoice numbering, CGST/SGST/IGST calculation and customer receivable.
- Simple SKU-level inventory, dispatch, delivery confirmation, returns and stock adjustments.
- Payment collection submission, verification, allocation, customer ledger and credit checks.
- Credit/debit note drafts and controlled posting to the customer ledger.
- Frozen Planet XLSB workbook staging importer; staged data is not silently promoted into live masters.
- Global Super Admin Database Manager for multiple providers, encrypted backup archives, connection testing and guarded same-engine migrations.

## Technology

- React 18 + TypeScript + Vite
- Supabase Auth + PostgreSQL + Row Level Security
- Supabase SQL migrations and Edge Functions
- Leaflet/OpenStreetMap outlet map
- PapaParse / SheetJS for CSV and XLSB/XLSX staging

## Start in Bolt.new

1. Import this repository/ZIP into Bolt.new.
2. Keep the React + Vite + TypeScript structure; do not convert it to Next.js unless there is a concrete platform requirement.
3. Connect a Supabase project through Bolt's Supabase integration (or use Bolt Cloud database only if it exposes the Supabase URL and public/anon key expected by `src/lib/supabase.ts`). Do not create a second database if Bolt has already provisioned and connected one.
4. Apply the SQL in `supabase/bolt_bootstrap.sql`, or apply the ordered files in `supabase/migrations/` exactly once.
5. Configure the two public frontend variables using `.env.example` as the template:
   - `VITE_SUPABASE_URL`
   - `VITE_SUPABASE_ANON_KEY` (a Supabase publishable/anon key; never a service-role key)
6. Deploy Edge Functions `bootstrap-global-admin` and `invite-user` and set their secrets as described in `docs/SETUP.md`.
7. Deploy `services/database-gateway` for Database Manager operations and set `VITE_DATABASE_GATEWAY_URL`; follow `docs/DATABASE_MANAGER.md`.
8. Run `npm install`, `npm run check`, and `npm run build` in Bolt's terminal. Ask Bolt to fix compile/runtime errors without relaxing RLS or removing business validations.
9. Create the first Global Super Admin using the one-time bootstrap flow, then remove `BOOTSTRAP_ADMIN_SECRET`.
10. Create the first company, verify its GSTIN/state/address, create invoice series, add opening stock and opening customer balances, then invite company users.

## Local development

```bash
npm install
cp .env.example .env.local
npm run dev
```

Open `http://localhost:5173`.

Without Supabase environment variables, the app still provides a clearly labelled local demo workspace. Demo records are local illustrative data and are not inserted into the database.

## Database bootstrap

The source of truth is `supabase/migrations/`. The combined `supabase/bolt_bootstrap.sql` is generated from the same ordered migrations for environments where the SQL editor is easier to use than the Supabase CLI.

For a linked Supabase project:

```bash
npx supabase login
npx supabase link --project-ref YOUR_PROJECT_REF
npx supabase db push --remote
npx supabase functions deploy bootstrap-global-admin
npx supabase functions deploy invite-user
```

Set `APP_ORIGIN` and `BOOTSTRAP_ADMIN_SECRET` using Supabase Edge Function secrets. Supabase supplies the project URL, anon key and service-role key to Edge Functions; never copy the service-role key into frontend environment variables.

## Database Manager

The Global Super Admin can register Supabase, Neon, PostgreSQL and MySQL connections. The separate Node gateway stores encrypted credentials and runs native backup/migration jobs. A successful data copy does not itself switch the DMS runtime from Supabase to Neon or MySQL; Auth, PostgREST/API, Storage objects, Edge Functions and engine-specific behavior require separate migration and testing. See [Database Manager guide](docs/DATABASE_MANAGER.md).

## Important production boundary

This is a Bolt-ready application foundation/MVP, not a tax-certified or production-audited ERP. Before live billing, validate GST treatment/place of supply, free-goods valuation, invoice formats/series, credit/debit note tax logic, payment/bank reconciliation, opening balances and legal company details with the business's accountant. Run the security and acceptance checklist in `docs/PRODUCTION_CHECKLIST.md`.
