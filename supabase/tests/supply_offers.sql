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

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Co', 'Bakery', 'Oslo', 'NO');
  return u;
end $$;

create temp table so_cast (k text primary key, id uuid);
insert into so_cast values ('buyer', pg_temp.mk_player('Nora Buyer')), ('seller', pg_temp.mk_player('Real Baker')), ('other', pg_temp.mk_player('Third Player'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from so_cast where k = $1 $$;
create function pg_temp.mp() returns numeric language sql as $$ select private.supply_market_price('NOK') $$;

create function pg_temp.offer(extra jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('companyKey', 'own.1', 'companyName', 'Real Bakery', 'tradeID', 'bakery', 'lineID', 'bread',
                                              'capacity', 100, 'currency', 'NOK', 'city', 'Oslo') || extra);
$$;

create function pg_temp.sum_kind(k text, knd text) returns numeric language sql as $$
  select coalesce(sum(amount), 0) from public.settlements where recipient_id = pg_temp.id(k) and kind = knd;
$$;
create function pg_temp.count_kind(k text, knd text) returns int language sql as $$
  select count(*)::int from public.settlements where recipient_id = pg_temp.id(k) and kind = knd;
$$;

create function pg_temp.listing(ln text) returns public.supply_listings language sql as $$
  select l from public.supply_listings l where l.line_id = ln and l.currency = 'NOK' and not l.stopped order by l.id limit 1;
$$;

create function pg_temp.send(buyer text, lid uuid, units int, price numeric, weeks int default 8) returns uuid language plpgsql as $$
declare l public.supply_listings;
begin
  select * into l from public.supply_listings where id = lid;
  perform pg_temp.as_user(pg_temp.id(buyer));
  return public.send_desk_request('supply', l.owner_id, l.company_key, 'own.1', l.line_id, units, price, 0, 0, weeks, 0, 0.8, 0, '');
end $$;

create function pg_temp.answer(rid uuid, act text, counter numeric default null) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user((select seller_id from public.desk_requests where id = rid));
  return public.answer_desk_request(rid, act, counter);
end $$;

create function pg_temp.status(rid uuid) returns text language sql as $$ select status from public.desk_requests where id = rid $$;

create function pg_temp.age(rid uuid) returns void language sql as $$
  update public.desk_requests set created_at = now() - interval '2 hours', answered_at = case when answered_at is null then null else now() - interval '2 hours' end where id = rid;
$$;

do $$
declare fn text;
begin
  foreach fn in array array['public.supply_market(text[])', 'public.sync_supply_offers(jsonb)', 'public.end_supply_contract(text, text)', 'public.my_supply_contracts()',
                            'public.send_desk_request(text, uuid, text, text, text, int, numeric, numeric, numeric, int, int, numeric, numeric, text)',
                            'public.answer_desk_request(uuid, text, numeric)', 'public.accept_desk_counter(uuid, boolean)', 'public.post_supply_want(text, text, text, int, numeric, int)',
                            'public.withdraw_supply_want(text, text)', 'public.my_supply_wants()', 'public.supply_wants_for_me()', 'public.answer_supply_want(uuid)'] loop
    if has_function_privilege('anon', fn, 'execute') then raise exception 'anon may call %', fn; end if;
    if not has_function_privilege('authenticated', fn, 'execute') then raise exception 'a player may not call %', fn; end if;
  end loop;
  if to_regprocedure('public.sign_supply_contract(text, text, uuid, int, text)') is not null then raise exception 'a contract can still be signed without an answer'; end if;
  if to_regprocedure('public.save_supply_listing(uuid, text, text, text, text, text, text, int, int, int, int, int, int, int, numeric, text)') is not null then
    raise exception 'the tiered listing call is still there';
  end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'supply_listings' and column_name in ('price_tier', 'quality_tier')) then
    raise exception 'quality or price tiers are still stored';
  end if;
  if to_regclass('public.desk_prices') is not null then raise exception 'the one-time price list table is still there'; end if;
end $$;

do $$
declare m jsonb; lines int := (select count(distinct line_id) from public.supply_trade_lines);
begin
  delete from public.world_flags where key = 'fakes_removed';
  perform private.supply_fill();
  perform pg_temp.as_user(pg_temp.id('buyer'));
  m := public.supply_market(array['NOK']);
  if jsonb_array_length(m -> 'listings') <> lines then raise exception 'an empty market got % suppliers for % lines', jsonb_array_length(m -> 'listings'), lines; end if;
  if (m -> 'listings' -> 0) ? 'priceTier' or (m -> 'listings' -> 0) ? 'qualityTier' then raise exception 'a listing still carries a tier'; end if;
  if private.supply_fill() <> 0 then raise exception 'a second run opened more suppliers'; end if;
end $$;

do $$
declare l public.supply_listings; price numeric; rid uuid; c jsonb; wk date := date_trunc('week', now())::date;
begin
  l := pg_temp.listing('bread');
  price := private.supply_unit_price(l);
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 30, %s, 0, 0, 8, 0, 0.8, 0, %L)', 'supply', l.owner_id, l.company_key, 'own.1', 'bread', price * 3, ''), 'outside_band');
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 30, %s, 0, 0, 0, 0, 0.8, 0, %L)', 'supply', l.owner_id, l.company_key, 'own.1', 'bread', price, ''), 'invalid_request');
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 30, %s, 0, 0, 8, 0, 0.8, 0, %L)', 'goods', l.owner_id, l.company_key, 'own.1', 'bread', price, ''), 'invalid_request');
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 30, %s, 0, 0, 8, 0, 0.8, 0, %L)', 'supply', l.owner_id, l.company_key, 'own.1', 'nothing', price, ''), 'no_listing');
  rid := pg_temp.send('buyer', l.id, 30, price, 8);
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 30, %s, 0, 0, 8, 0, 0.8, 0, %L)', 'supply', l.owner_id, l.company_key, 'own.1', 'bread', price, ''), 'already_requested');
  if exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('buyer')) then raise exception 'a contract exists before the supplier answered'; end if;
  perform private.bot_desk(1);
  if pg_temp.status(rid) <> 'pending' then raise exception 'a world-run supplier answered at once'; end if;
  perform pg_temp.age(rid);
  perform private.bot_desk(2);
  if pg_temp.status(rid) <> 'accepted' then raise exception 'a world-run supplier did not take a fair offer: %', pg_temp.status(rid); end if;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  c := public.my_supply_contracts();
  if jsonb_array_length(c -> 'active') <> 1 or (c -> 'active' -> 0 ->> 'unitPrice')::numeric <> price or (c -> 'active' -> 0 ->> 'unitsPerWeek')::int <> 30
     or (c -> 'active' -> 0 ->> 'endsAt') is null then raise exception 'the contract reads %', c; end if;
  if not exists (select 1 from jsonb_array_elements(public.desk_inbox()) e where e ->> 'id' = rid::text and e ->> 'status' = 'accepted' and e ->> 'role' = 'buyer') then
    raise exception 'the buyer did not hear the answer';
  end if;
  update public.supply_contracts set signed_at = wk::timestamp at time zone 'UTC' - interval '2 days' where buyer_id = pg_temp.id('buyer');
  perform private.run_supply_week(wk);
  perform private.run_supply_week(wk);
  if pg_temp.count_kind('buyer', 'supply_purchase') <> 1 or pg_temp.sum_kind('buyer', 'supply_purchase') >= 0 or pg_temp.sum_kind('buyer', 'supply_purchase') < -30 * price then
    raise exception 'the buyer was charged % times, % in all', pg_temp.count_kind('buyer', 'supply_purchase'), pg_temp.sum_kind('buyer', 'supply_purchase');
  end if;
