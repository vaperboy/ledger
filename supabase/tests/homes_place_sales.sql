\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(cc text default 'NO', money numeric default 20000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, 'Placer ' || left(u::text, 8), true, cc, now() - interval '40 days', now());
  if money > 0 then perform pg_temp.fund(u, money); end if;
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;

create function pg_temp.money() returns numeric language sql as $$
  select (select coalesce(sum(private.money_balance(id)), 0) from public.profiles where display_name like 'Placer %')
       + (select coalesce(sum(held), 0) from public.private_offers where kind in ('home', 'plot', 'building'))
       + (select coalesce(sum(price * 0.04), 0) from public.home_listings where status = 'sold')
       + (select coalesce(sum(fee), 0) from public.player_market_trades)
       + (select coalesce(sum(amount), 0) from public.treasury_entries where kind = 'sale_forfeit');
$$;

create function pg_temp.sell(k text, seller uuid, item bigint) returns uuid language plpgsql as $$
declare l uuid;
begin
  perform pg_temp.as_user(seller);
  if k = 'home' then
    insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (seller, 'building', item, 1, 6000000);
    return (public.home_list(gen_random_uuid(), item, 'nordic.4', 'NO', 'oslo', 'Home ' || item, 6000000, '{}'::jsonb) ->> 'id')::uuid;
  end if;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (seller, k, item, 1, 6000000);
  return (public.sale_list_place(gen_random_uuid(), k, item, 'NO', 6000000, jsonb_build_object('k', k, 'd', jsonb_build_object('title', 'Place ' || item))) ->> 'id')::uuid;
end $$;

create function pg_temp.custom(m text) returns void language sql as $$
  update private.sale_customs set method = m where country_code = 'NO';
$$;

create function pg_temp.owns(u uuid, k text) returns boolean language sql as $$
  select case when k = 'home' then exists (select 1 from public.home_listings where buyer_id = u and status = 'sold')
              or exists (select 1 from public.player_holdings where owner_id = u and kind = 'building')
    else exists (select 1 from public.player_holdings where owner_id = u and kind = case k when 'plot' then 'plot' else 'building' end) end;
$$;

create function pg_temp.end_now(k text, l uuid) returns void language plpgsql as $$
begin
  if k = 'home' then update public.home_listings set ends_at = now() - interval '1 second' where id = l;
  else update public.player_market_listings set ends_at = now() - interval '1 second' where id = l;
  end if;
end $$;

create function pg_temp.late(k text, l uuid) returns void language plpgsql as $$
begin
  if k = 'home' then update public.home_listings set due_at = now() - interval '1 second' where id = l;
  else update public.player_market_listings set due_at = now() - interval '1 second' where id = l;
  end if;
end $$;

create function pg_temp.status(k text, l uuid) returns text language sql as $$
  select case when k = 'home' then (select status from public.home_listings where id = l) else (select status from public.player_market_listings where id = l) end;
$$;

do $$
declare
  k text; item bigint := 100; s uuid; a uuid; b uuid; c uuid; l uuid; r jsonb; req uuid; o uuid; total numeric; fee numeric; before_a numeric; before_s numeric; extra numeric;
