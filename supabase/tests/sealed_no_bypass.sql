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

create function pg_temp.end_now(k text, l uuid) returns void language plpgsql as $$
begin
  if k = 'home' then update public.home_listings set ends_at = now() - interval '1 second' where id = l;
  else update public.player_market_listings set ends_at = now() - interval '1 second' where id = l;
  end if;
end $$;

create function pg_temp.status(k text, l uuid) returns text language sql as $$
  select case when k = 'home' then (select status from public.home_listings where id = l) else (select status from public.player_market_listings where id = l) end;
$$;

create function pg_temp.money() returns numeric language sql as $$
  select (select coalesce(sum(private.money_balance(id)), 0) from public.profiles where display_name like 'Placer %')
       + (select coalesce(sum(held), 0) from public.private_offers where kind in ('home', 'plot', 'building'))
       + (select coalesce(sum(price * 0.04), 0) from public.home_listings where status = 'sold')
       + (select coalesce(sum(fee), 0) from public.player_market_trades)
       + (select coalesce(sum(b.amount), 0) from private.sealed_bids b join private.sealed_lots l on l.id = b.lot_id where l.done_at is null)
       + (select coalesce(sum(amount), 0) from public.treasury_entries where kind in ('sale_forfeit', 'sealed_sale'));
$$;

create function pg_temp.free(p_skip int default 0, p_kind text default 'emptyPlot') returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.kind = p_kind and not p.starter
     and coalesce(to_jsonb(p) ->> 'role', '') not in ('home', 'public')
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.base_price, p.id offset p_skip limit 1;
$$;

create function pg_temp.holder(money numeric default 20000000000) returns uuid language plpgsql as $$
declare u uuid := pg_temp.mk('NO', 0);
begin
  update public.city_rules set value = 0 where key = 'sealedBids';
  perform pg_temp.as_user(u);
  perform pg_temp.fund(u, 20000000000);
  perform public.city_buy(gen_random_uuid(), pg_temp.free(0));
  update public.city_rules set value = 1 where key = 'sealedBids';
  perform private.money_post(private.money_wallet(u), money - private.money_balance(u), 'test_set', 'set:' || u::text);
  return u;
end $$;

create function pg_temp.note(u uuid) returns jsonb language sql as $$
  select meta from public.settlements where recipient_id = u and kind = 'repossession' order by created_at desc limit 1;
$$;

do $$
declare a uuid; fresh uuid := pg_temp.mk('NO', 20000000000); p text; low bigint;
begin
  perform pg_temp.as_user(fresh);
  perform public.city_browse('NO', 'oslo');
  a := pg_temp.holder();
  p := pg_temp.free(0);
  perform pg_temp.as_user(a);
  select (x ->> 'minimum')::bigint into low from jsonb_array_elements(public.sealed_read('NO')) x where x ->> 'placeID' = p;
  perform public.sealed_bid(p, low, gen_random_uuid());
  perform pg_temp.as_user(fresh);
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', p), 'sealed_bids');
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', p), 'sealed_bids');
  update private.sealed_lots set closes_at = now() - interval '1 second' where place_id = p;
  perform private.sealed_tick();
  if (select owner_id from public.city_holds where place_id = p) is distinct from a then raise exception 'the sealed bidder lost the place'; end if;
end $$;
