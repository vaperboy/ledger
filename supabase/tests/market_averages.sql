\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
update public.player_market_rules set value = 0 where key = 'holdings.enforce';

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, link text default null) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  if link is not null then update public.profiles set link_key = link where id = u; end if;
  perform pg_temp.fund(u, 1000000000000);
  return u;
end $$;

create function pg_temp.free(p_area int) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot limit 1;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann'); ben uuid := pg_temp.mk('Ben'); cat uuid := pg_temp.mk('Cat'); dan uuid := pg_temp.mk('Dan'); eve uuid := pg_temp.mk('Eve');
  twin uuid := pg_temp.mk('Twin A', 'same'); twin2 uuid := pg_temp.mk('Twin B', 'same');
  r jsonb; p text; kd text; where_p text; base bigint; charged bigint; i int; piece record; a jsonb; lid uuid; oid uuid; trade_key text;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  if private.city_demand_mille('NO', 'oslo', 2) <> 1000 then raise exception 'demand not neutral'; end if;
  r := public.city_browse('NO', 'oslo');
  if (r -> 'areas' -> 2 ->> 'demandMille')::int <> 1000 then raise exception 'browse demand missing %', r -> 'areas' -> 2; end if;

  p := pg_temp.free(2);
  select kind into kd from public.city_places where id = p;

  for i in 1 .. 20 loop
    insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille, place_id, amount) values ('NO', 'oslo', 2, kd, 'own', twin, twin2, 1500, p, 5);
    insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille, place_id, amount) values ('NO', 'oslo', 2, kd, 'own', twin2, twin, 1500, p, 5);
    insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille, place_id, amount) values ('NO', 'oslo', 2, kd, 'own', ann, ben, 1500, p, 5);
  end loop;
  r := public.place_market(p, 'own');
  if r ->> 'price' is not null or r ->> 'scope' <> 'none' or (r ->> 'deals')::int > 1 or jsonb_array_length(r -> 'sales') <> 1 then raise exception 'wash trades made an average %', r; end if;

  insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille, place_id, amount) values
    ('NO', 'oslo', 2, kd, 'own', cat, dan, 1100, p, 1100), ('NO', 'oslo', 2, kd, 'own', eve, dan, 1200, p, 1200), ('NO', 'oslo', 2, kd, 'own', dan, ann, 900, p, 900);
  r := public.place_market(p, 'own');
  if (r ->> 'price')::numeric <> 1150 or (r ->> 'deals')::int <> 4 or r ->> 'scope' <> 'area' or (r ->> 'low')::numeric <> 900 or (r ->> 'high')::numeric <> 1500
     or jsonb_array_length(r -> 'sales') <> 3 then raise exception 'median wrong %', r; end if;
  update private.city_deals set mille = 9000 where seller is not null;
  r := public.place_market(p, 'own');
  if (r ->> 'price')::numeric <> 1500 then raise exception 'ceiling ignored %', r; end if;
  update private.city_deals set area = 3, place_id = null;
  r := public.place_market(p, 'own');
  if r ->> 'scope' <> 'country' or r ->> 'price' is null then raise exception 'did not widen to the country %', r; end if;
  delete from private.city_deals;

  if private.demand_mille(0, 0) <> 1000 or private.demand_mille(2, 2) <> 1000 or private.demand_mille(7, 2) <> 1100 or private.demand_mille(500, 0) <> 1300
     or private.demand_mille(0, 500) <> 850 then raise exception 'demand bounds wrong'; end if;

  insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille)
    select 'NO', 'oslo', 2, kd, 'lease', u, null, 1000 from unnest(array[ben, cat, dan, eve, twin, twin2]) u;
  if private.city_demand_mille('NO', 'oslo', 2) <> private.demand_mille(5, 0) then raise exception 'linked accounts counted twice %', private.city_demand_mille('NO', 'oslo', 2); end if;

  select base_rent into base from public.city_places where id = p;
  r := public.city_lease(gen_random_uuid(), p);
  if (r ->> 'monthlyRent')::bigint <> base * private.demand_mille(5, 0) / 1000 then raise exception 'rent did not follow demand % %', r, base; end if;
  if not exists (select 1 from private.city_deals where buyer = ann and tenure = 'lease' and mille > 1000) then raise exception 'lease not recorded'; end if;

  p := pg_temp.free(2);
  select base_price into base from public.city_places where id = p;
  charged := base * private.city_demand_mille('NO', 'oslo', 2) / 1000;
  perform pg_temp.as_user(ben);
  r := public.city_buy(gen_random_uuid(), p, charged);
  if (r ->> 'charged')::bigint <> charged or charged <= base then raise exception 'price did not follow demand % %', r, base; end if;
  if not exists (select 1 from private.city_deals where buyer = ben and tenure = 'own' and seller is null) then raise exception 'buy not recorded'; end if;

  delete from private.city_deals;
  perform pg_temp.as_user(ann);
  insert into private.company_deals (trade, country_code, buyer, seller, mille) values ('bakery', 'NO', twin, twin2, 1500), ('bakery', 'NO', twin2, twin, 1500), ('bakery', 'NO', ann, ben, 1500);
  a := public.company_price('bakery', 'NO');
  if a ->> 'price' is not null or (a ->> 'deals')::int <> 1 or a ->> 'scope' <> 'none' then raise exception 'company wash %', a; end if;
  insert into private.company_deals (trade, country_code, buyer, seller, mille) values ('bakery', 'NO', cat, dan, 800), ('bakery', 'NO', eve, dan, 900);
  a := public.company_price('bakery', 'NO');
  if (a ->> 'price')::numeric <> 900 or (a ->> 'deals')::int <> 3 or a ->> 'scope' <> 'country' then raise exception 'company median %', a; end if;
  if public.company_price('bakery', 'SE') ->> 'scope' <> 'all' then raise exception 'company not widened'; end if;

  insert into public.company_listings (owner_id, company_key, company_name, trade, country, currency, value, ask, snapshot, expires_at)
    values (ben, 'own.1', 'Bake', 'cafe', 'NO', 'NOK', 1000, 1200, '{}', now() + interval '5 days') returning id into lid;
  insert into public.company_offers (listing_id, buyer_id, price) values (lid, cat, 1100) returning id into oid;
  update public.company_offers set status = 'accepted' where id = oid;
  if not exists (select 1 from private.company_deals where trade = 'cafe' and mille = 1100 and buyer = cat and seller = ben) then raise exception 'company sale not recorded'; end if;
  a := public.company_price('cafe', 'NO');
  if (a ->> 'asking')::numeric <> 1200 then raise exception 'company asking %', a; end if;

  for i in 1 .. 4 loop
    perform pg_temp.as_user(case i when 1 then ann when 2 then ben when 3 then cat else dan end);
    r := pg_temp.pmc('plot', 'NO', null, jsonb_build_array(jsonb_build_object('kind', 'plot', 'id', 7000 + i)), 1, 1000 + 100 * i, null, null, 1000 + 100 * i, gen_random_uuid());
    update public.player_holdings set value = 1000 where kind = 'plot' and item_id = 7000 + i;
    update private.listing_worths set value = 1000 where listing_id = (r ->> 'id')::uuid;
    if i < 4 then
      perform pg_temp.as_user(eve);
      if i = 2 then perform pg_temp.as_user(twin); elsif i = 3 then perform pg_temp.as_user(twin2); end if;
      perform pg_temp.pmb((r ->> 'id')::uuid, gen_random_uuid());
    end if;
  end loop;
  perform pg_temp.as_user(ann);
  a := public.property_market('plot', 'NO');
  if (a ->> 'deals')::int <> 3 or (a ->> 'price')::numeric <> 1200 or (a ->> 'asking')::numeric <> 1400 then raise exception 'plot average %', a; end if;
  a := public.listing_market((r ->> 'id')::uuid);
  if (a ->> 'price')::numeric <> 1200 then raise exception 'listing average %', a; end if;

  insert into public.auctions (def_id, serial, seller_id, start_price, ends_at, duration_hours, status, sold_for, winner_id, currency)
    select 'abacus', n, s, 10, now() - interval '1 day', 24, 'sold', price, w, private.wallet_currency(ann)
      from (values (1, twin, twin2, 100000), (2, twin2, twin, 100000), (3, ann, ben, 500), (4, cat, dan, 300), (5, eve, dan, 400)) v(n, s, w, price);
  a := public.auction_market('abacus');
  if (a ->> 'deals')::int <> 3 or (a ->> 'price')::numeric <> 400 then raise exception 'auction average %', a; end if;

  perform pg_temp.as_user(ann);
  select design into trade_key from public.home_designs order by design limit 1;
  a := public.home_average(trade_key, 'NO');
  if a ->> 'price' is not null or a ->> 'scope' <> 'none' then raise exception 'home average from nothing %', a; end if;
  insert into public.home_listings (seller_id, buyer_id, request_id, building_id, design, class, country_code, city, title, currency, value, price, package, status, expires_at, sold_at)
    select s, w, gen_random_uuid(), n, trade_key, 'house', 'NO', 'oslo', 'Home', 'NOK', price, price, '{}', 'sold', now() + interval '5 days', now() - interval '1 day'
      from (values (1, twin, twin2, 100000), (2, twin2, twin, 100000), (3, ann, ben, 500), (4, cat, dan, 300), (5, eve, dan, 400)) v(n, s, w, price);
  a := public.home_average(trade_key, 'NO');
  if (a ->> 'deals')::int <> 3 or (a ->> 'price')::numeric <> 400 or a ->> 'scope' <> 'country' then raise exception 'home average %', a; end if;
  if has_function_privilege('anon', 'public.home_average(text, text)', 'execute') then raise exception 'anon can read home average'; end if;

  if has_function_privilege('authenticated', 'private.city_demand_mille(text, text, int)', 'execute') then raise exception 'private function exposed'; end if;
  if has_function_privilege('anon', 'public.place_market(text, text)', 'execute') then raise exception 'anon can read'; end if;
end $$;
