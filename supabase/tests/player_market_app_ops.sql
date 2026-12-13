\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Paula78')), ('buyer', pg_temp.mk_player('Kari Nord')), ('blocked', pg_temp.mk_player('Ola Berg')), ('de', pg_temp.mk_player('Hans Rot', 'DE'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

insert into public.player_market_base_prices (country_code, subject, price)
select c, s, p from (values ('NO'), ('DE')) cc (c) cross join (values ('good:flour', 10), ('good:bread', 3), ('model:eq.oven', 1500)) b (s, p)
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer');
begin
  perform pg_temp.fund(bid);
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values
    (sid, 'stockLot', 1, 'flour', 1000, 10000), (sid, 'stockLot', 2, 'bread', 1000, 3000);
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); r jsonb; lid uuid; rows jsonb;
begin
  perform pg_temp.as_user(sid);
  r := public.run_once('create-req-0001', 'player_market_create',
    '{"kind":"goods","country":"NO","good":"flour","quantity":100,"price":10,"base":10}'::jsonb, 'device-seller-01');
  lid := (r ->> 'id')::uuid;
  if r ->> 'status' <> 'live' or (r ->> 'quantity')::int <> 100 or (r ->> 'unitPrice')::numeric <> 10 then raise exception 'create via run_once wrong %', r; end if;
  if (public.run_once('create-req-0001', 'player_market_create', '{"kind":"goods","country":"NO","good":"flour","quantity":100,"price":10,"base":10}'::jsonb, 'device-seller-01') ->> 'replayed')::boolean is not true then
    raise exception 'a repeated create must replay';
  end if;
  if (select count(*) from public.player_market_listings where seller_id = sid) <> 1 then raise exception 'a repeated create made a second listing'; end if;
  perform pg_temp.expect_error($q$select public.run_once('create-req-0002', 'player_market_create', '{"kind":"goods","country":"NO","good":"flour","quantity":10,"price":25,"base":10}'::jsonb)$q$, 'outside_band');
  perform pg_temp.expect_error($q$select public.run_once('create-req-0003', 'player_market_create', '{"kind":"goods","country":"NO","good":"flour","quantity":10,"price":4,"base":10}'::jsonb)$q$, 'outside_band');
  r := public.run_once('create-req-0004', 'player_market_create', '{"kind":"goods","country":"NO","good":"flour","quantity":10,"price":5,"base":10}'::jsonb);
  if (r ->> 'unitPrice')::numeric <> 5 then raise exception 'half the reference must be allowed'; end if;
  r := public.run_once('create-req-0005', 'player_market_create', '{"kind":"goods","country":"NO","good":"bread","quantity":10,"price":6,"base":3}'::jsonb);
  if (r ->> 'unitPrice')::numeric <> 6 then raise exception 'double the reference must be allowed'; end if;
  if (select count(*) from public.player_market_listings where seller_id = sid and status = 'live') <> 3 then raise exception 'three live listings expected'; end if;
  if (select expires_at - created_at from public.player_market_listings where id = lid) <> interval '28 days' then raise exception 'listings last 4 weeks'; end if;

  perform pg_temp.as_user(bid);
  rows := public.player_market_browse('NO', 'goods');
  if jsonb_array_length(rows) <> 3 then raise exception 'browse must list the three goods listings, got %', rows; end if;
  if (rows -> 0 ->> 'unitPrice')::numeric <> 5 or (rows -> 2 ->> 'unitPrice')::numeric <> 10 then raise exception 'browse must sort by price %', rows; end if;
  if (rows -> 0 ->> 'sellerName') <> 'Paula78' or (rows -> 0 ->> 'mine')::boolean or (rows -> 0 ->> 'computer')::boolean then raise exception 'browse seller fields wrong %', rows; end if;
  if jsonb_array_length(public.player_market_browse('DE', null)) <> 0 then raise exception 'country filter ignored'; end if;
  if jsonb_array_length(public.player_market_browse(null, 'plot')) <> 0 then raise exception 'kind filter ignored'; end if;
  if jsonb_array_length(public.player_market_browse(null, null, 1)) <> 1 then raise exception 'limit ignored'; end if;
  perform pg_temp.expect_error($q$select public.player_market_browse('norway')$q$, 'invalid_country');
  perform pg_temp.expect_error($q$select public.player_market_browse(null, 'castle')$q$, 'invalid_listing');

  r := public.run_once('buy-req-00001', 'player_market_buy', jsonb_build_object('listing', lid, 'quantity', 40, 'logistics', false), 'device-buyer-01');
  if (r ->> 'total')::numeric <> 400 or (r ->> 'fee')::numeric <> 12 then raise exception 'buy via run_once wrong %', r; end if;
  if (public.run_once('buy-req-00001', 'player_market_buy', jsonb_build_object('listing', lid, 'quantity', 40, 'logistics', false), 'device-buyer-01') ->> 'replayed')::boolean is not true then
    raise exception 'a repeated buy must replay';
  end if;
  if (select quantity from public.player_market_listings where id = lid) <> 60 then raise exception 'a repeated buy took goods twice'; end if;
  if (select count(*) from public.player_market_trades where buyer_id = bid) <> 1 then raise exception 'a repeated buy made two trades'; end if;
  if (select count(*) from public.settlements where kind = 'pm_sale' and recipient_id = sid) <> 1 then raise exception 'seller must be settled once'; end if;

  perform pg_temp.as_user(sid);
  r := public.player_market_mine();
  if jsonb_array_length(r -> 'listings') <> 3 or jsonb_array_length(r -> 'leases') <> 0 then raise exception 'mine wrong %', r; end if;
  r := public.run_once('renew-req-0001', 'player_market_renew', jsonb_build_object('listing', lid));
  if r ->> 'status' <> 'live' then raise exception 'renew wrong %', r; end if;
  r := public.run_once('withdraw-req-01', 'player_market_withdraw', jsonb_build_object('listing', lid));
  if r ->> 'status' <> 'withdrawn' then raise exception 'withdraw wrong %', r; end if;
  if jsonb_array_length(public.player_market_mine() -> 'listings') <> 2 then raise exception 'a withdrawn listing must leave mine'; end if;

  perform pg_temp.as_user(bid);
  if jsonb_array_length(public.player_market_browse('NO', 'goods')) <> 2 then raise exception 'a withdrawn listing must leave browse'; end if;
  perform pg_temp.expect_error($q$select public.run_once('buy-req-00002', 'player_market_buy', jsonb_build_object('listing', gen_random_uuid(), 'quantity', 1))$q$, 'not_found');
  perform pg_temp.expect_error($q$select public.run_once('bogus-req-001', 'player_market_sell_everything', '{}'::jsonb)$q$, 'unknown_action');
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); oid uuid := pg_temp.id('blocked'); bid uuid := pg_temp.id('buyer');
begin
  insert into public.blocks (blocker_id, blocked_id) values (bid, oid);
  perform pg_temp.as_user(oid);
  perform pg_temp.pmc('goods', 'NO', 'flour', '[]', 5, 10, null, null, 10);
  perform pg_temp.as_user(bid);
  if exists (select 1 from jsonb_array_elements(public.player_market_browse()) e where e ->> 'sellerName' = 'Ola Berg') then raise exception 'a blocked seller must not show'; end if;
  perform pg_temp.as_user(sid);
  if not exists (select 1 from jsonb_array_elements(public.player_market_browse()) e where e ->> 'sellerName' = 'Ola Berg') then raise exception 'other players still see the listing'; end if;
end $$;

do $$
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform set_config('role', 'postgres', true);
  if has_function_privilege('anon', 'public.player_market_browse(text, text, int)', 'execute') or has_function_privilege('anon', 'public.player_market_mine()', 'execute') then raise exception 'reads open to anon'; end if;
  if not has_function_privilege('authenticated', 'public.player_market_browse(text, text, int)', 'execute') then raise exception 'reads closed to players'; end if;
  perform set_config('request.jwt.claim.sub', '', true);
  perform pg_temp.expect_error($q$select public.player_market_browse()$q$, 'not_signed_in');
end $$;
