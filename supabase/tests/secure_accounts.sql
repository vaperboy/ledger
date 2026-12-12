create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, apple text default null) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', apple is null);
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at) values (u, nm, true, 'NO', now() - interval '40 days');
  if apple is not null then insert into auth.identities (user_id, provider, provider_id) values (u, 'apple', apple); end if;
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise exception 'expected % got %: %', code, sqlerrm, sql; end if;
end $$;

create function pg_temp.hit(path text) returns void language plpgsql as $$
begin
  perform set_config('ledger.gated', '', true);
  perform set_config('request.path', path, true);
  perform gate.online_gate();
end $$;

create function pg_temp.attest(u uuid) returns void language plpgsql as $$
begin
  insert into private.attest_sessions (user_id, key_id, valid_until) values (u, 'k', now() + interval '10 minutes')
    on conflict (user_id) do update set valid_until = excluded.valid_until;
end $$;

do $$
declare guest uuid := pg_temp.mk('Gus Guest'); apple uuid := pg_temp.mk('Ana Apple', 'sub-ana'); r jsonb;
begin
  perform pg_temp.as_user(guest);
  perform pg_temp.hit('/rest/v1/save_blobs');
  perform pg_temp.hit('/rpc/market_my_unlisted_read');
  perform pg_temp.fails('select pg_temp.hit(''/rpc/market_list'')', 'apple_required');
  perform pg_temp.fails('select pg_temp.hit(''/rest/v1/rpc/player_market_create'')', 'apple_required');
  perform pg_temp.fails('select pg_temp.hit(''/rpc/run_once/'')', 'apple_required');
  perform pg_temp.hit('/rpc/save_game');

  perform pg_temp.as_user(apple);
  perform pg_temp.fails('select pg_temp.hit(''/rpc/market_list'')', 'attest_required');
  r := public.online_access();
  if not (r ->> 'appleLinked')::boolean or (r ->> 'attested')::boolean then raise exception 'access wrong: %', r; end if;
  perform pg_temp.attest(apple);
  perform pg_temp.hit('/rpc/market_list');
  r := public.online_access();
  if not (r ->> 'attested')::boolean or (r ->> 'attestedUntil') is null then raise exception 'access wrong after attest: %', r; end if;
  update private.attest_sessions set valid_until = now() - interval '1 second' where user_id = apple;
  perform pg_temp.fails('select pg_temp.hit(''/rpc/market_list'')', 'attest_required');
  perform pg_temp.attest(apple);
  update private.store_flags set enabled = false where key = 'gate_attest';
  delete from private.attest_sessions where user_id = apple;
  perform pg_temp.hit('/rpc/market_list');
  update private.store_flags set enabled = true where key = 'gate_attest';
  update private.store_flags set enabled = false where key = 'gate_apple';
  perform pg_temp.attest(apple);
  perform pg_temp.as_user(guest);
  perform pg_temp.attest(guest);
  perform pg_temp.hit('/rpc/market_list');
  update private.store_flags set enabled = true where key = 'gate_apple';
  perform pg_temp.as_user(null);
  perform pg_temp.hit('/rpc/market_list');
end $$;

do $$
declare a uuid := pg_temp.mk('Bea Apple', 'sub-bea'); b uuid := pg_temp.mk('Bob Copy'); i int;
begin
  perform pg_temp.attest(a);
  perform pg_temp.as_user(a);
  for i in 1..6 loop perform pg_temp.hit('/rpc/publish_leaderboard'); end loop;
  perform pg_temp.fails('select pg_temp.hit(''/rpc/publish_leaderboard'')', 'rate_limited');
  perform pg_temp.hit('/rpc/market_list');
  update private.gate_counts set bucket = bucket - interval '1 minute' where user_id = a and rpc = 'publish_leaderboard' and kind = 'm';
  for i in 1..6 loop perform pg_temp.hit('/rpc/publish_leaderboard'); end loop;
  update private.gate_counts set n = 1000 where user_id = a and rpc = 'publish_leaderboard' and kind = 'd';
  update private.gate_counts set bucket = bucket - interval '1 minute' where user_id = a and rpc = 'publish_leaderboard' and kind = 'm';
  perform pg_temp.fails('select pg_temp.hit(''/rpc/publish_leaderboard'')', 'rate_limited');
  update private.store_flags set enabled = false where key = 'gate_limits';
  perform pg_temp.hit('/rpc/publish_leaderboard');
  update private.store_flags set enabled = true where key = 'gate_limits';

  insert into auth.identities (user_id, provider, provider_id) values (b, 'apple', 'sub-bea');
  perform pg_temp.as_user(b);
  perform pg_temp.fails('select pg_temp.hit(''/rpc/market_list'')', 'apple_taken');
end $$;

