\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '40 days', cc, now(), 40);
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric, cur text, wk int, held text default '[]') returns numeric language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return (public.sync_player_account(jsonb_build_object('currency', cur, 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0), held::jsonb) ->> 'cash')::numeric;
end $$;
create temp table wg (k text primary key, id uuid);
insert into wg values ('no', pg_temp.mk_player('Nina Nord', 'NO')), ('uk', pg_temp.mk_player('Una Kent', 'UK')), ('uk2', pg_temp.mk_player('Ulf Kemp', 'UK'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from wg where k = $1 $$;
select pg_temp.sync(id, 190000, 'NOK', 1) from wg where k = 'no';
select pg_temp.sync(id, 148987.34, 'GBP', 1) from wg where k <> 'no';
select pg_temp.set_wallet(pg_temp.id('no'), 1000000), pg_temp.set_wallet(pg_temp.id('uk'), 1000000), pg_temp.set_wallet(pg_temp.id('uk2'), 1000000);
update public.player_accounts set base_cash = 1000000 where owner_id in (select id from wg);
update public.profiles set level = 40 where id in (select id from wg);

do $$
declare s uuid := pg_temp.id('uk'); b uuid := pg_temp.id('no'); lid uuid; r jsonb; fee numeric := private.pm_fee(100000);
begin
  perform pg_temp.as_user(s);
  insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok, assets) values (s, 1, 0, 0, 200000);
  lid := (public.publish_company_listing('seed1.C1', 1, 'Kent Bakery', 'bakery', 'UK', 'GBP', 100000, 14, '{"name":"Kent Bakery"}'::jsonb, 0.5, 1) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  r := public.place_company_bid(lid, 100000, gen_random_uuid());
  perform pg_temp.as_user(s);
  perform public.answer_company_bid((r ->> 'offerID')::uuid, true);
  if private.money_balance(b) <> 1000000 - 102000 then raise exception 'a buyer abroad pays the asking price in game money: %', private.money_balance(b); end if;
  if private.money_balance(s) <> 1000000 + 100000 - fee then raise exception 'the seller gets the price less the fee: %', private.money_balance(s); end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_stake_purchase' and currency = 'NOK') then raise exception 'the purchase names the buyer wallet'; end if;
  if pg_temp.sync(b, 1000000, 'NOK', 2) <> 1000000 - 102000 then raise exception 'an app that reports what it had before the charge is charged once'; end if;
  if pg_temp.sync(s, 1000000, 'GBP', 2) <> 1000000 + 100000 - fee then raise exception 'and the seller is paid once'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('uk2'); b uuid := pg_temp.id('no'); l jsonb; bb numeric; sb numeric;
begin
  insert into public.player_market_base_prices (country_code, subject, price) values ('UK', 'good:flour', 10) on conflict (country_code, subject) do update set price = 10;
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (s, 'stockLot', 9001, 'flour', 100, 1000);
  perform pg_temp.as_user(s);
  l := public.player_market_create('goods', 'UK', 'flour', '[]', 100, 10, null, null, null);
  bb := private.money_balance(b);
  sb := private.money_balance(s);
  perform pg_temp.as_user(b);
  perform public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid(), 100);
  if bb - private.money_balance(b) <> 1000 or private.money_balance(s) - sb <> 970 then
    raise exception 'goods abroad: buyer %, seller %', bb - private.money_balance(b), private.money_balance(s) - sb;
  end if;
end $$;

do $$
declare s uuid := pg_temp.id('uk'); b uuid := pg_temp.id('no'); l jsonb; d jsonb; o public.market_offers; sb numeric;
begin
  perform pg_temp.as_user(s);
  update public.profiles set level = 40 where id in (s, b);
  l := public.market_list('{"id":"lux-1","kind":"luxury","title":"Gold watch","family":"w1","ref":"w1","age":4,"km":0,"seen":0.7,"cond":0.5,"base":400000}'::jsonb, 100, 'GBP');
  sb := private.money_balance(s);
  perform pg_temp.as_user(b);
  d := public.market_buy((l ->> 'id')::uuid);
  select * into o from public.market_offers where id = (d ->> 'id')::uuid;
  perform private.market_settle(o, 100);
  if private.money_balance(s) - sb <> 1354.43 then raise exception 'a price of 100 pounds is 1354.43 game money, got %', private.money_balance(s) - sb; end if;
end $$;

do $$
declare s uuid := pg_temp.id('uk'); sb numeric;
begin
  sb := private.money_balance(s);
  perform private.auction_pay(s, -13544, 'auction_win', 'wg:win', 'Won at auction', '{}'::jsonb);
  if sb - private.money_balance(s) <> 13544 then raise exception 'an auction win of 13544 game money costs %', sb - private.money_balance(s); end if;
end $$;