end $$;

do $$
declare l public.supply_listings; price numeric; rid uuid;
begin
  l := pg_temp.listing('beer');
  price := private.supply_unit_price(l);
  rid := pg_temp.send('buyer', l.id, 10, price * 0.5, 4);
  perform pg_temp.age(rid);
  perform private.bot_desk(3);
  if pg_temp.status(rid) <> 'declined' then raise exception 'a world-run supplier took a price far below its floor: %', pg_temp.status(rid); end if;
  rid := pg_temp.send('other', l.id, 10, round(price * 0.85, 2), 4);
  perform pg_temp.age(rid);
  perform private.bot_desk(4);
  if pg_temp.status(rid) <> 'countered' or (select counter_price from public.desk_requests where id = rid) <> round(price * 0.92, 2) then
    raise exception 'a world-run supplier did not counter near its floor: %', pg_temp.status(rid);
  end if;
  perform pg_temp.as_user(pg_temp.id('other'));
  perform public.accept_desk_counter(rid, true);
  if pg_temp.status(rid) <> 'accepted' or not exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('other') and listing_id = l.id and unit_price = round(price * 0.92, 2)) then
    raise exception 'taking the counter did not sign it: %', pg_temp.status(rid);
  end if;
  rid := pg_temp.send('other', l.id, 100000, price, 4);
  perform pg_temp.age(rid);
  perform private.bot_desk(6);
  if pg_temp.status(rid) <> 'declined' then raise exception 'a world-run supplier took more than its stock: %', pg_temp.status(rid); end if;
