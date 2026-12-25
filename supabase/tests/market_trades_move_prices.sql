\ir fixtures/market.sql
create function pg_temp.person(p_link text default null) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, left('T ' || translate(u::text, '0123456789abcdef-', 'bcdghjkmnpqrvlyz'), 20), true, now() - interval '40 days', 'NO', now());
  if p_link is not null then update public.profiles set link_key = p_link where id = u; end if;
  return u;
end $$;

create function pg_temp.sale(p_seller uuid, p_buyer uuid, p_units int) returns void language sql as $$
  insert into public.player_market_trades (seller_id, buyer_id, kind, country_code, subject, quantity, unit_price, total, fee)
    select p_seller, p_buyer, 'goods', 'NO', 'good:logs', p_units, private.goods_price('NO', 'logs'), p_units * private.goods_price('NO', 'logs'),
           round(p_units * private.goods_price('NO', 'logs') * 0.03, 2);
$$;

create function pg_temp.stock(p_seller uuid, p_units int) returns void language sql as $$
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value)
    values (p_seller, 'stockLot', nextval('private.holding_ids'), 'logs', p_units, p_units);
  insert into public.player_market_listings (seller_id, kind, country_code, currency, good, quantity_listed, quantity, unit_price, expires_at)
    values (p_seller, 'goods', 'NO', 'NOK', 'logs', p_units, p_units, private.goods_price('NO', 'logs'), now() + interval '7 days');
$$;

create function pg_temp.day() returns numeric language plpgsql as $$
begin
  update private.goods_prices set updated_at = now() - interval '1 day' where country_code = 'NO' and good = 'logs';
  perform private.goods_market_update();
  return private.goods_price('NO', 'logs');
end $$;

create function pg_temp.calm() returns numeric language plpgsql as $$
begin
  delete from public.player_market_trades where subject = 'good:logs';
  delete from public.player_market_listings where good = 'logs';
  update private.goods_prices set price = base, demand = baseline, supply = baseline where country_code = 'NO' and good = 'logs';
  return private.goods_price('NO', 'logs');
end $$;

do $$
declare p0 numeric; p numeric; lim numeric; big int; seller uuid; a uuid; b uuid; i int;
begin
  select daily_limit into lim from private.market_classes where class = 'raw';
  select greatest(1000, baseline * 10)::int into big from private.goods_prices where country_code = 'NO' and good = 'logs';
  p0 := pg_temp.calm();

  seller := pg_temp.person();
  for i in 1..20 loop perform pg_temp.sale(seller, pg_temp.person(), big); end loop;
  p := pg_temp.day();
  if p <= p0 then raise exception 'players buying must raise the price: % %', p0, p; end if;
  if p > p0 * (1 + lim) + 0.01 then raise exception 'the price rose past the daily limit: % %', p0, p; end if;

  p0 := pg_temp.calm();
  for i in 1..20 loop perform pg_temp.stock(pg_temp.person(), big); end loop;
  p := pg_temp.day();
  if p >= p0 then raise exception 'players stocking the market must lower the price: % %', p0, p; end if;
  if p < p0 * (1 - lim) - 0.01 then raise exception 'the price fell past the daily limit: % %', p0, p; end if;

  p0 := pg_temp.calm();
  seller := pg_temp.person(); a := pg_temp.person();
  for i in 1..30 loop perform pg_temp.sale(seller, a, big); end loop;
  if pg_temp.day() <> p0 then raise exception 'one buyer alone moved the price'; end if;

  p0 := pg_temp.calm();
  perform pg_temp.stock(pg_temp.person(), big);
  if pg_temp.day() <> p0 then raise exception 'one seller alone moved the price'; end if;

  p0 := pg_temp.calm();
  a := pg_temp.person(); b := pg_temp.person();
  for i in 1..30 loop perform pg_temp.stock(a, big); perform pg_temp.sale(a, b, big); perform pg_temp.stock(b, big); perform pg_temp.sale(b, a, big); end loop;
  if pg_temp.day() <> p0 then raise exception 'two friends moved the price'; end if;

  p0 := pg_temp.calm();
  for i in 1..10 loop perform pg_temp.stock(pg_temp.person('one-owner'), big); end loop;
  if pg_temp.day() <> p0 then raise exception 'linked accounts moved the price'; end if;
end $$;
