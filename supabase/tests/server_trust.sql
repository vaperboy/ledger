\ir fixtures/saves.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text, anon boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at) values (u, nm, true, cc, now() - interval '40 days');
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise; end if;
end $$;

create function pg_temp.tx(orig text, env text) returns jsonb language sql as $$
  select jsonb_build_object('originalTransactionId', orig, 'transactionId', orig, 'productId', 'com.ledger.gold.pouch', 'bundleId', 'com.matasdovyda.ledger', 'environment', env);
$$;

do $$
declare u uuid := pg_temp.mk('Shop Buyer', 'NO'); t uuid := pg_temp.mk('Shop Tester', 'NO'); r jsonb;
begin
  perform pg_temp.fails(format('select public.grant_purchase(%L, ''s-1'', ''com.ledger.gold.pouch'', %L)', u, pg_temp.tx('s-1', 'Sandbox')), 'sandbox_purchase');
  perform pg_temp.fails(format('select public.grant_purchase(%L, ''s-2'', ''com.ledger.gold.pouch'', %L)', u, pg_temp.tx('s-2', 'Xcode')), 'sandbox_purchase');
  r := public.grant_purchase(u, 'p-1', 'com.ledger.gold.pouch', pg_temp.tx('p-1', 'Production') || jsonb_build_object('appAccountToken', u));
  if not (r ->> 'granted')::boolean then raise exception 'production purchase refused: %', r - 'state'; end if;
  insert into private.store_testers (user_id) values (t);
  r := public.grant_purchase(t, 's-3', 'com.ledger.gold.pouch', pg_temp.tx('s-3', 'Sandbox') || jsonb_build_object('appAccountToken', t));
  if not (r ->> 'granted')::boolean then raise exception 'tester sandbox refused'; end if;
  update private.store_flags set enabled = true where key = 'sandbox_open';
  perform pg_temp.fails(format('select public.grant_purchase(%L, ''s-4'', ''com.ledger.gold.pouch'', %L)', u, pg_temp.tx('s-4', 'Sandbox')), 'sandbox_purchase');
  update private.store_flags set enabled = false where key = 'sandbox_open';
  perform pg_temp.as_user(u);
  perform pg_temp.fails(format('select public.admin_set_store_tester(%L, true)', u), 'not_admin');
  perform pg_temp.fails('select public.admin_set_sandbox_open(true)', 'not_admin');
end $$;

do $$
declare reader uuid := pg_temp.mk('Nora Reader', 'NO'); jp uuid := pg_temp.mk('Jun Yen', 'JP'); big uuid := pg_temp.mk('Bea Huge', 'NO'); r jsonb; v numeric;
begin
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values
    (jp, 1000000, 0, 10), (big, 20000000000, 0, 10), (reader, 5000, 0, 10);
  perform pg_temp.as_user(reader);
  r := public.read_leaderboards('global', 300);
  select (x ->> 'netWorth')::numeric into v from jsonb_array_elements(r) x where x ->> 'playerID' = jp::text;
  if v is distinct from 1000000 then
    raise exception 'a board figure is game money and is not converted: %', v;
  end if;
  if exists (select 1 from jsonb_array_elements(r) x where x ->> 'playerID' = big::text) then raise exception 'unreviewed giant listed'; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Sal Saver', 'NO'); r jsonb; i int; n int;
begin
  perform pg_temp.as_user(u);
  r := public.save_game(0, pg_temp.pack(1, 'v1'), null);
  for i in 1..5 loop r := public.save_game(0, pg_temp.pack(i + 1, 'v' || (i + 1)), i); end loop;
  select count(*) into n from private.save_history where user_id = u and slot = 0;
  if n <> 3 then raise exception 'backups kept: %', n; end if;
  r := public.save_backups(0);
  if jsonb_array_length(r) <> 3 or (r #>> '{0,rev}')::int <> 5 then raise exception 'backup list: %', r; end if;
  r := public.restore_save_backup(0, 5);
  if r ->> 'payload' <> pg_temp.pack(5, 'v5') then raise exception 'restore: %', r; end if;
  perform pg_temp.fails('select public.restore_save_backup(0, 1)', 'not_found');
end $$;

do $$
declare a uuid := pg_temp.mk('Ann Anon', 'NO', true); b uuid := pg_temp.mk('Bo Friend', 'NO');
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  insert into public.store_cabinet (user_id, def_id, serial, origin, source) select a, i.id, 1, 'found', 'box' from private.store_items i where not coalesce(i.bound, true) limit 1;
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.send_friend_gift(%L, (select def_id from public.store_cabinet where user_id = %L limit 1), 1)', b, a), 'link_account');
end $$;

do $$
declare u uuid := pg_temp.mk('Jo Jobs', 'NO');
begin
  perform pg_temp.as_user(u);
  update public.job_runs set last_run = null;
  perform private.run_due_jobs();
  if current_setting('request.jwt.claim.sub', true) <> u::text then raise exception 'caller claim lost: %', current_setting('request.jwt.claim.sub', true); end if;
  perform pg_temp.fails('select public.register_push_token(''not-a-token-but-long-enough-to-pass-the-old-length-rule'', ''production'', null)', 'invalid_value');
  perform public.register_push_token(repeat('ab', 32), 'production', null);
end $$;
