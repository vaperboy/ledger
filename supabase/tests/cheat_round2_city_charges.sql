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

update public.city_rules set value = 0 where key = 'sealedBids';

do $$
declare ann uuid := pg_temp.mk('NO', 1000000000000); plot text; ready text; kept text;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select p.id into plot from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.floor_m2 = 0 and p.role = 'plot' and not p.starter
     and not exists (select 1 from public.city_holds x where x.place_id = p.id) order by p.block, p.lot limit 1;
  select p.id into ready from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.floor_m2 > 0 and p.area = 4 and p.role = 'ready' and not p.starter
     and not exists (select 1 from public.city_holds x where x.place_id = p.id) order by p.block, p.lot limit 1;
  if plot is null or ready is null then raise exception 'no places to test with: % %', plot, ready; end if;
  perform public.city_buy(gen_random_uuid(), plot);
  perform public.city_buy(gen_random_uuid(), ready);
  select built_kind into kept from public.city_holds where place_id = ready;
  perform pg_temp.fails(format('select public.city_build(%L, ''house'', 2)', ready), 'unsuitable_place');
  if (select built_kind from public.city_holds where place_id = ready) is distinct from kept then raise exception 'the building changed'; end if;
  perform public.city_build(plot, 'house', 2);

  perform pg_temp.fails('select public.land_claim(gen_random_uuid(), ''SG'', ''c'', ''d'', 600)', 'land_closed');
  if (select coalesce(sum(taken_m2), 0) from public.land_countries) <> 0 then raise exception 'land was taken'; end if;
end $$;
