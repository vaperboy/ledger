\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age interval default '40 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - age, now());
  perform pg_temp.fund(u, 1000000000000);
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

create function pg_temp.spare(p_area int) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block desc, p.lot desc limit 1;
$$;

create function pg_temp.lease(place text, k uuid default gen_random_uuid()) returns jsonb language sql as $$
  select public.city_lease(k, place);
$$;

create function pg_temp.road_fill(cc_street text, who uuid, n int, p_key text, p_trade text) returns void language plpgsql as $$
declare p public.city_places; i int := 0;
begin
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (who, p_key, p_key, p_trade, 'oslo', 'NO') on conflict do nothing;
  for p in select * from public.city_places c where c.country_code = 'NO' and c.city_id = 'oslo' and private.road_street(c.area, c.address) = cc_street
      and c.role not in ('home', 'public') and not c.starter and c.civic is null and not exists (select 1 from public.city_holds h where h.place_id = c.id) order by c.id limit n loop
    insert into public.city_holds (place_id, owner_id, tenure, source, company_key, paid, billed_until) values (p.id, who, 'own', 'city', p_key, p.base_price, now() + interval '4 days');
  end loop;
end $$;

create function pg_temp.venture(place text, who uuid, b uuid, l uuid, st text) returns void language sql as $$
  insert into private.city_ventures (place_id, owner_id, builder_id, lender_id, kind, floors, cost, builder_fee, land_value, held, status)
    values (place, who, b, l, 'office', 1, 1000000, 100000, 500000, case when st = 'building' then 1100000 else 0 end, st);
$$;

do $$
declare
  boss uuid := pg_temp.mk('Road Boss'); ann uuid := pg_temp.mk('Ann Road'); bo uuid := pg_temp.mk('Bo Build'); lee uuid := pg_temp.mk('Lee Lend');
  st text; plan jsonb; joint text; alone text;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  insert into public.admins (user_id) values (boss);
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select private.road_street(c.area, c.address) into st from public.city_places c where c.country_code = 'NO' and c.city_id = 'oslo' and c.area = 0 and c.role not in ('home', 'public')
     and not c.starter and c.civic is null group by 1 order by count(*) desc, 1 limit 1;
  update public.road_rooms set room = 10;
  perform pg_temp.road_fill(st, ann, 2, 'annshop', 'cafe');
  select h.place_id into joint from public.city_holds h where h.owner_id = ann order by h.place_id limit 1;
  select h.place_id into alone from public.city_holds h where h.owner_id = ann and h.place_id <> joint limit 1;
  perform pg_temp.venture(joint, ann, bo, lee, 'building');
  perform pg_temp.as_user(boss);
  perform private.road_book('NO', 'oslo', 1000000000000, 'toll', 'test');
  update public.city_rules set value = 99 where key = 'roadWidenPlaces';
  plan := public.road_plan('NO', 'oslo', st, 'widen');
  if exists (select 1 from jsonb_array_elements(plan -> 'places') x where x ->> 'placeID' = joint) then raise exception 'road takes a joint building'; end if;
  if not exists (select 1 from jsonb_array_elements(plan -> 'places') x where x ->> 'placeID' = alone) then raise exception 'road skips an own place'; end if;
  perform public.road_start(gen_random_uuid(), 'NO', 'oslo', st, 'widen');
  perform pg_temp.fails(format('select pg_temp.venture(%L, %L, %L, %L, ''open'')', alone, ann, bo, lee), 'road_taking');
end $$;
