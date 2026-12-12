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
insert into cast_ids values ('seller', pg_temp.mk_player('Hold Seller')), ('buyer', pg_temp.mk_player('Hold Buyer'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

insert into public.player_market_base_prices (country_code, subject, price)
select 'NO', s, p from (values ('good:flour', 10), ('good:bread', 3), ('model:eq.oven', 1500)) b (s, p)
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); l jsonb; lid uuid;
begin
  if (select value from public.player_market_rules where key = 'holdings.enforce') <> 0 then raise exception 'the holdings rule must start switched off'; end if;
  perform pg_temp.as_user(sid);
  l := public.player_market_create('goods', 'NO', 'bread', '[]', 5, 3, null, null, 3);
  perform public.player_market_withdraw((l ->> 'id')::uuid);

  update public.player_market_rules set value = 1 where key = 'holdings.enforce';
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'flour', '[]', 1, 10, null, null, 10)$q$, 'not_held');

  perform public.sync_player_account('{"currency":"NOK","cash":1000,"netWorth":1000,"gameWeek":1}'::jsonb,
    '[{"kind":"stockLot","id":1,"good":"flour","quantity":60,"value":600},{"kind":"stockLot","id":2,"good":"flour","quantity":40,"value":400},{"kind":"equipment","id":5,"value":1200},{"kind":"building","id":9,"value":900000}]'::jsonb);
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'flour', '[]', 101, 10, null, null, 10)$q$, 'not_held');
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'bread', '[]', 1, 3, null, null, 3)$q$, 'not_held');
  l := public.player_market_create('goods', 'NO', 'flour', '[]', 100, 10, null, null, 10);
  lid := (l ->> 'id')::uuid;
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'flour', '[]', 1, 10, null, null, 10)$q$, 'not_held');

  perform pg_temp.as_user(bid);
  perform public.player_market_buy(lid, gen_random_uuid(), 40);
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'flour', '[]', 1, 10, null, null, 10)$q$, 'not_held');
  perform public.player_market_withdraw(lid);
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'flour', '[]', 61, 10, null, null, 10)$q$, 'not_held');
  perform public.player_market_create('goods', 'NO', 'flour', '[]', 60, 10, null, null, 10);

  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":6}]', 1, 1200, null, null, null)$q$, 'not_held');
  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"vehicle","id":5}]', 1, 1200, null, null, null)$q$, 'not_held');
  l := public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":5}]', 1, 1200, null, null, null);
  perform pg_temp.as_user(bid);
  perform public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid());
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":5}]', 1, 1200, null, null, null)$q$, 'not_held');
  perform public.sync_player_account('{"currency":"NOK","cash":1000,"netWorth":1000,"gameWeek":2}'::jsonb, '[{"kind":"building","id":9,"value":900000}]'::jsonb);
  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":5}]', 1, 1200, null, null, null)$q$, 'not_held');

  perform pg_temp.expect_error($q$select public.player_market_create('buildingForRent', 'NO', null, '[{"kind":"building","id":10}]', 1, 5000, 12, null, 5000)$q$, 'not_held');
  perform public.player_market_create('buildingForRent', 'NO', null, '[{"kind":"building","id":9}]', 1, 5000, 12, null, 5000);
  perform pg_temp.expect_error($q$select public.player_market_create('plot', 'NO', null, '[{"kind":"plot","id":3}]', 1, 5000, null, null, 5000)$q$, 'not_held');
  perform pg_temp.expect_error($q$select public.player_market_create('wholeBusiness', 'NO', null, '[]', 1, 50000, null, '{"buildings":[],"equipment":[],"staffContracts":[{"kind":"employmentContract","id":77}]}'::jsonb, 50000)$q$, 'not_held');

  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform public.player_market_create('plot', 'NO', null, '[{"kind":"plot","id":3}]', 1, 5000, null, null, 5000);
end $$;
