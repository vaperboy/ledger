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
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['auction', 'bid', 'property']);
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
declare
  boss uuid := pg_temp.mk('Road Boss'); ann uuid := pg_temp.mk('Ann Road'); ben uuid := pg_temp.mk('Ben Road'); law uuid := pg_temp.mk('Law Road'); twin uuid := pg_temp.mk('Twin Road');
  st text; r jsonb; r2 jsonb; plan jsonb; pid uuid; take uuid; take2 uuid; place text; place2 text; bal numeric; total bigint; value bigint; free text; k uuid := gen_random_uuid();
  before bigint; s record; n int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  insert into public.admins (user_id) values (boss);
  update public.profiles set link_key = (select link_key from public.profiles where id = ann) where id = twin;
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select private.road_street(c.area, c.address) into st from public.city_places c where c.country_code = 'NO' and c.city_id = 'oslo' and c.area = 0 and c.role not in ('home', 'public')
     and not c.starter and c.civic is null group by 1 order by count(*) desc, 1 limit 1;
  update public.road_rooms set room = 10;
  perform pg_temp.road_fill(st, ann, 2, 'annshop', 'cafe');
  perform pg_temp.road_fill(st, ben, 2, 'benshop', 'factory');
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (law, 'haugen', 'Haugen Law', 'law', 'oslo', 'NO'), (twin, 'twinlaw', 'Twin Law', 'law', 'oslo', 'NO');

  select * into s from private.road_streets('NO', 'oslo') x where x.street = st;
  if s.level <> 2 then raise exception 'no jam %', s; end if;
  r := public.road_state('NO', 'oslo');
  if not exists (select 1 from jsonb_array_elements(r -> 'streets') x where x ->> 'street' = st and (x ->> 'level')::int = 2 and jsonb_array_length(x -> 'companies') = 4) then raise exception 'state %', r -> 'streets'; end if;
  perform public.road_state('NO', 'oslo');
  select count(*) into n from public.settlements where recipient_id = ann and kind = 'city_road';
  if n <> 1 then raise exception 'jam told % times', n; end if;

  before := s.trips;
  perform public.road_night_set('annshop', true);
  select * into s from private.road_streets('NO', 'oslo') x where x.street = st;
  if s.trips >= before then raise exception 'night kept trips % %', s.trips, before; end if;
  perform pg_temp.fails('select public.road_night_set(''benshop'', true)', 'not_found');
  perform public.road_night_set('annshop', false);

  insert into public.player_holdings (owner_id, kind, item_id, value) values (ann, 'vehicle', 1, 1000), (ann, 'vehicle', 2, 1000), (ann, 'vehicle', 3, 1000);
  if (public.road_vehicle_tax('NO', 'oslo', 900000000) ->> 'counted')::bigint <> 914 then raise exception 'vehicle tax not bounded by the fleet'; end if;
  if (public.road_vehicle_tax('NO', 'oslo', 900) ->> 'counted')::bigint <> 0 then raise exception 'vehicle tax twice'; end if;
  update private.road_paid set paid_until = now() - interval '1 minute' where what = 'toll';
  bal := private.money_balance(ann);
  perform private.road_tolls('NO', 'oslo');
  perform private.road_tolls('NO', 'oslo');
  if private.money_balance(ann) >= bal then raise exception 'no toll'; end if;
  select count(*) into n from public.settlements where recipient_id = ann and kind = 'city_toll';
  if n <> 1 then raise exception 'toll % times', n; end if;
  perform private.city_note(ann, -1000, 'city_tax', 'Land tax paid', 'x', (select place_id from public.city_holds where owner_id = ann limit 1), '{}'::jsonb);
  if not exists (select 1 from private.road_ledger where kind = 'land_tax' and amount = 300) then raise exception 'no tax share'; end if;

  perform pg_temp.fails(format('select public.road_start(gen_random_uuid(), ''NO'', ''oslo'', %L, ''widen'')', st), 'not_admin');
  perform pg_temp.fails(format('select public.road_plan(''NO'', ''oslo'', %L, ''widen'')', st), 'not_admin');
  perform pg_temp.as_user(boss);
  perform pg_temp.fails(format('select public.road_start(gen_random_uuid(), ''NO'', ''oslo'', %L, ''widen'')', st), 'insufficient_funds');
  perform private.road_book('NO', 'oslo', 1000000000000, 'toll', 'test');
  update public.city_holds set source = 'saved' where owner_id = ben;
  delete from public.city_holds where owner_id is null;
  update public.city_rules set value = 99 where key = 'roadWidenPlaces';
  plan := public.road_plan('NO', 'oslo', st, 'widen');
  if exists (select 1 from jsonb_array_elements(plan -> 'places') x join public.city_holds h on h.place_id = x ->> 'placeID' where h.owner_id = ben) then raise exception 'takes a saved place'; end if;
  select h.place_id into place from public.city_holds h join public.city_places c on c.id = h.place_id where h.owner_id = ann order by c.base_price, c.id limit 1;
  select h.place_id into place2 from public.city_holds h where h.owner_id = ann and h.place_id <> place limit 1;
  update public.city_holds set ask_price = 900000000000, paid = 900000000000 where place_id = place;
  select base_price into value from public.city_places where id = place;
  r := public.road_start(k, 'NO', 'oslo', st, 'widen');
  if not exists (select 1 from public.push_outbox where title like 'The city needs %' and page = 'map') then raise exception 'road offer not told'; end if;
  r2 := public.road_start(k, 'NO', 'oslo', st, 'widen');
  if not exists (select 1 from public.settlements where kind = 'city_road' and label like '%You have 4 real days:%') then raise exception 'notice must say real days'; end if;
  if not (r2 ->> 'duplicate')::boolean then raise exception 'started twice'; end if;
  perform pg_temp.fails(format('select public.road_start(gen_random_uuid(), ''NO'', ''oslo'', %L, ''new'')', st), 'road_busy');
  pid := (r ->> 'project')::uuid;
  select id, t.total, t.free_place into take, total, free from private.road_takings t where t.place_id = place;
  select id into take2 from private.road_takings t where t.place_id = place2;
  if (select t.value from private.road_takings t where t.id = take) <> value then raise exception 'value follows the owner % %', (select t.value from private.road_takings t where t.id = take), value; end if;
  if total <> value + value * 15 / 100 + greatest(20000, value * 2 / 100) then raise exception 'total % of %', total, value; end if;
  if (select ask_price from public.city_holds where place_id = place) is not null then raise exception 'still for sale'; end if;

  perform pg_temp.fails(format('update public.city_holds set owner_id = %L where place_id = %L', ben, place), 'road_taking');
  perform pg_temp.fails(format('update public.city_holds set ask_price = 5 where place_id = %L', place), 'road_taking');
  if free is not null then
    perform pg_temp.fails(format('insert into public.city_holds (place_id, owner_id, tenure, source) values (%L, %L, ''own'', ''city'')', free, ben), 'place_taken');
  end if;

  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.road_accept(%L)', take), 'not_found');
  perform pg_temp.fails(format('select public.road_sue(%L)', take), 'not_found');
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.road_sue(%L, %L, ''annshop'')', take, ann), 'road_firm');
  perform pg_temp.fails(format('select public.road_sue(%L, %L, ''twinlaw'')', take, twin), 'road_firm');
  perform pg_temp.fails(format('select public.road_sue(%L, %L, ''benshop'')', take, ben), 'road_firm');
  r := public.road_state('NO', 'oslo');
  if not exists (select 1 from jsonb_array_elements(r -> 'takings') x, jsonb_array_elements(x -> 'firms') f where f ->> 'name' = 'Haugen Law')
     or exists (select 1 from jsonb_array_elements(r -> 'takings') x, jsonb_array_elements(x -> 'firms') f where f ->> 'name' = 'Twin Law') then raise exception 'firms %', r -> 'takings'; end if;
  bal := private.money_balance(law);
  r := public.road_sue(take, law, 'haugen');
  if (r ->> 'more')::int < 30 or private.money_balance(law) <> bal + (r ->> 'firmFee')::bigint then raise exception 'suit %', r; end if;
  perform pg_temp.fails(format('select public.road_sue(%L)', take), 'road_closed');
  perform pg_temp.fails(format('select public.road_accept(%L)', take), 'road_closed');
  perform public.road_accept(take2);
  perform pg_temp.fails(format('select public.road_sue(%L)', take2), 'road_closed');

  bal := private.money_balance(ann);
  perform private.road_tick_city('NO', 'oslo');
  if private.money_balance(ann) <> bal then raise exception 'paid early'; end if;
  update private.road_takings set deadline = now() - interval '1 minute' where status = 'accepted';
  update private.road_takings set suit_ends = now() - interval '1 minute', odds_more = 100, odds_moved = 0 where id = take;
  select t.total into total from private.road_takings t where t.id = take2;
  perform private.road_tick_city('NO', 'oslo');
  perform private.road_tick_city('NO', 'oslo');
  perform private.road_settle(take);
  perform private.road_settle(take2);
  select count(*) into n from public.settlements where recipient_id = ann and kind = 'city_road_paid';
  if n <> 2 then raise exception 'paid % times', n; end if;
  if (select t.status from private.road_takings t where t.id = take) <> 'more' or (select t.paid - t.total from private.road_takings t where t.id = take) <> value * 15 / 100 then raise exception 'more money wrong'; end if;
  if exists (select 1 from public.city_holds where place_id in (place, place2)) then raise exception 'still held'; end if;
  perform pg_temp.fails(format('insert into public.city_holds (place_id, owner_id, tenure, source) values (%L, %L, ''own'', ''city'')', place, ann), 'place_taken');

  if (select status from private.road_projects where id = pid) <> 'building' then raise exception 'not building'; end if;
  select room into before from private.road_streets('NO', 'oslo') x where x.street = st;
  update private.road_projects set done_at = now() - interval '1 minute' where id = pid;
  perform private.road_tick_city('NO', 'oslo');
  if (select status from private.road_projects where id = pid) <> 'done' or not exists (select 1 from private.road_bonus where project_id = pid and room = 60) then raise exception 'not done'; end if;
