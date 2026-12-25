create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text, anon boolean default false, age interval default interval '40 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at) values (u, nm, true, cc, now() - age);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise; end if;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$
  select coalesce((select balance from public.gold_wallets where user_id = u), 0);
$$;

create function pg_temp.tx(orig text, product text, storefront text) returns jsonb language sql as $$
  select jsonb_build_object('originalTransactionId', orig, 'transactionId', orig, 'productId', product, 'bundleId', 'com.matasdovyda.ledger',
                            'environment', 'Production', 'storefront', storefront);
$$;

do $$
declare guest uuid := pg_temp.mk('Gus Guest', 'NO', true); pal uuid := pg_temp.mk('Pia Pal', 'NO'); wk int := private.friend_week() - 1;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (guest, pal, 'accepted');
  insert into public.friend_race_scores (user_id, week, growth) values (guest, wk, 0.5), (pal, wk, 0.1);
  perform pg_temp.as_user(guest);
  perform pg_temp.fails('select public.claim_ad_gold(''guest-claim-1'')', 'link_account');
  perform pg_temp.fails('select public.claim_login_day()', 'link_account');
  perform pg_temp.fails('select public.claim_mission_gold(''m1'', ''d1'', 4)', 'link_account');
  perform pg_temp.fails(format('select public.claim_race_gold(%s)', wk), 'link_account');
  if pg_temp.gold(guest) <> 0 then raise exception 'guest got gold: %', pg_temp.gold(guest); end if;
end $$;

do $$
declare me uuid := pg_temp.mk('Rae Racer', 'NO'); ghost uuid := pg_temp.mk('Gil Ghost', 'NO', true); wk int := private.friend_week() - 1;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (me, ghost, 'accepted');
  insert into public.friend_race_scores (user_id, week, growth) values (me, wk, 0.5), (ghost, wk, 0.1);
  perform pg_temp.as_user(me);
  perform pg_temp.fails(format('select public.claim_race_gold(%s)', wk), 'no_reward');
end $$;

do $$
declare u uuid := pg_temp.mk('Lin Linked', 'NO'); r jsonb; i int;
begin
  perform pg_temp.as_user(u);
  r := public.claim_login_day();
  if not (r ->> 'opened')::boolean or pg_temp.gold(u) < 1 then raise exception 'login day: %', r - 'state'; end if;
  r := public.claim_ad_gold('linked-claim-1');
  if not (r ->> 'ok')::boolean then raise exception 'first ad refused: %', r - 'state'; end if;
  r := public.claim_ad_gold('linked-claim-2');
  if r ->> 'reason' <> 'cooldown' then raise exception 'cooldown missing: %', r - 'state'; end if;
  for i in 3..20 loop
    update public.ad_claims set created_at = created_at - interval '1 hour' where user_id = u;
    r := public.claim_ad_gold('linked-claim-' || i);
    exit when not (r ->> 'ok')::boolean;
  end loop;
  if r ->> 'reason' <> 'daily_limit' or (select count(*) from public.ad_claims where user_id = u) <> private.store_extra('adsPerDay') then
    raise exception 'daily cap: % after % claims', r - 'state', (select count(*) from public.ad_claims where user_id = u);
  end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Val Verified', 'NO'); r jsonb;
