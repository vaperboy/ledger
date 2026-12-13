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
insert into cast_ids values ('a', pg_temp.mk_player('Anna Led')), ('b', pg_temp.mk_player('Berit Led')), ('c', pg_temp.mk_player('Carl Led')), ('d', pg_temp.mk_player('Dag Led')), ('e', pg_temp.mk_player('Eva Led'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.player_market_base_prices (country_code, subject, price)
select 'NO', s, p from (values ('good:grain', 0.3), ('good:flour', 10), ('model:eq.oven', 1500)) b (s, p)
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare a uuid := pg_temp.id('a'); r jsonb; req uuid := gen_random_uuid();
begin
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error('select public.wallet_deposit(100, gen_random_uuid())', 'online_only');
  perform pg_temp.expect_error('select public.wallet_withdraw(100, gen_random_uuid())', 'online_only');
  perform pg_temp.as_user(pg_temp.id('e'));
  r := public.sync_player_account('{"currency":"NOK","cash":90000000,"netWorth":1,"gameWeek":0,"graceWeek":0}'::jsonb);
  if (r ->> 'cash')::numeric <> 2000000 or not (r ->> 'limited')::boolean then raise exception 'the first report must stop at the start allowance: %', r; end if;
  r := public.sync_player_account('{"currency":"NOK","cash":2040000,"netWorth":1,"gameWeek":1,"graceWeek":0}'::jsonb);
  if (r ->> 'cash')::numeric <> 2040000 or (r ->> 'limited')::boolean then raise exception 'an honest week must be paid: %', r; end if;
  r := public.sync_player_account('{"currency":"NOK","cash":2040000,"netWorth":1,"gameWeek":1,"graceWeek":0}'::jsonb);
  if (r ->> 'cash')::numeric <> 2040000 then raise exception 'repeating a report must change nothing: %', r; end if;
  r := public.sync_player_account('{"currency":"NOK","cash":999999999,"netWorth":1,"gameWeek":2,"graceWeek":0}'::jsonb);
  if (r ->> 'cash')::numeric > 2040000 + 20000 + 0.015 * 2200000 + 1 or not (r ->> 'limited')::boolean then raise exception 'one week cannot pay more than the bound: %', r; end if;
  r := public.sync_player_account('{"currency":"NOK","cash":0,"netWorth":1,"gameWeek":3,"graceWeek":0}'::jsonb);
  if (r ->> 'cash')::numeric < 0 then raise exception 'losses cannot go below nothing'; end if;
  perform pg_temp.as_user(a);
  perform pg_temp.set_wallet(a, 150000);
  if (public.wallet_state() ->> 'balance')::numeric <> 150000 then raise exception 'wallet state wrong'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); l jsonb; r jsonb; wa numeric; wb numeric;
begin
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'grain', '[]', 1000000000, 0.3, null, null, null)$q$, 'not_held');
  perform public.sync_player_account('{"currency":"NOK","cash":9000000000000,"netWorth":9000000000000,"gameWeek":1,"graceWeek":0}'::jsonb,
    '[{"kind":"stockLot","id":1,"good":"grain","quantity":1000000000,"value":300000000},{"kind":"stockLot","id":2,"good":"flour","quantity":500,"value":5000}]'::jsonb);
  if private.money_balance(a) <> 150000 + 2000000 then raise exception 'a first report may add only the start allowance: %', private.money_balance(a); end if;
  if (select cash from public.player_accounts where owner_id = a) <> 2150000 then raise exception 'cash in the account row must be the server balance'; end if;
  perform pg_temp.set_wallet(a, 150000);
  if (select coalesce(sum(quantity), 0) from public.player_holdings where owner_id = a and good = 'grain') <> 0 then raise exception 'grain beyond the registration limit must be refused'; end if;
  if (select coalesce(sum(quantity), 0) from public.player_holdings where owner_id = a and good = 'flour') <> 500 then raise exception 'small stock should register'; end if;
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'flour', '[]', 501, 10, null, null, null)$q$, 'not_held');
  l := public.player_market_create('goods', 'NO', 'flour', '[]', 500, 10, null, null, null);

  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.player_market_buy(%L, gen_random_uuid(), 100)', l ->> 'id'), 'insufficient_funds');
  if exists (select 1 from public.player_market_trades where buyer_id = b) then raise exception 'a refused purchase left a trade'; end if;
  perform pg_temp.set_wallet(b, 2000);
  r := public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid(), 100);
  if (r ->> 'total')::numeric <> 1000 or (r ->> 'fee')::numeric <> 30 then raise exception 'buy wrong %', r; end if;
  wa := private.money_balance(a); wb := private.money_balance(b);
  if wa <> 150000 + 970 or wb <> 1000 then raise exception 'ledger wrong seller %, buyer %', wa, wb; end if;
  if (select sum(quantity) from public.player_holdings where owner_id = b and good = 'flour') <> 100 or (select sum(quantity) from public.player_holdings where owner_id = a and good = 'flour') <> 400 then raise exception 'stock did not move'; end if;
  perform pg_temp.expect_error(format('select public.player_market_buy(%L, gen_random_uuid(), 401)', l ->> 'id'), 'quantity_unavailable');
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); l jsonb; l2 jsonb; r jsonb;
begin
  perform pg_temp.as_user(a);
  perform public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":2}'::jsonb, '[{"kind":"equipment","id":77,"value":1500}]'::jsonb);
  l := public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":77}]', 1, 1500, null, null, null);
  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":77}]', 1, 1500, null, null, null)$q$, 'already_listed');
  perform pg_temp.as_user(b);
  perform pg_temp.fund(b, 100000);
  r := public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid());
  if exists (select 1 from public.player_holdings where owner_id = a and kind = 'equipment' and item_id = 77) then raise exception 'the seller still holds a sold asset'; end if;
  if not exists (select 1 from public.player_holdings where owner_id = b and kind = 'equipment') then raise exception 'the buyer must hold it'; end if;
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":77}]', 1, 1500, null, null, null)$q$, 'not_held');
  perform public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":3}'::jsonb, '[{"kind":"equipment","id":77,"value":1500}]'::jsonb);
  perform pg_temp.expect_error($q$select public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":77}]', 1, 1500, null, null, null)$q$, 'not_held');
end $$;

do $$
declare c uuid := pg_temp.id('c'); l jsonb;
begin
  perform pg_temp.as_user(c);
  perform public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":1}'::jsonb, '[{"kind":"building","id":1,"value":1000000}]'::jsonb);
  perform pg_temp.expect_error($q$select public.player_market_create('buildingForSale', 'NO', null, '[{"kind":"building","id":1}]', 1, 900000000000, null, null, 500000000000)$q$, 'outside_band');
  l := public.player_market_create('buildingForSale', 'NO', null, '[{"kind":"building","id":1}]', 1, 1500000, null, null, 1);
  if l ->> 'id' is null then raise exception 'a fair building price must list'; end if;
  perform public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":2}'::jsonb, '[{"kind":"building","id":2,"value":900000000},{"kind":"plot","id":3,"value":4000000000}]'::jsonb);
  if exists (select 1 from public.player_holdings where owner_id = c and kind in ('building') and item_id = 2) or exists (select 1 from public.player_holdings where owner_id = c and kind = 'plot') then raise exception 'registration above the daily limit must be refused'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); d uuid := pg_temp.id('d'); r jsonb;
