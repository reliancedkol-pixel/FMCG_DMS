# Feature inventory and implementation status

The repository contains a React/Vite application shell, database migrations, RLS policies, Supabase Edge Functions and the core business screens described below. This is a functional MVP/foundation; production integrations and UAT remain required.

| Area | Current implementation | Remaining production work |
|---|---|---|
| Authentication | Supabase Auth sign-in/sign-up, profile, first-admin Edge Function | Configure providers, email policy, MFA and account recovery |
| Multi-company | Organization table, memberships, company switcher, tenant RLS | Tenant-isolation penetration tests, legal entity settings verification |
| User types/roles/groups | Company bootstrap defaults, CRUD screens, group membership UI | User CRUD lifecycle and admin policy review |
| Privileges | Feature catalogue, role/group/user grants and denies, authorization audit | Test every sensitive action and ensure permission changes refresh UI state |
| Route-to-market | Territories, routes, beats, beat-outlet mapping and geography | Map UX refinement, route optimization and coverage dashboards |
| Salesman mapping | Effective-dated assignment RPC and data scopes | Reassignment/overlap UX and approval rules |
| PJP/visits | PJP headers/outlet sequence, GPS check-in/out and outcomes | PJP adherence, geofence thresholds, visit-order linkage |
| Products/customers | Company-scoped CRUD with GST/HSN/MRP and customer credit fields | Import validation, selector UX, legal master verification |
| Rates/discounts | Rate history tables, price lists, schemes/rules and order pricing RPC | More complex slab stacking, approval workflow and price simulation |
| Orders | Multi-SKU orders, DB price resolution, Sub-admin approval, reservations | Amendment UI, substitutions/backorders and detailed order printing |
| GST billing | Invoice-series RPC, tax snapshots, CGST/SGST/IGST, receivable posting | Tax-law review, invoice PDF/e-invoice integration, cancellation workflow |
| Inventory | SKU balances, movements, reservation, dispatch and adjustments | Purchase/GRN/vendor module, physical count workflow and reconciliation |
| Delivery | Salesman task, delivery lines, full/partial/failed confirmation and returns | Proof-of-delivery file storage, offline queue and delivery reconciliation reports |
| Collections | Salesman receipt submission, verification and invoice allocation RPC | Bank statement integration, cheque clearance, reversal and unapplied receipt UX |
| Accounts/credit | Customer ledger, opening balance, aging/credit fields, credit validation | Complete accounting control reports and payment allocation ageing |
| Credit/debit notes | Draft documents and guarded posting RPC | Statutory document formatting and tax validation |
| Imports | XLSB/XLSX/CSV staging, source sheet/row preservation, import batches | Validation dashboard and explicit master-data promotion process |
| Reports | KPI, status, sales, collection and stock summary pages | Date/route/beat/customer filters, reconciled financial statements |
| PWA | Manifest and shell service worker that excludes Supabase requests | Offline order queue, sync conflict management and device testing |
| Database Manager (Global Super Admin) | Multiple saved Supabase/Neon/PostgreSQL/MySQL connections; server-side connection test; encrypted credentials; PostgreSQL/MySQL native backups; PostgreSQL-family and MySQL-family same-engine migration jobs; audit/job history | Deploy the separate gateway; verify restore/cutover in staging; migrate managed Auth/Storage/Edge Functions/settings separately; cross-engine conversion and non-Supabase runtime adapter remain future work |

## Important boundaries

- The import screen stages historical records; it does not post 1,823 historical lines as current invoices.
- Purchase/vendor management and GST statutory filing/e-invoice integrations are not implemented in this MVP.
- Free-goods tax valuation and invoice place-of-supply rules need confirmation by the business accountant.
- Opening stock and opening receivables are not provided as verified registers in the source workbook.
- The app must be built, tested against a real Supabase project, and passed through UAT before business deployment.
- Database Manager requires the separate Node.js service in `services/database-gateway`; the browser never connects directly to external database hosts.
- Database Manager currently backs up the configured database schema (PostgreSQL) or database dump (MySQL) into encrypted private Supabase Storage. It does not copy Supabase Storage file objects or managed Auth users/configuration.
- Native PostgreSQL schema migration requires the destination to provide the DMS schema dependencies (`auth.users`, `auth.uid()` and the `authenticated` role). This is normally a Supabase destination; a Neon/PostgreSQL target needs a reviewed compatibility setup.
- The current frontend still uses Supabase Auth and PostgREST. A successful data copy to Neon or MySQL is not a live application cutover. Cross-engine PostgreSQL ↔ MySQL migration is blocked intentionally until type/constraint/trigger/RLS conversion is implemented.