end $$;

do $$
declare mine jsonb; l public.supply_listings; mp numeric := pg_temp.mp();
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  mine := public.sync_supply_offers(pg_temp.offer());
  mine := public.sync_supply_offers(pg_temp.offer());
  if jsonb_array_length(mine) <> 1 then raise exception 'the seller has % offers', jsonb_array_length(mine); end if;
  select * into l from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  if l.unit_value <> mp or l.capacity_per_week <> 100 or l.line_id <> 'bread' or l.currency <> 'NOK' then raise exception 'the offer was written wrongly: %', l; end if;
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer(jsonb_build_object('unitValue', mp * 2.01))), 'price_outside_market');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer(jsonb_build_object('unitValue', mp * 0.49))), 'price_outside_market');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"capacity": 501}')), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.sync_supply_offers(%L)', pg_temp.offer('{"lineID": "beer"}')), 'not_supplied');
  perform public.sync_supply_offers(pg_temp.offer(jsonb_build_object('unitValue', mp * 1.2)));
  if (select unit_value from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped) <> round(mp * 1.2, 2) then raise exception 'a price inside the range was not taken'; end if;
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 5, %s, 0, 0, 8, 0, 0.8, 0, %L)', 'supply', pg_temp.id('seller'), 'own.1', 'own.1', 'bread', mp, ''), 'own_company');
end $$;

