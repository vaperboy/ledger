create schema if not exists gate;
revoke all on schema gate from public;
grant usage on schema gate to anon, authenticated, service_role;

insert into private.store_flags (key, enabled) values ('gate_apple', true), ('gate_attest', true), ('gate_limits', true) on conflict (key) do nothing;

create table private.gate_rules (
  rpc text primary key,
  per_minute int not null check (per_minute > 0),
  per_day int not null check (per_day > 0),
  needs_apple boolean not null default true,
  needs_attest boolean not null default true
);

create table private.gate_counts (
  user_id uuid not null references auth.users (id) on delete cascade,
  rpc text not null,
  kind text not null check (kind in ('m', 'd')),
  bucket timestamptz not null,
  n int not null default 0,
  primary key (user_id, rpc, kind, bucket)
);
create index gate_counts_bucket on private.gate_counts (bucket);

create table private.apple_links (
  user_id uuid primary key references auth.users (id) on delete cascade,
  subject_hash text not null unique,
  linked_at timestamptz not null default now()
);

create table private.attest_keys (
  key_id text not null check (char_length(key_id) between 20 and 100),
  user_id uuid not null references auth.users (id) on delete cascade,
  public_key text not null,
  counter bigint not null default 0,
  environment text not null check (environment in ('production', 'development')),
  created_at timestamptz not null default now(),
  primary key (key_id, user_id)
);
create index attest_keys_user on private.attest_keys (user_id);

create table private.attest_challenges (
  challenge text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  purpose text not null check (purpose in ('register', 'assert')),
  expires_at timestamptz not null
);
create index attest_challenges_expiry on private.attest_challenges (expires_at);
create index attest_challenges_user on private.attest_challenges (user_id);

create table private.attest_sessions (
  user_id uuid primary key references auth.users (id) on delete cascade,
  key_id text not null,
  valid_until timestamptz not null
);

alter table private.gate_rules enable row level security;
alter table private.gate_counts enable row level security;
alter table private.apple_links enable row level security;
alter table private.attest_keys enable row level security;
alter table private.attest_challenges enable row level security;
alter table private.attest_sessions enable row level security;

create function private.gate_on(k text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select f.enabled from private.store_flags f where f.key = k), true);
$$;

