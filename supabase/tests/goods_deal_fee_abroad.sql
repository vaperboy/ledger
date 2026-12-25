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

do $$
declare sam uuid := gen_random_uuid(); bea uuid; lst uuid; bal numeric;
begin
  insert into auth.users (id, aud, role) values (sam, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (sam, 'Sam Abroad', true, 'US', now() - interval '40 days', now());
  perform pg_temp.fund(sam, 1000000000);
  if private.wallet_currency(sam) <> 'USD' then raise exception 'wallet'; end if;
  bea := pg_temp.mk('Bea Buyer');
  perform pg_temp.firm(sam, 'own.1', 'bakery');
  perform pg_temp.firm(bea, 'own.1', 'cafe');
  insert into public.player_market_base_prices (country_code, subject, price) values ('NO', 'good:flour', 10) on conflict do nothing;
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity) values (sam, 'stockLot', 1, 'flour', 100);
  insert into public.player_market_listings (seller_id, kind, country_code, currency, good, quantity_listed, quantity, unit_price, expires_at)
    values (sam, 'goods', 'NO', 'NOK', 'flour', 100, 100, 10, now() + interval '30 days') returning id into lst;
  perform pg_temp.as_user(sam);
  bal := private.money_balance(sam);
  perform public.goods_deal_offer('own.1', bea, 'own.1', lst, 30);
  if bal - private.money_balance(sam) <> private.city_num('serviceOfferFee') then raise exception 'offer fee abroad %', bal - private.money_balance(sam); end if;
end $$;