do $$
declare lid uuid; rid uuid; r jsonb; cid uuid; mp numeric := pg_temp.mp(); price numeric; wk date := date_trunc('week', now())::date;
begin
  select id into lid from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  price := round(mp * 1.1, 2);
  rid := pg_temp.send('buyer', lid, 15, price, 12);
  perform pg_temp.as_user(pg_temp.id('seller'));
  r := public.desk_inbox();
  if not exists (select 1 from jsonb_array_elements(r) e where e ->> 'id' = rid::text and e ->> 'kind' = 'supply' and e ->> 'role' = 'seller' and (e ->> 'quantity')::int = 15
                  and (e ->> 'weeks')::int = 12 and (e ->> 'price')::numeric = price and e ->> 'product' = 'bread') then
    raise exception 'the supplier sees %', r;
  end if;
  perform public.ack_desk_inbox(array[rid]);
  perform pg_temp.expect_error(format('select public.answer_desk_request(%L, %L, %s)', rid, 'counter', mp * 3), 'outside_band');
  r := public.answer_desk_request(rid, 'counter', round(mp * 1.15, 2));
  if r ->> 'status' <> 'countered' then raise exception 'counter gave %', r; end if;
  if exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('buyer') and listing_id = lid) then raise exception 'a counter signed a contract'; end if;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  r := public.desk_inbox();
  if not exists (select 1 from jsonb_array_elements(r) e where e ->> 'id' = rid::text and e ->> 'status' = 'countered' and (e ->> 'counter')::numeric = round(mp * 1.15, 2)) then
    raise exception 'the buyer sees %', r;
  end if;
  r := public.accept_desk_counter(rid, true);
  if r ->> 'status' <> 'accepted' then raise exception 'taking the counter gave %', r; end if;
  select id into cid from public.supply_contracts where buyer_id = pg_temp.id('buyer') and listing_id = lid and ended_at is null;
  if cid is null or (select unit_price from public.supply_contracts where id = cid) <> round(mp * 1.15, 2) or (select units_per_week from public.supply_contracts where id = cid) <> 15 then
    raise exception 'the contract was not signed at the countered price';
  end if;
  if (select ends_at from public.supply_contracts where id = cid) < now() + interval '83 days' then raise exception 'the contract is shorter than asked'; end if;
  perform pg_temp.as_user(pg_temp.id('seller'));
  if not exists (select 1 from jsonb_array_elements(public.desk_inbox()) e where e ->> 'id' = rid::text and e ->> 'status' = 'accepted') then
    raise exception 'the supplier did not hear the counter was taken';
  end if;
  rid := pg_temp.send('other', lid, 400, mp, 8);
  r := pg_temp.answer(rid, 'accept');
  if r ->> 'status' <> 'declined' or r ->> 'why' <> 'full' then raise exception 'a new supplier took more than its limit: %', r; end if;
  rid := pg_temp.send('other', lid, 5, mp, 8);
  r := pg_temp.answer(rid, 'accept');
  if r ->> 'status' <> 'accepted' then raise exception 'a small order was refused: %', r; end if;
  update public.supply_contracts set signed_at = wk::timestamp at time zone 'UTC' - interval '2 days' where listing_id = lid;
  perform private.run_supply_week(wk);
  perform private.run_supply_week(wk);
  if pg_temp.count_kind('seller', 'supply_sale') <> 2 or pg_temp.sum_kind('seller', 'supply_sale') <= 0 then
    raise exception 'the seller was paid % times, % in all', pg_temp.count_kind('seller', 'supply_sale'), pg_temp.sum_kind('seller', 'supply_sale');
  end if;
  if pg_temp.count_kind('seller', 'supply_notice') <> 2 then raise exception 'the seller heard of its buyers % times', pg_temp.count_kind('seller', 'supply_notice'); end if;
end $$;

do $$
declare lid uuid; rid uuid; fee numeric;
begin
  select id into lid from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform public.end_supply_contract('own.1', 'bread');
  perform public.end_supply_contract('own.1', 'bread');
  fee := pg_temp.sum_kind('seller', 'supply_end_fee');
  if pg_temp.count_kind('buyer', 'supply_end_fee') <> 1 or fee <= 0 or pg_temp.sum_kind('buyer', 'supply_end_fee') <> -fee then
    raise exception 'the end fee did not move once from the buyer to the supplier';
  end if;
  perform pg_temp.expect_error(format('select pg_temp.send(%L, %L, 10, %s, 8)', 'buyer', lid, pg_temp.mp()), 'too_soon');
end $$;

do $$
declare lid uuid; rid uuid; r jsonb;
begin
  select id into lid from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  update public.supply_contracts set ends_at = now() - interval '1 hour' where buyer_id = pg_temp.id('other') and ended_at is null;
  perform private.desk_expire();
  if exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('other') and ended_at is null) then raise exception 'a contract ran past its length'; end if;
  if not exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('other') and end_reason = 'expired') then raise exception 'the contract did not end as expired'; end if;
  rid := pg_temp.send('other', lid, 5, pg_temp.mp(), 8);
  r := pg_temp.answer(rid, 'decline');
  if r ->> 'status' <> 'declined' then raise exception 'decline gave %', r; end if;
  perform pg_temp.as_user(pg_temp.id('other'));
  if not exists (select 1 from jsonb_array_elements(public.desk_inbox()) e where e ->> 'id' = rid::text and e ->> 'status' = 'declined') then
    raise exception 'the buyer was not told of the refusal';
  end if;
  rid := pg_temp.send('other', lid, 5, pg_temp.mp(), 8);
  update public.desk_requests set created_at = now() - interval '8 days' where id = rid;
  perform public.desk_inbox();
  if pg_temp.status(rid) <> 'expired' then raise exception 'an unanswered offer did not expire'; end if;