create function private.apple_linked(uid uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare subject text; h text;
begin
  if exists (select 1 from private.apple_links where user_id = uid) then return true; end if;
  select coalesce(i.provider_id, i.identity_data ->> 'sub') into subject from auth.identities i where i.user_id = uid and i.provider = 'apple' limit 1;
  if subject is null then return false; end if;
  h := encode(extensions.digest('apple:' || subject, 'sha256'), 'hex');
  begin
    insert into private.apple_links (user_id, subject_hash) values (uid, h);
  exception when unique_violation then
    raise exception 'apple_taken' using errcode = 'P0001';
  end;
  return true;
end $$;

create function private.attested(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.attest_sessions s where s.user_id = uid and s.valid_until > now());
$$;

create function private.online_gate_check(uid uuid, action text) returns void language plpgsql security definer set search_path = '' as $$
declare r private.gate_rules; c int; skip boolean;
begin
  if uid is null then return; end if;
  skip := coalesce(current_setting('ledger.gated', true), '') = action;
  select * into r from private.gate_rules where rpc = action;
  if not found then
    r.rpc := action; r.per_minute := 2147483647; r.per_day := 2147483647; r.needs_apple := true; r.needs_attest := true;
  end if;
  if r.needs_apple and private.gate_on('gate_apple') and not private.apple_linked(uid) then raise exception 'apple_required' using errcode = 'P0001'; end if;
  if r.needs_attest and private.gate_on('gate_attest') and not private.attested(uid) then raise exception 'attest_required' using errcode = 'P0001'; end if;
  if skip or not private.gate_on('gate_limits') or r.per_minute = 2147483647 then return; end if;
  insert into private.gate_counts (user_id, rpc, kind, bucket, n) values (uid, action, 'm', date_trunc('minute', now()), 1)
    on conflict (user_id, rpc, kind, bucket) do update set n = private.gate_counts.n + 1 returning n into c;
  if c > r.per_minute then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into private.gate_counts (user_id, rpc, kind, bucket, n) values (uid, action, 'd', date_trunc('day', now()), 1)
    on conflict (user_id, rpc, kind, bucket) do update set n = private.gate_counts.n + 1 returning n into c;
  if c > r.per_day then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  if random() < 0.01 then delete from private.gate_counts where bucket < now() - interval '2 days'; end if;
end $$;

create function gate.online_gate() returns void language plpgsql security definer set search_path = '' as $$
declare path text := current_setting('request.path', true); name text; uid uuid;
begin
  if path is null or position('/rpc/' in path) = 0 then return; end if;
  name := rtrim(substr(path, length(substring(path from '^.*/rpc/')) + 1), '/');
  if not exists (select 1 from private.gate_rules r where r.rpc = name) then return; end if;
  uid := nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
  if uid is null then return; end if;
  perform private.online_gate_check(uid, name);
  perform set_config('ledger.gated', name, true);
end $$;
revoke all on function gate.online_gate() from public;
grant execute on function gate.online_gate() to anon, authenticated, service_role;
revoke all on function private.online_gate_check(uuid, text) from public;

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'authenticator') then
    execute 'alter role authenticator set pgrst.db_pre_request = ''gate.online_gate''';
    perform pg_notify('pgrst', 'reload config');
  end if;
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('run_once', 60, 3000, true, true),
  ('market_list', 20, 400, true, true), ('market_cancel', 30, 600, true, true), ('market_offer', 30, 600, true, true), ('market_respond', 30, 600, true, true),
  ('market_answer', 30, 600, true, true), ('market_withdraw', 30, 600, true, true), ('market_buy', 20, 400, true, true), ('quick_sell', 30, 600, true, true),
  ('player_market_create', 20, 400, true, true), ('player_market_buy', 20, 400, true, true), ('player_market_renew', 30, 600, true, true),
  ('player_market_withdraw', 30, 600, true, true), ('player_market_start_lease', 10, 200, true, true), ('player_market_pay_rent', 20, 600, true, true),
  ('player_market_lease_notice', 20, 400, true, true),
  ('make_company_offer', 20, 300, true, true), ('answer_company_offer', 20, 300, true, true), ('publish_company_listing', 10, 200, true, true),
  ('withdraw_company_listing', 10, 200, true, true), ('ack_company_deals', 20, 400, true, true),
  ('place_live_order', 30, 600, true, true), ('place_exchange_order', 30, 600, true, true), ('cancel_exchange_order', 30, 600, true, true),
  ('list_on_exchange', 10, 100, true, true), ('delist_from_exchange', 10, 100, true, true),
  ('place_bid', 30, 600, true, true), ('buy_now', 30, 600, true, true), ('list_auction', 10, 100, true, true), ('cancel_auction', 10, 100, true, true),
  ('list_artifact', 10, 100, true, true),
  ('list_startup', 5, 50, true, true), ('buy_startup_offer', 20, 300, true, true), ('invest_in_startup', 20, 300, true, true),
  ('offer_startup_shares', 10, 100, true, true), ('cancel_startup_offer', 10, 100, true, true),
  ('post_supply_want', 20, 400, true, true), ('send_supply_offer', 20, 400, true, true), ('answer_supply_want', 20, 400, true, true),
  ('withdraw_supply_want', 20, 400, true, true), ('sign_supply_contract', 20, 400, true, true), ('update_supply_contract', 20, 400, true, true),
  ('end_supply_contract', 20, 400, true, true), ('end_supply_as_supplier', 20, 400, true, true), ('end_desk_supply', 20, 400, true, true),
  ('save_supply_listing', 20, 400, true, true), ('set_supply_listing_paused', 20, 400, true, true), ('stop_supply_listing', 20, 400, true, true),
  ('set_supply_logo', 10, 100, true, true), ('sync_supply_offers', 30, 1000, true, true), ('complain_about_supplier', 10, 100, true, true),
  ('send_desk_request', 30, 600, true, true), ('deliver_desk_request', 30, 600, true, true), ('accept_desk_counter', 30, 600, true, true),
  ('set_desk_price', 30, 600, true, true), ('remove_desk_price', 30, 600, true, true), ('ack_desk_inbox', 30, 600, true, true),
  ('reserve_settlements', 30, 600, true, true), ('claim_settlements', 30, 600, true, true), ('confirm_money_claims', 30, 600, true, true),
  ('ack_settlements', 30, 600, true, true),
  ('sync_player_account', 20, 2000, true, true), ('publish_leaderboard', 6, 1000, true, true), ('share_progress', 10, 1000, true, true),
  ('submit_race_score', 10, 1000, true, true), ('submit_goal_units', 10, 1000, true, true),
  ('report_company_cash', 30, 2000, true, true), ('report_exchange_value', 30, 2000, true, true), ('report_venture_value', 30, 2000, true, true),
  ('report_startup_progress', 30, 2000, true, true), ('report_startup_closed', 10, 200, true, true), ('report_supply_week', 30, 2000, true, true),
  ('report_desk_cash', 30, 2000, true, true), ('report_association_standing', 30, 2000, true, true), ('supplier_company_closed', 10, 200, true, true),
  ('send_friend_request', 10, 100, true, true), ('accept_friend_request', 30, 400, true, true), ('send_friend_gift', 20, 200, true, true),
  ('accept_friend_gifts', 20, 400, true, true), ('claim_friend_goal', 10, 200, true, true), ('send_chat', 20, 1000, true, true),
  ('update_my_profile', 10, 200, true, true), ('claim_username', 5, 20, true, true),
  ('create_player_group', 5, 20, true, true), ('apply_to_group', 10, 100, true, true), ('decide_group_application', 20, 400, true, true),
  ('update_group_rules', 10, 200, true, true), ('join_club', 10, 100, true, true), ('leave_club', 10, 100, true, true),
  ('create_venture', 5, 20, true, true), ('invite_venture_partner', 10, 100, true, true), ('cast_venture_vote', 30, 600, true, true),
  ('propose_venture_change', 10, 200, true, true), ('open_venture_meeting', 10, 100, true, true), ('close_venture_meeting', 10, 100, true, true),
  ('pay_venture_dividend', 10, 200, true, true), ('call_venture_emergency', 5, 50, true, true), ('request_venture_exit', 10, 100, true, true),
  ('offer_venture_buyback', 10, 100, true, true), ('reply_to_venture_offer', 30, 400, true, true), ('reply_to_venture_buyback', 30, 400, true, true),
  ('leave_venture', 10, 100, true, true), ('withdraw_venture_buyback', 10, 100, true, true),
  ('cast_ballot', 10, 100, true, true), ('stand_for_election', 5, 50, true, true), ('withdraw_candidacy', 5, 50, true, true),
  ('open_accountant_office', 5, 50, true, true), ('close_accountant_office', 5, 50, true, true), ('hire_accountant_office', 10, 100, true, true),
  ('end_accountant_hire', 10, 100, true, true), ('rate_accountant_hire', 10, 100, true, true),
  ('publish_franchise_listing', 10, 100, true, true), ('withdraw_franchise_listing', 10, 100, true, true), ('apply_to_franchise', 10, 100, true, true),
  ('answer_franchise_applicant', 20, 400, true, true), ('ack_franchise', 20, 400, true, true),
  ('save_game', 12, 600, false, false), ('restore_save_backup', 6, 100, false, false), ('redeem_code', 5, 30, false, false),
  ('open_boxes', 20, 400, false, false);

