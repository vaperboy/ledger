-- In-app feedback (0170) and "Reward game tester" (0171): players send feedback, only administrators read it, the Discord ping is
-- skipped unless a webhook is stored, and the tester bundle (badge, 500 gold, thank-you line) is paid once per player and logged.
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.owns(u uuid, c text) returns boolean language sql as $$ select exists (select 1 from public.cosmetic_grants where user_id = u and cosmetic_id = c) $$;

create function pg_temp.expect_error(q text, code text) returns void language plpgsql as $$
begin
  execute q;
  raise exception 'expected % but the call worked: %', code, q;
exception when others then
  if sqlerrm not like code || '%' then raise; end if;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'admin', pg_temp.mk_player('Ada Ames');
insert into cast_ids select 'p', pg_temp.mk_player('Pia Player');
insert into cast_ids select 'q', pg_temp.mk_player('Quin Quick');
insert into cast_ids select 'r', pg_temp.mk_player('Rex Rival');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.admins (user_id) values (pg_temp.id('admin'));

create schema vault;
create table vault.decrypted_secrets (name text primary key, decrypted_secret text);
create schema net;
create table public.net_log (id serial primary key, url text, body jsonb);
create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds integer default 5000)
returns bigint language plpgsql as $$ begin insert into public.net_log (url, body) values (url, body); return 1; end $$;
grant usage on schema vault, net to authenticated;

-- A player sends feedback; it is stored with the device line and the sender, and no Discord call happens without a webhook.
do $$
declare p uuid := pg_temp.id('p'); out jsonb; row_ public.feedback;
begin
  perform pg_temp.as_user(p);
  out := public.submit_feedback('bug', '  The bank screen freezes when I repay a loan.  ', null, 'iPhone 16 Pro', '27.0', '52 (1.0)');
  if not (out ->> 'ok')::boolean then raise exception 'submit failed: %', out; end if;
  select * into row_ from public.feedback where id = (out ->> 'id')::uuid;
  if row_.user_id <> p or row_.kind <> 'bug' or row_.body <> 'The bank screen freezes when I repay a loan.' or row_.device <> 'iPhone 16 Pro' or row_.os <> '27.0' or row_.build <> '52 (1.0)' then
    raise exception 'feedback row wrong: %', to_jsonb(row_);
  end if;
  if (select count(*) from public.net_log) <> 0 then raise exception 'a ping went out without a webhook'; end if;
  if (public.feedback_access() ->> 'read')::boolean then raise exception 'a player can read feedback'; end if;
  if not (public.feedback_access() ->> 'send')::boolean then raise exception 'send is off'; end if;
end $$;

-- Bad input is refused and nothing is written.
do $$
declare p uuid := pg_temp.id('p'); n int := (select count(*) from public.feedback); other uuid := pg_temp.id('q');
begin
  perform pg_temp.as_user(p);
  perform pg_temp.expect_error($q$select public.submit_feedback('rant', 'Some text here', null, '', '', '')$q$, 'invalid_feedback_kind');
  perform pg_temp.expect_error($q$select public.submit_feedback('bug', '  ', null, '', '', '')$q$, 'invalid_feedback_text');
  perform pg_temp.expect_error($q$select public.submit_feedback('bug', 'ab', null, '', '', '')$q$, 'invalid_feedback_text');
  perform pg_temp.expect_error(format($q$select public.submit_feedback('bug', %L, null, '', '', '')$q$, repeat('x', 2001)), 'invalid_feedback_text');
  perform pg_temp.expect_error($q$select public.submit_feedback('bug', 'Text', 'somewhere/else.png', '', '', '')$q$, 'invalid_screenshot');
  perform pg_temp.expect_error(format($q$select public.submit_feedback('bug', 'Text', %L, '', '', '')$q$, other::text || '/' || gen_random_uuid()::text || '.jpg'), 'invalid_screenshot');
  if (select count(*) from public.feedback) <> n then raise exception 'bad feedback was stored'; end if;
  perform set_config('request.jwt.claim.sub', '', true);
  perform pg_temp.expect_error($q$select public.submit_feedback('bug', 'Text', null, '', '', '')$q$, 'not_signed_in');
end $$;

-- A screenshot path in the sender's own folder is accepted.
do $$
declare p uuid := pg_temp.id('p'); out jsonb; shot text := pg_temp.id('p')::text || '/' || gen_random_uuid()::text || '.jpg';
begin
  perform pg_temp.as_user(p);
  out := public.submit_feedback('idea', 'Let me rename a company after founding it.', shot, 'iPhone 15', '26.2', '52 (1.0)');
  if (select screenshot from public.feedback where id = (out ->> 'id')::uuid) is distinct from shot then raise exception 'screenshot path not kept'; end if;
end $$;

-- At most ten a player an hour.
do $$
declare r uuid := pg_temp.id('r'); i int;
begin
  perform pg_temp.as_user(r);
  for i in 1..10 loop perform public.submit_feedback('other', 'Note number ' || i, null, '', '', ''); end loop;
  perform pg_temp.expect_error($q$select public.submit_feedback('other', 'One too many', null, '', '', '')$q$, 'rate_limited');
