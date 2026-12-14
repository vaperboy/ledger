create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at) values (u, nm, true, 'NO', now() - interval '40 days');
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise exception 'expected % got %: %', code, sqlerrm, sql; end if;
end $$;

do $$
declare boss uuid := pg_temp.mk('Ada Lindqvist'); pal uuid := pg_temp.mk('Pia Player'); r jsonb;
begin
  insert into public.admins (user_id) values (boss);

  perform pg_temp.as_user(null);
  r := public.launch_status(5);
  if (r ->> 'updateRequired')::boolean or (r ->> 'maintenance')::boolean then raise exception 'fresh config blocks: %', r; end if;

  perform pg_temp.as_user(pal);
  perform pg_temp.fails('select public.admin_set_launch_config(10, false, '''', '''')', 'not_admin');
  perform pg_temp.fails('select public.admin_launch_config()', 'not_admin');
  perform pg_temp.fails('select public.admin_crash_list(5)', 'not_admin');

  perform pg_temp.as_user(boss);
  perform pg_temp.fails('select public.admin_set_launch_config(-1, false, '''', '''')', 'invalid_value');
  perform pg_temp.fails('select public.admin_set_launch_config(10, false, '''', ''http://nope'')', 'invalid_value');
  r := public.admin_set_launch_config(10, true, 'Back at noon', 'https://apps.apple.com/app/id1');
  if (r ->> 'minBuild')::int <> 10 or r ->> 'message' <> 'Back at noon' then raise exception 'config not stored: %', r; end if;
  if not exists (select 1 from public.admin_audit where action = 'launch_config' and actor_id = boss) then raise exception 'change not audited'; end if;

  perform pg_temp.as_user(null);
  r := public.launch_status(9);
  if not (r ->> 'updateRequired')::boolean or not (r ->> 'maintenance')::boolean or r ->> 'storeUrl' <> 'https://apps.apple.com/app/id1' then raise exception 'old build not stopped: %', r; end if;
  r := public.launch_status(10);
  if (r ->> 'updateRequired')::boolean then raise exception 'current build stopped: %', r; end if;

  perform pg_temp.as_user(pal);
  if not (public.launch_status(10) ->> 'maintenance')::boolean then raise exception 'maintenance hidden from a player'; end if;
  perform pg_temp.as_user(boss);
  if (public.launch_status(10) ->> 'maintenance')::boolean then raise exception 'admin did not pass maintenance'; end if;
  perform public.admin_set_launch_config(0, false, '', '');
end $$;

do $$
declare pal uuid := pg_temp.mk('Rae Reporter'); boss uuid := pg_temp.mk('Bo Larsen'); r jsonb; i int;
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.as_user(pal);
  perform pg_temp.fails('select public.report_crash(7, ''1.0'', ''iOS 18.2'', ''iPhone16,1'', ''boom'', ''sig'', '''')', 'invalid_request');
  perform pg_temp.fails('select public.report_crash(7, ''1.0'', ''iOS 18.2'', ''iPhone16,1'', ''crash'', '''', '''')', 'invalid_request');
  perform pg_temp.fails(format('select public.report_crash(7, ''1.0'', ''iOS 18.2'', ''iPhone16,1'', ''crash'', %L, '''')', repeat('x', 201)), 'invalid_request');
  perform public.report_crash(7, '1.0', 'iOS 18.2', 'iPhone16,1', 'crash', 'EXC_BAD_ACCESS in Ledger', 'frame 1' || chr(10) || 'frame 2');
  perform public.report_crash(7, '1.0', 'iOS 18.2', 'iPhone16,1', 'crash', 'EXC_BAD_ACCESS in Ledger', 'frame 1');
  perform public.report_crash(7, '1.0', 'iOS 18.3', 'iPhone15,2', 'hang', 'Main thread hang', 'frame 9');
  perform public.report_crash(8, '1.1', 'iOS 18.3', 'iPhone15,2', 'crash', 'Fatal error', 'frame 3');
  if exists (select 1 from information_schema.columns where table_schema = 'private' and table_name = 'crash_reports' and column_name ~ 'user|player|account|email') then
    raise exception 'a crash report holds a person';
  end if;

  perform pg_temp.fails('select public.admin_crash_list(5)', 'not_admin');
  perform pg_temp.as_user(boss);
  r := public.admin_crash_list(10);
  if jsonb_array_length(r) <> 2 or (r -> 0 ->> 'build')::int <> 8 or (r -> 1 ->> 'count')::int <> 3 then raise exception 'grouping wrong: %', r; end if;
  if (r -> 1 -> 'signatures' -> 0 ->> 'count')::int <> 2 or r -> 1 -> 'signatures' -> 0 ->> 'signature' <> 'EXC_BAD_ACCESS in Ledger' then raise exception 'signature grouping wrong: %', r; end if;

  perform pg_temp.as_user(pal);
  for i in 1..5 loop
    perform set_config('ledger.gated', '', true);
    perform set_config('request.path', '/rpc/report_crash', true);
    perform gate.online_gate();
  end loop;
  perform set_config('ledger.gated', '', true);
  perform set_config('request.path', '/rpc/report_crash', true);
  perform pg_temp.fails('select gate.online_gate()', 'rate_limited');
end $$;

do $$
declare f text;
begin
  foreach f in array array['public.admin_launch_config()', 'public.admin_set_launch_config(int,boolean,text,text)', 'public.admin_crash_list(int)'] loop
    if has_function_privilege('anon', f, 'execute') then raise exception 'anon can run %', f; end if;
  end loop;
  if has_function_privilege('anon', 'public.report_crash(int,text,text,text,text,text,text)', 'execute') then raise exception 'anon can report'; end if;
  if has_function_privilege('anon', 'public.launch_status(int)', 'execute') then raise exception 'anon can read launch status'; end if;
  if not has_function_privilege('authenticated', 'public.launch_status(int)', 'execute') then raise exception 'launch status closed to players'; end if;
end $$;
