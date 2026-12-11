-- WHOOP data cache. Only service_role may read/write raw wearable records.
create table if not exists public.whoop_data (
  data_type text not null,
  record_id text not null,
  started_at timestamptz,
  payload jsonb not null,
  fetched_at timestamptz not null default now(),
  primary key (data_type, record_id)
);

alter table public.whoop_data enable row level security;
revoke all on public.whoop_data from anon, authenticated;
grant all privileges on table public.whoop_data to service_role;

alter table public.whoop_connections
  add column if not exists last_synced_at timestamptz;
