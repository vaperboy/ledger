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

create temp table oe_cast (k text primary key, id uuid);
insert into oe_cast values ('seller', pg_temp.mk_player('Larsen Farms')), ('lean', pg_temp.mk_player('Kyst Bakery')),
  ('normal', pg_temp.mk_player('Fjord Cafe')), ('generous', pg_temp.mk_player('Nord Deli'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from oe_cast where k = $1 $$;
create function pg_temp.mp() returns numeric language sql as $$ select private.supply_market_price('NOK') $$;

create function pg_temp.offer(uv numeric) returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('companyKey', 'own.1', 'companyName', 'Larsen Farms', 'tradeID', 'bakery', 'lineID', 'bread',
                                              'capacity', 100, 'currency', 'NOK', 'city', 'Oslo', 'unitValue', uv));
$$;

create function pg_temp.ask(buyer text, need int, g text) returns uuid language plpgsql as $$
begin
  perform pg_temp.as_user(pg_temp.id(buyer));
  return public.send_supply_offer(pg_temp.id('seller'), 'own.1', 'own.1', 'bread', need, g);
end $$;

create function pg_temp.contract(buyer text) returns public.supply_contracts language sql as $$
  select c from public.supply_contracts c where c.buyer_id = pg_temp.id(buyer) and c.ended_at is null
$$;

do $$
declare fn text;
begin
  foreach fn in array array['public.send_supply_offer(uuid, text, text, text, int, text)', 'public.update_supply_contract(text, text, int, text)', 'public.end_desk_supply(uuid)'] loop
    if has_function_privilege('anon', fn, 'execute') then raise exception 'anon may call %', fn; end if;
    if not has_function_privilege('authenticated', fn, 'execute') then raise exception 'a player may not call %', fn; end if;
  end loop;
  if has_function_privilege('authenticated', 'private.supply_follow_listing_price()', 'execute') then raise exception 'a player may call the price follower'; end if;
  if private.supply_order_units(20, 'lean') <> 18 or private.supply_order_units(20, 'normal') <> 20 or private.supply_order_units(20, 'generous') <> 24 then
    raise exception 'generosity gives %, %, %', private.supply_order_units(20, 'lean'), private.supply_order_units(20, 'normal'), private.supply_order_units(20, 'generous');
  end if;
end $$;

do $$
declare price numeric := round(pg_temp.mp() * 1.1, 2); r public.desk_requests; rid uuid; e jsonb;
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform public.sync_supply_offers(pg_temp.offer(price));
  perform pg_temp.as_user(pg_temp.id('lean'));
  perform pg_temp.expect_error(format('select public.send_supply_offer(%L, %L, %L, %L, 10, %L)', pg_temp.id('seller'), 'own.1', 'own.1', 'bread', 'huge'), 'invalid_request');
  perform pg_temp.expect_error(format('select public.send_supply_offer(%L, %L, %L, %L, 0, %L)', pg_temp.id('seller'), 'own.1', 'own.1', 'bread', 'lean'), 'invalid_request');
  perform pg_temp.expect_error(format('select public.send_supply_offer(%L, %L, %L, %L, 10, %L)', pg_temp.id('seller'), 'own.1', 'own.1', 'beer', 'lean'), 'no_listing');
  rid := pg_temp.ask('lean', 10, 'lean');
  select * into r from public.desk_requests where id = rid;
  if r.quantity <> 9 or r.price <> price or r.generosity <> 'lean' or r.need <> 10 or r.weeks <> 156 then raise exception 'a lean ask reads %', r; end if;
  rid := pg_temp.ask('normal', 6, 'normal');
  if (select quantity from public.desk_requests where id = rid) <> 6 then raise exception 'a normal ask is not the need'; end if;
  rid := pg_temp.ask('generous', 10, 'generous');
  if (select quantity from public.desk_requests where id = rid) <> 12 then raise exception 'a generous ask is not 120 percent of the need'; end if;
  perform pg_temp.as_user(pg_temp.id('seller'));
  e := (select x from jsonb_array_elements(public.desk_inbox()) x where x ->> 'id' = rid::text);
  if e ->> 'generosity' <> 'generous' or (e ->> 'need')::int <> 10 or (e ->> 'price')::numeric <> price or (e ->> 'quantity')::int <> 12 then raise exception 'the supplier sees %', e; end if;
  perform pg_temp.expect_error(format('select public.answer_desk_request(%L, %L, %s)', rid, 'counter', price), 'invalid_request');
end $$;

do $$
declare rid uuid; c public.supply_contracts; price numeric := round(pg_temp.mp() * 1.1, 2); newer numeric := round(pg_temp.mp() * 1.25, 2);
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  for rid in select id from public.desk_requests where seller_id = pg_temp.id('seller') and status = 'pending' and product = 'bread' and buyer_id in (pg_temp.id('lean'), pg_temp.id('normal')) loop
    if public.answer_desk_request(rid, 'accept') ->> 'status' <> 'accepted' then raise exception 'accepting failed'; end if;
  end loop;
  c := pg_temp.contract('lean');
  if c.id is null or c.units_per_week <> 9 or c.unit_price <> price or c.ends_at is not null or c.generosity <> 'lean' or c.need <> 10 then raise exception 'the lean contract reads %', c; end if;
  perform public.sync_supply_offers(pg_temp.offer(newer));
  if (pg_temp.contract('lean')).unit_price <> newer or (pg_temp.contract('normal')).unit_price <> newer then raise exception 'running contracts did not take the supplier price'; end if;
  if (select q.price from public.desk_requests q where q.buyer_id = pg_temp.id('generous') and q.status = 'pending') <> newer then raise exception 'an open ask did not take the supplier price'; end if;
  update public.supply_contracts set ends_at = now() - interval '1 day' where buyer_id = pg_temp.id('lean') and ended_at is null;
  perform private.desk_expire();
  if (pg_temp.contract('lean')).id is null then raise exception 'a supply contract ended with time'; end if;
end $$;

do $$
declare c jsonb; rid uuid; room int; l public.supply_listings;
begin
  perform pg_temp.as_user(pg_temp.id('lean'));
  c := public.update_supply_contract('own.1', 'bread', 10, 'generous');
  if (c ->> 'unitsPerWeek')::int <> 12 or c ->> 'generosity' <> 'generous' then raise exception 'switching to generous gave %', c; end if;
  select * into l from public.supply_listings where owner_id = pg_temp.id('seller') and not stopped;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id) + 12;
  c := public.update_supply_contract('own.1', 'bread', 1000, 'normal');
  if (c ->> 'unitsPerWeek')::int <> room then raise exception 'a big need was not held to the supplier room: % of %', c ->> 'unitsPerWeek', room; end if;
  perform pg_temp.expect_error(format('select public.update_supply_contract(%L, %L, 10, %L)', 'own.1', 'beer', 'normal'), 'not_found');
  perform pg_temp.expect_error(format('select public.update_supply_contract(%L, %L, 10, %L)', 'own.1', 'bread', 'more'), 'invalid_request');
  perform public.update_supply_contract('own.1', 'bread', 10, 'lean');
  if (pg_temp.contract('lean')).units_per_week <> 9 then raise exception 'going back to lean did not shrink the order'; end if;

  rid := (select id from public.desk_requests where buyer_id = pg_temp.id('lean') and status = 'accepted');
  perform pg_temp.as_user(pg_temp.id('normal'));
  perform pg_temp.expect_error(format('select public.end_desk_supply(%L)', rid), 'not_found');
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform private.money_post(private.money_wallet(pg_temp.id('seller')), 1000000, 'test_fund', 'end-fee');
  if (public.end_desk_supply(rid) ->> 'ended')::int <> 1 then raise exception 'the supplier could not end the supply'; end if;
  if (public.end_desk_supply(rid) ->> 'ended')::int <> 0 then raise exception 'ending twice ended something'; end if;
  if (pg_temp.contract('lean')).id is not null or (pg_temp.contract('normal')).id is null then raise exception 'ending one supply touched the wrong contracts'; end if;
  if not exists (select 1 from public.supply_contracts where buyer_id = pg_temp.id('lean') and end_reason = 'stopped') then raise exception 'the ended supply has no reason'; end if;
end $$;
