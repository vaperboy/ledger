\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000000);
  return u;
end $$;
create function pg_temp.settle_in(who uuid, p_city text) returns void language plpgsql as $$
declare p public.city_places;
begin
  perform private.city_is_open('NO', 'oslo');
  insert into public.city_opened (country_code, city_id) values ('NO', p_city) on conflict do nothing;
  perform public.city_browse('NO', p_city);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (who, 'own.1', 'Van Co', 'cafe', p_city, 'NO') on conflict do nothing;
  select c.* into p from public.city_places c where c.country_code = 'NO' and c.city_id = p_city and c.role not in ('home', 'public') and not c.starter
     and c.civic is null and not exists (select 1 from public.city_holds h where h.place_id = c.id) order by c.id limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, paid, billed_until) values (p.id, who, 'own', 'city', 'own.1', p.base_price, now() + interval '4 days');
end $$;
create function pg_temp.pay(p_city text, amount bigint) returns bigint language sql as $$ select (public.road_vehicle_tax('NO', p_city, amount) ->> 'counted')::bigint $$;

do $$
declare a uuid := pg_temp.mk('Vic Vans'); one bigint; first bigint; second bigint; i int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(a);
  perform pg_temp.settle_in(a, 'oslo');
  perform pg_temp.settle_in(a, 'bergen');
  for i in 1 .. 4 loop
    insert into public.player_holdings (owner_id, kind, item_id, value) values (a, 'vehicle', i, 1000);
  end loop;
  one := private.road_vehicle_cap(a, 'NO');
  first := pg_temp.pay('oslo', one / 4);
  second := pg_temp.pay('bergen', one / 2);
  if first <> one / 4 or second <> one / 2 then raise exception 'a fleet split over two cities pays both: % % of %', first, second, one; end if;
  delete from private.road_paid where owner_id = a;
  delete from private.road_ledger where ref = a::text;
  first := pg_temp.pay('oslo', 50000);
  second := pg_temp.pay('bergen', 50000);
  if first <> one then raise exception 'full fleet counted %, cap %', first, one; end if;
  if second <> 0 then raise exception 'the same fleet counted again in another city: %', second; end if;
  update private.road_paid set paid_until = now() - interval '1 second' where owner_id = a;
  update private.road_ledger set at = now() - make_interval(days => private.pm_num('lease.period_days')::int + 1) where ref = a::text;
  if pg_temp.pay('bergen', 50000) <> one then raise exception 'the next period counts again'; end if;
end $$;
