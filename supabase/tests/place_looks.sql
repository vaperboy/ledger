\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, funds numeric default 1000000000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, funds);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.own(u uuid, place text) returns void language sql as $$
  insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until) values (place, u, 'own', 'player', 1, now() + interval '30 days');
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Looks'); ben uuid := pg_temp.mk('Ben Looks');
  p public.city_places; r jsonb; seen jsonb;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select * into p from public.city_places a where a.country_code = 'NO' and a.city_id = 'oslo' and a.floor_m2 > 0
     and not exists (select 1 from public.city_holds h where h.place_id = a.id) order by a.area, a.block, a.lot limit 1;
  perform pg_temp.fails(format('select public.city_look(%L, %L)', p.id, '{"wall":"wall.red"}'), 'not_owned');
  perform pg_temp.own(ann, p.id);
  perform public.city_look(p.id, '{"wall":"wall.red","awning":"awning.green"}');
  perform pg_temp.fails(format('select public.city_look(%L, %L)', p.id, '{"wall":"<b>"}'), 'invalid_look');
  perform pg_temp.fails(format('select public.city_look(%L, %L)', p.id, '{"wall":7}'), 'invalid_look');
  update public.city_places set floors = p.floors + 1, floor_m2 = p.floor_m2 + 100 where id = p.id;

  perform pg_temp.as_user(ben);
  r := public.city_browse('NO', 'oslo');
  select x into seen from jsonb_array_elements(r -> 'holders') x where x ->> 'placeID' = p.id;
  if seen -> 'look' ->> 'wall' is distinct from 'wall.red' then raise exception 'look not shown %', seen; end if;
  if (seen ->> 'floors')::int <> p.floors + 1 or (seen ->> 'floorM2')::bigint <> p.floor_m2 + 100 then raise exception 'floors not shown %', seen; end if;
  if seen -> 'joined' <> 'null'::jsonb then raise exception 'joined wrong %', seen; end if;
  perform pg_temp.fails(format('select public.city_look(%L, %L)', p.id, '{"wall":"wall.blue"}'), 'not_owned');

  delete from public.city_holds where place_id = p.id;
  if exists (select 1 from private.place_looks where place_id = p.id) then raise exception 'look outlived the hold'; end if;
end $$;
