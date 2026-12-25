\ir fixtures/market.sql

create function pg_temp.loud(cc text, town text, expected bigint) returns void language plpgsql as $$
declare got bigint; a int;
begin
  for a in 0 .. 5 loop perform private.city_open(cc, town, a); end loop;
  select private.city_hash(string_agg(p.id || '=' || (private.city_noise(p, 'factory') is not null)::int || (private.city_noise(p, 'nightclub') is not null)::int, ',' order by p.id collate "C")) into got
    from public.city_places p join public.city_cities c on c.country_code = p.country_code and c.city_id = p.city_id
   where p.country_code = cc and p.city_id = town and p.block < private.city_initial(cc, town, p.area::int);
  if got <> expected then raise exception 'noise of % differs: %', town, got; end if;
end $$;

do $$
declare got bigint; spot text; boss uuid := gen_random_uuid();
begin
  select private.city_hash(string_agg(country_code || '.' || city_id || '=' || private.city_local_rule(country_code, city_id), ',' order by (country_code || '.' || city_id) collate "C")) into got from public.city_cities;
  if got <> 1868594155 then raise exception 'local rules differ: %', got; end if;
  perform pg_temp.loud('NO', 'oslo', 276302586);
  perform pg_temp.loud('UK', 'lon', 938262);
  perform pg_temp.loud('JP', 'tyo', 1429169781);
  select private.city_hash(string_agg(p.id, ',' order by p.id collate "C")) into got from public.city_places p
   where p.country_code = 'NO' and p.city_id = 'oslo' and p.block < private.city_initial('NO', 'oslo', p.area::int) and private.city_nightlife(p);
  if got is distinct from 0 then raise exception 'nightlife street differs: %', got; end if;
  insert into auth.users (id, aud, role) values (boss, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (boss, 'Style Boss', true, 'NO', now() - interval '40 days', now());
  perform set_config('request.jwt.claim.sub', boss::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  insert into public.city_styles (country_code, style_id, name, modern) values ('NO', 'neon', 'Neon', true) on conflict do nothing;
  select p.id into spot from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 0 and not private.city_nightlife(p) order by p.block, p.lot limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source) values (spot, boss, 'own', 'city');
  begin
    perform public.city_style(spot, 'neon');
    raise exception 'neon allowed outside the nightlife street';
  exception when others then
    if sqlerrm <> 'style_refused' then raise; end if;
  end;
  delete from public.city_holds where place_id = spot;
  select p.id into spot from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 0 and private.city_nightlife(p) order by p.block, p.lot limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source) values (spot, boss, 'own', 'city');
  perform public.city_style(spot, 'neon');
end $$;
