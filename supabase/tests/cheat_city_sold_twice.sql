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
  ann uuid := pg_temp.mk('Ann Sale'); ben uuid := pg_temp.mk('Ben Sale'); place text; l uuid; price bigint; bal numeric;
begin
  update public.city_rules set value = 0 where key = 'sealedBids';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  place := pg_temp.free(4, 0, 'emptyPlot');
  perform public.city_buy(gen_random_uuid(), place);
  update public.city_holds set built_kind = 'house', built_floors = 2, built_ready_at = now() - interval '1 hour' where place_id = place;
  perform pg_temp.own(ann, 1);
  perform public.city_link(place, 'building', 1);
  l := pg_temp.home(1);

  perform pg_temp.fails(format('select public.city_give_up(gen_random_uuid(), %L)', place), 'place_listed');
  perform pg_temp.fails(format('select public.city_ask(%L, (select base_price from public.city_places where id = %L))', place, place), 'place_listed');

  perform pg_temp.as_user(ben);
  perform public.home_buy(l, gen_random_uuid());
  if exists (select 1 from public.city_holds where place_id = place) then raise exception 'the seller still holds the city place of the home sold'; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.city_give_up(gen_random_uuid(), %L)', place), 'not_held');
  perform public.sync_player_account('{"currency":"NOK","cash":0,"netWorth":0,"gameWeek":1,"graceWeek":0}', '[{"kind":"building","id":1,"value":6000000}]');
  if exists (select 1 from public.player_holdings where owner_id = ann and kind = 'building' and item_id = 1) then raise exception 'the sold home came back to the seller'; end if;

  place := pg_temp.free(4, 1, 'emptyPlot');
  perform public.city_buy(gen_random_uuid(), place);
  update public.city_holds set built_kind = 'house', built_floors = 2, built_ready_at = now() - interval '1 hour' where place_id = place;
  perform pg_temp.own(ann, 2);
  perform public.city_link(place, 'building', 2);
  perform public.city_give_up(gen_random_uuid(), place);
  if exists (select 1 from public.player_holdings where owner_id = ann and kind = 'building' and item_id = 2) then raise exception 'the building sold back to the city can be sold again'; end if;
end $$;
