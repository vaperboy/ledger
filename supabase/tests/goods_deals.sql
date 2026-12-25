\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.firm(u uuid, k text, t text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, k || ' AS', t, 'Oslo', 'NO');
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.pay_month(u uuid) returns jsonb language plpgsql as $$
declare was text := current_setting('request.jwt.claim.sub', true); r jsonb; m int; w int;
begin
  select month, week into m, w from private.rent_months where owner_id = u order by month desc limit 1;
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.rent_month(coalesce(m + 1, 24321), coalesce(w + 5, 5));
  perform set_config('request.jwt.claim.sub', coalesce(was, ''), true);
  return r;
end $$;

do $$
declare sam uuid; bea uuid; pia uuid; lst uuid; d uuid; w uuid; p public.city_places; bal bigint; theirs bigint; r jsonb;
begin
  sam := pg_temp.mk('Sam Seller'); bea := pg_temp.mk('Bea Buyer'); pia := pg_temp.mk('Pia Port');
  perform pg_temp.firm(sam, 'own.1', 'bakery');
  perform pg_temp.firm(bea, 'own.1', 'cafe');
  perform pg_temp.firm(bea, 'own.2', 'taxi');
  insert into public.player_market_base_prices (country_code, subject, price) values ('NO', 'good:flour', 10) on conflict do nothing;
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity) values (sam, 'stockLot', 1, 'flour', 100);
  insert into public.player_market_listings (seller_id, kind, country_code, currency, good, quantity_listed, quantity, unit_price, expires_at)
    values (sam, 'goods', 'NO', 'NOK', 'flour', 100, 100, 10, now() + interval '30 days') returning id into lst;

  perform pg_temp.as_user(sam);
  perform pg_temp.fails(format('select public.goods_deal_offer(''own.1'', %L, ''own.2'', %L, 5)', bea, lst), 'wrong_trade');
  perform pg_temp.fails(format('select public.goods_deal_offer(''own.1'', %L, ''own.1'', %L, 500)', bea, lst), 'not_found');
  if jsonb_array_length(public.goods_deal_prospects(lst)) < 1 then raise exception 'no prospects'; end if;
  d := public.goods_deal_offer('own.1', bea, 'own.1', lst, 30);
  perform pg_temp.fails(format('select public.goods_deal_offer(''own.1'', %L, ''own.1'', %L, 5)', bea, lst), 'already_offered');
  perform pg_temp.fails(format('select public.goods_deal_answer(%L, true)', d), 'offer_gone');

  perform pg_temp.as_user(bea);
  if jsonb_array_length(public.goods_deal_inbox() -> 'toAnswer') <> 1 then raise exception 'inbox'; end if;
  if public.goods_deal_answer(d, true) <> 'live' then raise exception 'answer'; end if;
  if not exists (select 1 from public.settlements where recipient_id = bea and label = 'A business offers to supply your company every 7 real days.') then raise exception 'offer must say real days'; end if;
  if not exists (select 1 from public.settlements where label like 'Your supply offer was accepted. A delivery goes every 7 real days, next on %. Keep the goods listed.') then raise exception 'answer must say real days'; end if;
  if (select quantity from public.player_market_listings where id = lst) <> 70 then raise exception 'first delivery missing'; end if;
  if (select delivered from public.goods_deals where id = d) <> 30 then raise exception 'count'; end if;
  perform pg_temp.fails(format('select public.goods_deal_answer(%L, true)', d), 'offer_gone');

  perform private.goods_deal_tick();
  if (select quantity from public.player_market_listings where id = lst) <> 70 then raise exception 'delivered early'; end if;
  update public.goods_deals set next_due = now() - interval '1 minute' where id = d;
  perform pg_temp.as_user(null);
  perform private.goods_deal_tick();
  if (select quantity from public.player_market_listings where id = lst) <> 40 then raise exception 'weekly delivery missing'; end if;
  if current_setting('request.jwt.claim.sub', true) <> '' then raise exception 'kept the buyer identity'; end if;

  perform pg_temp.as_user(sam);
  perform public.goods_deal_stop(d);
  if not exists (select 1 from public.settlements where label like 'The other side ends the supply after the next delivery, on %.') then raise exception 'end must say the date'; end if;
  perform pg_temp.fails(format('select public.goods_deal_stop(%L)', d), 'offer_gone');
  update public.goods_deals set next_due = now() - interval '1 minute' where id = d;
  perform pg_temp.as_user(null);
  perform private.goods_deal_tick();
  if (select quantity from public.player_market_listings where id = lst) <> 10 then raise exception 'last delivery missing'; end if;
  if (select status || ':' || end_reason from public.goods_deals where id = d) <> 'ended:seller' then raise exception 'not ended after the last delivery'; end if;
  update public.goods_deals set status = 'live', ending = false, end_reason = null, next_due = now() + interval '7 days' where id = d;

  update public.player_market_listings set unit_price = 11 where id = lst;
  for i in 1 .. 3 loop
    update public.goods_deals set next_due = now() - interval '1 minute' where id = d;
    perform private.goods_deal_tick();
  end loop;
  if (select status || ':' || end_reason from public.goods_deals where id = d) <> 'ended:stopped' then raise exception 'dearer goods still delivered'; end if;
  if not exists (select 1 from public.settlements where label = 'Deliveries failed several times in a row.') then raise exception 'stop must not say weeks'; end if;
  if (select quantity from public.player_market_listings where id = lst) <> 10 then raise exception 'paid more than agreed'; end if;

  select * into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.area = 3 and (q.kind = 'warehouse' or 'warehouse' = any (q.uses))
    and not exists (select 1 from public.city_holds x where x.place_id = q.id) order by q.id limit 1;
  if p.id is null then
    perform pg_temp.as_user(pia);
    perform public.city_browse('NO', 'oslo');
    select * into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.area = 3 and (q.kind = 'warehouse' or 'warehouse' = any (q.uses))
      and not exists (select 1 from public.city_holds x where x.place_id = q.id) order by q.id limit 1;
  end if;
  if p.id is null then raise exception 'no harbour warehouse in oslo'; end if;
  perform pg_temp.as_user(pia);
  perform pg_temp.fails(format('select public.warehouse_space_offer(%L, 2000)', p.id), 'not_found');
  insert into public.city_holds (place_id, owner_id, tenure, source) values (p.id, pia, 'own', 'city');
  perform pg_temp.fails(format('select public.warehouse_space_offer(%L, 100000)', p.id), 'price_outside_market');
  update public.city_places set floor_m2 = 200 where id = p.id;
  if private.warehouse_slots(p.id) <> 0 then raise exception 'a 200 m2 warehouse has no space to rent out'; end if;
  perform pg_temp.fails(format('select public.warehouse_space_offer(%L, 2000)', p.id), 'too_small');
  update public.city_places set floor_m2 = 600 where id = p.id;
  if private.warehouse_slots(p.id) <> 2 then raise exception '600 m2 holds two lettings: %', private.warehouse_slots(p.id); end if;
  w := public.warehouse_space_offer(p.id, 2000);
  perform pg_temp.fails(format('select public.warehouse_space_take(%L)', w), 'offer_gone');

  perform pg_temp.as_user(bea);
  bal := private.money_balance(bea); theirs := private.money_balance(pia);
  perform public.warehouse_space_take(w);
  perform pg_temp.as_user(pia);
  if (public.goods_deal_inbox() -> 'rentedOutM2' ->> p.id)::int <> 250 then raise exception 'rented out area: %', public.goods_deal_inbox() -> 'rentedOutM2'; end if;
  r := public.warehouse_space_board('NO') -> 'spaces' -> 0;
  if (r ->> 'slots')::int <> 2 or (r ->> 'floorM2')::int <> 600 or (r ->> 'spaceM2')::int <> 250 then raise exception 'area on the board: %', r; end if;
  perform pg_temp.as_user(bea);
  if private.money_balance(bea) <> bal - 2000 or private.money_balance(pia) <> theirs + 2000 then raise exception 'space money'; end if;
  perform pg_temp.as_user(pia);
  if jsonb_array_length(public.warehouse_space_board('NO') -> 'spaces' -> 0 -> 'tenants') <> 1 then raise exception 'owner sees tenants'; end if;
  perform pg_temp.as_user(bea);
  if (public.goods_deal_inbox() -> 'rentedCountries') <> '["NO"]'::jsonb then raise exception 'rented countries'; end if;
  perform pg_temp.fails(format('select public.warehouse_space_take(%L)', w), 'already_offered');
  r := public.warehouse_space_board('NO');
  if jsonb_array_length(r -> 'spaces') <> 1 or not (r -> 'spaces' -> 0 ->> 'rented')::boolean then raise exception 'board'; end if;

  perform pg_temp.pay_month(bea);
  perform pg_temp.pay_month(bea);
  if private.money_balance(bea) > bal - 4000 then raise exception 'second month not charged'; end if;
  delete from public.city_holds where place_id = p.id;
  perform private.goods_deal_tick();
  if exists (select 1 from public.warehouse_tenants) then raise exception 'tenant kept without a warehouse'; end if;
  if has_function_privilege('anon', 'public.goods_deal_inbox()', 'execute') then raise exception 'anon can read'; end if;
  if has_table_privilege('authenticated', 'public.goods_deals', 'select') then raise exception 'table open'; end if;
end $$;