end $$;

do $$
declare w uuid; r jsonb; mp numeric := pg_temp.mp();
begin
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform pg_temp.expect_error(format('select public.post_supply_want(%L, %L, %L, 10, %s, 8)', 'own.1', 'bread', 'NOK', mp * 5), 'invalid_request');
  perform pg_temp.expect_error(format('select public.post_supply_want(%L, %L, %L, 10, %s, 8)', 'own.9', 'bread', 'NOK', mp), 'not_found');
  perform public.post_supply_want('own.1', 'bread', 'NOK', 12, round(mp * 1.1, 2), 6);
  perform public.post_supply_want('own.1', 'bread', 'NOK', 12, round(mp * 1.1, 2), 6);
  if (select count(*) from public.supply_wants where buyer_id = pg_temp.id('buyer') and status = 'open') <> 1 then raise exception 'a second request for the same line stayed open'; end if;
  select id into w from public.supply_wants where buyer_id = pg_temp.id('buyer') and status = 'open';
  if (select count(*) from jsonb_array_elements(public.my_supply_wants()) e where e ->> 'status' = 'open') <> 1 then raise exception 'the buyer does not see its request'; end if;
  perform pg_temp.as_user(pg_temp.id('seller'));
  r := public.supply_wants_for_me();
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'lineID' <> 'bread' or (r -> 0 ->> 'units')::int <> 12 then raise exception 'the supplier sees %', r; end if;
  perform pg_temp.as_user(pg_temp.id('other'));
  if jsonb_array_length(public.supply_wants_for_me()) <> 0 then raise exception 'a player with no matching offer sees requests'; end if;
  perform pg_temp.as_user(pg_temp.id('seller'));
  r := public.answer_supply_want(w);
  if r ->> 'status' <> 'accepted' then raise exception 'answering a request gave %', r; end if;
  if (select status from public.supply_wants where id = w) <> 'filled' then raise exception 'the request stayed open'; end if;
  if not exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('buyer') and line_id = 'bread' and ended_at is null
                  and unit_price = round(mp * 1.1, 2) and units_per_week = 12) then
    raise exception 'no contract came from the request';
  end if;
end $$;

do $$
declare w uuid; ln text := (select line_id from public.supply_trade_lines where line_id not in ('bread', 'beer') order by line_id limit 1); l public.supply_listings;
begin
  l := pg_temp.listing(ln);
  perform pg_temp.as_user(pg_temp.id('other'));
  w := public.post_supply_want('own.1', ln, 'NOK', 10, private.supply_unit_price(l), 6);
  perform private.bot_desk(7);
  if (select status from public.supply_wants where id = w) <> 'open' then raise exception 'a world-run supplier answered at once'; end if;
  update public.supply_wants set created_at = now() - interval '2 hours' where id = w;
  perform private.bot_desk(8);
  if (select status from public.supply_wants where id = w) <> 'filled' then raise exception 'a world-run supplier did not answer a fair request'; end if;
  if not exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('other') and line_id = ln and ended_at is null) then raise exception 'no contract came from the request'; end if;
end $$;

do $$
declare lid uuid; rid uuid;
begin
  select id into lid from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  rid := pg_temp.send('other', lid, 5, pg_temp.mp(), 8);
  perform pg_temp.as_user(pg_temp.id('seller'));
  if jsonb_array_length(public.sync_supply_offers('[]'::jsonb)) <> 0 then raise exception 'the offer stayed up'; end if;
  perform pg_temp.as_user(pg_temp.id('other'));
  perform public.desk_inbox();
  if pg_temp.status(rid) <> 'declined' then raise exception 'an offer to a stopped supplier stayed open: %', pg_temp.status(rid); end if;
end $$;

do $$
begin
  perform pg_temp.as_user(pg_temp.id('buyer'));
  update private.supply_calls set n = 3000 where user_id = pg_temp.id('buyer') and kind = 'market';
  perform pg_temp.expect_error($q$select public.supply_market(array['NOK'])$q$, 'rate_limited');
end $$;
