\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(cc text default 'NO', money numeric default 20000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, 'Round ' || left(u::text, 8), true, cc, now() - interval '40 days', now());
  if money > 0 then perform pg_temp.fund(u, money); end if;
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.free(p_skip int) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 5 and p.kind = 'emptyPlot' and p.role = 'plot' and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot offset p_skip limit 1;
$$;

do $$
declare ann uuid := pg_temp.mk('NO', 1000000000); ben uuid := pg_temp.mk('NO', 1000000000); first_ text; second_ text;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  update public.city_rules set value = 0 where key = 'sealedBids';
  first_ := pg_temp.free(0);
  perform public.city_buy(gen_random_uuid(), first_);
  update public.city_rules set value = 1 where key = 'sealedBids';

  second_ := pg_temp.free(0);
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', second_), 'sealed_bids');
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (ann, 'own.1', 'Ann Cafe', 'cafe', 'oslo', 'NO'), (ann, 'own.2', 'Ann Farm', 'farm', 'oslo', 'NO');
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L, ''own.1'')', second_), 'sealed_bids');
  perform public.city_lease(gen_random_uuid(), second_, 'own.2');

  perform pg_temp.as_user(ben);
  perform public.city_lease(gen_random_uuid(), pg_temp.free(0));
end $$;
