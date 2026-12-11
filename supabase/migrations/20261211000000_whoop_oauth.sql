-- Vitalia single-owner WHOOP OAuth storage.
-- Access is restricted to Edge Functions using the Supabase service-role key.
create table if not exists public.whoop_oauth_states (
  state_hash text primary key,
  created_at timestamptz not null default now()
);

create table if not exists public.whoop_connections (
  id integer primary key check (id = 1),
  whoop_user_id text,
  access_token text not null,
  refresh_token text,
  token_type text,
  scope text,
  expires_at timestamptz,
  connected_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.whoop_oauth_states enable row level security;
alter table public.whoop_connections enable row level security;

-- No anon/authenticated policies are intentionally created.
revoke all on public.whoop_oauth_states from anon, authenticated;
revoke all on public.whoop_connections from anon, authenticated;

create index if not exists whoop_oauth_states_created_at_idx
  on public.whoop_oauth_states (created_at);
