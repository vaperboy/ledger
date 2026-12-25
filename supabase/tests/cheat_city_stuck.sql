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

create function pg_temp.pay_month(u uuid) returns jsonb language plpgsql as $$
declare was text := current_setting('request.jwt.claim.sub', true); r jsonb; m int; w int;
begin
  select month, week into m, w from private.rent_months where owner_id = u order by month desc limit 1;
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.rent_month(coalesce(m + 1, 24321), coalesce(w + 5, 5));
  perform set_config('request.jwt.claim.sub', coalesce(was, ''), true);
  return r;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Stuck'); ben uuid := pg_temp.mk('Ben Stuck'); cat uuid := pg_temp.mk('Cat Stuck'); place text; l uuid; good uuid; pid uuid;
begin
  update public.city_rules set value = 0 where key = 'sealedBids';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  place := pg_temp.free(4, 0, 'emptyPlot');
  perform public.city_buy(gen_random_uuid(), place);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ann, 'plot', 1, 1, 100000);
  perform public.city_link(place, 'plot', 1);
  l := (public.sale_list_place(gen_random_uuid(), 'plot', 1, 'NO', 100000, '{"k":"plot","d":{}}') ->> 'id')::uuid;
  update public.player_market_listings set method = 'round', reserve = 1, ends_at = now() + interval '1 day' where id = l;
  perform pg_temp.as_user(ben);
  perform public.sale_bid('plot', l, 100000, gen_random_uuid());
  insert into private.road_projects (key, country_code, city_id, street, kind, room, works) values (gen_random_uuid(), 'NO', 'oslo', '4:x', 'widen', 1, 1) returning id into pid;
  insert into private.road_takings (project_id, place_id, owner_id, tenure, value, bonus, moving, total, deadline) values (pid, place, ann, 'own', 1, 0, 0, 1, now() + interval '4 days');

  perform pg_temp.own(cat, 2);
  perform pg_temp.as_user(cat);
  good := pg_temp.home(2);
  update public.home_listings set method = 'auction', reserve = price, ends_at = now() + interval '1 day' where id = good;
  perform pg_temp.as_user(ben);
  perform public.sale_bid('home', good, 6500000, gen_random_uuid());

  update public.player_market_listings set ends_at = now() - interval '2 seconds' where id = l;
  update public.home_listings set ends_at = now() - interval '1 second' where id = good;
  perform private.sales_tick();
  if (select status from public.home_listings where id = good) <> 'agreed' then raise exception 'one stuck sale stopped the others'; end if;
  if exists (select 1 from public.private_offers where buyer_id = ben and target = l::text and held > 0) then raise exception 'the money for the stuck sale is still held'; end if;
end $$;

do $$
declare
  dan uuid := pg_temp.mk('Dan Debt'); eve uuid := pg_temp.mk('Eve Debt'); a text; b text;
begin
  perform pg_temp.as_user(dan);
  a := pg_temp.free(4, 1, 'emptyPlot');
  perform public.city_buy(gen_random_uuid(), a);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (dan, 'plot', 7, 1, 0);
  perform public.city_link(a, 'plot', 7);
  perform pg_temp.as_user(eve);
  b := pg_temp.free(4, 1, 'emptyPlot');
  perform public.city_buy(gen_random_uuid(), b);
  perform pg_temp.set_wallet(dan, 0);
  perform pg_temp.pay_month(dan);
  perform pg_temp.pay_month(dan);
  perform pg_temp.pay_month(dan);
  if (pg_temp.pay_month(eve) -> 'lines' -> 0 ->> 'paid')::numeric <= 0 then raise exception 'one debtor stopped the billing for everyone'; end if;
  if exists (select 1 from public.city_holds where place_id = a) then raise exception 'the debtor kept the place'; end if;
end $$;