end $$;

-- Only administrators list, open or reward.
do $$
declare fid uuid := (select id from public.feedback limit 1); p uuid := pg_temp.id('p');
begin
  perform pg_temp.as_user(p);
  perform pg_temp.expect_error($q$select public.admin_feedback_list()$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_feedback_list('bug')$q$, 'not_admin');
  perform pg_temp.expect_error(format($q$select public.admin_feedback_get(%L)$q$, fid), 'not_admin');
  perform pg_temp.expect_error(format($q$select public.admin_reward_tester(%L)$q$, p), 'not_admin');
  perform pg_temp.expect_error(format($q$select public.admin_tester_rewarded(%L)$q$, p), 'not_admin');
  if (select count(*) from public.tester_rewards) <> 0 or pg_temp.owns(p, 'gold.flair.tester') or pg_temp.gold(p) <> 0 then raise exception 'a refused reward paid out'; end if;
end $$;

-- The list is newest first, can be filtered by type, and names the sender; opening one shows the whole text and the device.
do $$
declare a uuid := pg_temp.id('admin'); l jsonb; one jsonb; bug_id uuid;
begin
  perform pg_temp.as_user(a);
  update public.feedback set created_at = now() - interval '3 hours' where kind = 'bug';
  update public.feedback set created_at = now() - interval '2 hours' where kind = 'idea';
  l := public.admin_feedback_list();
  if jsonb_array_length(l) <> 12 then raise exception 'list size %', jsonb_array_length(l); end if;
  if (l -> (jsonb_array_length(l) - 1) ->> 'kind') <> 'bug' or (l -> (jsonb_array_length(l) - 2) ->> 'kind') <> 'idea' then raise exception 'not newest first: %', l; end if;
  if jsonb_array_length(public.admin_feedback_list('bug')) <> 1 or jsonb_array_length(public.admin_feedback_list('idea')) <> 1 then raise exception 'filter wrong'; end if;
  if jsonb_array_length(public.admin_feedback_list('other')) <> 10 then raise exception 'other filter wrong'; end if;
  if jsonb_array_length(public.admin_feedback_list(null, now() - interval '90 minutes', 50)) <> 2 then raise exception 'paging wrong'; end if;
  if jsonb_array_length(public.admin_feedback_list(null, null, 3)) <> 3 then raise exception 'limit wrong'; end if;
  bug_id := ((public.admin_feedback_list('bug')) -> 0 ->> 'id')::uuid;
  one := public.admin_feedback_get(bug_id);
  if one ->> 'body' <> 'The bank screen freezes when I repay a loan.' or one ->> 'device' <> 'iPhone 16 Pro' or one ->> 'build' <> '52 (1.0)'
     or one -> 'player' ->> 'name' <> 'Pia Player' or (one ->> 'rewarded')::boolean then
    raise exception 'feedback detail wrong: %', one;
  end if;
  if (public.admin_feedback_list('idea') -> 0 ->> 'hasScreenshot')::boolean is not true then raise exception 'screenshot flag missing'; end if;
  perform pg_temp.expect_error($q$select public.admin_feedback_list('rant')$q$, 'invalid_feedback_kind');
  perform pg_temp.expect_error($q$select public.admin_feedback_get(gen_random_uuid())$q$, 'not_found');
  if (public.feedback_access() ->> 'read')::boolean is not true then raise exception 'admin cannot read'; end if;
end $$;

-- With a webhook stored, a new feedback pings it once with a short message that cannot mention anyone; a non-https value is ignored.
do $$
declare q uuid := pg_temp.id('q'); logged public.net_log;
begin
  perform pg_temp.as_user(q);
  insert into vault.decrypted_secrets values ('ledger_feedback_webhook', 'http://example.invalid/hook');
  perform public.submit_feedback('bug', 'Skipped, the address is not https', null, '', '', '');
  if (select count(*) from public.net_log) <> 0 then raise exception 'a non-https webhook was called'; end if;
  update vault.decrypted_secrets set decrypted_secret = 'https://discord.invalid/api/webhooks/1/abc' where name = 'ledger_feedback_webhook';
  perform public.submit_feedback('bug', E'Crash on the market screen @everyone\n`code`', null, 'iPhone 14', '26.1', '52 (1.0)');
  select * into logged from public.net_log;
  if (select count(*) from public.net_log) <> 1 or logged.url <> 'https://discord.invalid/api/webhooks/1/abc' then raise exception 'ping not sent once: %', to_jsonb(logged); end if;
  if logged.body ->> 'content' not like 'New Magnate feedback (bug) from Quin Quick, build 52 (1.0):%Crash on the market screen%' then raise exception 'ping text wrong: %', logged.body; end if;
  if logged.body ->> 'content' like '%`%' or logged.body -> 'allowed_mentions' -> 'parse' <> '[]'::jsonb then raise exception 'ping not safe: %', logged.body; end if;
end $$;

