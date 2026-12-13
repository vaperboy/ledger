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
insert into cast_ids values ('ann', pg_temp.mk_player('Ann Syn')), ('bob', pg_temp.mk_player('Bob Syn'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

do $$
declare r jsonb; a public.player_accounts; n int;
begin
  perform pg_temp.as_user(pg_temp.id('ann'));
  r := public.sync_player_account(
    '{"currency":"NOK","cash":125000.456,"netWorth":900000,"loanTotal":250000,"loanCount":2,"taxOwed":4000,"wageShortfall":0,"graceWeek":0,"gameWeek":10}'::jsonb,
    '[{"kind":"building","id":7,"value":600000},{"kind":"equipment","id":8,"value":12000},{"kind":"stockLot","id":9,"good":"flour","quantity":400,"value":220},{"kind":"employmentContract","id":10}]'::jsonb);
  if not (r ->> 'accepted')::boolean or (r -> 'holdings' ->> 'accepted')::int <> 4 then raise exception 'sync failed: %', r; end if;
  select * into a from public.player_accounts where owner_id = pg_temp.id('ann');
  if a.cash <> 125000.46 or a.net_worth <> 737220.46 or a.loan_total <> 250000 or a.loan_count <> 2 or a.tax_owed <> 4000 or a.game_week <> 10 or a.grace_week <> 0 then raise exception 'account row wrong'; end if;
  if (select quantity from public.player_holdings where owner_id = pg_temp.id('ann') and kind = 'stockLot' and good = 'flour') <> 400 then raise exception 'stock lot wrong'; end if;

  r := public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"graceWeek":3,"gameWeek":11}'::jsonb, '[{"kind":"plot","id":1}]'::jsonb);
  select count(*) into n from public.player_holdings where owner_id = pg_temp.id('ann');
  if n <> 1 then raise exception 'holdings must be replaced, found %', n; end if;
  select * into a from public.player_accounts where owner_id = pg_temp.id('ann');
  if a.grace_week <> 3 or a.loan_total <> 0 or a.game_week <> 11 then raise exception 'second sync wrong'; end if;

  r := public.sync_player_account('{"currency":"NOK","cash":999,"netWorth":999,"gameWeek":5}'::jsonb, '[]'::jsonb);
  if (r ->> 'accepted')::boolean or not (r ->> 'stale')::boolean then raise exception 'older week must be refused'; end if;
  if (select game_week from public.player_accounts where owner_id = pg_temp.id('ann')) <> 11 then raise exception 'stale sync changed the row'; end if;
  if (select count(*) from public.player_holdings where owner_id = pg_temp.id('ann')) <> 1 then raise exception 'stale sync changed holdings'; end if;
end $$;

select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"graceWeek":5,"gameWeek":12}'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"loanTotal":-5,"gameWeek":12}'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"nok","cash":1,"netWorth":1,"gameWeek":12}'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":"1","netWorth":1,"gameWeek":12}'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1}'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12}'::jsonb, '[{"kind":"castle","id":1}]'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12}'::jsonb, '[{"kind":"building","id":1},{"kind":"building","id":1}]'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12}'::jsonb, '[{"kind":"stockLot","id":1}]'::jsonb)$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12}'::jsonb, (select jsonb_agg(jsonb_build_object('kind', 'building', 'id', g)) from generate_series(1, 3001) g))$$, 'invalid_account');
select pg_temp.expect_error($$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12}'::jsonb, '{"kind":"plot"}'::jsonb)$$, 'invalid_account');

do $$
begin
  if (select count(*) from public.player_holdings where owner_id = pg_temp.id('ann')) <> 1 then raise exception 'a refused sync changed holdings'; end if;
  perform pg_temp.as_user(pg_temp.id('bob'));
  perform set_config('role', 'authenticated', true);
  if exists (select 1 from public.player_accounts where owner_id = pg_temp.id('ann')) or exists (select 1 from public.player_holdings where owner_id = pg_temp.id('ann')) then
    raise exception 'another player can read an account';
  end if;
  perform set_config('role', 'postgres', true);
  if has_function_privilege('anon', 'public.sync_player_account(jsonb, jsonb)', 'execute') then raise exception 'sync open to anon'; end if;
  if not has_function_privilege('authenticated', 'public.sync_player_account(jsonb, jsonb)', 'execute') then raise exception 'sync closed to players'; end if;
  perform set_config('request.jwt.claim.sub', '', true);
  perform pg_temp.expect_error($q$select public.sync_player_account('{"currency":"NOK","cash":1,"netWorth":1,"gameWeek":12}'::jsonb)$q$, 'not_signed_in');
end $$;
