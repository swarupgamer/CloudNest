-- ═══════════════════════════════════════════════════════════
-- CLOUDNEST - Complete Supabase Database Schema
-- Run this in: Supabase Dashboard → SQL Editor → New Query
-- ═══════════════════════════════════════════════════════════

-- ── PROFILES ──────────────────────────────────────────────
create table if not exists profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  display_name  text,
  avatar_url    text,
  created_at    timestamptz default now()
);

-- ── STORAGE PROVIDERS ─────────────────────────────────────
create table if not exists storage_providers (
  id                    uuid primary key default gen_random_uuid(),
  provider_type         text not null check (provider_type in ('mega', 'google_drive')),
  label                 text not null,
  status                text not null default 'connected'
                          check (status in ('connected','disconnected','reauth_required','error')),
  mega_email            text,
  mega_password_enc     text,
  google_access_token   text,
  google_refresh_token  text,
  google_token_expiry   timestamptz,
  google_account_email  text unique,
  total_bytes           bigint not null default 21474836480, -- 20GB default
  used_bytes            bigint not null default 0,
  last_synced_at        timestamptz,
  added_by              uuid references profiles(id),
  created_at            timestamptz default now(),
  updated_at            timestamptz default now()
);

-- ── FOLDERS ───────────────────────────────────────────────
create table if not exists folders (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  parent_id   uuid references folders(id) on delete cascade,
  created_by  uuid references profiles(id),
  created_at  timestamptz default now()
);

-- ── FILES ─────────────────────────────────────────────────
create table if not exists files (
  id                   uuid primary key default gen_random_uuid(),
  name                 text not null,
  folder_id            uuid references folders(id) on delete set null,
  storage_provider_id  uuid references storage_providers(id) not null,
  object_key           text not null,
  size_bytes           bigint not null,
  mime_type            text not null,
  thumbnail_url        text,
  duration_seconds     int,
  uploaded_by          uuid references profiles(id),
  created_at           timestamptz default now(),
  deleted_at           timestamptz
);

-- ── ACTIVITY LOG ──────────────────────────────────────────
create table if not exists activity_log (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references profiles(id),
  action      text not null,  -- 'uploaded' | 'deleted' | 'restored' | 'created_folder'
  file_id     uuid references files(id) on delete set null,
  folder_id   uuid references folders(id) on delete set null,
  description text,
  created_at  timestamptz default now()
);

-- ── SESSIONS ──────────────────────────────────────────────
create table if not exists sessions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references profiles(id) on delete cascade,
  device_info text,
  last_active timestamptz default now(),
  created_at  timestamptz default now()
);

-- ── INDEXES ───────────────────────────────────────────────
create index if not exists idx_files_folder    on files(folder_id);
create index if not exists idx_files_provider  on files(storage_provider_id);
create index if not exists idx_files_deleted   on files(deleted_at);
create index if not exists idx_files_mime      on files(mime_type);
create index if not exists idx_files_name      on files using gin(to_tsvector('english', name));
create index if not exists idx_activity_user   on activity_log(user_id);
create index if not exists idx_folders_parent  on folders(parent_id);

-- ── ROW LEVEL SECURITY ────────────────────────────────────
-- All authenticated users have equal access (no admin roles)
alter table profiles          enable row level security;
alter table storage_providers enable row level security;
alter table folders           enable row level security;
alter table files             enable row level security;
alter table activity_log      enable row level security;
alter table sessions          enable row level security;

-- Profiles
create policy "Users can read all profiles"
  on profiles for select to authenticated using (true);
create policy "Users can update own profile"
  on profiles for update to authenticated using (auth.uid() = id);

-- Storage providers (all members see and manage all providers)
create policy "Members manage storage providers"
  on storage_providers for all to authenticated using (true) with check (true);

-- Folders
create policy "Members manage folders"
  on folders for all to authenticated using (true) with check (true);

-- Files
create policy "Members manage files"
  on files for all to authenticated using (true) with check (true);

-- Activity log
create policy "Members read activity"
  on activity_log for select to authenticated using (true);
create policy "Members write activity"
  on activity_log for insert to authenticated with check (true);

-- Sessions
create policy "Users manage own sessions"
  on sessions for all to authenticated using (auth.uid() = user_id);

-- ── AUTO-CREATE PROFILE ON SIGNUP ─────────────────────────
create or replace function handle_new_user()
returns trigger language plpgsql security definer as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, split_part(new.email, '@', 1));
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure handle_new_user();

-- ── STORAGE USAGE VIEW ────────────────────────────────────
create or replace view storage_usage_summary as
select
  sp.id,
  sp.label,
  sp.provider_type,
  sp.status,
  sp.total_bytes,
  coalesce(sum(f.size_bytes) filter (where f.deleted_at is null), 0) as used_bytes,
  count(f.id) filter (where f.deleted_at is null) as file_count,
  sp.mega_email,
  sp.google_account_email,
  sp.last_synced_at
from storage_providers sp
left join files f on f.storage_provider_id = sp.id
group by sp.id;

-- ── SEARCH FUNCTION ───────────────────────────────────────
create or replace function search_files(search_query text)
returns setof files language sql stable as $$
  select * from files
  where deleted_at is null
    and to_tsvector('english', name) @@ plainto_tsquery('english', search_query)
  order by created_at desc;
$$;

-- ── TRASH CLEANUP (run via Supabase pg_cron extension) ────
-- Enable pg_cron: Dashboard → Extensions → pg_cron
-- Then run:
-- select cron.schedule('trash-cleanup', '0 0 * * *',
--   $$delete from files where deleted_at < now() - interval '30 days'$$);