do $$
declare a uuid := pg_temp.mk('Cy Check', 'sub-cy'); cnt int;
begin
  perform pg_temp.attest(a);
  perform pg_temp.as_user(a);
  perform pg_temp.hit('/rpc/market_list');
  perform set_config('ledger.gated', 'market_list', true);
  perform private.online_gate_check(a, 'market_list');
  perform private.online_gate_check(a, 'market_list');
  select g.n into cnt from private.gate_counts g where user_id = a and rpc = 'market_list' and kind = 'm';
  if cnt <> 1 then raise exception 'inner check counted again: %', cnt; end if;
  perform set_config('ledger.gated', '', true);
  perform pg_temp.fails('select private.online_gate_check(pg_temp.mk(''No Link''), ''anything_else'')', 'apple_required');
end $$;

do $$
declare a uuid := pg_temp.mk('Dee Device', 'sub-dee'); b uuid := pg_temp.mk('Ed Device', 'sub-ed'); c uuid := pg_temp.mk('Flo Device', 'sub-flo');
        ch text; r jsonb; key text := 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
begin
  ch := public.attest_issue_challenge(a, 'register');
  if char_length(ch) < 40 then raise exception 'short challenge %', ch; end if;
  perform pg_temp.fails(format('select public.attest_register_key(%L, %L, %L, %L, %L)', a, key, 'pk', 'production', 'unknown-challenge'), 'attest_challenge');
  perform pg_temp.fails(format('select public.attest_register_key(%L, %L, %L, %L, %L)', b, key, 'pk', 'production', ch), 'attest_challenge');
  r := public.attest_register_key(a, key, 'pk-a', 'production', ch);
  if (r ->> 'attestedUntil') is null or not private.attested(a) then raise exception 'not attested after register: %', r; end if;
  perform pg_temp.fails(format('select public.attest_register_key(%L, %L, %L, %L, %L)', a, key, 'pk-a', 'production', ch), 'attest_challenge');
  perform pg_temp.fails(format('select public.attest_register_key(%L, %L, %L, %L, %L)', a, key, 'pk-a', 'production', public.attest_issue_challenge(a, 'register')), 'attest_known');
  r := public.attest_register_key(b, key, 'pk-b', 'production', public.attest_issue_challenge(b, 'register'));
  perform pg_temp.fails(format('select public.attest_register_key(%L, %L, %L, %L, %L)', c, key, 'pk-c', 'production', public.attest_issue_challenge(c, 'register')), 'attest_device_full');
  if (public.attest_key_for(a, key) ->> 'publicKey') <> 'pk-a' or public.attest_key_for(c, key) is not null then raise exception 'key lookup wrong'; end if;

  update private.attest_sessions set valid_until = now() - interval '1 minute' where user_id = a;
  if private.attested(a) then raise exception 'expired session still attested'; end if;
  ch := public.attest_issue_challenge(a, 'assert');
  perform pg_temp.fails(format('select public.attest_accept_assertion(%L, %L, 0, %L)', a, key, ch), 'attest_replay');
  perform pg_temp.fails(format('select public.attest_accept_assertion(%L, %L, 1, %L)', a, key, 'nope'), 'attest_challenge');
  perform pg_temp.fails(format('select public.attest_accept_assertion(%L, %L, 1, %L)', a, 'ZZZZZZZZZZZZZZZZZZZZZZZZZZZZ', public.attest_issue_challenge(a, 'assert')), 'attest_unknown_key');
  r := public.attest_accept_assertion(a, key, 1, ch);
  if not private.attested(a) then raise exception 'assertion did not attest'; end if;
  perform pg_temp.fails(format('select public.attest_accept_assertion(%L, %L, 1, %L)', a, key, public.attest_issue_challenge(a, 'assert')), 'attest_replay');
  perform pg_temp.fails(format('select public.attest_accept_assertion(%L, %L, 2, %L)', a, key, public.attest_issue_challenge(a, 'register')), 'attest_challenge');
  r := public.attest_accept_assertion(a, key, 5, public.attest_issue_challenge(a, 'assert'));
  if (select counter from private.attest_keys where user_id = a and key_id = key) <> 5 then raise exception 'counter not stored'; end if;

  update private.attest_challenges set expires_at = now() - interval '1 second' where user_id = a;
  perform pg_temp.fails(format('select public.attest_accept_assertion(%L, %L, 9, %L)', a, key, ch), 'attest_challenge');
end $$;

do $$
declare u uuid := pg_temp.mk('Gil Grant', 'sub-gil'); f text;
begin
  perform pg_temp.as_user(u);
  foreach f in array array['public.attest_issue_challenge(uuid,text)', 'public.attest_key_for(uuid,text)', 'public.attest_register_key(uuid,text,text,text,text)', 'public.attest_accept_assertion(uuid,text,bigint,text)'] loop
    if has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute') then raise exception 'player can run %', f; end if;
  end loop;
  if not has_function_privilege('authenticated', 'public.online_access()', 'execute') or has_function_privilege('anon', 'public.online_access()', 'execute') then raise exception 'online_access grants wrong'; end if;
  if has_schema_privilege('authenticated', 'private', 'usage') or has_schema_privilege('anon', 'private', 'usage') then raise exception 'player reaches attest tables'; end if;
end $$;
