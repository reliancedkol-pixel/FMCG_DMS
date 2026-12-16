# Architecture

## Runtime

`Browser/PWA → React/Vite → Supabase Auth → RLS-protected PostgreSQL / guarded RPCs → Supabase Edge Functions`

The browser uses the publishable/anon key, which does not bypass RLS. Business mutations with inventory/financial side effects are handled by PostgreSQL RPC functions using transactions and permission checks. Edge Functions use the service-role key only server-side for one-time Global Admin bootstrap and email invitations.

## Tenant model

`organizations` is the tenant root. Business records contain `organization_id`; memberships establish company access. `has_org_permission()` resolves role, group and individual permissions. `has_data_scope()` and hierarchy-aware route/beat/outlet helpers constrain field users to effective territories, routes, beats and outlets.

Global Super Admin is a platform profile flag, not a company role. Company Sub-admin receives company scope; Salesman has no automatic company-wide scope and must be assigned effective route/beat scopes.

## Transaction lifecycle

- Order submission: validate customer/outlet, product, effective price, approved discount, credit and stock; store snapshots. Do not record a receivable.
- Approval: reserve available stock for paid and free quantities.
- Invoice posting: atomically allocate invoice number, create immutable invoice/line snapshots, deduct stock at dispatch, create stock movements, create customer receivable, mark order billed and create delivery task.
- Delivery confirmation: record delivered/returned quantities and adjust stock for returns.
- Payment: salesman submits receipt; finance verifies; receipt is posted to customer ledger and allocated to invoice(s).
- Credit/debit notes: draft then post through RPC; posted documents create ledger movements.

## Pricing and tax

Price selection order in the SQL function: customer-product rate, applicable approved price list/price-list item, then product base rate. Approved scheme/rule resolution applies a selected scheme to each order line. A manual override requires permission.

GST uses the supplier registration state code and the selected place-of-supply state code. Same state leads to CGST+SGST; different state leads to IGST. GST-inclusive and exclusive pricing modes are supported. This calculation structure must be checked against the actual transaction facts and applicable Indian GST rules before production use.

## Security invariants

- RLS is enabled on tenant business tables.
- Sensitive stock, order approval, invoice posting, delivery, payment verification and financial-note posting are guarded by server-side functions.
- Posted invoices and notes are not edited directly.
- User-specific `deny` overrides inherited grants.
- Frontend navigation is convenience only; backend RLS/RPC is the security boundary.
- Service-role key never appears in Vite environment variables, Git, or browser bundles.
