\ir fixtures/saves.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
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
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, level, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', 10, now());
  return u;
end $$;

create temp table dl_cast (k text primary key, id uuid);
insert into dl_cast values ('a', pg_temp.mk_player('Lena Ask')), ('b', pg_temp.mk_player('Odd Brun'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from dl_cast where k = $1 $$;

do $$
declare a uuid := pg_temp.id('a'); r jsonb;
begin
  perform pg_temp.as_user(a);
  r := public.claim_device('device-aaaa1111');
  if r ->> 'holder' <> 'me' or (r ->> 'epoch')::bigint <> 1 then raise exception 'first claim: %', r; end if;
  r := public.claim_device('device-aaaa1111');
  if r ->> 'holder' <> 'me' or (r ->> 'epoch')::bigint <> 1 then raise exception 'renew: %', r; end if;
  r := public.claim_device('device-bbbb2222');
  if r ->> 'holder' <> 'other' or (r ->> 'epoch')::bigint <> 1 then raise exception 'second device: %', r; end if;
  if (select device_id from public.device_leases where user_id = a) <> 'device-aaaa1111' then raise exception 'lease moved without takeover'; end if;
  r := public.claim_device('device-bbbb2222', true);
  if r ->> 'holder' <> 'me' or (r ->> 'epoch')::bigint <> 2 then raise exception 'takeover: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a');
begin
  perform pg_temp.expect_error('select private.require_lease(''' || a || ''', ''device-aaaa1111'')', 'other_device');
  update public.device_leases set renewed_at = now() - interval '3 minutes' where user_id = a;
  perform private.require_lease(a, 'device-aaaa1111');
  if (select epoch from public.device_leases where user_id = a) <> 3 then raise exception 'lapsed lease not taken over'; end if;
  if (select device_id from public.device_leases where user_id = a) <> 'device-aaaa1111' then raise exception 'lapsed lease holder'; end if;
  perform private.require_lease(a, null);
  perform private.require_lease(pg_temp.id('b'), null);
end $$;

do $$
declare a uuid := pg_temp.id('a'); r jsonb;
begin
  perform pg_temp.as_user(a);
  r := public.save_game(0, pg_temp.pack(1, 'x'), null);
  if (r ->> 'rev')::bigint <> 1 then raise exception 'create: %', r; end if;
  perform pg_temp.expect_error(format('select public.save_game(0, %L, 0)', pg_temp.pack(2, 'y')), 'save_conflict');
  r := public.save_game(0, pg_temp.pack(2, 'y'), 1);
  if (r ->> 'rev')::bigint <> 2 then raise exception 'update: %', r; end if;
  r := public.save_game(0, pg_temp.pack(3, 'z'), 0, true);
  if (r ->> 'rev')::bigint <> 3 then raise exception 'force: %', r; end if;
  if public.save_rev(0) <> 3 then raise exception 'save_rev'; end if;
  if (select payload from public.save_blobs where user_id = a and slot = 0) <> pg_temp.pack(3, 'z') then raise exception 'payload'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); r jsonb;
begin
  perform private.settle(a, 100, 'USD', 'test', 'r1', 'one');
  perform private.settle(a, 50, 'USD', 'test', 'r2', 'two');
  perform pg_temp.as_user(a);
  r := public.reserve_settlements('device-aaaa1111');
  if jsonb_array_length(r) <> 2 then raise exception 'first device: %', r; end if;
  r := public.reserve_settlements('device-bbbb2222');
  if jsonb_array_length(r) <> 0 then raise exception 'second device: %', r; end if;
  update public.settlements set reserved_until = now() - interval '1 minute' where recipient_id = a;
  r := public.reserve_settlements('device-bbbb2222');
  if jsonb_array_length(r) <> 2 then raise exception 'after expiry: %', r; end if;
  perform public.ack_settlements((select array_agg((e ->> 'id')::uuid) from jsonb_array_elements(r) e));
  if jsonb_array_length(public.reserve_settlements('device-aaaa1111')) <> 0 then raise exception 'first device after ack'; end if;
  if jsonb_array_length(public.reserve_settlements('device-bbbb2222')) <> 0 then raise exception 'second device after ack'; end if;
end $$;

do $$
declare fn text;
begin
  foreach fn in array array['public.claim_device(text, boolean)', 'public.save_game(int, text, bigint, boolean, text)', 'public.save_rev(int)', 'public.reserve_settlements(text)'] loop
    if has_function_privilege('anon', fn, 'execute') then raise exception 'anon may call %', fn; end if;
    if not has_function_privilege('authenticated', fn, 'execute') then raise exception 'a player may not call %', fn; end if;
  end loop;
end $$;
