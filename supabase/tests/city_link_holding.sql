\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.firm(u uuid, k text, t text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, k || ' AS', t, 'Oslo', 'NO');
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.job(u uuid, k text) returns uuid language plpgsql as $$
declare p public.city_places; made uuid;
begin
  select q.* into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0
    and not exists (select 1 from public.city_service_jobs j where j.place_id = q.id) order by q.id limit 1;
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at) values (p.id, u, k, now() + interval '3 days') returning id into made;
  return made;
end $$;

do $$
declare ann uuid := pg_temp.mk('Ann Plot'); place text; r jsonb;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select id into place from public.city_places p where country_code = 'NO' and city_id = 'oslo' and area = 3 and kind = 'emptyPlot' and floors = 0
    and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by id limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until) values (place, ann, 'own', 'player', 1000, now() + interval '4 days');
  perform pg_temp.fails(format('select public.city_link(%L, ''building'', 4242)', place), 'not_held');
  update public.city_holds set asset_kind = 'building', item_id = 4242 where place_id = place;
  if private.warehouse_holds(ann, place) then raise exception 'a made up building is a warehouse'; end if;
  update public.city_holds set asset_kind = null, item_id = null where place_id = place;
  insert into public.player_holdings (owner_id, kind, item_id, value) values (ann, 'building', 4243, 1000);
  perform public.city_link(place, 'building', 4243);
  if not private.warehouse_holds(ann, place) then raise exception 'a held building is no warehouse'; end if;
  perform public.city_link(place, 'plot', 7);
end $$;
