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
  ann uuid := pg_temp.mk('Ann Twin'); twin uuid := pg_temp.mk('Twin Twin'); place text; base bigint; j uuid; u uuid;
begin
  update public.city_rules set value = 0 where key = 'sealedBids';
  insert into private.company_devices (user_id, device_id) values (ann, 'one-phone-000000'), (twin, 'one-phone-000000');
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  place := pg_temp.free(4, 0);
  perform public.city_buy(gen_random_uuid(), place);
  select base_price into base from public.city_places where id = place;
  perform public.city_ask(place, base * 2);
  perform pg_temp.as_user(twin);
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', place), 'same_device');

  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (twin, 'own.1', 'Pipes', 'plumber', 'Oslo', 'NO');
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at)
    select q.id, ann, 'burstPipe', now() + interval '3 days' from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0 order by q.id limit 1 returning id into j;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.city_service_call(%L, %L, ''own.1'', 2100, null)', j, twin), 'same_device');
end $$;
