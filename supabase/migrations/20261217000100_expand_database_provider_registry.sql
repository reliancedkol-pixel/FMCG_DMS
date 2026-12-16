-- Expand provider registry. Native backup/migration capabilities remain enforced by the gateway adapter registry.
alter table public.platform_database_connections
  drop constraint if exists platform_database_connections_provider_check;
alter table public.platform_database_connections
  add constraint platform_database_connections_provider_check
  check (provider in ('supabase','neon','postgresql','mysql','mariadb','mongodb','sqlserver','oracle','redis'));
