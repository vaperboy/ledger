\ir fixtures/market.sql
create function pg_temp.person(p_link text default null) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, left('P ' || translate(u::text, '0123456789abcdef-', 'bcdghjkmnpqrvlyz'), 20), true, now() - interval '40 days', 'NO', now());
  if p_link is not null then update public.profiles set link_key = p_link where id = u; end if;
  return u;
end $$;

create function pg_temp.sale(p_seller uuid, p_buyer uuid, p_model text, p_price numeric) returns void language sql as $$
  insert into public.player_market_trades (seller_id, buyer_id, kind, country_code, subject, quantity, unit_price, total, fee)
    values (p_seller, p_buyer, 'equipmentOrVehicle', 'NO', 'model:' || p_model, 1, p_price, p_price, round(p_price * 0.03, 2));
$$;

create function pg_temp.ask(p_key text) returns jsonb language sql as $$
  select public.market_prices('NO', array[p_key]) -> 'items' -> 0;
$$;

create function pg_temp.settle(p_key text) returns numeric language plpgsql as $$
begin
  update private.goods_prices set updated_at = now() - interval '10 days' where country_code = 'NO' and good = p_key;
  perform private.goods_market_update();
  return private.goods_price('NO', p_key);
end $$;

do $$
declare me uuid := pg_temp.person(); q jsonb; base numeric; used numeric; model text; key text; car numeric; up numeric; down numeric; i int; a uuid; b uuid;
begin
  perform set_config('request.jwt.claim.sub', me::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  used := private.pm_num('used.base_factor');
  select substr(subject, 7), price into model, base from public.player_market_base_prices where country_code = 'NO' and subject like 'model:eq.%' order by subject limit 1;
  key := 'model:' || model;

  q := pg_temp.ask(key);
  if not (q ->> 'estimated')::boolean or (q ->> 'price')::numeric <> base or (q ->> 'buy')::numeric <> base or (q ->> 'forSale')::int <> 0 or q -> 'rent' <> 'null'::jsonb then
    raise exception 'no sales must give the estimated catalogue value: %', q;
  end if;
  if pg_temp.settle(key) <> base then raise exception 'a price moved with no one trading'; end if;

  a := pg_temp.person('same-owner'); b := pg_temp.person('same-owner');
  for i in 1..10 loop perform pg_temp.sale(a, b, model, round(base * used * 1.35, 2)); end loop;
  if not (pg_temp.ask(key) ->> 'estimated')::boolean then raise exception 'sales between linked accounts counted'; end if;
  a := pg_temp.person(); b := pg_temp.person();
  for i in 1..10 loop perform pg_temp.sale(a, b, model, round(base * used * 1.35, 2)); end loop;
  perform pg_temp.sale(pg_temp.person(), pg_temp.person(), model, base * 20);
  perform pg_temp.sale(pg_temp.person(), pg_temp.person(), model, base * 20);
  perform pg_temp.sale(pg_temp.person(), pg_temp.person(), model, base * 20);
  if not (pg_temp.ask(key) ->> 'estimated')::boolean then raise exception 'one repeated pair or wild prices made an average: %', pg_temp.ask(key); end if;
  delete from public.player_market_trades where subject = key;

  for i in 1..4 loop perform pg_temp.sale(pg_temp.person(), pg_temp.person(), model, round(base * used * 1.2, 2)); end loop;
  q := pg_temp.ask(key);
  if (q ->> 'estimated')::boolean or abs((q ->> 'buy')::numeric - base * 1.2) > base * 0.001 or abs((q ->> 'sell')::numeric - base * 1.2 * 0.97) > base * 0.001 then
    raise exception 'averages from clean sales: % of %', q, base;
  end if;
  up := pg_temp.settle(key);
  if up <= base or up > base * power(1.015, 10) + 0.01 then raise exception 'clean sales must move the price within the daily limit: % %', base, up; end if;

  select price into car from public.player_market_base_prices where country_code = 'NO' and subject = 'lux:c15';
  for i in 1..30 loop
    perform set_config('request.jwt.claim.sub', pg_temp.person()::text, true);
    perform public.report_goods_week(1, '{"lux:c15":{"wanted":1000,"bought":1000}}');
  end loop;
  up := pg_temp.settle('lux:c15');
  if up <= car or up > car * power(1.03, 10) + 0.01 then raise exception 'a shortage must raise the price within the limit: % %', car, up; end if;
  if (pg_temp.ask('lux:c15') ->> 'wanted')::int <= 0 then raise exception 'wanted is not counted'; end if;

  delete from private.market_reports;
  for i in 1..30 loop
    perform set_config('request.jwt.claim.sub', pg_temp.person()::text, true);
    perform public.report_goods_week(1, '{"lux:c15":{"produced":1000}}');
  end loop;
  update private.goods_prices set demand = baseline, supply = baseline where country_code = 'NO' and good = 'lux:c15';
  down := pg_temp.settle('lux:c15');
  if down >= up then raise exception 'a surplus must lower the price: % %', up, down; end if;

  select public.market_prices('NO', array['art:' || id]) -> 'items' -> 0 into q from private.store_items where private.auction_value(id) is not null order by id limit 1;
  if q is null or not (q ->> 'estimated')::boolean or (q ->> 'price')::numeric <= 0 then raise exception 'a collectible with no sales: %', q; end if;
  if exists (select 1 from jsonb_array_elements(public.goods_market('NO') -> 'goods') x where x ->> 'good' like '%:%') then raise exception 'items leaked into the goods list'; end if;
end $$;

do $$
begin
  if not exists (select 1 from private.goods_prices where country_code = 'NO' and good like 'model:mach.%' and price > 0) then raise exception 'production machines have no shared price'; end if;
end $$;
