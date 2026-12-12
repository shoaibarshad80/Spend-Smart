-- ============================================================
-- SpendSmart × Supabase — SECURE PER-USER SCHEMA (v2)
--
-- Run this ONCE in the Supabase SQL Editor for your project:
--   Dashboard → SQL Editor → New query → paste ALL → Run.
--
-- What you get
--   8 tables: profiles · expenses · budgets · goals · income_entries
--             · ledger_entries · notifications · user_settings · user_settings
--   plus the `avatars` storage bucket for profile pictures.
--
--   Every table carries a user_id column that is filled automatically
--   with the signed-in user's id (auth.uid()), and Row Level Security
--   policies so each account can only ever read and write ITS OWN rows.
--   There is no demo/anon access any more: while nobody is signed in,
--   the tables are invisible even to someone holding the publishable
--   key. Data is created only by signed-in users (email + password, or
--   Continue with Google).
--
-- Notes
--   • This schema is fresh-project safe and re-runnable: tables use
--     IF NOT EXISTS and policies are dropped before they are created.
--   • If you previously ran the OLD demo schema (anon read/write),
--     delete those tables first — the new shape adds user_id.
--   • The app seeds nothing by itself: while a table is empty the app
--     keeps its local state; every add/edit/delete in the app is
--     mirrored to Supabase from then on, scoped to the signed-in user.
-- ============================================================

-- ---------- profiles (one row per user, id = 'profile') ----------
create table if not exists public.profiles (
  id text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  full_name text not null default '',
  email text not null default '',
  phone text not null default '',
  member_tier text not null default 'Smart Saver',
  join_date text not null default '',
  monthly_income numeric not null default 0,
  occupation text not null default '',
  streak_days int not null default 0,
  health_score int not null default 0,
  biometrics_enabled boolean not null default false,
  app_lock_enabled boolean not null default false,
  avatar_url text not null default '',
  updated_at timestamptz not null default now(),
  primary key (id, user_id)
);

-- ---------- expenses ----------
create table if not exists public.expenses (
  id text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null,
  amount numeric not null,
  category_id text not null,
  date timestamptz not null,
  note text,
  created_at timestamptz not null default now(),
  primary key (id, user_id)
);

-- ---------- budgets (one row per user, id = 1) ----------
create table if not exists public.budgets (
  id int not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  monthly_limit numeric not null default 0,
  primary key (id, user_id)
);

-- ---------- goals (icon_codepoint = IconData codepoint) ----------
create table if not exists public.goals (
  id text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  icon_codepoint bigint not null default 0,
  target_amount numeric not null default 0,
  saved_amount numeric not null default 0,
  monthly_saving numeric not null default 0,
  target_date timestamptz not null,
  created_at timestamptz not null default now(),
  primary key (id, user_id)
);

-- ---------- income_entries (job salary + one-off earnings) ----------
create table if not exists public.income_entries (
  id text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  source text not null,
  amount numeric not null,
  date timestamptz not null,
  type text not null default 'other' check (type in ('job', 'other')),
  created_at timestamptz not null default now(),
  primary key (id, user_id)
);

-- ---------- ledger_entries (Lend & Borrow) ----------
create table if not exists public.ledger_entries (
  id text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  person text not null,
  amount numeric not null,
  note text not null default '',
  date timestamptz not null,
  direction text not null check (direction in ('given', 'taken')),
  settled boolean not null default false,
  settled_date timestamptz,
  created_at timestamptz not null default now(),
  primary key (id, user_id)
);

-- ---------- notifications ----------
create table if not exists public.notifications (
  id text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  type text not null,
  title text not null,
  body text not null default '',
  time_ago text not null default '',
  icon_codepoint bigint not null default 0,
  color_value bigint not null default 4282339879,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (id, user_id)
);

-- ---------- user_settings (per-user key/value preferences) ----------
-- Account-level settings: theme, currency, language, notification
-- toggles, savings plan, auto-budget switch, setup-done flag and the
-- app-lock PIN hash. One row per setting; `value` is JSON so each key
-- can store what it needs (bool, number or string).
create table if not exists public.user_settings (
  key text not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  value jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (key, user_id)
);

-- ---------- indexes (every query is per-user) ----------
create index if not exists expenses_user_date_idx        on public.expenses        (user_id, date desc);
create index if not exists goals_user_created_idx        on public.goals           (user_id, created_at);
create index if not exists income_user_date_idx          on public.income_entries  (user_id, date desc);
create index if not exists ledger_user_date_idx          on public.ledger_entries  (user_id, date desc);
create index if not exists notifications_user_created_idx on public.notifications  (user_id, created_at desc);

