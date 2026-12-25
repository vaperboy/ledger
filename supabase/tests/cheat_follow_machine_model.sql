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
create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;
create temp table mm_cast (k text primary key, id uuid);
insert into mm_cast values ('seller', pg_temp.mk_player('Machine Seller')), ('buyer', pg_temp.mk_player('Machine Buyer'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mm_cast where k = $1 $$;
\ir fixtures/fund.sql
select pg_temp.fund_all();
insert into public.player_market_base_prices (country_code, subject, price)
values ('NO', 'model:eq.cheat.small', 1000), ('NO', 'model:eq.cheat.big', 1000000)
on conflict (country_code, subject) do update set price = excluded.price;
create function pg_temp.sync(items text) returns jsonb language sql as $$
  select public.sync_player_account('{"currency":"NOK","cash":1000,"netWorth":1000,"gameWeek":1}'::jsonb, items::jsonb);
$$;
create function pg_temp.list(item bigint, model text, price numeric) returns text language sql as $$
  select format('select public.player_market_create(''equipmentOrVehicle'', ''NO'', %L, ''[{"kind":"equipment","id":%s}]'', 1, %s, null, null, %s)', model, item, price, price);
$$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); r jsonb; lid uuid; small numeric; big numeric; moved bigint;
begin
  small := private.pm_reference_server('NO', 'model:eq.cheat.small', 0);
  big := private.pm_reference_server('NO', 'model:eq.cheat.big', 0);
  perform pg_temp.as_user(sid);
  perform pg_temp.sync('[{"kind":"equipment","id":1,"value":0,"model":"eq.cheat.small"},{"kind":"equipment","id":2,"value":0},{"kind":"equipment","id":3,"value":0}]');
  perform pg_temp.expect_error(pg_temp.list(1, 'eq.cheat.big', big), 'not_held');
  perform pg_temp.sync('[{"kind":"equipment","id":1,"value":0,"model":"eq.cheat.big"},{"kind":"equipment","id":2,"value":0},{"kind":"equipment","id":3,"value":0}]');
  perform pg_temp.expect_error(pg_temp.list(1, 'eq.cheat.big', big), 'not_held');
  execute pg_temp.list(2, 'eq.cheat.small', small) into r;
  perform public.player_market_withdraw((r ->> 'id')::uuid);
  perform pg_temp.expect_error(pg_temp.list(2, 'eq.cheat.big', big), 'not_held');
  execute pg_temp.list(3, 'eq.cheat.big', big) into r;

  execute pg_temp.list(1, 'eq.cheat.small', small) into r;
  lid := (r ->> 'id')::uuid;
  perform pg_temp.as_user(bid);
  perform public.player_market_buy(lid, gen_random_uuid());
  select item_id into moved from public.player_holdings where owner_id = bid and kind = 'equipment';
  if (select model from public.player_holdings where owner_id = bid and item_id = moved) <> 'eq.cheat.small' then raise exception 'the model did not follow the machine'; end if;
  perform pg_temp.expect_error(pg_temp.list(moved, 'eq.cheat.big', big), 'not_held');
end $$;
