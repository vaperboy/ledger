-- Supply open to players: a buyer reads the suppliers of its currency, buys from a world-run supplier and from a real
-- player's company, the seller is paid once a week, prices and sizes are bounded, and only signed-in players get in.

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
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table so_cast (k text primary key, id uuid);
insert into so_cast values ('buyer', pg_temp.mk_player('Nora Buyer', 'NO')), ('seller', pg_temp.mk_player('Real Baker', 'NO')),
                           ('other', pg_temp.mk_player('Third Player', 'NO'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from so_cast where k = $1 $$;
create function pg_temp.offer(extra jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('companyKey', 'own.7', 'companyName', 'Real Bakery', 'tradeID', 'bakery', 'lineID', 'bread',
                                              'capacity', 100, 'currency', 'NOK', 'city', 'Oslo') || extra);
$$;
create function pg_temp.paid(k text, knd text) returns table (n int, total numeric) language sql as $$
  select count(*)::int, coalesce(sum(amount), 0) from public.settlements where recipient_id = pg_temp.id(k) and kind = knd;
$$;

-- Only signed-in players reach the calls the app uses; the calls the app does not use stay closed.
do $$
declare fn text;
begin
  foreach fn in array array['public.supply_market(text[])', 'public.sync_supply_offers(jsonb)', 'public.sign_supply_contract(text, text, uuid, int, text)',
                            'public.end_supply_contract(text, text)', 'public.my_supply_contracts()'] loop
    if has_function_privilege('anon', fn, 'execute') then raise exception 'anon may call %', fn; end if;
    if not has_function_privilege('authenticated', fn, 'execute') then raise exception 'a player may not call %', fn; end if;
  end loop;
  foreach fn in array array['public.save_supply_listing(uuid, text, text, text, text, text, text, int, int, int, int, int, int, int, numeric, text)',
                            'public.report_supply_week(uuid, int, int)', 'public.stop_supply_listing(uuid)', 'public.supply_listings_for_line(text)',
                            'public.end_supply_as_supplier(uuid)', 'public.set_supply_listing_paused(uuid, boolean)'] loop
    if has_function_privilege('authenticated', fn, 'execute') then raise exception '% is open to players', fn; end if;
  end loop;
  if has_table_privilege('authenticated', 'private.supply_calls', 'select') then raise exception 'players read the call counts'; end if;
end $$;

do $$
begin
  set local role anon;
  perform pg_temp.expect_error($q$select public.supply_market(array['NOK'])$q$, 'permission denied');
  perform pg_temp.expect_error($q$select public.sync_supply_offers('[]'::jsonb)$q$, 'permission denied');
  perform pg_temp.expect_error($q$select public.sign_supply_contract('own.1', 'bread', gen_random_uuid(), 10, 'NOK')$q$, 'permission denied');
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  set local role authenticated;
  perform pg_temp.expect_error($q$select public.supply_market(array['NOK'])$q$, 'not_signed_in');
  reset role;
end $$;

-- The world fills every line; the buyer reads them as players with a profile, a company and a country, and nothing marks them out.
do $$
declare m jsonb; row jsonb; n int;
begin
  delete from public.world_flags where key = 'fakes_removed';
  perform private.supply_fill();
  perform pg_temp.as_user(pg_temp.id('buyer'));
  set local role authenticated;
  m := public.supply_market(array['NOK']);
  reset role;
  select count(distinct x ->> 'lineID') into n from jsonb_array_elements(m -> 'listings') x;
  if n <> (select count(distinct line_id) from public.supply_trade_lines) then raise exception 'the buyer sees % lines', n; end if;
  if (m -> 'marketPrices' ->> 'NOK')::numeric <> 1000 then raise exception 'market price is %', m -> 'marketPrices'; end if;
  for row in select x from jsonb_array_elements(m -> 'listings') x loop
    if coalesce(row ->> 'ownerName', '') = '' or coalesce(row ->> 'profileCode', '') = '' or coalesce(row ->> 'companyName', '') = ''
       or row ->> 'country' <> 'NO' or row ->> 'currency' <> 'NOK' or row ->> 'availability' <> 'available' then
      raise exception 'a supplier does not read as a player: %', row;
    end if;
    if row ? 'isBot' or row ? 'bot' or row ? 'supplier' then raise exception 'a supplier is marked as run by the world: %', row; end if;
  end loop;
  if exists (select 1 from public.supply_listings where currency <> 'NOK') then raise exception 'suppliers opened in a currency nobody asked for'; end if;
  if jsonb_array_length(public.supply_market(array['XXX', 'nok', null]) -> 'listings') <> 0 then raise exception 'an unknown currency lists suppliers'; end if;
  if exists (select 1 from private.supply_wanted where currency <> 'NOK') then raise exception 'an unknown currency is kept'; end if;
end $$;

-- A company abroad buys in another currency: the first ask opens suppliers there, on every line, and they stay for the hourly run.
do $$
declare m jsonb; n int;
begin
  perform pg_temp.as_user(pg_temp.id('buyer'));
  m := public.supply_market(array['SEK']);
  select count(distinct x ->> 'lineID') into n from jsonb_array_elements(m -> 'listings') x where x ->> 'currency' = 'SEK' and x ->> 'country' = 'SE';
  if n <> (select count(distinct line_id) from public.supply_trade_lines) then raise exception 'a company abroad finds suppliers on % lines', n; end if;
  n := (select count(*) from public.supply_listings);
  perform private.supply_fill();
  perform public.supply_market(array['SEK', 'NOK']);
  if n <> (select count(*) from public.supply_listings) then raise exception 'asking again opened more suppliers'; end if;
end $$;

-- Buying from a world-run supplier: the deal is signed for what the buyer needs, a repeated call renews it in place, and the
-- week is charged once however often it is settled.
do $$
declare lid uuid; c1 jsonb; c2 jsonb; wk date := date_trunc('week', now())::date; p record;
begin
  select l.id into lid from public.supply_listings l where l.line_id = 'bread' and l.currency = 'NOK' and not l.stopped order by l.id limit 1;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  c1 := public.sign_supply_contract('own.1', 'bread', lid, 30, 'NOK');
  c2 := public.sign_supply_contract('own.1', 'bread', lid, 30, 'NOK');
  if c1 ->> 'id' <> c2 ->> 'id' or (c2 ->> 'unitsPerWeek')::int <> 30 then raise exception 'a repeated sign made another deal: % %', c1, c2; end if;
  if (select count(*) from public.supply_contracts where buyer_id = pg_temp.id('buyer')) <> 1 then raise exception 'more than one deal was written'; end if;
  perform private.run_supply_week(wk);
  perform private.run_supply_week(wk);
  select * into p from pg_temp.paid('buyer', 'supply_purchase');
  if p.n <> 1 or p.total >= 0 or p.total < -30 * 1000 then raise exception 'the buyer was charged % times, % in all', p.n, p.total; end if;
  if exists (select 1 from public.settlements s join public.profiles pr on pr.id = s.recipient_id where pr.is_bot) then
    raise exception 'a world-run supplier was paid';
  end if;
  if jsonb_array_length(public.my_supply_contracts() -> 'active') <> 1 then raise exception 'the buyer does not see its deal'; end if;
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'bread', %L, 10, 'SEK')$q$, lid), 'currency_mismatch');
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'bread', %L, 0, 'NOK')$q$, lid), 'invalid_units');
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'beer', %L, 10, 'NOK')$q$, lid), 'not_found');
end $$;

