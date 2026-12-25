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
  ann uuid := pg_temp.mk('Ann Floors'); ben uuid := pg_temp.mk('Ben Floors'); poor uuid;
  p public.city_places; other public.city_places; r jsonb; fair bigint; bal numeric; ann_bal numeric; k uuid := gen_random_uuid(); cost bigint; top int; n int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select a.* into p from public.city_places a join public.city_places b on b.country_code = a.country_code and b.city_id = a.city_id and b.area = a.area and b.block = a.block and b.lot = a.lot + 1
   where a.country_code = 'NO' and a.city_id = 'oslo' and a.floor_m2 > 0 and b.floor_m2 > 0 and a.floors >= 1 and b.floors >= 1
     and not exists (select 1 from public.city_holds h where h.place_id in (a.id, b.id)) order by a.area, a.block, a.lot limit 1;
  select * into other from public.city_places where country_code = p.country_code and city_id = p.city_id and area = p.area and block = p.block and lot = p.lot + 1;
  update public.city_places set floors = 2, floor_m2 = 400 where id in (p.id, other.id);
  perform pg_temp.fails(format('select public.building_offer(%L, 0, 0, 100)', p.id), 'not_owned');
  perform pg_temp.own(ann, p.id);
  perform pg_temp.own(ann, other.id);
  r := public.building_get(p.id);
  if jsonb_array_length(r -> 'units') <> 2 or not (r ->> 'owned')::boolean or jsonb_array_length(r -> 'neighbours') <> 1 then raise exception 'get wrong %', r; end if;
  fair := (r -> 'units' -> 1 ->> 'fair')::bigint;
  perform pg_temp.fails(format('select public.building_offer(%L, 1, 0, %s)', p.id, fair * 10), 'outside_band');
  perform pg_temp.fails(format('select public.building_offer(%L, 5, 0, %s)', p.id, fair), 'invalid_floor');
  perform public.building_offer(p.id, 1, 0, fair);

  perform pg_temp.fails(format('select public.building_take(gen_random_uuid(), %L, 1, 0, %s)', p.id, fair), 'own_listing');
  perform pg_temp.as_user(ben);
  if jsonb_array_length(public.building_offers('NO', 'oslo')) <> 1 then raise exception 'offer missing'; end if;
  perform pg_temp.fails(format('select public.building_take(gen_random_uuid(), %L, 1, 0, %s)', p.id, fair + 1), 'price_changed');
  bal := private.money_balance(ben); ann_bal := private.money_balance(ann);
  r := public.building_take(k, p.id, 1, 0, fair);
  if private.money_balance(ben) <> bal - fair * 4 or private.money_balance(ann) <> ann_bal + fair then raise exception 'take money wrong % %', private.money_balance(ben) - bal, private.money_balance(ann) - ann_bal; end if;
  r := public.building_take(k, p.id, 1, 0, fair);
  if not (r ->> 'duplicate')::boolean or private.money_balance(ben) <> bal - fair * 4 then raise exception 'retry charged twice'; end if;

  if jsonb_array_length(public.building_mine()) <> 1 then raise exception 'tenancy not listed'; end if;
  ann_bal := private.money_balance(ann);
  perform private.building_tick();
  perform pg_temp.pay_month(ben);
  if private.money_balance(ann) <> ann_bal then raise exception 'the money paid at signing covers the first month end'; end if;
  perform pg_temp.pay_month(ben);
  if private.money_balance(ann) <> ann_bal + fair then raise exception 'rent not paid'; end if;

  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.building_divide(gen_random_uuid(), %L, 1, true)', p.id), 'floor_let');
  r := public.building_get(p.id);
  if r -> 'units' -> 1 ->> 'tenant' <> 'Ben Floors' then raise exception 'tenant missing %', r; end if;
  top := (r ->> 'cap')::int;
  if top > 2 then
    cost := (r -> 'rebuild' -> 0 ->> 'cost')::bigint;
    r := public.building_rebuild(gen_random_uuid(), p.id, 3, cost);
    if (r ->> 'noticed')::int <> 1 then raise exception 'no notice %', r; end if;
    update private.building_floors set notice_at = now() - interval '1 second' where place_id = p.id;
    perform private.building_tick();
    if exists (select 1 from private.building_floors where place_id = p.id) then raise exception 'tenant stayed after notice'; end if;
    perform pg_temp.fails(format('select public.building_rebuild(gen_random_uuid(), %L, 3, %s)', p.id, cost - 1), 'price_changed');
    perform pg_temp.fails(format('select public.building_rebuild(gen_random_uuid(), %L, %s, %s)', p.id, top + 1, cost), 'too_tall');
    ann_bal := private.money_balance(ann);
    perform public.building_rebuild(gen_random_uuid(), p.id, 3, cost);
    if private.money_balance(ann) <> ann_bal - cost then raise exception 'rebuild not charged'; end if;
    update private.building_works set ready_at = now() - interval '1 second';
    perform private.building_tick();
    if (select floors from public.city_places where id = p.id) <> 3 or (select floor_m2 from public.city_places where id = p.id) <> 600 then raise exception 'not rebuilt'; end if;
  else
    perform public.building_end(p.id, 1, 0);
    update private.building_floors set notice_at = now() - interval '1 second' where place_id = p.id;
    perform private.building_tick();
  end if;

  perform public.building_divide(gen_random_uuid(), p.id, 0, true);
  r := public.building_get(p.id);
  if (select count(*) from jsonb_array_elements(r -> 'units') u where (u ->> 'level')::int = 0) <> 2 then raise exception 'not divided %', r; end if;
  perform public.building_divide(gen_random_uuid(), p.id, 0, false);
  perform public.building_join(gen_random_uuid(), p.id, other.id);
  r := public.building_get(other.id);
  if r ->> 'placeID' <> p.id or (r -> 'units' -> 0 ->> 'm2')::bigint <= 200 then raise exception 'not joined %', r; end if;
  perform public.building_separate(p.id);

  poor := pg_temp.mk('Poor Floors', 0);
  select (u ->> 'fair')::bigint into fair from jsonb_array_elements(public.building_get(p.id) -> 'units') u where (u ->> 'level')::int = 1 limit 1;
  perform public.building_offer(p.id, 1, 0, fair);
  perform pg_temp.fund(poor, fair * 4);
  perform pg_temp.as_user(poor);
  perform public.building_take(gen_random_uuid(), p.id, 1, 0, fair);
  for n in 1 .. 4 loop
    perform pg_temp.pay_month(poor);
  end loop;
  if exists (select 1 from private.building_floors where place_id = p.id and tenant_id = poor) then raise exception 'unpaid tenant stayed'; end if;

  perform pg_temp.as_user(ann);
  perform public.building_offer(p.id, 1, 0, fair);
  delete from public.city_holds where place_id = p.id;
  if exists (select 1 from private.building_floors where place_id = p.id) then raise exception 'floors left after the place was given up'; end if;
end $$;
