# Setup & Supabase activation

## 1. Bolt project

Import the project folder/repository into Bolt.new. Use the `BOLT_BUILD_PROMPT.md` prompt to have Bolt inspect, install, compile and improve the existing project. Bolt can work on the React/Vite frontend; Supabase must be connected before the live features run.

## 2. Database connection

Recommended: connect one Supabase project through Bolt's Supabase integration. If Bolt automatically provisions a Supabase-backed database for this project, use that database. Avoid creating duplicate projects.

Required browser environment:

```dotenv
VITE_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
VITE_SUPABASE_ANON_KEY=YOUR_PUBLIC_PUBLISHABLE_OR_ANON_KEY
```

The publishable/anon key is public by design and is safe for a browser only because database access is constrained by RLS. Never use the Supabase service-role key here.

## 3. Apply schema

Preferred CLI method:

```bash
npx supabase login
npx supabase link --project-ref YOUR_PROJECT_REF
npx supabase db push --remote
```

Supabase CLI migration deployment expects the project to be linked; `db push --remote` applies pending timestamped migrations. See the Supabase migration documentation: https://supabase.com/docs/guides/local-development/database-migrations

SQL editor alternative: paste `supabase/bolt_bootstrap.sql` into the connected project's SQL Editor and execute it once on a new, empty project. Do not run the combined bootstrap on top of a partially migrated or production database. For an existing database, use the CLI migration history or reconcile schema first.

## 4. Deploy Edge Functions

```bash
npx supabase functions deploy bootstrap-global-admin
npx supabase functions deploy invite-user
```

Set the following Edge Function secrets (not frontend variables):

- `APP_ORIGIN`: exact Bolt preview or deployed app origin, e.g. `https://your-app-name.bolt.host` (replace with the actual origin).
- `BOOTSTRAP_ADMIN_SECRET`: random one-time string, at least 24 characters.

Supabase provides `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` to deployed Edge Functions. The service-role key must remain server-side.

## 5. Initial Global Super Admin

1. Enable email/password auth in Supabase.
2. For first-time bootstrap only, configure email confirmation according to your chosen onboarding policy. The initial admin signup flow requires an authenticated session; if email confirmation is enabled and no session is returned, confirm the email and sign in before using the SQL/Edge Function bootstrap route.
3. Open the app's Create account screen and register the first administrator.
4. Enter `BOOTSTRAP_ADMIN_SECRET` in the optional one-time bootstrap field if a session is active. The Edge Function refuses to promote anyone if a Global Super Admin already exists.
5. Verify that the profile has `is_global_super_admin=true` and that the Companies module is visible.
6. Remove the bootstrap secret immediately:

```bash
npx supabase secrets unset BOOTSTRAP_ADMIN_SECRET
```

If email confirmation is enforced and the sign-up UI does not receive a session, an authenticated administrator bootstrap must be performed after confirmation. Do not promote arbitrary users through the public frontend or expose the service-role key.

## 6. First business onboarding

Create Frozen Planet only after confirming its legal registered address and GST registration details. The workbook has different addresses in Invoice and POS sheets; the form leaves address blank intentionally. Verify GSTIN `19GPNPS1850C1ZK`, PAN and state code against official business records before posting invoices.

Then:

1. Create branches/warehouses as needed.
2. Configure financial year and GST invoice series.
3. Import and validate product and customer masters.
4. Reconcile the 8 SKU rows without SKU IDs and ambiguous customer profiles.
5. Enter a separately verified SKU opening balance.
6. Enter and reconcile opening customer receivables.
7. Create Sub-admin and Salesman users.
8. Assign groups, role privileges, territories, routes, beats and outlet scopes.
9. Configure rates and discounts with effective dates and approval controls.
10. Run a test order → approval → invoice → delivery → receipt → ledger reconciliation before live use.

## 7. Database Manager deployment (Global Super Admin)

The Database Manager screen is visible only to the Global Super Admin. External database access is performed by a separate Node.js service; never connect to external database hosts from browser JavaScript and never put database passwords, `DB_VAULT_KEY` or a Supabase service-role key in Bolt frontend variables.

### Apply the new migration