-- A player's company offers what its trade produces at the market price; sending the same set again changes nothing.
do $$
declare mine jsonb; l public.supply_listings;
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  mine := public.sync_supply_offers(pg_temp.offer());
  mine := public.sync_supply_offers(pg_temp.offer());
  if jsonb_array_length(mine) <> 1 then raise exception 'the seller has % offers', jsonb_array_length(mine); end if;
  select * into l from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  if l.unit_value <> 1000 or l.capacity_per_week <> 100 or l.line_id <> 'bread' or l.currency <> 'NOK' then raise exception 'the offer was written wrongly: %', l; end if;
  if (select count(*) from public.supply_listings where owner_id = pg_temp.id('seller')) <> 1 then raise exception 'the offer was written twice'; end if;
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.7', 'bread', %L, 10, 'NOK')$q$, l.id), 'own_listing');
end $$;

-- Prices outside the range around the market price, offers that are too large and lines the trade does not produce are refused.
do $$
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"unitValue": 2000.01}')), 'price_outside_market');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"unitValue": 499.99}')), 'price_outside_market');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"unitValue": 50000000}')), 'price_outside_market');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"unitValue": "1000"}')), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"capacity": 501}')), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"capacity": 0}')), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"lineID": "beer"}')), 'not_supplied');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"currency": "XXX"}')), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"companyName": ""}')), 'invalid_listing');
  perform pg_temp.expect_error($q$select public.sync_supply_offers('{"a": 1}'::jsonb)$q$, 'invalid_listing');
  if (select unit_value from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped) <> 1000 then raise exception 'a refused price was kept'; end if;
  perform public.sync_supply_offers(pg_temp.offer('{"unitValue": 1500}'));
  if (select unit_value from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped) <> 1500 then raise exception 'a price inside the range was not taken'; end if;
  perform public.sync_supply_offers(pg_temp.offer('{"unitValue": 1000}'));
