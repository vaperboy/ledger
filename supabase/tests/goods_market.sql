\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute sql;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg not like code || '%' then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.mk(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('ann', pg_temp.mk('Ann Player')), ('ben', pg_temp.mk('Ben Player')), ('cal', pg_temp.mk('Cal Elsewhere', 'IN'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

create function pg_temp.row(g text, cc text default 'NO') returns private.goods_prices language sql as $$
  select * from private.goods_prices where country_code = cc and good = g;
$$;

create function pg_temp.run(days numeric) returns void language plpgsql as $$
begin
  update private.goods_prices set updated_at = now() - days * interval '1 day';
  perform private.goods_market_update();
end $$;

update public.player_market_rules set value = 1 where key = 'goods.min_players';

create function pg_temp.near(a numeric, b numeric) returns boolean language sql as $$ select abs(a - b) <= 0.0001 * greatest(1, abs(b)) $$;

do $$
begin
  if (select string_agg(class || ' ' || low || ' ' || high || ' ' || sensitivity || ' ' || daily_limit, ', ' order by class) from private.market_classes where class in ('raw', 'processed', 'finished'))
     <> 'finished 0.75 1.4 0.35 0.02, processed 0.6 2.0 0.5 0.03, raw 0.5 2.5 0.6 0.04' then raise exception 'class table differs from the market rules'; end if;
  if (select count(*) from private.market_goods where position(':' in good) = 0) <> 41 or (select count(*) from private.goods_prices where position(':' in good) = 0) <> 23 * 41 then raise exception 'every good needs a price in every country'; end if;
  if exists (select 1 from private.market_goods where good in ('power', 'legal', 'guards')) then raise exception 'services and power keep their own rules'; end if;
  if (select class from private.market_goods where good = 'logs') <> 'raw' or (select class from private.market_goods where good = 'timber') <> 'processed'
     or (select class from private.market_goods where good = 'bread') <> 'finished' then raise exception 'classes wrong'; end if;
  if exists (select 1 from private.goods_prices where position(':' in good) = 0 and (price is null or price <> base)) then raise exception 'prices start at base'; end if;
  if (pg_temp.row('cement')).base <> 5600 or (pg_temp.row('cement', 'PL')).base <> 4340 then raise exception 'base follows the cost index'; end if;
  if exists (select 1 from private.goods_prices s join private.computer_player_demand d on d.country_code = s.country_code and d.good = s.good where s.baseline <> d.weekly_demand) then
    raise exception 'computer volume differs from the computer players';
  end if;
end $$;

do $$
begin
  if not pg_temp.near(private.goods_target(100, 200, 100, 'raw'), 100 * power(2.0, 0.6)) then raise exception 'scarce raw'; end if;
  if not pg_temp.near(private.goods_target(100, 100, 200, 'processed'), 100 * power(0.5, 0.5)) then raise exception 'flooded processed'; end if;
  if not pg_temp.near(private.goods_target(100, 200, 100, 'finished'), 100 * power(2.0, 0.35)) then raise exception 'scarce finished'; end if;
  if private.goods_target(100, 1000000, 1, 'raw') <> 250 or private.goods_target(100, 1, 1000000, 'raw') <> 50 then raise exception 'raw range'; end if;
  if private.goods_target(100, 1000000, 1, 'processed') <> 200 or private.goods_target(100, 1, 1000000, 'processed') <> 60 then raise exception 'processed range'; end if;
  if private.goods_target(100, 1000000, 1, 'finished') <> 140 or private.goods_target(100, 1, 1000000, 'finished') <> 75 then raise exception 'finished range'; end if;
  if private.goods_target(100, 5, 0, 'raw') <> 250 then raise exception 'zero supply gives the top'; end if;
  if private.goods_target(100, 0, 5, 'raw') <> 50 then raise exception 'zero demand gives the bottom'; end if;
  if private.goods_target(100, 0, 0, 'raw') <> 100 then raise exception 'no information stays at base'; end if;
  if not pg_temp.near(private.goods_step(100, 250, 0.04, 1), 104) or not pg_temp.near(private.goods_step(100, 50, 0.04, 1), 96) then raise exception 'daily limit'; end if;
  if private.goods_step(100, 101, 0.04, 1) <> 101 or private.goods_step(100, 250, 0.04, 0) <> 100 then raise exception 'step'; end if;
end $$;

do $$
declare start numeric; i int; baseline0 numeric;
begin
  update private.goods_prices set demand = baseline * 100, supply = baseline, baseline = 0 where country_code = 'NO' and good = 'logs';
  update public.player_market_rules set value = 30 where key = 'goods.half_life_days';
  start := (pg_temp.row('logs')).price;
  for i in 1..24 loop
    update private.goods_prices set updated_at = now() - interval '1 hour' where country_code = 'NO' and good = 'logs';
    perform private.goods_market_update();
  end loop;
  if (pg_temp.row('logs')).price > start * 1.04 + 0.0001 or (pg_temp.row('logs')).price < start * 1.039 then raise exception 'a day of hourly updates must move exactly the daily limit: % from %', (pg_temp.row('logs')).price, start; end if;

  update private.goods_prices set price = start, demand = 1000, supply = 1, updated_at = now() - interval '3 days' where country_code = 'NO' and good = 'logs';
  perform private.goods_market_update();
  if not pg_temp.near((pg_temp.row('logs')).price, start * power(1.04, 3)) then raise exception 'three missed days: %', (pg_temp.row('logs')).price; end if;
  perform private.goods_market_update();
  if not pg_temp.near((pg_temp.row('logs')).price, start * power(1.04, 3)) then raise exception 'running twice must not move twice'; end if;
  update private.goods_prices set price = start, demand = 1000, supply = 1, updated_at = now() - interval '300 days' where country_code = 'NO' and good = 'logs';
  perform private.goods_market_update();
  if (pg_temp.row('logs')).price > start * 2.5 + 0.001 then raise exception 'a long gap may not leave the range'; end if;
  update public.player_market_rules set value = 2 where key = 'goods.half_life_days';
  select weekly_demand into baseline0 from private.computer_player_demand where country_code = 'NO' and good = 'logs';
  update private.goods_prices set price = base, demand = baseline0, supply = baseline0, baseline = baseline0 where country_code = 'NO' and good = 'logs';
end $$;

do $$
declare sand numeric;
begin
  update private.goods_prices set price = 6, demand = 0, supply = 0, baseline = 0 where country_code = 'NO' and good = 'grain';
  perform pg_temp.run(1.0 / 24);
  if (pg_temp.row('grain')).price <> 6 then raise exception 'nothing known keeps the base'; end if;
  update private.goods_prices set demand = 10, supply = 0 where country_code = 'NO' and good = 'grain';
  perform pg_temp.run(1.0 / 24);
  if (pg_temp.row('grain')).price <= 6 then raise exception 'a cheap good must still move in an hour'; end if;
end $$;

do $$
declare ann uuid := pg_temp.id('ann'); ben uuid := pg_temp.id('ben'); cal uuid := pg_temp.id('cal'); r jsonb; d numeric := (pg_temp.row('logs')).baseline; p0 numeric;
begin
  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.report_goods_week(1, ''{}'')', 'not_signed_in');
  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select public.report_goods_week(-1, ''{}'')', 'invalid_report');
  perform pg_temp.fails('select public.report_goods_week(1, ''[]'')', 'invalid_report');
  perform pg_temp.fails('select public.report_goods_week(1, ''{"logs":{"bought":-1}}'')', 'invalid_report');
  perform pg_temp.fails('select public.report_goods_week(1, ''{"logs":{"bought":"NaN"}}'')', 'invalid_report');
  perform pg_temp.fails('select public.report_goods_week(1, ''{"logs":{"wanted":1e30}}'')', 'invalid_report');
  perform pg_temp.fails('select public.report_goods_week(1, ''{"logs":{"price":1}}'')', 'invalid_report');
  perform pg_temp.fails('select public.report_goods_week(1, ''{"logs":{"bought":1,"imported":2}}'')', 'invalid_report');
  if exists (select 1 from private.market_reports) then raise exception 'a refused report was kept'; end if;

  r := public.report_goods_week(1, '{"logs":{"bought":1000000000,"wanted":1000000000,"imported":1000000000},"unknown":{"bought":1},"power":{"bought":5}}', 'DE');
  if r ->> 'country' <> 'NO' or (r ->> 'goods')::int <> 1 or (r ->> 'ignored')::int <> 2 then raise exception 'report answer %', r; end if;
  perform pg_temp.fails('select public.report_goods_week(1, ''{}'')', 'already_reported');
  p0 := (pg_temp.row('logs')).price;
  perform pg_temp.run(30);
  if not pg_temp.near((pg_temp.row('logs')).demand, d + 0.1 * d * (1 - power(0.5, 15))) then raise exception 'one player is capped: % of %', (pg_temp.row('logs')).demand, d; end if;
  if (pg_temp.row('logs')).price > p0 * power(1.1, 0.6) + 0.001 then raise exception 'one player moved the price too far'; end if;
  if (pg_temp.row('logs')).import_share > 0.2501 or (pg_temp.row('logs')).import_share < 0.24 then raise exception 'import share % ', (pg_temp.row('logs')).import_share; end if;
  if (pg_temp.row('logs', 'DE')).demand <> (pg_temp.row('logs', 'DE')).baseline then raise exception 'the server country must win over the argument'; end if;

  perform public.report_goods_week(2, '{"logs":{"produced":1000000000}}');
  if (select count(*) from private.market_report_lines where user_id = ann) <> 1 then raise exception 'a new week must replace the old one'; end if;
  perform pg_temp.run(30);
  if (pg_temp.row('logs')).supply <= d or (pg_temp.row('logs')).supply > d * 1.1 + 0.001 or (pg_temp.row('logs')).demand > d * 1.001 then raise exception 'reports must not add up: % %', (pg_temp.row('logs')).demand, (pg_temp.row('logs')).supply; end if;
  if (pg_temp.row('logs')).price >= (pg_temp.row('logs')).base then raise exception 'dumping must lower the price'; end if;

  update private.market_reports set reported_at = now() - interval '8 days' where user_id = ann;
  perform pg_temp.run(30);
  if (pg_temp.row('logs')).supply > d * 1.001 then raise exception 'an old report must stop counting'; end if;

  perform pg_temp.as_user(cal);
  perform pg_temp.fails('select public.report_goods_week(1, ''{}'')', 'invalid_country');
  if public.report_goods_week(1, '{}', 'SE') ->> 'country' <> 'SE' then raise exception 'the argument is used when the server has no country'; end if;

  perform set_config('ledger.gated', '', true);
  update private.store_flags set enabled = false where key in ('gate_apple', 'gate_attest');
  perform pg_temp.fails('do $f$ begin for i in 1..7 loop perform private.online_gate_check((select id from cast_ids where k = ''ann''), ''report_goods_week''); end loop; end $f$', 'rate_limited');
end $$;

do $$
declare ann uuid := pg_temp.id('ann'); ben uuid := pg_temp.id('ben'); l jsonb; lid uuid; cbase numeric; d numeric;
begin
  delete from private.market_reports;
  update private.goods_prices set price = base, demand = baseline, supply = baseline, import_share = 0 where country_code = 'NO';
  select base_price.price into cbase from public.player_market_base_prices base_price where country_code = 'NO' and subject = 'good:cement';
  d := (pg_temp.row('cement')).baseline;
  perform pg_temp.as_user(ann);
  l := pg_temp.pmc('goods', 'NO', 'cement', '[]', 50, cbase * 1.8, null, null, null);
  lid := (l ->> 'id')::uuid;
  perform pg_temp.run(1);
  if (pg_temp.row('cement')).supply <= d then raise exception 'a listing counts as supply'; end if;
  perform pg_temp.as_user(ben);
  perform pg_temp.pmb(lid, gen_random_uuid(), 10);
  perform pg_temp.run(1);
  if (pg_temp.row('cement')).demand <= d then raise exception 'a purchase counts as demand'; end if;

  update private.goods_prices set price = cbase * 0.6 where country_code = 'NO' and good = 'cement';
  if public.player_market_reference_price('NO', 'good:cement') <> round(cbase * 0.6, 4) then raise exception 'the band must follow the market price'; end if;
  perform pg_temp.fails(format('select pg_temp.pmb(%L, gen_random_uuid(), 1)', lid), 'outside_band');
  perform pg_temp.as_user(ann);
  if public.player_market_withdraw(lid) ->> 'status' <> 'withdrawn' then raise exception 'a seller must be able to take an offer back'; end if;
  perform pg_temp.fails(format('select public.player_market_create(''goods'', ''NO'', ''cement'', ''[]'', 40, %s)', cbase * 1.8), 'outside_band');
  perform public.player_market_create('goods', 'NO', 'cement', '[]', 40, cbase);

  perform pg_temp.pmc('goods', 'NO', 'livestock', '[]', 5, (pg_temp.row('livestock')).price, null, null, null);
end $$;

do $$
declare n int; bad int; pr numeric;
begin
  perform private.cp_seed_world();
  update private.goods_prices set price = base * 1.5 where country_code = 'DE' and good = 'bread';
  perform private.cp_run_all(true);
  select price into pr from public.player_market_base_prices where country_code = 'DE' and subject = 'good:bread';
  select count(*), count(*) filter (where not l.unit_price between pr * 1.5 * 0.5 and pr * 1.5 * 2) into n, bad
    from public.player_market_listings l join private.computer_players c on c.user_id = l.seller_id
   where l.status = 'live' and l.kind = 'goods' and l.good = 'bread' and l.country_code = 'DE';
  if n = 0 or bad > 0 then raise exception 'computer players must sell at the market price: % of %', bad, n; end if;
  if exists (select 1 from public.player_market_listings l join private.computer_players c on c.user_id = l.seller_id
              where l.status = 'live' and l.kind = 'goods' and l.good = 'bread' and l.country_code = 'DE' and l.unit_price < pr) then raise exception 'computer prices ignore the market'; end if;
  perform pg_temp.run(30);
  if exists (select 1 from private.goods_prices s where s.country_code = 'DE' and s.demand > s.baseline * 1.001) then raise exception 'computer players must be counted once'; end if;
end $$;

do $$
declare ann uuid := pg_temp.id('ann'); r jsonb; g jsonb;
begin
  delete from private.goods_price_days;
  update private.goods_prices set price = base, import_share = 0 where country_code = 'NO';
  insert into private.goods_price_days (country_code, good, day, price) values
    ('NO', 'steel', (now() at time zone 'utc')::date - 35, 1), ('NO', 'steel', (now() at time zone 'utc')::date - 7, 40000), ('NO', 'steel', (now() at time zone 'utc')::date - 1, 42000);
  perform pg_temp.as_user(ann);
  r := public.goods_market('NO');
  if r ->> 'currency' <> 'NOK' or jsonb_array_length(r -> 'goods') <> 41 or r -> 'classes' -> 'raw' ->> 'dailyLimit' <> '0.04' then raise exception 'market answer %', r; end if;
  select x into g from jsonb_array_elements(r -> 'goods') x where x ->> 'good' = 'steel';
  if (g ->> 'price')::numeric <> 46000 or (g ->> 'importPrice')::numeric <> 57500 or (g ->> 'change7d')::numeric <> 0.15 then raise exception 'steel %', g; end if;
  if private.goods_import_price(100, 0) <> 125 or private.goods_import_price(100, 0.5) <> 137.5 or private.goods_import_price(100, 1) <> 150 then raise exception 'import price'; end if;
  if pg_column_size(r) > 16000 or length(r::text) > 12000 then raise exception 'market answer too large: %', length(r::text); end if;
  r := public.goods_market_history('NO', 'steel');
  if jsonb_array_length(r -> 'days') <> 2 then raise exception 'history %', r; end if;
  perform pg_temp.fails('select public.goods_market(''XX'')', 'invalid_country');
  perform pg_temp.fails('select public.goods_market_history(''NO'', ''power'')', 'not_found');
  update public.player_market_rules set value = 1.1 where key = 'goods.inflation';
  if public.player_market_reference_price('NO', 'good:steel') <> 50600 then raise exception 'inflation scales the price'; end if;
end $$;

do $$
declare f record;
begin
  if not exists (select 1 from public.job_runs where name = 'goods_market' and every = interval '1 hour') then raise exception 'the job is missing'; end if;
  update public.job_runs set last_run = now();
  update public.job_runs set last_run = null where name = 'goods_market';
  update private.goods_prices set updated_at = now() - interval '1 day';
  perform private.run_due_jobs();
  if exists (select 1 from private.goods_prices where updated_at < now()) then raise exception 'the job did not update the prices'; end if;
  for f in select p.oid, p.oid::regprocedure::text as sig, s.nspname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where p.proname in ('report_goods_week', 'goods_market', 'goods_market_history') or p.proname like 'goods\_%' loop
    if has_function_privilege('anon', f.oid, 'execute') then raise exception '% open to anon', f.sig; end if;
    if f.nspname = 'private' and has_function_privilege('authenticated', f.oid, 'execute') then raise exception 'private % is reachable', f.sig; end if;
    if f.nspname = 'public' and not has_function_privilege('authenticated', f.oid, 'execute') then raise exception '% closed to players', f.sig; end if;
  end loop;
  if exists (select 1 from pg_class c join pg_namespace s on s.oid = c.relnamespace
              where s.nspname = 'private' and c.relname in ('market_classes', 'market_goods', 'goods_prices', 'goods_price_days', 'market_reports', 'market_report_lines')
                and (not c.relrowsecurity or has_table_privilege('authenticated', c.oid, 'select') or has_table_privilege('anon', c.oid, 'select'))) then
    raise exception 'market tables are open';
  end if;
end $$;
