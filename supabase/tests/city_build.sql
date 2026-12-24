\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare ann uuid := gen_random_uuid(); plot text; ready text;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  insert into auth.users (id, aud, role) values (ann, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (ann, 'Ann Builds', true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(ann, 1000000000000);
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');

  select p.id into plot from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.floors = 0 and p.role = 'plot' and not p.starter
     and not exists (select 1 from public.city_holds x where x.place_id = p.id) order by p.block, p.lot limit 1;
  select p.id into ready from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.floors > 0 and p.role = 'ready' and not p.starter
     and not exists (select 1 from public.city_holds x where x.place_id = p.id) order by p.area, p.block, p.lot limit 1;
  if plot is null or ready is null then raise exception 'no places to test with: % %', plot, ready; end if;
  perform public.city_buy(gen_random_uuid(), plot);
  perform public.city_buy(gen_random_uuid(), ready);

  perform public.city_link(plot, 'plot', 1);
  perform pg_temp.fails(format('select public.city_link(%L, ''building'', 2)', plot), 'not_built');
  perform pg_temp.fails(format('select public.city_build(%L, ''factory'', 1)', plot), 'zone_refused');
  perform pg_temp.fails(format('select public.city_link(%L, ''building'', 2)', plot), 'not_built');
  perform pg_temp.fails(format('select public.city_build(%L, ''house'', 99)', plot), 'zone_refused');
  perform public.city_build(plot, 'house', 2);
  perform pg_temp.fails(format('select public.city_link(%L, ''building'', 2)', plot), 'still_building');
  if (select built_ready_at - now() from public.city_holds where place_id = plot) < interval '10 minutes' then raise exception 'built too fast'; end if;
  update public.city_holds set built_ready_at = now() - interval '1 second' where place_id = plot;
  perform public.city_link(plot, 'building', 2);
  perform public.city_link(ready, 'building', 3);
end $$;
