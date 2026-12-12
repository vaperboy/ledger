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
insert into cast_ids values ('buyer', pg_temp.mk_player('Real Buyer', 'NO')), ('tenant', pg_temp.mk_player('Real Tenant', 'NO'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
create function pg_temp.cp(k text) returns uuid language sql as $$ select user_id from private.computer_players where cp_key = $1 $$;

do $$
declare n int; bad int;
begin
  if (select count(*) from private.computer_players) <> 0 then raise exception 'migrations must not seed computer players'; end if;
  n := private.cp_seed_world();
  if n <> 46 or (select count(*) from private.computer_players) <> 46 then raise exception 'expected 46 computer players, got %', n; end if;
  if private.cp_seed_world() <> 0 then raise exception 'seeding twice must add nothing'; end if;
  if (select count(distinct country_code) from private.computer_players) <> 23 or exists (select 1 from private.computer_players group by country_code having count(*) <> 2) then raise exception 'two per country needed'; end if;
  if exists (select 1 from private.computer_players where cp_key <> 'cp-' || country_code || '-' || (slot + 1)) then raise exception 'ids must be cp-country-n'; end if;
  if exists (select 1 from private.computer_players c join public.profiles p on p.id = c.user_id where p.is_bot or not p.adult_confirmed or p.deleted_at is not null or p.country_code <> c.country_code or p.display_name ~* 'cp-|bot|computer') then
    raise exception 'computer players must look like real players';
  end if;
  if (select count(*) from private.computer_players c join public.leaderboard_entries e on e.user_id = c.user_id) <> 46 then raise exception 'computer players must be ranked'; end if;
  if (select count(*) from private.computer_players c join public.player_accounts a on a.owner_id = c.user_id) <> 46 then raise exception 'computer players need an account row'; end if;
  if exists (select 1 from private.computer_players where slot = 0 and boldness > 0.5) or exists (select 1 from private.computer_players where slot = 1 and boldness < 0.5) then raise exception 'temperaments by slot'; end if;
  select count(*) into bad from (select c.user_id from private.computer_players c left join public.player_holdings h on h.owner_id = c.user_id and h.kind = 'stockLot' group by c.user_id having count(h.*) <> 31) x;
  if bad <> 0 then raise exception 'every computer player needs stock of all 31 goods'; end if;
  if exists (select 1 from private.computer_players c where (select count(*) from private.computer_player_assets a where a.user_id = c.user_id and a.kind = 'equipment') <> 4
      or (select count(*) from private.computer_player_assets a where a.user_id = c.user_id and a.kind = 'vehicle') <> 2 or (select count(*) from private.computer_player_assets a where a.user_id = c.user_id and a.kind = 'building') <> 3) then
    raise exception 'assets per computer player';
  end if;
end $$;

do $$
declare n int; bad int; r record;
begin
  update public.player_market_rules set value = 1 where key = 'holdings.enforce';
  n := private.cp_run_all(true);
  if n <> 46 then raise exception 'all computer players must run, ran %', n; end if;
  if exists (select 1 from private.cp_missing_offers()) then raise exception 'essential goods without an offer: %', (select string_agg(country_code || ':' || good, ',') from private.cp_missing_offers()); end if;
  select count(*) into bad from public.player_market_listings l join private.computer_players c on c.user_id = l.seller_id
   where l.status = 'live' and not private.pm_in_band(l.unit_price, private.cp_listing_reference(l));
  if bad <> 0 then raise exception '% listings outside the band', bad; end if;
  if exists (select 1 from public.player_market_listings l join private.computer_players c on c.user_id = l.seller_id where l.status = 'live' and l.expires_at < now() + interval '27 days') then raise exception 'listing days'; end if;
  select count(*) into bad from (select d.country_code, d.good from private.computer_player_demand d
    where (select count(distinct l.seller_id) from public.player_market_listings l where l.status = 'live' and l.kind = 'goods' and l.good = d.good and l.country_code = d.country_code) < 1) x;
  if bad <> 0 then raise exception 'a good has no seller'; end if;
  if exists (select 1 from private.computer_players c where (select count(*) from public.player_market_listings l where l.seller_id = c.user_id and l.status = 'live' and l.kind = 'buildingForRent') <> 3
      or (select count(*) from public.player_market_listings l where l.seller_id = c.user_id and l.status = 'live' and l.kind = 'equipmentOrVehicle') <> 6) then
    raise exception 'each computer player should rent out 3 buildings and sell 6 machines';
  end if;
  if (select count(distinct l.seller_id) from public.player_market_listings l where l.status = 'live' and l.country_code = 'NO') <> 2 then raise exception 'two sellers per country'; end if;
  if (select min(runs) from private.computer_players) <> 1 or private.cp_run_all(false) <> 0 then raise exception 'a computer player ran twice in one week'; end if;
  select count(*) into bad from public.player_market_listings l join private.computer_players c on c.user_id = l.seller_id where l.status = 'live' group by c.user_id having count(*) > private.pm_num('listing.max_live') limit 1;
  if found then raise exception 'listing limit broken'; end if;
end $$;

do $$
declare cp1 uuid := pg_temp.cp('cp-NO-1'); cp2 uuid := pg_temp.cp('cp-NO-2'); bid uuid := pg_temp.id('buyer'); l public.player_market_listings; r jsonb; cash0 numeric; stock0 bigint; sold_qty int := 40; gain numeric;
        eq public.player_market_listings; asset text; n int;
begin
  select * into l from public.player_market_listings where seller_id = cp2 and status = 'live' and kind = 'goods' and good = 'bread' order by unit_price limit 1;
  cash0 := (select cash from private.computer_players where user_id = cp2);
  stock0 := private.cp_stock(cp2, 'bread');
  perform pg_temp.as_user(bid);
  r := public.player_market_buy(l.id, gen_random_uuid(), sold_qty);
  gain := (r ->> 'total')::numeric - (r ->> 'fee')::numeric;
  perform set_config('request.jwt.claim.sub', '', true);
  perform private.cp_run(cp2);
  if (select cash from private.computer_players where user_id = cp2) < cash0 + gain - 0.01 then
    raise exception 'sale money must reach the computer player: % vs % + %', (select cash from private.computer_players where user_id = cp2), cash0, gain;
  end if;
  if exists (select 1 from public.settlements where recipient_id = cp2 and claimed_at is null) then raise exception 'settlements must be claimed'; end if;
  if private.cp_stock(cp2, 'bread') < stock0 - sold_qty then raise exception 'stock must go down by the sale only: % -> %', stock0, private.cp_stock(cp2, 'bread'); end if;
  if not exists (select 1 from public.player_market_listings where seller_id = cp2 and status = 'live' and kind = 'goods' and good = 'bread') then raise exception 'the offer must stay'; end if;

  select * into eq from public.player_market_listings where seller_id = cp1 and status = 'live' and kind = 'equipmentOrVehicle' order by id limit 1;
  asset := eq.asset_keys[1];
  perform pg_temp.as_user(bid);
  perform public.player_market_buy(eq.id, gen_random_uuid());
  perform set_config('request.jwt.claim.sub', '', true);
  perform private.cp_run(cp1);
  if exists (select 1 from private.computer_player_assets where user_id = cp1 and kind || ':' || item_id = asset) or exists (select 1 from public.player_holdings where owner_id = cp1 and kind || ':' || item_id = asset) then
    raise exception 'a sold machine must leave the computer player';
  end if;
  if exists (select 1 from public.player_market_listings where seller_id = cp1 and status = 'live' and asset_keys && array[asset]) then raise exception 'a sold machine was listed again'; end if;
end $$;

do $$
declare cp1 uuid := pg_temp.cp('cp-DE-1'); l public.player_market_listings; ref numeric; id1 uuid; id2 uuid; id3 uuid; g text := 'cement';
begin
  select * into l from public.player_market_listings where seller_id = cp1 and status = 'live' and kind = 'goods' and good = g order by id limit 1;
  if l.id is null then g := 'bricks'; select * into l from public.player_market_listings where seller_id = cp1 and status = 'live' and kind = 'goods' and good = g order by id limit 1; end if;
  ref := private.cp_listing_reference(l);
  id1 := l.id;
  update public.player_market_listings set unit_price = round(ref * 2.5, 2) where id = id1;
  perform private.cp_run(cp1);
  if (select status from public.player_market_listings where id = id1) <> 'withdrawn' then raise exception 'an offer outside the band must be taken down'; end if;
  if not exists (select 1 from public.player_market_listings where seller_id = cp1 and status = 'live' and kind = 'goods' and good = g and unit_price between ref * 0.5 and ref * 2) then raise exception 'a fair offer must replace it'; end if;

  select id into id2 from public.player_market_listings where seller_id = cp1 and status = 'live' and kind = 'goods' and good = g order by id limit 1;
  update public.player_market_listings set unit_price = round(ref * 1.6, 2), created_at = now() - interval '15 days' where id = id2;
  perform private.cp_run(cp1);
  if (select status from public.player_market_listings where id = id2) <> 'withdrawn' then raise exception 'a stale overpriced offer must be taken down'; end if;

  select id into id3 from public.player_market_listings where seller_id = cp1 and status = 'live' and kind = 'goods' and good = g order by id limit 1;
  update public.player_market_listings set expires_at = now() + interval '3 days' where id = id3;
  perform private.cp_run(cp1);
  if (select expires_at from public.player_market_listings where id = id3) < now() + interval '20 days' then raise exception 'an offer near its end must be renewed'; end if;
end $$;

do $$
declare cp2 uuid := pg_temp.cp('cp-NO-2'); tid uuid := pg_temp.id('tenant'); l public.player_market_listings; lease jsonb; lease_id uuid; key text;
begin
  select * into l from public.player_market_listings where seller_id = cp2 and status = 'live' and kind = 'buildingForRent' order by id limit 1;
  key := l.asset_keys[1];
  perform pg_temp.as_user(tid);
  lease := public.player_market_start_lease(l.id, gen_random_uuid());
  lease_id := (lease ->> 'id')::uuid;
  perform set_config('request.jwt.claim.sub', '', true);
  perform private.cp_run(cp2);
  if exists (select 1 from public.player_market_listings where seller_id = cp2 and status = 'live' and kind = 'buildingForRent' and asset_keys = array[key]) then raise exception 'a rented building must not be offered again'; end if;
  if exists (select 1 from public.settlements where recipient_id = cp2 and claimed_at is null) then raise exception 'rent settlements unclaimed'; end if;

  update public.player_market_leases set started_at = now() - interval '3 months 2 days' where id = lease_id;
  insert into public.player_accounts (owner_id, currency, cash, net_worth) values (tid, 'NOK', 0, 0) on conflict (owner_id) do update set cash = 0;
  update public.profiles set last_seen_at = now() - interval '30 days' where id = tid;
  perform private.cp_run(cp2);
  if (select missed_payments from public.player_market_leases where id = lease_id) < 1 then raise exception 'the landlord must record missed rent of an idle tenant'; end if;
  update public.player_market_leases set missed_payments = 2 where id = lease_id;
  perform private.cp_run(cp2);
  if (select status from public.player_market_leases where id = lease_id) <> 'ended' or (select end_reason from public.player_market_leases where id = lease_id) <> 'evicted' then raise exception 'two missed months allow eviction'; end if;
  if not exists (select 1 from public.player_market_listings where seller_id = cp2 and status = 'live' and kind = 'buildingForRent' and asset_keys = array[key]) then raise exception 'an empty building must be offered again'; end if;
end $$;

do $$
declare cp1 uuid := pg_temp.cp('cp-FR-1'); before_cash numeric; n int;
begin
  perform private.cp_seed_holdings(cp1);
  if (select runs from private.computer_players where user_id = cp1) <> 0 or (select last_run_at from private.computer_players where user_id = cp1) is not null then raise exception 'reset must clear the run counters'; end if;
  select count(*) into n from public.player_holdings where owner_id = cp1;
  if n <> 31 + 9 then raise exception 'reset holdings wrong: %', n; end if;
end $$;

do $$
declare f record; bad text;
begin
  for f in select p.oid::regprocedure as sig, p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'private' and p.proname like 'cp\_%' loop
    if has_function_privilege('anon', f.oid, 'execute') or has_function_privilege('authenticated', f.oid, 'execute') then raise exception 'private % is reachable', f.sig; end if;
    if not (select prosecdef or proname in ('cp_cover_weeks', 'cp_nudge', 'cp_undercut_share', 'cp_restock_ceiling', 'cp_reserve_share', 'cp_jitter') from pg_proc where oid = f.oid) then raise exception '% is not security definer', f.sig; end if;
  end loop;
  perform set_config('role', 'authenticated', true);
  begin
    perform 1 from private.computer_players;
    raise exception 'players can read the computer player table';
  exception when insufficient_privilege then null;
  end;
  perform set_config('role', 'postgres', true);
end $$;
