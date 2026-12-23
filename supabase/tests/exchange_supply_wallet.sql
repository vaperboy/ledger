create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', cc, now(), 40);
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric, cur text, wk int, held text default '[]', extra jsonb default '{}') returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.sync_player_account(jsonb_build_object('currency', cur, 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0) || extra, held::jsonb);
end $$;
create temp table mb (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mb where k = $1 $$;
create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;
insert into mb values ('owner', pg_temp.mk_player('Odd Owen', 'UK')), ('seller', pg_temp.mk_player('Sid Sale', 'UK')), ('buyer', pg_temp.mk_player('Bea Buy', 'UK'));
select pg_temp.sync(id, 148987.34, 'GBP', 1) from mb;
update public.money_accounts set balance = 2000000000 where owner_kind = 'player';
update public.profiles set level = 40;

do $$
declare o uuid := pg_temp.id('owner'); s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; l public.exchange_listings; pounds numeric := 13.5443038; nav numeric; ws numeric; wb numeric; gross numeric; tax numeric; gtax numeric;
begin
  perform pg_temp.as_user(o);
  lid := (public.list_on_exchange('own.1', 'Owen plc', 40000000, 'GBP') ->> 'id')::uuid;
  perform pg_temp.eq(private.money_balance(o), 2000000000 - ceil(1500000 * pounds * 100) / 100, 'the listing fee is in pounds');
  select * into l from public.exchange_listings where id = lid;
  nav := private.exchange_nav(l);
  insert into public.exchange_holdings (listing_id, owner_id, shares, cost) values (lid, s, 100, 0);
  wb := private.money_balance(b);
  ws := private.money_balance(s);
  update public.profiles set level = 40;
  perform pg_temp.as_user(s);
  perform public.place_exchange_order(lid, 'sell', 100, nav, 'GBP');
  perform pg_temp.as_user(b);
  perform public.place_exchange_order(lid, 'buy', 100, nav, 'GBP');
  gross := round(100 * round(nav, 4), 2);
  tax := round(gross * private.transfer_tax_rate('UK'), 2);
  gtax := round(gross * private.gains_tax_rate('UK'), 2);
  perform pg_temp.eq(private.money_balance(b), wb - ceil(round((gross + tax) * pounds, 2) * 100) / 100, 'shares cost their price in pounds');
  perform pg_temp.eq(private.money_balance(s), ws + floor(round((gross - gtax) * pounds, 2) * 100) / 100, 'the seller gets the price in pounds');
  wb := private.money_balance(b);
  perform private.acct_exchange_buyout(lid);
  perform pg_temp.eq(private.money_balance(b), wb + floor(round(least(round(l.value * 100 / l.total_shares, 2), gross) * pounds, 2) * 100) / 100, 'a buyout is paid in pounds');
end $$;

do $$
declare c uuid := pg_temp.id('owner'); a uuid := pg_temp.id('buyer'); ln text; lid uuid; cid uuid; wk date := date_trunc('week', now())::date - 7; pounds numeric := 13.5443038; wa numeric; wc numeric;
begin
  ln := (select line_id from public.supply_trade_lines where trade_id = 'bakery' order by line_id limit 1);
  insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week, lead_days, min_order, terms_days, unit_value, currency)
    values (c, 'own.8', 'Owen Bakes', 'bakery', 'Leeds', 'GB', ln, 100, 3, 1, 14, 10, 'GBP') returning id into lid;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price, need)
    values (a, 'own.1', ln, lid, c, 'Owen', 14, 10, 14) returning id into cid;
  update public.supply_contracts set signed_at = wk::timestamp at time zone 'UTC' where id = cid;
  update public.profiles set last_seen_at = now();
  wa := private.money_balance(a);
  wc := private.money_balance(c);
  perform private.run_supply_week(wk);
  perform pg_temp.eq(private.money_balance(a), wa - round(140 * pounds, 2), 'goods supplied cost pounds');
  perform pg_temp.eq(private.money_balance(c), wc + round(140 * pounds, 2), 'the supplier is paid pounds');
  wa := private.money_balance(a);
  perform pg_temp.as_user(a);
  perform public.end_supply_contract('own.1', ln);
  perform pg_temp.eq(private.money_balance(a), wa - round(280 * pounds, 2), 'the fee for ending early');
end $$;
