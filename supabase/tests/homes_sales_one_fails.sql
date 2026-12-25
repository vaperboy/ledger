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
declare s uuid := pg_temp.mk('NO', 0); a uuid := pg_temp.mk(); c uuid := pg_temp.mk(); d uuid := pg_temp.mk(); l1 uuid; l2 uuid;
begin
  perform pg_temp.custom('round');
  l1 := pg_temp.sell('plot', s, 1);
  perform public.sale_choose('plot', l1, 'round');
  l2 := pg_temp.sell('plot', s, 2);
  perform public.sale_choose('plot', l2, 'round');
  perform pg_temp.as_user(d);
  perform public.sale_bid('plot', l1, 6200000, gen_random_uuid());
  perform public.sale_bid('plot', l2, 6200000, gen_random_uuid());
  perform pg_temp.as_user(a);
  perform public.sale_bid('plot', l1, 6600000, gen_random_uuid());
  perform pg_temp.as_user(c);
  perform public.sale_bid('plot', l2, 6600000, gen_random_uuid());
  update public.profiles set link_key = (select link_key from public.profiles where id = s) where id = a;
  update public.player_market_listings set ends_at = now() - interval '2 seconds' where id = l1;
  update public.player_market_listings set ends_at = now() - interval '1 second' where id = l2;
  perform private.sales_tick();
  if (select status from public.player_market_listings where id = l2) <> 'sold' then raise exception 'one failing sale stopped the next'; end if;
  perform pg_temp.eq(private.money_balance(a), 20000000, 'refused bid back');
end $$;