end $$;

-- An offer written around the checks cannot be bought.
do $$
declare bad uuid;
begin
  insert into public.supply_listings (owner_id, company_key, company_name, trade_id, line_id, capacity_per_week, unit_value, currency, clean_weeks)
    values (pg_temp.id('other'), 'own.3', 'Dear Brewery', 'brewery', 'beer', 400, 900000, 'NOK', 12) returning id into bad;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'beer', %L, 100, 'NOK')$q$, bad), 'price_outside_market');
  update public.supply_listings set unit_value = 1000, capacity_per_week = 900000 where id = bad;
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'beer', %L, 100, 'NOK')$q$, bad), 'price_outside_market');
  update public.supply_listings set stopped = true where id = bad;
end $$;

-- Buying from a real player's company: the seller hears of the buyer once and is paid once for the week; the buyer pays the same.
do $$
declare lid uuid; c jsonb; wk date := date_trunc('week', now())::date; s record; b record; before numeric;
begin
  select id into lid from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  select total into before from pg_temp.paid('buyer', 'supply_purchase');
  perform pg_temp.as_user(pg_temp.id('buyer'));
  c := public.sign_supply_contract('own.2', 'bread', lid, 15, 'NOK');
  c := public.sign_supply_contract('own.2', 'bread', lid, 15, 'NOK');
  if (c ->> 'unitsPerWeek')::int <> 15 or (c ->> 'unitPrice')::numeric <> 1000 then raise exception 'the deal reads %', c; end if;
  -- A new supplier takes twenty units a week at first, whatever is asked.
  perform pg_temp.as_user(pg_temp.id('other'));
  c := public.sign_supply_contract('own.4', 'bread', lid, 400, 'NOK');
  if (c ->> 'unitsPerWeek')::int <> 5 or (c ->> 'need')::int <> 400 then raise exception 'a new supplier took %', c; end if;
  perform private.run_supply_week(wk);
  perform private.run_supply_week(wk);
  select * into s from pg_temp.paid('seller', 'supply_sale');
  select * into b from pg_temp.paid('buyer', 'supply_purchase');
  if s.n <> 2 or s.total <= 0 or s.total > 20 * 1000 then raise exception 'the seller was paid % times, % in all', s.n, s.total; end if;
  if (select count(*) from public.settlements where recipient_id = pg_temp.id('seller') and kind = 'supply_sale' and ref = (c ->> 'id') || ':' || wk) <> 1 then
    raise exception 'one deal paid the seller more than once for the week';
  end if;
  if -(b.total - before) + -(select coalesce(sum(amount), 0) from public.settlements where recipient_id = pg_temp.id('other') and kind = 'supply_purchase') <> s.total then
    raise exception 'the seller got % but the buyers paid something else', s.total;
  end if;
  if (select n from pg_temp.paid('seller', 'supply_notice')) <> 2 then raise exception 'the seller heard of its buyers % times', (select n from pg_temp.paid('seller', 'supply_notice')); end if;
  if (select (public.my_supply_contracts() ->> 'asSupplier')::int from (select pg_temp.as_user(pg_temp.id('seller'))) x) <> 2 then
    raise exception 'the seller does not count its buyers';
  end if;
