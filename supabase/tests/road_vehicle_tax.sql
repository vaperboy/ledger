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

do $$
declare ann uuid := pg_temp.mk('Ann Road'); ben uuid := pg_temp.mk('Ben Road'); st text; bal numeric; vans int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select private.road_street(c.area, c.address) into st from public.city_places c where c.country_code = 'NO' and c.city_id = 'oslo' and c.area = 0 and c.role not in ('home', 'public')
     and not c.starter and c.civic is null group by 1 order by count(*) desc, 1 limit 1;
  perform pg_temp.road_fill(st, ann, 2, 'annshop', 'cafe');
  perform pg_temp.road_fill(st, ben, 2, 'benshop', 'cafe');
  if (public.road_vehicle_tax('NO', 'oslo', 40000) ->> 'counted')::bigint <> 0 then raise exception 'tax without a vehicle'; end if;
  update private.computer_player_countries set cost_index = 2 where country_code = 'NO';
  insert into public.player_holdings (owner_id, kind, item_id, value) values (ben, 'vehicle', 1, 1000);
  perform pg_temp.as_user(ben);
  if (public.road_vehicle_tax('NO', 'oslo', 40000) ->> 'counted')::bigint <> 610 then raise exception 'rate not scaled by the price level'; end if;
  select sum(x.vans) into vans from private.road_companies('NO', 'oslo') x where x.owner_id = ann and x.area = 0;
  delete from private.road_paid;
  bal := private.money_balance(ann);
  perform private.road_tolls('NO', 'oslo');
  update private.road_paid set paid_until = now() - interval '1 minute' where what = 'toll';
  perform private.road_tolls('NO', 'oslo');
  if bal - private.money_balance(ann) <> vans * 28 * 35 * 2 then raise exception 'toll not scaled % %', bal - private.money_balance(ann), vans; end if;
end $$;