begin
  foreach k in array array['home', 'plot', 'building'] loop
    fee := case k when 'home' then 0.04 else 0.03 end;

    item := item + 1; perform pg_temp.custom('round');
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'own_listing');
    perform pg_temp.as_user(a);
    req := gen_random_uuid();
    r := public.sale_offer(k, l, 5900000, req);
    r := public.sale_offer(k, l, 5900000, req);
    if not (r ->> 'duplicate')::boolean then raise exception '% offer twice %', k, r; end if;
    perform pg_temp.eq(private.money_balance(a), 14100000, k || ' offer held once');
    o := (r -> 'mine' ->> 'id')::uuid;
    perform public.sale_answer(o, 'withdraw');
    perform public.sale_answer(o, 'withdraw');
    perform pg_temp.eq(private.money_balance(a), 20000000, k || ' withdrawn offer');
    r := public.sale_offer(k, l, 5900000, gen_random_uuid());
    o := (r -> 'mine' ->> 'id')::uuid;
    perform pg_temp.as_user(s);
    perform public.sale_answer(o, 'accept');
    perform public.sale_answer(o, 'accept');
    perform pg_temp.eq(private.money_balance(a), 14100000, k || ' buyer paid');
    perform pg_temp.eq(private.money_balance(s), 5900000 * (1 - fee), k || ' seller got');
    if not pg_temp.owns(a, k) or pg_temp.owns(s, k) then raise exception '% not moved', k; end if;
    if k <> 'home' and not exists (select 1 from public.settlements where recipient_id = a and kind = 'pm_purchase' and meta -> 'package' ->> 'k' = k) then raise exception '% no package for the buyer', k; end if;
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after offer');

    item := item + 1;
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO', 100); b := pg_temp.mk('NO'); c := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform pg_temp.as_user(a);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'insufficient_funds');
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 1, gen_random_uuid())', k, l), 'outside_band');
    update public.profiles set link_key = (select link_key from public.profiles where id = s) where id = b;
    perform pg_temp.as_user(b);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'own_listing');
    insert into private.company_devices (user_id, device_id) values (s, 'phone-' || k), (c, 'phone-' || k);
    perform pg_temp.as_user(c);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'same_device');
    if k <> 'home' then perform pg_temp.fails(format('select public.player_market_buy(%L, gen_random_uuid())', l), 'same_device'); end if;
    delete from private.company_devices where user_id = c;
    insert into public.blocks (blocker_id, blocked_id) values (s, c);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'not_found');
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after refusals');

    item := item + 1;
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); b := pg_temp.mk('US'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform pg_temp.as_user(a); perform public.sale_offer(k, l, 5900000, gen_random_uuid());
    perform pg_temp.as_user(b); r := public.sale_offer(k, l, 6300000, gen_random_uuid());
    if r ->> 'method' <> 'round' or not (r ->> 'leading')::boolean then raise exception '% no round %', k, r; end if;
    perform pg_temp.eq(private.money_balance(a), 20000000, k || ' outbid refunded');
    if k <> 'home' then
      perform pg_temp.as_user(a);
      perform pg_temp.fails(format('select public.player_market_buy(%L, gen_random_uuid())', l), 'bidding');
      perform pg_temp.as_user(s);
      perform pg_temp.fails(format('select public.player_market_withdraw(%L)', l), 'binding');
    end if;
    perform pg_temp.as_user(a);
    req := gen_random_uuid();
    r := public.sale_bid(k, l, 6600000, req);
    r := public.sale_bid(k, l, 6600000, req);
    if not (r ->> 'duplicate')::boolean then raise exception '% bid twice %', k, r; end if;
    perform pg_temp.end_now(k, l);
    perform private.sales_tick();
    perform private.sales_tick();
    if pg_temp.status(k, l) <> 'sold' or not pg_temp.owns(a, k) then raise exception '% round not sold %', k, pg_temp.status(k, l); end if;
    perform pg_temp.eq(private.money_balance(b), 20000000, k || ' loser whole');
    extra := 20000000 - private.money_balance(a);
    perform pg_temp.eq(private.money_balance(s), extra - round(extra * fee, 2), k || ' round seller got');
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after round');

    item := item + 1; perform pg_temp.custom('auction');
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform public.sale_choose(k, l, 'auction');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 7000000, gen_random_uuid());
    perform pg_temp.eq(private.money_balance(a), 19300000, k || ' a tenth held');
    perform pg_temp.end_now(k, l);
    perform private.sales_tick();
    if pg_temp.status(k, l) <> 'agreed' then raise exception '% not agreed %', k, pg_temp.status(k, l); end if;
    perform pg_temp.eq(private.money_balance(a), 19400000, k || ' deposit is a tenth of the price');
    if k <> 'home' then
      perform pg_temp.as_user(s);
      perform pg_temp.fails(format('select pg_temp.pmc(%L, ''NO'', null, ''[{"kind":"%s","id":%s}]'', 1, 6000000, null, null, 6000000)', case k when 'plot' then 'plot' else 'buildingForSale' end, k, item), 'already_listed');
      perform pg_temp.as_user(a);
    end if;
    perform public.sale_pay(k, l);
    perform public.sale_pay(k, l);
    perform pg_temp.eq(private.money_balance(a), 14000000, k || ' auction paid');
    perform pg_temp.eq(private.money_balance(s), 6000000 * (1 - fee), k || ' auction seller got');
    if not pg_temp.owns(a, k) then raise exception '% auction not moved', k; end if;
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after auction');

    item := item + 1;
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform public.sale_choose(k, l, 'auction');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 6500000, gen_random_uuid());
    perform pg_temp.end_now(k, l);
    perform private.sales_tick();
    perform pg_temp.late(k, l);
    perform private.sales_tick();
    perform private.sales_tick();
    perform pg_temp.eq(private.money_balance(a), 19400000, k || ' forfeit');
    perform pg_temp.eq(private.money_balance(s), 0, k || ' seller keeps the place, no money');
    if pg_temp.status(k, l) <> 'withdrawn' or not pg_temp.owns(s, k) then raise exception '% after forfeit', k; end if;
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after forfeit');

    item := item + 1; perform pg_temp.custom('round');
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); b := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform public.sale_choose(k, l, 'private', a);
    perform pg_temp.as_user(b);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'not_found');
    if k <> 'home' then
      perform pg_temp.fails(format('select public.player_market_buy(%L, gen_random_uuid())', l), 'not_found');
      if public.player_market_browse('NO', null) @> jsonb_build_array(jsonb_build_object('id', l)) then raise exception '% private is public', k; end if;
    end if;
    perform pg_temp.as_user(a);
    if k = 'home' then perform public.home_buy(l, gen_random_uuid()); else perform public.player_market_buy(l, gen_random_uuid()); end if;
    perform pg_temp.eq(private.money_balance(a), 14000000, k || ' private paid');
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after private');

    item := item + 1;
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform pg_temp.as_user(a); perform public.sale_offer(k, l, 5900000, gen_random_uuid());
    delete from auth.users where id = s;
    perform private.offer_expire();
    perform pg_temp.eq(private.money_balance(a), 20000000, k || ' seller deleted the account');
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after delete');

    item := item + 1;
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); total := pg_temp.money();
    l := pg_temp.sell(k, s, item);
    perform pg_temp.as_user(a); perform public.sale_offer(k, l, 5900000, gen_random_uuid());
    update public.profiles set deleted_at = now() where id = s;
    perform private.offer_expire();
    perform pg_temp.eq(private.money_balance(a), 20000000, k || ' seller closed the account');
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after closing');
  end loop;
end $$;
