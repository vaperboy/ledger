\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(cc text default 'NO', money numeric default 20000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, 'Round ' || left(u::text, 8), true, cc, now() - interval '40 days', now());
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

create function pg_temp.sell(k text, seller uuid, item bigint, m text) returns uuid language plpgsql as $$
declare l uuid;
begin
  update private.sale_customs set method = m where country_code = 'NO';
  perform pg_temp.as_user(seller);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (seller, case k when 'plot' then 'plot' else 'building' end, item, 1, 6000000);
  if k = 'home' then
    l := (public.home_list(gen_random_uuid(), item, 'nordic.4', 'NO', 'oslo', 'Home ' || item, 6000000, '{}'::jsonb) ->> 'id')::uuid;
  else
    l := (public.sale_list_place(gen_random_uuid(), k, item, 'NO', 6000000, jsonb_build_object('k', k, 'd', jsonb_build_object('title', 'Place ' || item))) ->> 'id')::uuid;
  end if;
  perform public.sale_choose(k, l, m);
  return l;
end $$;

create function pg_temp.end_now(k text, l uuid) returns void language plpgsql as $$
begin
  if k = 'home' then update public.home_listings set ends_at = now() - interval '1 second' where id = l;
  else update public.player_market_listings set ends_at = now() - interval '1 second' where id = l;
  end if;
  perform private.sales_tick();
end $$;

create function pg_temp.late(k text, l uuid) returns void language plpgsql as $$
begin
  if k = 'home' then update public.home_listings set due_at = now() - interval '1 second' where id = l;
  else update public.player_market_listings set due_at = now() - interval '1 second' where id = l;
  end if;
  perform private.sales_tick();
end $$;

create function pg_temp.status(k text, l uuid) returns text language sql as $$
  select case when k = 'home' then (select status from public.home_listings where id = l) else (select status from public.player_market_listings where id = l) end;
$$;

create function pg_temp.block(a uuid, b uuid) returns void language sql as $$
  insert into public.blocks (blocker_id, blocked_id) values (a, b);
$$;

do $$
declare s uuid; a uuid; c uuid; l uuid; k text; item bigint := 700;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  foreach k in array array['home', 'plot', 'building'] loop
    item := item + 1; s := pg_temp.mk('NO', 0); a := pg_temp.mk(); c := pg_temp.mk();
    l := pg_temp.sell(k, s, item, 'auction');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 6100000, gen_random_uuid());
    perform pg_temp.block(s, a);
    perform pg_temp.block(s, c);
    perform pg_temp.as_user(a);
    perform public.sale_state(k, l);
    perform public.sale_bid(k, l, 6300000, gen_random_uuid());
    perform pg_temp.as_user(c);
    perform pg_temp.fails(format('select public.sale_bid(%L, %L, 6900000, gen_random_uuid())', k, l), 'not_found');
    perform pg_temp.end_now(k, l);
    perform pg_temp.as_user(a);
    perform public.sale_pay(k, l);
    if pg_temp.status(k, l) <> 'sold' then raise exception '% blocked during the auction: %', k, pg_temp.status(k, l); end if;

    item := item + 1; s := pg_temp.mk('NO', 0); a := pg_temp.mk();
    l := pg_temp.sell(k, s, item, 'auction');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 6100000, gen_random_uuid());
    perform pg_temp.end_now(k, l);
    perform pg_temp.block(s, a);
    perform pg_temp.as_user(a);
    perform public.sale_pay(k, l);
    if pg_temp.status(k, l) <> 'sold' or private.money_balance(a) <> 20000000 - 6000000 then raise exception '% blocked while paying: % %', k, pg_temp.status(k, l), private.money_balance(a); end if;

    item := item + 1; s := pg_temp.mk('NO', 0); a := pg_temp.mk();
    l := pg_temp.sell(k, s, item, 'auction');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 6100000, gen_random_uuid());
    perform pg_temp.end_now(k, l);
    update public.player_holdings set value = 60000000 where owner_id = s;
    perform pg_temp.as_user(a);
    perform public.sale_pay(k, l);
    if pg_temp.status(k, l) <> 'withdrawn' or private.money_balance(a) <> 20000000 then raise exception '% sale failing on the seller side: % %', k, pg_temp.status(k, l), private.money_balance(a); end if;
    perform pg_temp.late(k, l);
    if private.money_balance(a) <> 20000000 then raise exception '% refunded more than once', k; end if;

    item := item + 1; s := pg_temp.mk('NO', 0); a := pg_temp.mk();
    l := pg_temp.sell(k, s, item, 'auction');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 6100000, gen_random_uuid());
    perform pg_temp.end_now(k, l);
    perform pg_temp.block(s, a);
    perform pg_temp.late(k, l);
    if private.money_balance(a) <> 20000000 - 600000 then raise exception '% unpaid winner keeps the deposit: %', k, private.money_balance(a); end if;

    item := item + 1; s := pg_temp.mk('NO', 0); a := pg_temp.mk();
    l := pg_temp.sell(k, s, item, 'round');
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 6300000, gen_random_uuid());
    c := pg_temp.mk();
    perform pg_temp.as_user(c);
    perform public.sale_bid(k, l, 6100000, gen_random_uuid());
    perform pg_temp.block(s, a);
    perform pg_temp.end_now(k, l);
    if pg_temp.status(k, l) <> 'sold' then raise exception '% round with a block: %', k, pg_temp.status(k, l); end if;

    item := item + 1; s := pg_temp.mk('NO', 0); a := pg_temp.mk();
    l := pg_temp.sell(k, s, item, 'offers');
    perform pg_temp.block(s, a);
    perform pg_temp.as_user(a);
    perform pg_temp.fails(format('select public.sale_offer(%L, %L, 6000000, gen_random_uuid())', k, l), 'not_found');
  end loop;
end $$;