begin
  perform pg_temp.as_user(d);
  r := public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":10,"graceWeek":3}'::jsonb);
  perform public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":11,"graceWeek":0}'::jsonb);
  if (select grace_week from public.player_accounts where owner_id = d) <> 3 then raise exception 'grace must not be dropped at once'; end if;
  perform pg_temp.expect_error($q$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":100000,"graceWeek":0}'::jsonb)$q$, 'implausible_week');
  update public.player_accounts set grace_changed_at = now() - interval '2 days' where owner_id = d;
  perform public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12,"graceWeek":0}'::jsonb);
  if (select grace_week from public.player_accounts where owner_id = d) <> 2 then raise exception 'grace leaves one week per day'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); l jsonb; i int; t numeric;
begin
  perform pg_temp.as_user(a);
  perform pg_temp.fund(a, 1000000000);
  perform pg_temp.fund(b, 1000000000);
  perform public.register_device('wash-device-0001');
  perform pg_temp.as_user(b);
  perform public.register_device('wash-device-0002');
  for i in 1..30 loop
    perform pg_temp.as_user(a);
    insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (a, 'stockLot', 5000 + i, 'grain', 10, 3);
    l := public.player_market_create('goods', 'NO', 'grain', '[]', 10, 0.6, null, null, null);
    perform pg_temp.as_user(b);
    perform public.player_market_buy((l ->> 'id')::uuid, gen_random_uuid(), 10);
    perform pg_temp.as_user(a);
    insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (a, 'stockLot', 7000 + i, 'grain', 10, 3);
  end loop;
  t := private.pm_reference_server('NO', 'good:grain');
  if t > 0.3 * 1.4 + 0.001 then raise exception 'two accounts moved the reference to %', t; end if;
  if (select count(distinct (seller_id, buyer_id)) from public.player_market_trades where subject = 'good:grain') <> 1 then raise exception 'fixture: one pair expected'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); l jsonb; fee numeric;
begin
  if private.pm_fee(0.15) <> 0.01 or private.pm_fee(100) <> 3 or private.pm_fee(0.005) > 0.005 then raise exception 'fee rule wrong'; end if;
end $$;


do $$
declare d uuid := pg_temp.id('d'); reg jsonb;
begin
  perform pg_temp.as_user(d);
  reg := public.sync_player_account('{"currency":"NOK","cash":0,"netWorth":0,"gameWeek":1,"graceWeek":0}'::jsonb,
    '[{"kind":"stockLot","id":1,"good":"grain","quantity":1000000000,"value":1},{"kind":"stockLot","id":2,"good":"nosuchgood","quantity":5,"value":1}]'::jsonb);
  if (select coalesce(sum(quantity), 0) from public.player_holdings where owner_id = d) <> 0 then raise exception 'stock claimed below its price was registered: %', reg; end if;
  perform pg_temp.expect_error($q$select public.player_market_create('goods', 'NO', 'grain', '[]', 1000000000, 0.3, null, null, null)$q$, 'not_held');
end $$;
