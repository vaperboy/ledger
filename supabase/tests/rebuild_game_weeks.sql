\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, funds numeric default 1000000000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, funds);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.own(u uuid, place text) returns void language sql as $$
  insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until) values (place, u, 'own', 'player', 1, now() + interval '30 days');
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Rebuild'); p public.city_places; r jsonb; cost bigint; bal numeric; week_floors int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select a.* into p from public.city_places a where a.country_code = 'NO' and a.city_id = 'oslo' and a.floor_m2 > 0 and a.floors >= 1
     and not exists (select 1 from public.city_holds h where h.place_id = a.id) and private.building_cap(a, null) > 2 order by a.area, a.block, a.lot limit 1;
  update public.city_places set floors = 2, floor_m2 = 400 where id = p.id;
  perform pg_temp.own(ann, p.id);
  insert into public.player_accounts (owner_id, currency, cash, net_worth, game_week) values (ann, 'NOK', 0, 0, 100)
    on conflict (owner_id) do update set game_week = 100;
  cost := (public.building_get(p.id) -> 'rebuild' -> 0 ->> 'cost')::bigint;
  perform pg_temp.fails(format('select public.building_rebuild_start(gen_random_uuid(), %L, 3, %s, 99)', p.id, cost), 'stale_week');
  bal := private.money_balance(ann);
  r := public.building_rebuild_start(gen_random_uuid(), p.id, 3, cost, 100);
  if (r ->> 'needWeeks')::int <> 35 or (r ->> 'startWeek')::int <> 100 or r ? 'readyAt' then raise exception 'wrong start %', r; end if;
  if private.money_balance(ann) <> bal - cost then raise exception 'rebuild not charged'; end if;
  update private.building_works set asked_at = now() - interval '400 days' where place_id = p.id;
  perform private.building_tick();
  if (select floors from public.city_places where id = p.id) <> 2 then raise exception 'finished by the real clock'; end if;
  if jsonb_array_length(public.building_rebuild_waiting()) <> 1 then raise exception 'not waiting'; end if;
  update public.player_accounts set game_week = 134 where owner_id = ann;
  perform pg_temp.fails(format('select public.building_rebuild_done(%L)', p.id), 'weeks_not_reached');
  update public.player_accounts set game_week = 135 where owner_id = ann;
  update public.player_market_rules set value = 1 where key = 'week.per_day';
  update private.building_works set asked_at = now() where place_id = p.id;
  perform pg_temp.fails(format('select public.building_rebuild_done(%L)', p.id), 'weeks_not_reached');
  update public.player_market_rules set value = 1040 where key = 'week.per_day';
  r := public.building_rebuild_done(p.id);
  if not (r ->> 'done')::boolean or (select floors from public.city_places where id = p.id) <> 3 then raise exception 'not rebuilt %', r; end if;
  r := public.building_rebuild_done(p.id);
  if (r ->> 'done')::boolean or (select floors from public.city_places where id = p.id) <> 3 then raise exception 'rebuilt twice %', r; end if;
  if jsonb_array_length(public.building_rebuild_waiting()) <> 0 then raise exception 'still waiting'; end if;
end $$;
