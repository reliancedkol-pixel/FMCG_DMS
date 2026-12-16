# Production readiness checklist

## Identity and authorization
- [ ] Promote only the first Global Super Admin; remove bootstrap secret afterwards.
- [ ] Require strong password policy, verified email and recovery process.
- [ ] Consider MFA for Global Super Admin and finance users.
- [ ] Test role, group and user grants/denials, including explicit denial precedence.
- [ ] Test deactivated user/session revocation.
- [ ] Test company and route/beat/outlet isolation using separate accounts.

## Finance and GST
- [ ] Verify legal entity name, GSTIN, PAN, GST registrations and registered address.
- [ ] Confirm supplier registration, place of supply and tax mode for each invoice.
- [ ] Validate HSN/GST rate master against current applicable tax classification.
- [ ] Confirm free-goods valuation and tax treatment.
- [ ] Verify invoice series and historical invoice register; prohibit duplicate numbering.
- [ ] Reconcile invoice tax calculations with accountant-approved examples.
- [ ] Validate credit/debit notes, round-off, cancellation and statutory reporting.
- [ ] Reconcile opening customer balance and all payment/advance records.

## Inventory and operations
- [ ] Verify SKU list and resolve 8 missing SKU IDs.
- [ ] Enter audited opening SKU stock by branch/warehouse.
- [ ] Test stock reservation, invoice dispatch, returns and stock adjustments.
- [ ] Test full, partial and failed delivery; record returned/undelivered stock correctly.
- [ ] Validate route, beat, outlet and salesman mappings and effective dates.
- [ ] Test PJP, GPS permissions, offline behavior and duplicate visits.

## Database Manager and disaster recovery
- [ ] Deploy `services/database-gateway` as a private trusted service with exact CORS origin.
- [ ] Store `SUPABASE_SERVICE_ROLE_KEY` and `DB_VAULT_KEY` only in the gateway secret manager.
- [ ] Keep a separately encrypted recovery copy of `DB_VAULT_KEY`; losing it makes stored credentials and encrypted archives unreadable.
- [ ] Test saved Supabase, Neon/PostgreSQL and MySQL connections with least-privilege credentials.
- [ ] Configure backup retention, private archive bucket access and signed download URLs.
- [ ] Take a backup and run a restore test against a non-production destination.
- [ ] Confirm app data, Auth users, Storage files, Edge Functions, project settings and integrations are handled separately before any cutover.
- [ ] Block cross-engine migration until DDL, type, constraint, trigger, routine, RLS and authorization conversion has been tested.
- [ ] Compare source/target row counts, invoice totals, ledger totals, stock balances and login behavior before cutover.

## Technical and security
- [ ] Run `npm run check` and `npm run build` in Bolt.
- [ ] Apply migrations to a clean staging project and verify schema/function errors.
- [ ] Test RLS under Global Admin, Sub-admin, Salesman and read-only users.
- [ ] Confirm no service-role key is in frontend bundle, Git or logs.
- [ ] Configure exact Edge Function `APP_ORIGIN`.
- [ ] Test backups and restore procedure.
- [ ] Verify storage access policies for delivery/payment evidence.
- [ ] Perform UAT with real order-to-cash transactions before production.