begin
  update private.store_flags set enabled = true where key = 'ad_verification';
  perform pg_temp.as_user(u);
  r := public.claim_ad_gold('verified-claim-1');
  if r ->> 'reason' <> 'unverified' or pg_temp.gold(u) <> 0 then raise exception 'unverified ad paid: %', r - 'state'; end if;
  r := public.record_ad_view('tx-1', u, 'verified-claim-1', 'unit');
  if not (r ->> 'recorded')::boolean then raise exception 'view not recorded'; end if;
  r := public.record_ad_view('tx-1', u, 'verified-claim-1', 'unit');
  if (r ->> 'recorded')::boolean then raise exception 'view recorded twice'; end if;
  r := public.claim_ad_gold('verified-claim-1');
  if not (r ->> 'ok')::boolean or pg_temp.gold(u) < 1 then raise exception 'verified ad refused: %', r - 'state'; end if;
  perform pg_temp.fails(format('select public.record_ad_view(''tx-2'', %L, ''short'', '''')', u), 'invalid_request');
  perform pg_temp.fails('select public.admin_set_ad_verification(false)', 'not_admin');
  update private.store_flags set enabled = false where key = 'ad_verification';
  if has_function_privilege('authenticated', 'public.record_ad_view(text, uuid, text, text)', 'execute')
     or has_function_privilege('anon', 'public.record_ad_view(text, uuid, text, text)', 'execute') then
    raise exception 'players can record ad views';
  end if;
end $$;

do $$
declare fresh uuid := pg_temp.mk('Fay Fresh', 'NO', false, interval '1 hour'); old uuid := pg_temp.mk('Olaf Old', 'NO'); r jsonb;
begin
  perform pg_temp.as_user(fresh);
  r := public.claim_level_gold(60);
  if (r ->> 'paidTo')::int <> 1 or not (r ->> 'paced')::boolean then raise exception 'fresh account level: %', r - 'state'; end if;
  if (select level_gold_paid from public.gold_wallets where user_id = fresh) <> 1 then raise exception 'paid past pace'; end if;
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values (old, 1000000, 0, 400);
  perform pg_temp.as_user(old);
  if private.level_pace(old) <> 6 then raise exception 'pace for 40 days and no trades: %', private.level_pace(old); end if;
  r := public.claim_level_gold(20);
  if (r ->> 'paidTo')::int <> 6 or not (r ->> 'paced')::boolean then raise exception 'level past server level paid: %', r - 'state'; end if;
  r := public.claim_level_gold(6);
  if (r ->> 'gold')::int <> 0 then raise exception 'level paid twice: %', r - 'state'; end if;
end $$;

do $$
declare rich uuid := pg_temp.mk('Ria Rich', 'NO'); fresh uuid := pg_temp.mk('Ned New', 'NO'); seller uuid := pg_temp.mk('Sol Seller', 'NO');
        lid uuid; stored numeric;
begin
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values (rich, 10000000, 0, 100);
  perform private.money_post(private.money_wallet(rich), 30000000, 'start_grant', 'trust-rich');
  perform private.money_post(private.money_wallet(fresh), 5000000, 'start_grant', 'trust-fresh');
  perform private.auction_cash_check(rich, gen_random_uuid(), 20000000, 100000000);
  perform pg_temp.fails(format('select private.auction_cash_check(%L, gen_random_uuid(), 40000000, 100000000)', rich), 'auction_cash');
  perform private.auction_cash_check(fresh, gen_random_uuid(), 4000000, 100000000);
  perform pg_temp.fails(format('select private.auction_cash_check(%L, gen_random_uuid(), 6000000, 100000000)', fresh), 'auction_cash');
  perform private.auction_cash_check(rich, gen_random_uuid(), 100, 50);
  insert into public.company_listings (owner_id, company_key, company_name, trade, currency, value, ask, snapshot, expires_at)
    values (seller, 'c1', 'Sol Bakery', 'bakery', 'EUR', 100000, 100000, '{}'::jsonb, now() + interval '7 days') returning id into lid;
  insert into public.company_offers (listing_id, buyer_id, price, buyer_cash) values (lid, rich, 100000, 999999999);
  select buyer_cash into stored from public.company_offers where listing_id = lid and buyer_id = rich;
  if abs(stored - 30000000) > 0.01 then raise exception 'offer cash not bounded: %', stored; end if;
  perform pg_temp.as_user(rich);
  perform public.report_company_cash(500000000);
  select buyer_cash into stored from public.company_offers where listing_id = lid and buyer_id = rich;
  if stored > 30000000 then raise exception 'reported cash not bounded: %', stored; end if;
  perform public.report_company_cash(1000);
  select buyer_cash into stored from public.company_offers where listing_id = lid and buyer_id = rich;
  if abs(stored - 30000000) > 0.01 then raise exception 'reported cash replaced the wallet: %', stored; end if;
end $$;

do $$
declare nl uuid := pg_temp.mk('Noor Dutch', 'NL'); no_nl uuid := pg_temp.mk('Ola Store', 'NO'); no uuid := pg_temp.mk('Per Norsk', 'NO');
        r jsonb; t private.store_pass_rewards;
begin
  r := public.grant_purchase(nl, 'pass-nl', 'com.ledger.season.bundle', pg_temp.tx('pass-nl', 'com.ledger.season.bundle', 'NLD') || jsonb_build_object('appAccountToken', nl));
  if (r ->> 'boxes')::int <> 0 or (r ->> 'gold')::int <> 10 + private.box_gold('cabinet')
     or exists (select 1 from public.gold_box_stock where user_id = nl and count > 0) then
    raise exception 'NL pass delivered a box: %', r - 'state';
  end if;
  r := public.grant_purchase(no_nl, 'pass-st', 'com.ledger.season.bundle', pg_temp.tx('pass-st', 'com.ledger.season.bundle', 'BEL') || jsonb_build_object('appAccountToken', no_nl));
  if (r ->> 'boxes')::int <> 0 then raise exception 'Belgian storefront delivered a box: %', r - 'state'; end if;
  r := public.grant_purchase(no, 'pass-no', 'com.ledger.season.bundle', pg_temp.tx('pass-no', 'com.ledger.season.bundle', 'NOR') || jsonb_build_object('appAccountToken', no));
  if (r ->> 'boxes')::int <> 1 or (r ->> 'gold')::int <> 10 then raise exception 'Norwegian pass lost its box: %', r - 'state'; end if;
  select * into t from private.store_pass_rewards
   where season = private.pass_season_def(private.current_season()) and track = 'p' and kind = 'box' order by tier limit 1;
  insert into public.admins (user_id) values (nl), (no);
  perform pg_temp.as_user(nl);
  r := public.claim_pass_tier(private.current_season(), 'p', t.tier, 7000);
  if r #>> '{reward,kind}' <> 'gold' or (r #>> '{reward,amount}')::int <> t.amount * private.box_gold('cabinet')
     or exists (select 1 from public.gold_box_stock where user_id = nl and count > 0) then
    raise exception 'NL premium tier gave a box: %', r - 'state';
  end if;
  perform pg_temp.as_user(no);
  r := public.claim_pass_tier(private.current_season(), 'p', t.tier, 7000);
  if r #>> '{reward,kind}' <> 'box' then raise exception 'Norwegian premium box replaced: %', r - 'state'; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Pip Push', 'NO'); r jsonb; n int;
begin
  insert into public.device_tokens (token, user_id, environment) values (repeat('cd', 32), u, 'production');
  insert into private.push_players (user_id, timezone)
    select u, 'Etc/GMT' || case when o > 0 then '-' || o when o < 0 then '+' || -o else '' end
      from (select 12 - extract(hour from now() at time zone 'utc')::int as o) x;
  perform private.queue_push(u, 'gift', 'A gift', 'Someone sent you a gift.');
  r := public.claim_push_batch(10);
  if jsonb_array_length(r) <> 1 or r #>> '{0,user_id}' <> u::text then raise exception 'first claim: %', r; end if;
  if jsonb_array_length(public.claim_push_batch(10)) <> 0 then raise exception 'claimed row handed out twice'; end if;
  update public.push_outbox set claimed_at = now() - interval '6 minutes' where user_id = u;
  r := public.claim_push_batch(10);
  if jsonb_array_length(r) <> 1 or (select attempts from public.push_outbox where user_id = u) <> 2 then raise exception 'retry: %', r; end if;
  n := public.finish_push(array[(r #>> '{0,id}')::bigint]);
  if n <> 1 or jsonb_array_length(public.claim_push_batch(10)) <> 0 then raise exception 'sent row handed out'; end if;
  if private.run_push_job() <> 'idle' then raise exception 'job not idle with nothing due'; end if;
  perform private.queue_push(u, 'gift', 'Another', 'A second gift.');
  if private.run_push_job() <> 'no_http' then raise exception 'job without http: %', private.run_push_job(); end if;
  update public.push_outbox set attempts = 3, claimed_at = now() - interval '10 minutes' where sent_at is null;
  if jsonb_array_length(public.claim_push_batch(10)) <> 0 then raise exception 'row past three attempts handed out'; end if;
  insert into public.push_outbox (user_id, category, title, body, created_at, sent_at) values (u, 'gift', 'Old', 'Old one.', now() - interval '9 days', now() - interval '8 days');
  insert into public.push_outbox (user_id, category, title, body, created_at) values (u, 'gift', 'Stale', 'Stale one.', now() - interval '2 days');
  if jsonb_array_length(public.claim_push_batch(10)) <> 0 then raise exception 'stale row handed out'; end if;
  update public.job_runs set last_run = now() where name = 'push';
  if exists (select 1 from public.push_outbox where title in ('Old', 'Stale', 'Another')) then raise exception 'push job did not prune'; end if;
  if (select every from public.job_runs where name = 'push') <> interval '1 minute' then raise exception 'push job missing'; end if;
  if has_function_privilege('authenticated', 'public.claim_push_batch(int)', 'execute') or has_function_privilege('authenticated', 'public.finish_push(bigint[])', 'execute') then
    raise exception 'players can drain the push queue';
  end if;
end $$;
