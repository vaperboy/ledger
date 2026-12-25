-- A refresh token whose apple_tokens row goes away (the account was deleted while Apple could not be reached) is kept here
-- until the apple-revoke edge function has revoked it. No user id, and only the service role reads or writes it.
create table if not exists public.apple_revocations (
  refresh_token text primary key,
  tried_at timestamptz not null default now()
);
alter table public.apple_revocations enable row level security;
revoke all on public.apple_revocations from anon, authenticated;

create or replace function private.queue_apple_revocation() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.apple_revocations (refresh_token) values (old.refresh_token) on conflict do nothing;
  return old;
end $$;

drop trigger if exists apple_token_kept_for_revoke on public.apple_tokens;
create trigger apple_token_kept_for_revoke after delete on public.apple_tokens
  for each row execute function private.queue_apple_revocation();
