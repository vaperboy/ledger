\ir fixtures/saves.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise; end if;
end $$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

do $$
declare u uuid := pg_temp.mk('Save Checker'); r jsonb;
begin
  perform pg_temp.as_user(u);
  perform pg_temp.fails($q$select public.save_game(0, 'this is not a save at all', null)$q$, 'invalid_save');
  perform pg_temp.fails(format('select public.save_game(0, %L, null)', 'ledger-save-1' || E'\n' || '{"title":"x"}' || E'\n' || 'QUJDREVGR0hJSktMTU5PUA=='), 'invalid_save');
  perform pg_temp.fails(format('select public.save_game(3, %L, null)', pg_temp.pack(1)), 'invalid_request');
  r := public.save_game(0, pg_temp.pack(10, 'ten'), null);
  r := public.save_game(0, pg_temp.pack(12, 'twelve'), 1);
  perform pg_temp.fails(format('select public.save_game(0, %L, 2, true)', pg_temp.pack(5, 'five')), 'save_older');
  perform pg_temp.fails(format('select public.save_game(0, %L, 2, false)', pg_temp.pack(5, 'five')), 'save_older');
  r := public.save_game(0, pg_temp.pack(12, 'again'), 2, true);
  if (r ->> 'rev')::int <> 3 then raise exception 'same week refused: %', r; end if;
  if (select week from public.save_blobs where user_id = u and slot = 0) <> 12 then raise exception 'high water not kept'; end if;
  perform public.reset_save_slot(0);
  if exists (select 1 from public.save_blobs where user_id = u) or exists (select 1 from private.save_history where user_id = u) then raise exception 'reset left a save'; end if;
  r := public.save_game(0, pg_temp.pack(1, 'fresh'), null);
  if (r ->> 'rev')::int <> 1 then raise exception 'new game save refused: %', r; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Save Hoarder'); i int;
begin
  perform pg_temp.as_user(u);
  update public.player_market_rules set minimum = 100, value = 2000 where key = 'save.account_chars';
  update public.player_market_rules set value = 100000 where key = 'save.max_chars';
  perform public.save_game(0, pg_temp.pack(1, repeat('a', 400)), null);
  perform pg_temp.fails(format('select public.save_game(0, %L, 1)', pg_temp.pack(2, repeat('b', 3000))), 'storage_full');
  perform pg_temp.fails(format('select public.save_game(1, %L, null)', pg_temp.pack(1, repeat('c', 1200))), 'storage_full');
  update public.player_market_rules set value = 100000 where key = 'save.max_chars';
  perform pg_temp.fails(format('select public.save_game(0, %L, 1)', pg_temp.pack(2, repeat('d', 200000))), 'invalid_request');
  update public.player_market_rules set minimum = 1, value = 2 where key = 'save.writes_day';
  perform public.save_game(0, pg_temp.pack(2, 'x'), 1);
  perform pg_temp.fails(format('select public.save_game(0, %L, 2)', pg_temp.pack(3, 'x')), 'rate_limited');
  update public.player_market_rules set value = 1 where key = 'save.restores_day';
  perform public.restore_save_backup(0, 1);
  perform pg_temp.fails('select public.restore_save_backup(0, 1)', 'rate_limited');
end $$;

do $$
declare u uuid := pg_temp.mk('Sandbox Hopeful'); r jsonb;
begin
  update private.store_flags set enabled = true where key = 'sandbox_open';
  if private.sandbox_allowed(u) then raise exception 'the sandbox switch opens sandbox receipts to everyone'; end if;
  insert into private.store_testers (user_id) values (u);
  if not private.sandbox_allowed(u) then raise exception 'a listed tester lost the sandbox'; end if;
end $$;

do $$
begin
  if has_table_privilege('anon', 'public.grant_notices', 'select') or has_table_privilege('authenticated', 'public.grant_notices', 'insert')
     or has_table_privilege('authenticated', 'public.grant_notices', 'update') or has_table_privilege('authenticated', 'public.grant_notices', 'delete') then
    raise exception 'grant_notices still has table grants for players';
  end if;
  if not exists (select 1 from private.store_flags where key = 'import_open' and not enabled) then raise exception 'import must start closed'; end if;
end $$;

do $$
declare dev text := 'device-redeem-0001'; n int; r jsonb; ids uuid[] := '{}'; u uuid; i int;
begin
  for i in 1..12 loop
    u := pg_temp.mk('Redeemer ' || i);
    insert into public.device_leases (user_id, device_id) values (u, dev);
    ids := ids || u;
  end loop;
  for i in 1..10 loop
    perform pg_temp.as_user(ids[i]);
    r := public.redeem_code('NOSUCHCODE-' || i || '-XXXX');
    if r ->> 'reason' <> 'invalid' then raise exception 'try % should be answered: %', i, r; end if;
  end loop;
  perform pg_temp.as_user(ids[11]);
  r := public.redeem_code('NOSUCHCODE-11-XXXX');
  if r ->> 'reason' <> 'locked' then raise exception 'a device may not try codes through many accounts: %', r; end if;
end $$;
