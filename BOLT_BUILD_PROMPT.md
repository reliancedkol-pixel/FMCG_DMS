# Paste this into Bolt.new after importing the project

You are continuing an existing FMCG Distribution Management System codebase. Do not replace the product with a generic CRUD dashboard. First inspect the entire repository, README, `docs/`, and every SQL migration in `supabase/migrations/`.

## Required architecture

- Keep React + TypeScript + Vite.
- Use the connected Supabase project as the only authoritative database.
- Apply migrations in timestamp order. If Bolt provisioned its own compatible Supabase-backed project, use that connection instead of creating a second database.
- Configure `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` from the connected project. Only the public/anon/publishable key belongs in browser code.
- Keep `SUPABASE_SERVICE_ROLE_KEY` server-side in Supabase Edge Function secrets only.
- Preserve PostgreSQL RLS, security-definer RPC boundaries, organization isolation, route/beat/outlet scopes and immutable posted accounting records. Never fix an access problem by disabling RLS or allowing all users to read all rows.

## Business scope

The platform is multi-company. The initial business is Frozen Planet, but never hardcode it as the only company. The hierarchy is company → state/territory → route → beat → outlet. A customer account can link to multiple physical outlets. Salesman assignments and PJP/visit history must be effective-dated and retained when routes or beats change.

Roles are Global Super Admin, company Sub-admin and Salesman as the primary operating model. Company-specific user types, roles and groups are configurable. The Global Super Admin controls user privileges through role, group and individual grants/denials. Default access is deny. Server-side authorization must be enforced by RLS and RPCs; hiding navigation is not security.

## Features that must remain connected end-to-end

1. Companies, branches, GST registrations, financial years and invoice series.
2. Product/SKU, HSN, GST, MRP, purchase basic, unit, barcode and categories.
3. Customer accounts and multiple physical outlets with GSTIN, addresses, contacts, coordinates, credit limits and salesman mapping.
4. Price lists, regional rates, customer/product rates, effective dates and full rate history.
5. Customer/product/customer-product discount schemes, quantity slabs, free quantity, approval and override limits.
6. Territory, route, beat, beat-outlet mapping, visit sequence, salesman assignment, PJP, GPS check-in/out and visit outcome.
7. Salesman multi-SKU orders, database-calculated pricing, order approvals, reserved stock and order history.
8. GST invoice posting with supplier and place-of-supply state codes, CGST/SGST/IGST, rounding, invoice series, invoice line snapshots and printable invoice view.
9. SKU-level stock, opening balance, stock movements, reservation, dispatch deduction, delivery, shortage, returns and audit.
10. Payment receipt submission, verification, invoice allocation, unapplied amounts, customer ledger, credit limit and overdue tracking.
11. Credit/debit notes posted only by guarded RPCs, never direct editing of posted financial rows.
12. User invitations, user groups, role/user-type management, authorization matrix, effective data scopes, audit logs and company-scoped reports.
13. Workbook staging for `Frozen Planet GST FP Billing 2026 to 2027.xlsb`; the importer must preserve source sheet and row and must not automatically post ambiguous records.

## Work required in this Bolt session

- Install dependencies and run `npm run check` and `npm run build`.
- Resolve all TypeScript errors, missing imports, runtime errors and invalid Supabase table/column names.
- Review each screen against the actual SQL schema; every query and mutation must use existing columns or a new migration.
- Verify that the six ordered migrations and `supabase/bolt_bootstrap.sql` are consistent.
- Ensure the first Global Super Admin bootstrap works only once and can be disabled after setup.
- Add an admin-facing import batch detail/review screen with source sheet/row, validation status, errors and explicit approval before promoting master data. Do not auto-import historic invoice lines as new current invoices.
- Add company and customer/outlet selectors instead of requiring users to type UUIDs for normal workflows.
- Add an invoice printable view/PDF-ready layout using invoice and invoice-line snapshots; do not recompute historical prices from live masters.
- Add filters/date ranges and useful exports to route, beat, visit, order, billing, stock, delivery, collection and outstanding reports.
- Ensure Salesman screens show only assigned routes, beats, outlets, orders and delivery tasks.
- Ensure PJP visit completion links to the outlet/order/collection activity when available.
- Add tests for tenant isolation, role permissions, pricing priority, discount selection, GST split, stock reservation/posting, partial delivery, payment allocations, credit limits and permission revocation.

## Business and financial correctness

- Order submission is not a sale. Post an invoice to create receivables.
- Payment submission is not verified money. Only verified receipts reduce outstanding, and allocations must sum to no more than the verified receipt or invoice due.
- Never mutate or delete a posted invoice; use controlled cancellation/credit/debit note flows.
- Do not assume every supply is intra-state. GST depends on supplier registration and place of supply.
- Free-goods tax valuation is a business/accountant decision; keep this rule explicit and configurable until approved.
- The Frozen Planet workbook has conflicting registered address values across invoice and POS layouts, distinct transaction and customer-profile name fields, 8 product rows without SKU IDs and free rows with zero invoice references. Preserve these for manual review.
- The workbook has no verified opening stock register or payment register. Do not invent these values.

## Final response after build

Report exactly which checks passed, which failed, which migrations were applied, whether a Supabase project is connected, and whether hosting is deployed. Do not claim GitHub push, database creation, tax compliance or production readiness unless those steps actually succeeded.


## Database Manager integration
The source includes a Global Super Admin-only `Database Manager` page and a separate `services/database-gateway` Node service. Keep database passwords and service-role credentials server-side. Preserve the provider compatibility warnings and do not claim that a copied PostgreSQL/MySQL database automatically makes the React app run on that engine. Validate the frontend API contract against the gateway, apply migration `20261215000700_platform_database_manager.sql`, run connection/backup/migration tests on staging, and ensure the UI reports omitted managed Supabase Auth/Storage/Edge Function settings explicitly. Never expose the DB vault key or secret ciphertext to the browser.
