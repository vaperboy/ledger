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
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); l jsonb; r jsonb; ref numeric; i int;
begin
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 50000, null, %L, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":1}]', '{"ageYears":5}'), 'outside_band');
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":1}]', 1, 330000 * 0.78 * power(0.86, 5) * 0.5, null, '{"ageYears":5}', 1);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 100000, null, null, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":2}]'), 'outside_band');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 100000, null, %L, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":2}]', '{"colour":"red"}'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 100000, null, %L, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":2}]', '{"ageYears":"old"}'), 'invalid_listing');
  l := public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":3}]', 1, 330000 * 0.78 * power(0.86, 30) * 0.5, null, '{"ageYears":99}', 1);
  if (select age_years from public.player_market_listings where id = (l ->> 'id')::uuid) <> 30 then raise exception 'age should clamp to 30'; end if;
  l := public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":4}]', 1, 200000, null, '{"ageYears":-4}', 1);
  if (select age_years from public.player_market_listings where id = (l ->> 'id')::uuid) <> 0 then raise exception 'negative age should clamp to 0'; end if;
  if (select bundle from public.player_market_listings where id = (l ->> 'id')::uuid) is not null then raise exception 'details must not be stored as a bundle'; end if;

  l := public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":5}]', 1, 100000, null, '{"ageYears":4}', 1);
  perform pg_temp.as_user(bid);
  r := public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid());
  if (select unit_price from public.player_market_trades where id = (r ->> 'tradeID')::uuid) <> 100000 or (select subject from public.player_market_trades where id = (r ->> 'tradeID')::uuid) <> 'model:veh.van_s' then raise exception 'used trade should record per model'; end if;
  for i in 1..2 loop
    perform pg_temp.as_user(sid);
    l := public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', jsonb_build_array(jsonb_build_object('kind', 'vehicle', 'id', 40 + i)), 1, 100000, null, '{"ageYears":4}', 1);
    perform pg_temp.as_user(bid);
    perform public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid());
  end loop;
  if public.player_market_reference_price('NO', 'model:veh.van_s', null) <> 100000 then raise exception 'three trades make the median the reference, whatever the age'; end if;
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 49999, null, %L, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":60}]', '{"ageYears":1}'), 'outside_band');
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":61}]', 1, 50000, null, '{"ageYears":1}', 1);
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":62}]', 1, 200000, null, null, 1);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 200001, null, null, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":63}]'), 'outside_band');
end $$;

do $$
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 218399, null, null, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_l', '[{"kind":"vehicle","id":70}]'), 'outside_band');
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_l', '[{"kind":"vehicle","id":71}]', 1, 218400, null, null, 1);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 873601, null, null, 1)', 'equipmentOrVehicle', 'NO', 'veh.van_l', '[{"kind":"vehicle","id":72}]'), 'outside_band');
  perform public.player_market_create('equipmentOrVehicle', 'NO', 'veh.van_l', '[{"kind":"vehicle","id":73}]', 1, 873600, null, '{"ageYears":0}', 1);
end $$;