The `20261215000700_platform_database_manager.sql` migration creates private connection, job and audit tables plus a private `platform-database-archives` Storage bucket. Apply it with `npx supabase db push --remote` (or execute the combined bootstrap only on a new blank project).

### Deploy the gateway

Deploy `services/database-gateway` as a Docker service on Railway, Render, a VPS or another trusted server environment. The container installs PostgreSQL and MySQL native client tools. Run one gateway worker instance (the current job queue is single-process). For Supabase `pg_dump` connections, use a direct connection when your network supports it; use the Supabase session pooler when the worker is IPv4-only. Set these server-side variables:

```dotenv
PORT=8787
SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVER_SIDE_SERVICE_ROLE_KEY
DB_VAULT_KEY=64_HEX_CHARACTERS_FROM_openssl_rand_hex_32
CORS_ORIGIN=https://YOUR_EXACT_BOLT_APP_ORIGIN
ARCHIVE_BUCKET=platform-database-archives
MAX_BACKUP_BYTES=536870912
```

Generate the vault key with `openssl rand -hex 32`. Store it in the hosting provider's secret manager and keep a separate encrypted recovery copy. **Losing this key makes saved database passwords and encrypted backup archives unrecoverable.** The current version does not implement automatic vault-key rotation.

Set the frontend variable in Bolt:

```dotenv
VITE_DATABASE_GATEWAY_URL=https://YOUR_DATABASE_GATEWAY_HOST
```

Rebuild/redeploy the Bolt frontend and verify the gateway health endpoint at `/health`. The gateway validates every API token against Supabase Auth and then checks `profiles.is_global_super_admin=true` and `is_active=true`. Only this role can manage connections or start database jobs.

### Supported operation matrix in this version

| Provider | Test/save connection | Native backup | Same-engine migration | Live DMS runtime cutover |
|---|---:|---:|---:|---:|
| Supabase | Yes | Yes (configured application schema) | To PostgreSQL-family target when Supabase Auth compatibility objects exist | Supabase remains the supported runtime |
| Neon | Yes | Yes (configured PostgreSQL schema) | PostgreSQL-family migration where required Auth compatibility exists | Not yet; requires Auth/API abstraction |
| PostgreSQL | Yes | Yes (configured PostgreSQL schema) | PostgreSQL-family migration where required Auth compatibility exists | Not yet; requires Auth/API abstraction |
| MySQL | Yes | Yes (native database dump) | MySQL-to-MySQL logical migration | Not yet; DMS schema is PostgreSQL-specific |

Cross-engine PostgreSQL ↔ MySQL migration is deliberately blocked. A future adapter must map data types, generated columns, constraints, indexes, triggers, routines, permissions and RLS semantics rather than merely replay incompatible SQL.

### Backup and migration scope

PostgreSQL backup uses `pg_dump` custom format for the selected schema; MySQL backup uses `mysqldump` with routines, triggers and events. Archives are encrypted with AES-256-GCM before upload to the private Storage bucket. The job panel stores status, progress and archive metadata; download links are short-lived.

When adding a destination connection, the administrator can opt into queueing the initial same-engine schema/data copy immediately after a successful connection test. This action must be explicitly selected and the target database name confirmed. The current native PostgreSQL copy is limited to the selected schema and requires matching source/destination schema names. Its DMS schema dependencies need `auth.users`, `auth.uid()` and the `authenticated` database role at the destination. Managed Supabase Auth user records, Storage file objects, Edge Functions, API keys, Auth provider settings, Realtime settings, Vault root keys and other project settings are not copied by this gateway. Supabase's own clone/restore guidance also requires separate project reconfiguration; review the official docs before any production move: https://supabase.com/docs/guides/platform/clone-project and https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore.

Always take a fresh target backup, test the restore in staging, compare row counts and financial totals, test RLS and login, and keep the old database available until cutover validation is signed off.

## 8. Local development

```bash
npm install
cp .env.example .env.local
npm run dev
```

Commands:

```bash
npm run check
npm run build
npm run preview
```

`npm run db:push` and `npm run functions:deploy` use the Supabase CLI and require an authenticated, linked project.
