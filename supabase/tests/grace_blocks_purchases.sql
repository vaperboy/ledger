\ir fixtures/market.sql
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
insert into cast_ids values ('seller', pg_temp.mk_player('Grace Seller')), ('buyer', pg_temp.mk_player('Grace Buyer')), ('free', pg_temp.mk_player('Grace Free'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

insert into public.player_market_base_prices (country_code, subject, price)
select 'NO', s, p from (values ('good:flour', 10), ('model:eq.oven', 1500)) b (s, p)
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); fid uuid := pg_temp.id('free'); goods uuid; oven uuid; house uuid; lease jsonb;
begin
  perform pg_temp.as_user(sid);
  goods := (pg_temp.pmc('goods', 'NO', 'flour', '[]', 100, 10, null, null, 10) ->> 'id')::uuid;
  oven := (pg_temp.pmc('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":1}]', 1, 1200, null, null, null) ->> 'id')::uuid;
  house := (pg_temp.pmc('buildingForRent', 'NO', null, '[{"kind":"building","id":2}]', 1, 5000, 12, null, 5000) ->> 'id')::uuid;
  perform pg_temp.pmc('buildingForRent', 'NO', null, '[{"kind":"building","id":3}]', 1, 5000, 12, null, 5000);
  perform pg_temp.pmc('plot', 'NO', null, '[{"kind":"plot","id":4}]', 1, 5000, null, null, 5000);

  perform pg_temp.as_user(bid);
  perform public.sync_player_account('{"currency":"NOK","cash":10,"netWorth":-5000,"loanTotal":90000,"loanCount":1,"graceWeek":2,"gameWeek":30}'::jsonb);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L)', oven, gen_random_uuid()), 'in_grace');
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', house, gen_random_uuid()), 'in_grace');
  if (select status from public.player_market_listings where id = oven) <> 'live' then raise exception 'a blocked purchase changed the listing'; end if;
  if exists (select 1 from public.player_market_trades where buyer_id = bid) or exists (select 1 from public.player_market_leases where tenant_id = bid) then raise exception 'a blocked purchase left a record'; end if;
  perform pg_temp.pmb(goods, gen_random_uuid(), 10);

  update public.player_market_rules set value = 0 where key = 'grace.block_big';
  perform pg_temp.pmb(oven, gen_random_uuid());
  update public.player_market_rules set value = 1 where key = 'grace.block_big';

  perform public.sync_player_account('{"currency":"NOK","cash":900000,"netWorth":800000,"graceWeek":0,"gameWeek":31}'::jsonb);
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', house, gen_random_uuid()), 'in_grace');
  update public.player_accounts set grace_changed_at = now() - interval '2 days' where owner_id = bid;
  perform public.sync_player_account('{"currency":"NOK","cash":900000,"netWorth":800000,"graceWeek":0,"gameWeek":32}'::jsonb);
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', house, gen_random_uuid()), 'in_grace');
  update public.player_accounts set grace_changed_at = now() - interval '2 days' where owner_id = bid;
  perform public.sync_player_account('{"currency":"NOK","cash":900000,"netWorth":800000,"graceWeek":0,"gameWeek":33}'::jsonb);
  lease := public.player_market_start_lease(house, gen_random_uuid());
  if lease is null then raise exception 'a player out of grace must be able to rent'; end if;

  perform pg_temp.as_user(fid);
  perform public.player_market_start_lease((select id from public.player_market_listings where assets @> '[{"kind":"building","id":3}]'), gen_random_uuid());
end $$;
