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

create function pg_temp.firm(u uuid, k text, t text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, k || ' AS', t, 'Oslo', 'NO');
$$;

do $$
declare
  kim uuid := pg_temp.mk('Kim Far', 'KR'); jun uuid := pg_temp.mk('Jun Far', 'JP'); una uuid := pg_temp.mk('Una Far', 'UK');
  p public.city_places; j uuid; bal numeric; other numeric; l uuid; m uuid; fee bigint;
begin
  perform pg_temp.as_user(kim);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(kim, 'own.1', 'plumber');
  select q.* into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0 order by q.id limit 1;
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at) values (p.id, null, 'burstPipe', now() + interval '3 days') returning id into j;
  bal := private.money_balance(kim);
  perform public.city_service_bid(j, 'own.1', 2100);
  if private.money_balance(kim) <> bal + 2100 then raise exception 'a government job paid % instead of 2100', private.money_balance(kim) - bal; end if;

  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at)
    select q.id, una, 'burstPipe', now() + interval '3 days' from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0 and q.id <> p.id order by q.id limit 1 returning id into j;
  perform pg_temp.as_user(una);
  bal := private.money_balance(una);
  fee := public.city_service_advertise(j);
  if fee <> 105 or private.money_balance(una) <> bal - 105 then raise exception 'advert fee abroad %', fee; end if;

  perform pg_temp.as_user(una);
  perform pg_temp.own(una, 1);
  l := pg_temp.home(1);
  perform pg_temp.firm(jun, 'own.9', 'estate');
  m := public.city_agent_ask(l, jun, 'own.9');
  perform pg_temp.as_user(jun);
  perform public.city_agent_answer(m, true);
  bal := private.money_balance(una); other := private.money_balance(jun);
  perform pg_temp.as_user(kim);
  perform public.home_buy(l, gen_random_uuid());
  set constraints all immediate;
  if private.money_balance(jun) - other <> 120000 then raise exception 'agent paid %', private.money_balance(jun) - other; end if;
  if private.money_balance(una) - bal <> 6000000 * 0.96 - 120000 then raise exception 'seller got %', private.money_balance(una) - bal; end if;
end $$;