end $$;

do $$
declare
  boss uuid := (select user_id from public.admins limit 1); cat uuid := pg_temp.mk('Cat Road'); st text; place text; take uuid; bal numeric; left_ bigint;
begin
  perform pg_temp.as_user(cat);
  select private.road_street(c.area, c.address) into st from public.city_places c where c.country_code = 'NO' and c.city_id = 'oslo' and c.area = 1 and c.role not in ('home', 'public')
     and not c.starter and c.civic is null group by 1 order by count(*) desc, 1 limit 1;
  update public.city_rules set value = 99 where key = 'roadWidenPlaces';
  perform pg_temp.road_fill(st, cat, 1, 'catshop', 'cafe');
  select place_id into place from public.city_holds where owner_id = cat;
  perform private.road_book('NO', 'oslo', 1000000000000, 'toll', 'test');
  perform pg_temp.as_user(boss);
  perform public.road_start(gen_random_uuid(), 'NO', 'oslo', st, 'widen');
  select id into take from private.road_takings where owner_id = cat;
  perform pg_temp.as_user(cat);
  perform public.road_sue(take);
  update private.road_takings set suit_ends = now() - interval '1 minute', odds_more = 0, odds_moved = 100 where id = take;
  select private.road_balance('NO', 'oslo') into left_;
  bal := private.money_balance(cat);
  perform private.road_settle(take);
  if private.money_balance(cat) <> bal or not exists (select 1 from public.city_holds where place_id = place) then raise exception 'moved road still took it'; end if;
  if private.road_balance('NO', 'oslo') <= left_ then raise exception 'money not back'; end if;
end $$;
