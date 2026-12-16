# Extensible Database Manager

The Global Super Admin can securely register and test connections to multiple database families. The gateway uses a server-side adapter registry; provider names are validated both by the API and database schema.

## Connection adapters

| Provider | Connection test | Native backup / migration |
|---|---|---|
| Supabase, Neon, PostgreSQL | Yes | PostgreSQL native tools; same-family migration |
| MySQL | Yes | MySQL native tools; MySQL-to-MySQL |
| MariaDB | Yes (MySQL protocol driver) | Not enabled yet |
| MongoDB | Yes (ping) | Not enabled yet |
| Microsoft SQL Server | Yes (SELECT @@VERSION) | Not enabled yet |
| Oracle Database | Yes (version query) | Not enabled yet |
| Redis | Yes (PING) | Not enabled yet |

This is an extensible registry, not a claim that all database engines have identical capabilities. New providers require a driver, secure connection test, provider-specific backup/restore runner, migration runner, schema changes, and integration tests before those operations are enabled.

## Security and deployment

All credentials continue to be encrypted at rest with AES-256-GCM using the existing `DB_VAULT_KEY`. The browser receives connection metadata only. Keep the gateway on HTTPS and use least-privilege database accounts. Provider-specific TLS settings and managed-service networking requirements still apply.

The gateway package now includes MongoDB, Microsoft SQL Server, Oracle Thin mode, and Redis drivers. Rebuild/redeploy the Render database-gateway service after pulling these commits. Oracle uses node-oracledb Thin mode by default; verify compatibility with your Oracle server version.

## Important limitations

- Connection testing does not migrate the live FMCG application.
- Native backup/migration is deliberately disabled for MariaDB, MongoDB, SQL Server, Oracle and Redis until their specific dump/restore and migration implementations are validated.
- Existing PostgreSQL migrations require the documented Supabase Auth compatibility objects and referenced Auth user IDs.
- PostgreSQL ↔ MySQL and all other cross-family migrations remain blocked.
- The in-memory job queue remains single-instance only.
