-- Vitalia private health data foundation
-- Apply in Supabase SQL Editor. This migration creates private, user-scoped tables.
create extension if not exists pgcrypto;

create table if not exists public.health_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null unique references auth.users(id) on delete cascade,
  display_name text not null default 'Abba',
  timezone text not null default 'Asia/Kolkata',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.health_profile_access (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.health_profiles(id) on delete cascade,
  invited_email text not null,
  member_user_id uuid references auth.users(id) on delete set null,
  access_role text not null default 'viewer' check (access_role in ('viewer','editor')),
  status text not null default 'pending' check (status in ('pending','accepted','revoked')),
  invited_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  unique(profile_id, invited_email)
);

create table if not exists public.health_records (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.health_profiles(id) on delete cascade,
  record_type text not null check (record_type in (
    'glucose','blood_pressure','weight','meal','exercise','symptom','note','lab_result','device_metric'
  )),
  recorded_at timestamptz not null,
  source text not null default 'manual',
  client_record_id uuid,
  payload jsonb not null default '{}'::jsonb,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(profile_id, client_record_id)
);

create index if not exists health_records_profile_recorded_idx
  on public.health_records(profile_id, recorded_at desc);
create index if not exists health_records_type_recorded_idx
  on public.health_records(profile_id, record_type, recorded_at desc);
create index if not exists health_profile_access_member_idx
  on public.health_profile_access(member_user_id, status);

create or replace function public.can_access_health_profile(target_profile_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.health_profiles p
    where p.id = target_profile_id and p.owner_user_id = auth.uid()
  ) or exists (
    select 1 from public.health_profile_access a
    where a.profile_id = target_profile_id
      and a.member_user_id = auth.uid()
      and a.status = 'accepted'
  );
$$;

create or replace function public.can_edit_health_profile(target_profile_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.health_profiles p
    where p.id = target_profile_id and p.owner_user_id = auth.uid()
  ) or exists (
    select 1 from public.health_profile_access a
    where a.profile_id = target_profile_id
      and a.member_user_id = auth.uid()
      and a.status = 'accepted'
      and a.access_role = 'editor'
  );
$$;

alter table public.health_profiles enable row level security;
alter table public.health_profile_access enable row level security;
alter table public.health_records enable row level security;

drop policy if exists "profile owner and accepted members can read" on public.health_profiles;
create policy "profile owner and accepted members can read"
on public.health_profiles for select to authenticated
using (owner_user_id = auth.uid() or public.can_access_health_profile(id));

drop policy if exists "users create own profile" on public.health_profiles;
create policy "users create own profile"
on public.health_profiles for insert to authenticated
with check (owner_user_id = auth.uid());

drop policy if exists "only owner updates profile" on public.health_profiles;
create policy "only owner updates profile"
on public.health_profiles for update to authenticated
using (owner_user_id = auth.uid())
with check (owner_user_id = auth.uid());

drop policy if exists "owner manages invitations" on public.health_profile_access;
create policy "owner manages invitations"
on public.health_profile_access for all to authenticated
using (exists (
  select 1 from public.health_profiles p
  where p.id = profile_id and p.owner_user_id = auth.uid()
))
with check (exists (
  select 1 from public.health_profiles p
  where p.id = profile_id and p.owner_user_id = auth.uid()
));

drop policy if exists "invited email can read own invitation" on public.health_profile_access;
create policy "invited email can read own invitation"
on public.health_profile_access for select to authenticated
using (lower(invited_email) = lower(coalesce(auth.jwt() ->> 'email','')));

drop policy if exists "accepted members can read health records" on public.health_records;
create policy "accepted members can read health records"
on public.health_records for select to authenticated
using (public.can_access_health_profile(profile_id));

drop policy if exists "owner and editors can add health records" on public.health_records;
create policy "owner and editors can add health records"
on public.health_records for insert to authenticated
with check (public.can_edit_health_profile(profile_id) and created_by = auth.uid());

drop policy if exists "owner and editors can update health records" on public.health_records;
create policy "owner and editors can update health records"
on public.health_records for update to authenticated
using (public.can_edit_health_profile(profile_id))
with check (public.can_edit_health_profile(profile_id));

drop policy if exists "owner and editors can delete health records" on public.health_records;
create policy "owner and editors can delete health records"
on public.health_records for delete to authenticated
using (public.can_edit_health_profile(profile_id));

-- Invitee accepts their own invitation. The invited email must match the
-- authenticated account; the invite owner cannot be impersonated.
create or replace function public.accept_health_profile_invite(invite_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  invite public.health_profile_access;
begin
  select * into invite
  from public.health_profile_access
  where id = invite_id
    and lower(invited_email) = lower(coalesce(auth.jwt() ->> 'email',''))
    and status = 'pending'
  for update;

  if not found then
    return false;
  end if;

  update public.health_profile_access
  set member_user_id = auth.uid(), status = 'accepted', accepted_at = now()
  where id = invite_id;

  return true;
end;
$$;

revoke all on function public.accept_health_profile_invite(uuid) from public;
grant execute on function public.accept_health_profile_invite(uuid) to authenticated;

grant select, insert, update on public.health_profiles to authenticated;
grant select, insert, update, delete on public.health_profile_access to authenticated;
grant select, insert, update, delete on public.health_records to authenticated;