end $$;

-- Ending early moves the fee once; ending again does nothing, and the deal cannot be reopened straight away.
do $$
declare lid uuid;
begin
  select id into lid from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform public.end_supply_contract('own.2', 'bread');
  perform public.end_supply_contract('own.2', 'bread');
  if (select total from pg_temp.paid('buyer', 'supply_end_fee')) <> -30000 or (select n from pg_temp.paid('buyer', 'supply_end_fee')) <> 1 then
    raise exception 'the buyer paid the fee wrongly: %', (select total from pg_temp.paid('buyer', 'supply_end_fee'));
  end if;
  if (select total from pg_temp.paid('seller', 'supply_end_fee')) <> 30000 or (select n from pg_temp.paid('seller', 'supply_end_fee')) <> 1 then
    raise exception 'the seller got the fee wrongly';
  end if;
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.2', 'bread', %L, 15, 'NOK')$q$, lid), 'too_soon');
end $$;

-- Calls are counted per day.
do $$
declare lid uuid;
begin
  select l.id into lid from public.supply_listings l where l.line_id = 'wine' and l.currency = 'NOK' and not l.stopped order by l.id limit 1;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  update private.supply_calls set n = 120 where user_id = pg_temp.id('buyer') and kind = 'sign';
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'wine', %L, 10, 'NOK')$q$, lid), 'rate_limited');
  update private.supply_calls set n = 3000 where user_id = pg_temp.id('buyer') and kind = 'market';
  perform pg_temp.expect_error($q$select public.supply_market(array['NOK'])$q$, 'rate_limited');
  perform pg_temp.as_user(pg_temp.id('seller'));
  update private.supply_calls set n = 300 where user_id = pg_temp.id('seller') and kind = 'offers';
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer()), 'rate_limited');
  delete from private.supply_calls;
end $$;

-- A company that stops offering takes its offer down, and its buyers are told once.
do $$
declare f jsonb;
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  if jsonb_array_length(public.sync_supply_offers('[]'::jsonb)) <> 0 then raise exception 'the offer stayed up'; end if;
  if exists (select 1 from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped) then raise exception 'the offer is still open'; end if;
  perform pg_temp.as_user(pg_temp.id('other'));
  f := public.my_supply_contracts();
  if jsonb_array_length(f -> 'fallbacks') <> 1 or f -> 'fallbacks' -> 0 ->> 'endReason' <> 'stopped' then raise exception 'the buyer was not told: %', f; end if;
  if jsonb_array_length(public.my_supply_contracts() -> 'fallbacks') <> 0 then raise exception 'the buyer was told twice'; end if;
end $$;

-- A barred player cannot trade.
do $$
declare lid uuid;
begin
  select l.id into lid from public.supply_listings l where l.line_id = 'wine' and l.currency = 'NOK' and not l.stopped order by l.id limit 1;
  insert into public.convictions (player_id, kind, summary, trade_ban_until)
    values (pg_temp.id('buyer'), (enum_range(null::public.conviction_kind))[1], 'Barred for the test.', now() + interval '7 days');
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform pg_temp.expect_error(format($q$select public.sign_supply_contract('own.1', 'wine', %L, 10, 'NOK')$q$, lid), 'barred');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer()), 'barred');
end $$;
