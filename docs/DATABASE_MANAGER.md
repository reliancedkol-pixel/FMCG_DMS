# Global Super Admin — Database Manager

## Purpose

The Database Manager centralizes multiple named database connections for the platform. The current control plane is the application's Supabase project; external connections are reached only by the trusted Node.js gateway in `services/database-gateway`.

## Included in this project

- Global Super Admin-only navigation and page.
- Extensible connection registry for Supabase, Neon, PostgreSQL, MySQL, MariaDB, MongoDB, Microsoft SQL Server, Oracle Database and Redis, including edit/reconfigure and disable actions.
- Optional initial same-engine schema/data copy can be queued as soon as a new target connection passes its connection test and is saved; the admin must select the source and explicitly enable it.
- Test-before-save and saved-connection test actions through provider-specific drivers.
- MariaDB, MongoDB, Microsoft SQL Server, Oracle Database and Redis currently have connection-test adapters only; native backup/migration is deliberately disabled until dedicated runners are validated.
- Password encryption at rest using AES-256-GCM in the gateway.
- Browser-safe connection metadata; password ciphertext is never returned by the API.
- Backup job queue and encrypted private archive storage.
- Job status, result, error and audit history.
- Native PostgreSQL schema backup/migration and MySQL database backup/migration within the same engine family.
- Exact target-database-name confirmation before destructive schema migration.

## Architecture

```text
Bolt React frontend
   │ Supabase user access token
   ▼
Database Gateway (Node.js / HTTPS)
   ├── validates Supabase Auth token
   ├── checks profiles.is_global_super_admin + is_active
   ├── encrypts/decrypts connection credentials (AES-256-GCM)
   ├── tests remote connections with pg / mysql2
   ├── runs pg_dump / pg_restore / mysqldump / mysql
   └── writes jobs and encrypted archives through Supabase service role
          │
          ├── platform_database_connections (private, RLS, service-role only)
          ├── platform_database_jobs (private job tracking)
          ├── platform_database_audit_events (platform audit log)
          └── platform-database-archives (private Storage bucket)
```

The browser never connects directly to a remote database and never receives a service-role key or a database password after save.

## Supported adapters

| Provider | Connection test | Backup / migration |
|---|---|---|
| Supabase, Neon, PostgreSQL | Yes | PostgreSQL native backup; same-family migration with DMS Auth prerequisites |
| MySQL | Yes | Native backup and MySQL-to-MySQL migration |
| MariaDB | Yes | Not enabled yet |
| MongoDB | Yes (ping) | Not enabled yet |
| Microsoft SQL Server | Yes (version query) | Not enabled yet |
| Oracle Database | Yes (version query) | Not enabled yet |
| Redis | Yes (PING) | Not enabled yet |

Cross-engine PostgreSQL ↔ MySQL migration is blocked. It would otherwise risk losing behavior in generated columns, numeric/date semantics, constraints, indexes, triggers, procedures, grants, and Row Level Security.

## What the current migration copies

For PostgreSQL it uses `pg_dump` custom format for the selected schema and `pg_restore` to the destination. Source and target schema names must match. The target must already expose `auth.users`, `auth.uid()` and the `authenticated` role because the current DMS schema contains Supabase-auth references. Before restoring, the gateway checks that every Auth user ID referenced by application foreign keys already exists on the target. Clone/migrate Auth users first; this job does not transfer Auth accounts or passwords. This prerequisite can be met natively by a Supabase project; non-Supabase PostgreSQL requires a separately reviewed compatibility layer.

For MySQL it uses `mysqldump` with transactional data and routine/trigger/event options and restores into another MySQL database.

**A data/schema copy is not the same as switching the running application.** This app currently calls Supabase Auth, PostgREST, RPC and Storage. Neon and vanilla PostgreSQL do not automatically provide those Supabase services, and MySQL does not implement the DMS PostgreSQL schema. A live move requires a backend data-access layer, an authentication replacement/bridge, and equivalent authorization semantics.

## Explicitly not migrated by the current gateway

- Supabase managed Auth users, hashed credentials, sessions and provider configuration.
- Supabase Storage file objects (the database backup contains metadata only, not the actual uploaded files).
- Supabase Edge Function source code, function secrets, schedules or deployment settings.
- API keys, project-level Auth/Realtime/network settings and external integrations.
- Supabase Vault root key and encrypted values that depend on it.
- Cross-engine PostgreSQL ↔ MySQL DDL/behavior translation.

Before a production move, use the official Supabase clone/restore guidance as well as this app's checklist. A Supabase project clone transfers more database components than this gateway's schema-only archive, but still requires manual project reconfiguration and does not transfer Storage objects as part of the database copy:

- https://supabase.com/docs/guides/platform/clone-project
- https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore
- https://supabase.com/docs/guides/platform/backups

## Security requirements

1. Deploy one gateway worker instance over HTTPS with exact CORS origins. The built-in queue is single-process and should not be horizontally scaled until a distributed job lock/queue is added.
2. The gateway must use a dedicated Supabase service-role key stored in server environment variables only.
3. Set `DB_VAULT_KEY` to 32 random bytes represented as 64 hex characters.
4. Store a recovery copy of `DB_VAULT_KEY` in a separate secure secret manager. The current version does not support key rotation; losing the key makes stored credentials and encrypted archives unreadable.
5. Use least-privilege DB accounts and SSL verification wherever the provider supports it.
6. Keep the archive bucket private. Downloads use 120-second signed URLs.
7. Back up the destination before a migration. The migration replaces matching objects in the target schema.
8. Run full restore, row-count, finance, inventory, authentication and RLS verification in staging before cutover.

## Deployment

Follow the Database Manager section in [SETUP.md](SETUP.md). Apply `20261215000700_platform_database_manager.sql`, deploy the Docker service, set its server-side environment variables, configure `VITE_DATABASE_GATEWAY_URL` in Bolt, and verify `/health` before opening the module.
