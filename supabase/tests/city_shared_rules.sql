\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Rules'); boss uuid := pg_temp.mk('Boss Rules'); r jsonb; spot text; plot text; town text; was timestamptz;
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');

  perform pg_temp.as_user(boss);
  select p.id into spot from public.city_places p join public.city_areas a using (country_code, city_id, area)
   where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 2 and p.block < a.blocks order by p.block, p.lot limit 1;
  r := public.city_admin_add(spot, 'tram');
  if (r ->> 'opensAt')::numeric <= extract(epoch from now()) then raise exception 'tram has no future opening %', r; end if;
  if (public.city_additions('NO', 'oslo') -> 'additions' -> 0 ->> 'opensAt') is null then raise exception 'date not read'; end if;
  if (select (x ->> 'opensAt') from jsonb_array_elements(public.city_admin_state('NO') -> 'cities') c, jsonb_array_elements(c -> 'additions') x limit 1) is null then
    raise exception 'admin does not see the date';
  end if;
  r := public.city_admin_add(spot, 'park');
  if r ->> 'opensAt' is not null then raise exception 'a park waited %', r; end if;

  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.city_survey(''x'')', 'not_signed_in');
  perform pg_temp.fails('select public.city_surveys_read(''NO'', ''oslo'')', 'not_signed_in');

  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.fails(format('select public.city_survey(%L)', spot), 'invalid_place');
  select p.id into plot from public.city_places p join public.city_areas a using (country_code, city_id, area)
   where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 5 and p.block < a.blocks order by p.block, p.lot limit 1;
  if plot is null then raise exception 'no countryside plot'; end if;
  r := public.city_survey(plot);
  if jsonb_array_length(public.city_surveys_read('NO', 'oslo') -> 'places') <> 0 then raise exception 'survey done at once'; end if;
  select ready_at into was from public.city_surveys where place_id = plot;
  perform pg_temp.as_user(boss);
  perform public.city_survey(plot);
  if (select ready_at from public.city_surveys where place_id = plot) <> was then raise exception 'second survey moved the date'; end if;
  update public.city_surveys set ready_at = now() - interval '1 second';
  if (public.city_surveys_read('NO', 'oslo') -> 'places' ->> 0) <> plot then raise exception 'survey not shared'; end if;
end $$;
