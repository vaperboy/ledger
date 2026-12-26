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
declare sam uuid; bea uuid; ben uuid; lst uuid; a jsonb; b jsonb; paid numeric; before numeric; got numeric; cpu uuid; board jsonb;
begin
  sam := pg_temp.mk('Sam Seller'); bea := pg_temp.mk('Bea Buyer'); ben := pg_temp.mk('Ben Buyer');
  perform pg_temp.firm(sam, 'own.1', 'bakery');
  perform pg_temp.firm(bea, 'own.1', 'cafe');
  perform pg_temp.firm(bea, 'own.2', 'taxi');
  perform pg_temp.firm(ben, 'own.1', 'cafe');
  insert into public.player_market_base_prices (country_code, subject, price) values ('NO', 'good:flour', 10) on conflict do nothing;
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity) values (sam, 'stockLot', 1, 'flour', 100);
  insert into public.player_market_listings (seller_id, kind, country_code, currency, good, quantity_listed, quantity, unit_price, expires_at)
    values (sam, 'goods', 'NO', 'NOK', 'flour', 50, 50, 10, now() + interval '30 days') returning id into lst;

  perform pg_temp.as_user(bea);
  perform pg_temp.fails(format('select public.goods_deal_take(''own.2'', %L, 30)', lst), 'wrong_trade');
  perform pg_temp.fails(format('select public.goods_deal_take(''own.1'', %L, 500)', lst), 'cannot_deliver');
  before := private.money_balance(bea); got := private.money_balance(sam);
  a := public.goods_deal_take('own.1', lst, 30);
  if a ->> 'status' <> 'live' or (a ->> 'delivered')::int <> 30 then raise exception 'take: %', a; end if;
  paid := before - private.money_balance(bea);
  if paid <> 300 then raise exception 'paid %', paid; end if;
  b := public.goods_deal_take('own.1', lst, 30);
  if b ->> 'id' <> a ->> 'id' then raise exception 'a repeat made a second deal'; end if;
  if private.money_balance(bea) <> before - 300 or (select quantity from public.player_market_listings where id = lst) <> 20 then raise exception 'a repeat moved goods or money'; end if;
  if (select count(*) from public.settlements where recipient_id = bea and kind = 'pm_purchase') <> 1 then raise exception 'goods must move once'; end if;
  if private.money_balance(sam) <= got then raise exception 'seller not paid'; end if;

  perform pg_temp.as_user(ben);
  before := private.money_balance(ben);
  perform pg_temp.fails(format('select public.goods_deal_take(''own.1'', %L, 30)', lst), 'cannot_deliver');
  if private.money_balance(ben) <> before or exists (select 1 from public.goods_deals where buyer_id = ben) then raise exception 'a failed take left something behind'; end if;
  a := public.goods_deal_take('own.1', lst, 20);
  if (select quantity from public.player_market_listings where id = lst) <> 0 then raise exception 'second buyer'; end if;

  update public.goods_deals set next_due = now() - interval '1 minute' where buyer_id = bea;
  perform pg_temp.as_user(null);
  perform private.goods_deal_tick();
  if (select missed from public.goods_deals where buyer_id = bea) <> 1 then raise exception 'a run out seller must count as missed'; end if;

  select id into cpu from public.profiles p where private.is_computer(p.id) limit 1;
  if exists (select 1 from public.player_market_listings where kind = 'goods' and status = 'live' and private.is_computer(seller_id)) then raise exception 'computer players still list goods'; end if;
  if private.cp_try_list('goods', 'NO', 'flour', '[]'::jsonb, 5, 10, null, null, null) then raise exception 'computer players can still list goods'; end if;

  if not has_function_privilege('anon', 'public.goods_prices_public(text)', 'execute') then raise exception 'a guest must read prices'; end if;
  if has_function_privilege('anon', 'public.goods_deal_take(text, uuid, int)', 'execute') then raise exception 'anon can trade'; end if;
  perform private.goods_market_update();
  perform set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claim.role', 'anon', true);
  board := public.goods_prices_public('NO');
  if board ->> 'country' <> 'NO' then raise exception 'guest prices: %', board; end if;
  if jsonb_array_length(board -> 'goods') < 1 then raise exception 'no guest prices'; end if;
  if exists (select 1 from jsonb_array_elements(board -> 'goods') g where (g ->> 'importPrice')::numeric <= (g ->> 'price')::numeric) then raise exception 'import not dearer'; end if;
end $$;
