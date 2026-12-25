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
declare got bigint;
begin
  select private.city_hash(string_agg(country_code || '.' || city_id || '=' || private.city_local_rule(country_code, city_id), ',' order by (country_code || '.' || city_id) collate "C")) into got from public.city_cities;
  if got <> 1868594155 then raise exception 'local rules differ: %', got; end if;
  perform pg_temp.loud('NO', 'oslo', 646045163);
  perform pg_temp.loud('UK', 'lon', 1403600235);
  perform pg_temp.loud('JP', 'tyo', 1429169781);
end $$;