-- A failing webhook never blocks the feedback.
do $$
declare q uuid := pg_temp.id('q'); n int := (select count(*) from public.feedback);
begin
  perform pg_temp.as_user(q);
  drop function net.http_post(text, jsonb, jsonb, jsonb, integer);
  create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds integer default 5000)
    returns bigint language plpgsql as $f$ begin raise exception 'webhook down'; end $f$;
  perform public.submit_feedback('other', 'Saved even when Discord is down', null, '', '', '');
  if (select count(*) from public.feedback) <> n + 1 then raise exception 'feedback lost when the webhook failed'; end if;
end $$;

-- Reward game tester: the badge, 500 gold and the thank-you line arrive together, once, and are logged.
do $$
declare a uuid := pg_temp.id('admin'); p uuid := pg_temp.id('p'); fid uuid; out jsonb; notices jsonb; audits int := (select count(*) from public.admin_audit where action = 'tester_reward');
begin
  perform pg_temp.as_user(a);
  select id into fid from public.feedback where user_id = p and kind = 'bug';
  if public.admin_tester_rewarded(p) then raise exception 'rewarded before the reward'; end if;
  out := public.admin_reward_tester(p, fid);
  if (out ->> 'gold')::int <> 500 or out ->> 'item' <> 'gold.flair.tester' or out -> 'player' ->> 'name' <> 'Pia Player' then raise exception 'reward answer wrong: %', out; end if;
  if pg_temp.gold(p) <> 500 then raise exception 'gold is %', pg_temp.gold(p); end if;
  if not pg_temp.owns(p, 'gold.flair.tester') then raise exception 'badge not granted'; end if;
  if (select count(*) from public.admin_audit where action = 'tester_reward') <> audits + 1 then raise exception 'reward not logged'; end if;
  if (select actor_id from public.admin_audit where action = 'tester_reward' order by id desc limit 1) <> a then raise exception 'wrong actor logged'; end if;
  if not public.admin_tester_rewarded(p) then raise exception 'reward not recorded'; end if;
  if (public.admin_feedback_get(fid) ->> 'rewarded')::boolean is not true then raise exception 'item not marked rewarded'; end if;
  perform pg_temp.as_user(p);
  notices := public.take_grant_notices();
  if jsonb_array_length(notices) <> 1 or (notices -> 0 ->> 'gold')::int <> 500 or notices -> 0 ->> 'item' <> 'gold.flair.tester'
     or notices -> 0 ->> 'note' not like 'Thanks for helping build Magnate%' or char_length(notices -> 0 ->> 'note') > 120 then
    raise exception 'thank-you notice wrong: %', notices;
  end if;
  if public.take_grant_notices() <> '[]'::jsonb then raise exception 'the notice came twice'; end if;
end $$;

-- A second reward for the same player is refused, from any feedback item, and pays nothing more.
do $$
declare a uuid := pg_temp.id('admin'); p uuid := pg_temp.id('p'); idea_id uuid; audits int := (select count(*) from public.admin_audit where action = 'tester_reward');
begin
  perform pg_temp.as_user(a);
  idea_id := ((public.admin_feedback_list('idea')) -> 0 ->> 'id')::uuid;
  perform pg_temp.expect_error(format($q$select public.admin_reward_tester(%L, %L)$q$, p, idea_id), 'already_rewarded');
  perform pg_temp.expect_error(format($q$select public.admin_reward_tester(%L)$q$, p), 'already_rewarded');
  if pg_temp.gold(p) <> 500 or (select count(*) from public.grant_notices where user_id = p) <> 1 then raise exception 'a refused second reward still paid'; end if;
  if (select count(*) from public.admin_audit where action = 'tester_reward') <> audits then raise exception 'a refused reward was logged as given'; end if;
end $$;

-- A reward from a player profile (no feedback item) works, and bad targets are refused.
do $$
declare a uuid := pg_temp.id('admin'); q uuid := pg_temp.id('q'); r uuid := pg_temp.id('r'); fid uuid;
begin
  perform pg_temp.as_user(a);
  perform public.admin_reward_tester(q);
  if pg_temp.gold(q) <> 500 or not pg_temp.owns(q, 'gold.flair.tester') then raise exception 'profile reward did not pay'; end if;
  perform pg_temp.expect_error($q$select public.admin_reward_tester(gen_random_uuid())$q$, 'unknown_player');
  select id into fid from public.feedback where user_id = q limit 1;
  perform pg_temp.expect_error(format($q$select public.admin_reward_tester(%L, %L)$q$, r, fid), 'unknown_feedback');
  if pg_temp.gold(r) <> 0 then raise exception 'a refused reward paid out'; end if;
end $$;

-- The Tester badge is a real catalogue item that no box or shop can give.
do $$
begin
  if not exists (select 1 from private.store_cosmetics where id = 'gold.flair.tester' and kind = 'richListFlair' and source = 'gift' and price is null) then
    raise exception 'tester badge missing from the catalogue';
  end if;
  perform pg_temp.expect_error($q$select private.gift_check(array['gold.flair.tester'], '{}'::jsonb)$q$, 'invalid_gift_item');
end $$;
