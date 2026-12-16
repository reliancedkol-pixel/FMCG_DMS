-- Global Super Admin database connection registry, backup/migration jobs and audit trail.
-- Database passwords are encrypted by the trusted database-gateway service (AES-256-GCM).
-- Browser roles are deliberately denied direct access to these tables.

create table if not exists public.platform_database_connections (
  id uuid primary key default gen_random_uuid(),
  label text not null,
  provider text not null check (provider in ('supabase','neon','postgresql','mysql')),
  host text not null,
  port integer not null check (port between 1 and 65535),
  database_name text not null,
  schema_name text not null default 'public',
  username text not null,
  ssl_mode text not null default 'require' check (ssl_mode in ('require','verify-full','disable')),
  connection_role text not null default 'both' check (connection_role in ('source','target','both')),
  secret_ciphertext text not null,
  secret_key_version integer not null default 1,
  is_active boolean not null default true,
  last_test_at timestamptz,
  last_test_status text,
  last_test_message text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_platform_db_connections_provider
  on public.platform_database_connections(provider, is_active);

create table if not exists public.platform_database_jobs (
  id uuid primary key default gen_random_uuid(),
  job_type text not null check (job_type in ('backup','migration','restore')),
  status text not null default 'queued' check (status in ('queued','running','completed','failed','cancelled')),
  source_connection_id uuid references public.platform_database_connections(id) on delete set null,
  target_connection_id uuid references public.platform_database_connections(id) on delete set null,
  progress_percent integer not null default 0 check (progress_percent between 0 and 100),
  tables_processed integer not null default 0,
  rows_processed bigint not null default 0,
  archive_path text,
  archive_size_bytes bigint,
  result jsonb not null default '{}'::jsonb,
  error_message text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz not null default now()
);

create index if not exists idx_platform_db_jobs_recent
  on public.platform_database_jobs(created_at desc);
create index if not exists idx_platform_db_jobs_status
  on public.platform_database_jobs(status, created_at);

create table if not exists public.platform_database_audit_events (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users(id) on delete set null,
  connection_id uuid references public.platform_database_connections(id) on delete set null,
  job_id uuid references public.platform_database_jobs(id) on delete set null,
  event_type text not null,
  outcome text not null default 'success' check (outcome in ('success','failure','warning')),
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_platform_db_audit_recent
  on public.platform_database_audit_events(created_at desc);

alter table public.platform_database_connections enable row level security;
alter table public.platform_database_jobs enable row level security;
alter table public.platform_database_audit_events enable row level security;

-- No policies are created intentionally: anon/authenticated clients cannot read secrets,
-- mutate connections, or trigger backup jobs. The gateway uses the service-role key.
revoke all on public.platform_database_connections from anon, authenticated;
revoke all on public.platform_database_jobs from anon, authenticated;
revoke all on public.platform_database_audit_events from anon, authenticated;
grant all on public.platform_database_connections to service_role;
grant all on public.platform_database_jobs to service_role;
grant all on public.platform_database_audit_events to service_role;

-- Private bucket for encrypted logical database archives.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('platform-database-archives','platform-database-archives',false, null, array['application/octet-stream','application/gzip','application/x-pg-dump'])
on conflict (id) do update set public=false;

-- No storage.objects policy is granted to browser roles. The gateway uses service_role.
