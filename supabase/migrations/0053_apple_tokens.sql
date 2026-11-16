-- Refresh tokens Apple gave at Sign in with Apple, kept so the account's Apple authorisation can be revoked when it is deleted.
-- Only the apple-revoke edge function (service role) reads or writes this table; no policy opens it to players.
create table if not exists public.apple_tokens (
  user_id uuid primary key references auth.users (id) on delete cascade,
  refresh_token text not null,
  created_at timestamptz not null default now()
);
alter table public.apple_tokens enable row level security;
revoke all on public.apple_tokens from anon, authenticated;