create function public.online_access() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); until timestamptz;
begin
  select s.valid_until into until from private.attest_sessions s where s.user_id = uid and s.valid_until > now();
  return jsonb_build_object(
    'appleLinked', private.apple_linked(uid),
    'appleRequired', private.gate_on('gate_apple'),
    'attested', until is not null,
    'attestRequired', private.gate_on('gate_attest'),
    'attestedUntil', case when until is null then null else extract(epoch from until) end);
end $$;

create function public.attest_issue_challenge(p_user uuid, p_purpose text) returns text language plpgsql security definer set search_path = '' as $$
declare c text := translate(encode(extensions.gen_random_bytes(32), 'base64'), '+/=' || E'\n', '-_');
begin
  if p_user is null or p_purpose not in ('register', 'assert') or not exists (select 1 from auth.users where id = p_user) then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select count(*) from private.attest_challenges where user_id = p_user and expires_at > now()) >= 10 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  delete from private.attest_challenges where expires_at < now();
  insert into private.attest_challenges (challenge, user_id, purpose, expires_at) values (c, p_user, p_purpose, now() + interval '5 minutes');
  return c;
end $$;

create function public.attest_key_for(p_user uuid, p_key_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare k private.attest_keys;
begin
  select * into k from private.attest_keys where user_id = p_user and key_id = p_key_id;
  if not found then return null; end if;
  return jsonb_build_object('publicKey', k.public_key, 'counter', k.counter, 'environment', k.environment);
end $$;

create function private.attest_open_session(p_user uuid, p_key_id text) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare until timestamptz := now() + interval '30 minutes';
begin
  insert into private.attest_sessions (user_id, key_id, valid_until) values (p_user, p_key_id, until)
    on conflict (user_id) do update set key_id = excluded.key_id, valid_until = excluded.valid_until;
  return until;
end $$;

create function private.attest_take_challenge(p_user uuid, p_challenge text, p_purpose text) returns void language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from private.attest_challenges where challenge = p_challenge and user_id = p_user and purpose = p_purpose and expires_at > now();
  get diagnostics n = row_count;
  if n = 0 then raise exception 'attest_challenge' using errcode = 'P0001'; end if;
end $$;

create function public.attest_register_key(p_user uuid, p_key_id text, p_public_key text, p_environment text, p_challenge text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare until timestamptz;
begin
  if p_user is null or p_key_id is null or char_length(p_key_id) not between 20 and 100 or p_public_key is null or p_environment not in ('production', 'development') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.attest_take_challenge(p_user, p_challenge, 'register');
  if exists (select 1 from private.attest_keys where user_id = p_user and key_id = p_key_id) then raise exception 'attest_known' using errcode = 'P0001'; end if;
  if (select count(*) from private.attest_keys where key_id = p_key_id) >= 2 then raise exception 'attest_device_full' using errcode = 'P0001'; end if;
  if (select count(*) from private.attest_keys where user_id = p_user) >= 3 then raise exception 'attest_keys_full' using errcode = 'P0001'; end if;
  insert into private.attest_keys (key_id, user_id, public_key, counter, environment) values (p_key_id, p_user, p_public_key, 0, p_environment);
  until := private.attest_open_session(p_user, p_key_id);
  return jsonb_build_object('attestedUntil', extract(epoch from until));
end $$;

create function public.attest_accept_assertion(p_user uuid, p_key_id text, p_counter bigint, p_challenge text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare k private.attest_keys; until timestamptz;
begin
  select * into k from private.attest_keys where user_id = p_user and key_id = p_key_id for update;
  if not found then raise exception 'attest_unknown_key' using errcode = 'P0001'; end if;
  if p_counter is null or p_counter <= k.counter then raise exception 'attest_replay' using errcode = 'P0001'; end if;
  perform private.attest_take_challenge(p_user, p_challenge, 'assert');
  update private.attest_keys set counter = p_counter where user_id = p_user and key_id = p_key_id;
  until := private.attest_open_session(p_user, p_key_id);
  return jsonb_build_object('attestedUntil', extract(epoch from until));
end $$;

revoke execute on function public.online_access(), public.attest_issue_challenge(uuid, text), public.attest_key_for(uuid, text),
  public.attest_register_key(uuid, text, text, text, text), public.attest_accept_assertion(uuid, text, bigint, text) from public, anon, authenticated;
revoke all on function private.apple_linked(uuid), private.attested(uuid), private.gate_on(text), private.attest_open_session(uuid, text),
  private.attest_take_challenge(uuid, text, text) from public;
grant execute on function public.online_access() to authenticated;
grant execute on function public.attest_issue_challenge(uuid, text), public.attest_key_for(uuid, text),
  public.attest_register_key(uuid, text, text, text, text), public.attest_accept_assertion(uuid, text, bigint, text) to service_role;
