create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Paula78')), ('buyer', pg_temp.mk_player('Kari Nord')), ('other', pg_temp.mk_player('Ola Berg'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

do $$
declare n int; no_van numeric; us_van numeric; sid uuid := pg_temp.id('seller'); l jsonb;
begin
  select count(distinct country_code) into n from public.player_market_base_prices;
  if n <> 23 then raise exception 'expected 23 countries, found %', n; end if;
  if (select count(*) from public.player_market_base_prices where subject like 'good:%') <> 23 * 31 then raise exception 'goods not seeded for every country'; end if;
  if (select count(*) from public.player_market_base_prices where subject like 'model:veh.%') <> 23 * 26 then raise exception 'vehicles not seeded for every country'; end if;
  if (select count(*) from public.player_market_base_prices where subject like 'model:eq.%') <> 23 * 321 then raise exception 'equipment not seeded for every country'; end if;
  if exists (select 1 from public.player_market_countries c where not exists (select 1 from public.player_market_base_prices b where b.country_code = c.code)) then raise exception 'a country has no prices'; end if;
  if (select price from public.player_market_base_prices where country_code = 'NO' and subject = 'good:grain') <> 0.3 then raise exception 'grain base price wrong'; end if;
  if (select price from public.player_market_base_prices where country_code = 'NO' and subject = 'model:veh.van_s') <> 330000 then raise exception 'vehicle price wrong'; end if;
  select price into no_van from public.player_market_base_prices where country_code = 'NO' and subject = 'model:eq.' || (select split_part(subject, '.', 2) || '.' || split_part(subject, '.', 3) from public.player_market_base_prices where country_code = 'NO' and subject like 'model:eq.%' order by subject limit 1);
  if no_van <= 0 then raise exception 'equipment price missing'; end if;
  if (select count(distinct price) from public.player_market_base_prices where subject = (select min(subject) from public.player_market_base_prices where subject like 'model:eq.%')) < 2 then raise exception 'equipment prices should follow each country cost index'; end if;
  if (select count(distinct price) from public.player_market_base_prices where subject = 'good:grain') <> 1 then raise exception 'goods prices should be the same everywhere'; end if;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); l jsonb; eq text; p numeric;
begin
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 999, null, null, 999)', 'goods', 'NO', 'grain', '[]'), 'outside_band');
  l := public.player_market_create('goods', 'NO', 'grain', '[]', 5, 0.3, null, null, 999);
  if (select base_price from public.player_market_listings where id = (l ->> 'id')::uuid) is not null then raise exception 'declared base price for goods must not be kept'; end if;
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 1, null, null, 1)', 'goods', 'NO', 'unseeded_good', '[]'), 'no_reference_price');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 1, null, null, null)', 'goods', 'NO', 'unseeded_good', '[]'), 'no_reference_price');

  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 330000, null, null, 330000)', 'equipmentOrVehicle', 'NO', '[{"kind":"vehicle","id":1}]'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 330000, null, null, 330000)', 'equipmentOrVehicle', 'NO', 'veh.not_a_model', '[{"kind":"vehicle","id":1}]'), 'no_reference_price');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 100000, null, null, 100000)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":1}]'), 'outside_band');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 700000, null, null, 700000)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":1}]'), 'outside_band');
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":1}]', 1, 165000, null, null, 1);
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":2},{"kind":"vehicle","id":3}]', 1, 1320000, null, null, 1);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 1320001, null, null, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":4},{"kind":"vehicle","id":5}]'), 'outside_band');

  l := public.player_market_create('buildingForSale', 'NO', null, '[{"kind":"building","id":90}]', 1, 777777, null, null, 777777);
  if (select base_price from public.player_market_listings where id = (l ->> 'id')::uuid) <> 777777 then raise exception 'buildings keep the declared value'; end if;
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 1555555, null, null, 777777)', 'buildingForSale', 'NO', '[{"kind":"building","id":91}]'), 'outside_band');
  perform public.player_market_create('plot', 'NO', null, '[{"kind":"plot","id":92}]', 1, 50000, null, null, 50000);
  perform public.player_market_create('wholeBusiness', 'NO', null, '[]', 1, 100000, null, '{"equipment":[{"kind":"equipment","id":93}]}', 100000);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 100000, null, %L, null)', 'wholeBusiness', 'NO', '[]', '{"equipment":[{"kind":"equipment","id":94}]}'), 'no_reference_price');
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); l jsonb; r jsonb; i int;
begin
  perform pg_temp.as_user(sid);
  l := public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":10},{"kind":"vehicle","id":11}]', 1, 600000, null, null, 1);
  perform pg_temp.as_user(bid);
  r := public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid());
  if (select unit_price from public.player_market_trades where id = (r ->> 'tradeID')::uuid) <> 300000 then raise exception 'a trade of two assets should record the price per asset'; end if;
  if (select subject from public.player_market_trades where id = (r ->> 'tradeID')::uuid) <> 'model:veh.van_s' then raise exception 'trade subject should be the model'; end if;
  for i in 1..2 loop
    perform pg_temp.as_user(sid);
    l := public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', jsonb_build_array(jsonb_build_object('kind', 'vehicle', 'id', 20 + i)), 1, 300000, null, null, 1);
    perform pg_temp.as_user(bid);
    perform public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid());
  end loop;
  if public.player_market_reference_price('NO', 'model:veh.van_s', null) <> 300000 then raise exception 'three trades should now set the reference'; end if;
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 149999, null, null, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":30}]'), 'outside_band');
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":31}]', 1, 150000, null, null, 1);
end $$;
