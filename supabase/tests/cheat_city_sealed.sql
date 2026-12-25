\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, cc, now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.free(p_area int, p_skip int default 0, p_kind text default null) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and (p_kind is null or p.kind = p_kind)
     and p.role not in ('home', 'public') and not p.starter and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot offset p_skip limit 1;
$$;

create function pg_temp.home(k bigint) returns uuid language sql as $$
  select (public.home_list(gen_random_uuid(), k, 'nordic.4', 'NO', 'oslo', 'Home ' || k, 6000000, '{"buildingID":1}'::jsonb) ->> 'id')::uuid;
$$;

create function pg_temp.own(u uuid, k bigint, v numeric default 6000000) returns void language sql as $$
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (u, 'building', k, 1, v);
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Bid'); ben uuid := pg_temp.mk('Ben Bid'); cat uuid := pg_temp.mk('Cat Bid'); own text; spot text; second text; low bigint; bal numeric; pid uuid;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  update public.city_rules set value = 0 where key = 'sealedBids';
  own := pg_temp.free(4, 0, 'emptyPlot');
  perform public.city_buy(gen_random_uuid(), own);
  update public.city_rules set value = 1 where key = 'sealedBids';
  spot := pg_temp.free(4, 1, 'emptyPlot');
  second := pg_temp.free(4, 2, 'emptyPlot');
  low := (private.sealed_json(ann, (select p from public.city_places p where p.id = spot)) ->> 'minimum')::bigint;
  perform public.sealed_bid(spot, low, gen_random_uuid());
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', spot), 'sealed_bids');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', spot), 'sealed_bids');
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', spot), 'sealed_bids');

  perform pg_temp.as_user(ann);
  bal := private.money_balance(ann);
  perform public.sealed_bid(second, (private.sealed_json(ann, (select p from public.city_places p where p.id = second)) ->> 'minimum')::bigint, gen_random_uuid());
  insert into private.road_projects (key, country_code, city_id, street, kind, room, works) values (gen_random_uuid(), 'NO', 'oslo', '4:x', 'widen', 1, 1) returning id into pid;
  insert into private.road_taken (place_id, project_id) values (second, pid);
  update private.sealed_lots set closes_at = now() - interval '1 second' where place_id = second;
  perform private.sealed_tick();
  if private.money_balance(ann) <> bal then raise exception 'the sealed money did not come back'; end if;
  if private.sealed_place(ann, (select p from public.city_places p where p.id = second)) then raise exception 'a place under a road is still sold'; end if;
end $$;