-- ============================================================
-- Row Level Security — REAL MODE (per-user, no anon access)
-- ------------------------------------------------------------
-- user_id is defaulted server-side from the JWT, and every policy
-- pins the row to auth.uid(). Two users of the app can never see or
-- modify each other's records, and an anonymous request holding only
-- the publishable key sees nothing at all.
-- ============================================================
alter table public.profiles        enable row level security;
alter table public.expenses        enable row level security;
alter table public.budgets         enable row level security;
alter table public.goals           enable row level security;
alter table public.income_entries  enable row level security;
alter table public.ledger_entries  enable row level security;
alter table public.notifications   enable row level security;
alter table public.user_settings   enable row level security;

drop policy if exists "own profiles rows"        on public.profiles;
drop policy if exists "own expenses rows"        on public.expenses;
drop policy if exists "own budgets rows"         on public.budgets;
drop policy if exists "own goals rows"           on public.goals;
drop policy if exists "own income_entries rows"  on public.income_entries;
drop policy if exists "own ledger_entries rows"  on public.ledger_entries;
drop policy if exists "own notifications rows"   on public.notifications;
drop policy if exists "own user_settings rows"   on public.user_settings;

create policy "own profiles rows" on public.profiles
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own expenses rows" on public.expenses
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own budgets rows" on public.budgets
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own goals rows" on public.goals
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own income_entries rows" on public.income_entries
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own ledger_entries rows" on public.ledger_entries
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own notifications rows" on public.notifications
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own user_settings rows" on public.user_settings
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ============================================================
-- Realtime — live multi-device sync (matches the app's channels)
-- ============================================================
do $$ begin alter publication supabase_realtime add table public.profiles;       exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.expenses;       exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.budgets;        exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.goals;          exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.income_entries; exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.ledger_entries; exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.notifications;  exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.user_settings;  exception when duplicate_object then null; end $$;

-- ============================================================
-- Storage — profile pictures (avatars bucket)
-- Public read (anyone with the URL can view a small square photo),
-- writes locked to the owner by user id folder.
-- Run once; re-running is safe (drops + recreates the policies).
-- ============================================================
insert into storage.buckets (id, name, public)
  values ('avatars', 'avatars', true)
  on conflict (id) do update set public = true;

drop policy if exists "avatar owner write" on storage.objects;
drop policy if exists "avatar owner update" on storage.objects;
drop policy if exists "avatar public read" on storage.objects;
create policy "avatar owner write" on storage.objects
  for insert to authenticated with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatar owner update" on storage.objects
  for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatar public read" on storage.objects
  for select using (bucket_id = 'avatars');

-- ============================================================
-- CHECKLIST — Continue with Google
-- ------------------------------------------------------------
-- A. Google Cloud Console (console.cloud.google.com):
--    1. Create (or select) a project → APIs & Services → OAuth
--       consent screen → External → app name + support email.
--    2. Credentials → Create credentials → OAuth client ID →
--       "Web application". Authorized redirect URI:
--         https://uskiinirktgnwpjwsxnd.supabase.co/auth/v1/callback
--    3. Copy the Client ID and the Client Secret.
-- B. Supabase Dashboard → Authentication → Sign In / Providers →
--    Google → Enable → paste Client ID + Secret → Save.
-- B2. Recommended: Authentication → Sign In / Providers → Email →
--     turn OFF "Confirm email". The free plan's built-in email
--     service allows only a couple of messages per hour — with
--     confirmation ON, repeated sign-ups hit "email rate limit
--     exceeded". With it OFF, sign-up returns a session instantly.
-- C. Supabase → Authentication → URL Configuration:
--    • Site URL → https://shoaibarshad80.github.io/Spend-Smart/
--      (new projects default to http://localhost:3000 — leaving it
--      means Google sign-in ends on "localhost refused to connect")
--    • Redirect URLs → add BOTH of:
--         https://shoaibarshad80.github.io/Spend-Smart/**
--         io.supabase.spendsmart://login-callback
-- D. App side: nothing to configure — "Continue with Google" is
--    already wired in the login and register screens and reads the
--    URL + publishable key from --dart-define / Actions secrets.
--
-- Keeping the keys safe (this repo contains NO real keys):
--   • Locally: flutter run --dart-define=SUPABASE_URL=... \
--                --dart-define=SUPABASE_ANON_KEY=...
--     (the publishable key goes into SUPABASE_ANON_KEY — it is the
--     public client key, but the repo still does not hardcode it)
--   • CI: set SUPABASE_URL and SUPABASE_ANON_KEY as GitHub Actions
--     repo secrets — .github/workflows/deploy.yml passes them to the
--     build automatically.
-- ============================================================
