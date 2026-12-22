create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age interval default '0') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at) values (u, nm, true, 'NO', now() - age);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise exception 'expected % got %: %', code, sqlerrm, sql; end if;
end $$;

create function pg_temp.ev(nm text, props jsonb default '{}', ago interval default '0', sess uuid default '11111111-1111-1111-1111-111111111111') returns jsonb language sql as $$
  select jsonb_build_object('name', nm, 'session', sess, 'build', 70, 'at', extract(epoch from now() - ago), 'props', props);
$$;

create function pg_temp.metric(d date, m text, k text default '') returns numeric language sql as $$
  select value from private.analytics_daily where day = d and metric = m and key = k;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Player'); ben uuid := pg_temp.mk('Ben Player'); boss uuid := pg_temp.mk('Ada Lindqvist', '40 days');
  today date := (now() at time zone 'utc')::date; r jsonb; i int; who text;
begin
  insert into public.admins (user_id) values (boss);

  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.track_events(''[]'')', 'not_signed_in');

  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select public.track_events(''{}'')', 'invalid_request');
  perform pg_temp.fails(format('select public.track_events(%L)', (select jsonb_agg(pg_temp.ev('session_start')) from generate_series(1, 51))), 'invalid_request');

  r := public.track_events(jsonb_build_array(
    pg_temp.ev('made_up_name'),
    pg_temp.ev('session_start', jsonb_build_object('big', repeat('x', 700))),
    pg_temp.ev('session_start', jsonb_build_object('nested', jsonb_build_object('a', 1))),
    pg_temp.ev('session_start') || '{"session":"nope"}',
    pg_temp.ev('session_start') || '{"build":"x"}',
    pg_temp.ev('session_start') - 'build'));
  if (r ->> 'accepted')::int <> 0 or (r ->> 'rejected')::int <> 6 then raise exception 'bad events accepted: %', r; end if;

  r := public.track_events(jsonb_build_array(
    pg_temp.ev('session_start', '{}', '1 day'),
    pg_temp.ev('funnel_start', '{}', '1 day'),
    pg_temp.ev('funnel_face', '{}', '1 day' - interval '1 second')));
  if (r ->> 'accepted')::int <> 3 then raise exception 'good events refused: %', r; end if;

  r := public.track_events(jsonb_build_array(
    pg_temp.ev('funnel_company'),
    pg_temp.ev('tutorial_step', '{"step":"setPrice"}'),
    pg_temp.ev('session_end', '{"seconds":120}'),
    pg_temp.ev('week_snapshot', '{"profit":100,"cash":1000,"level":3,"net_worth":5000,"companies":1,"trades":"bakery,cafe"}'),
    pg_temp.ev('decision_answered'),
    pg_temp.ev('decision_expired', '{"count":2}'),
    pg_temp.ev('store_view', '{"screen":"store"}'),
    pg_temp.ev('purchase_done', '{"product":"gold.small"}'),
    pg_temp.ev('gold_spend', '{"kind":"box","price":60}'),
    pg_temp.ev('server_error', '{"call":"save_game","kind":"offline","count":3}'),
    pg_temp.ev('slow_screen', '{"screen":"store","ms":900}'),
    pg_temp.ev('day_timing', '{"compute_ms":40,"total_ms":900}')));
  if (r ->> 'accepted')::int <> 12 then raise exception 'events refused: %', r; end if;
  perform public.track_events(jsonb_build_array(pg_temp.ev('session_start', '{}', '30 days'), pg_temp.ev('session_start', '{}', interval '-2 days')));
  if (select count(*) from private.analytics_events where day < today - 2 or day > today) <> 0 then raise exception 'a wild clock was trusted'; end if;

  perform pg_temp.as_user(ben);
  perform public.track_events(jsonb_build_array(
    pg_temp.ev('funnel_start', '{}', '0', '22222222-2222-2222-2222-222222222222'),
    pg_temp.ev('week_snapshot', '{"profit":300,"cash":3000,"level":5,"net_worth":7000,"companies":2,"trades":"cafe"}')));

  if exists (select 1 from private.analytics_events where player in (ann::text, ben::text)) then raise exception 'the account id is stored'; end if;

  perform private.analytics_run();
  if pg_temp.metric(today, 'dau') <> 2 or pg_temp.metric(today, 'new_players') <> 1 or pg_temp.metric(today - 1, 'new_players') <> 1 then raise exception 'players wrong'; end if;
  if pg_temp.metric(today - 1, 'cohort') <> 1 or pg_temp.metric(today - 1, 'return_d1') <> 1 then raise exception 'return wrong'; end if;
  if pg_temp.metric(today - 1, 'funnel', 'funnel_company') <> 1 or pg_temp.metric(today - 1, 'funnel', 'tutorial_setPrice') <> 1 then raise exception 'funnel wrong'; end if;
  if pg_temp.metric(today, 'quit_point', 'funnel_start') <> 1 then raise exception 'quit point wrong'; end if;
  if pg_temp.metric(today, 'session_seconds_p50') <> 120 then raise exception 'session length wrong'; end if;
  if pg_temp.metric(today, 'cash_p50') <> 2000 or pg_temp.metric(today, 'profit_p25') <> 150 then raise exception 'economy wrong'; end if;
  if pg_temp.metric(today, 'trade', 'cafe') <> 2 or pg_temp.metric(today, 'trade', 'bakery') <> 1 then raise exception 'trade mix wrong'; end if;
  if pg_temp.metric(today, 'decisions_answered') <> 1 or pg_temp.metric(today, 'decisions_expired') <> 2 then raise exception 'decisions wrong'; end if;
  if pg_temp.metric(today, 'store_view', 'store') <> 1 or pg_temp.metric(today, 'purchase_done', 'gold.small') <> 1 or pg_temp.metric(today, 'gold_spent') <> 60 then raise exception 'store wrong'; end if;
  if pg_temp.metric(today, 'server_error', 'save_game:offline') <> 3 or pg_temp.metric(today, 'slow_screen_ms_p95', 'store') <> 900 or pg_temp.metric(today, 'total_ms_p50') <> 900 then raise exception 'errors wrong'; end if;
  perform private.analytics_run();
  if pg_temp.metric(today, 'dau') <> 2 then raise exception 'a second run doubled'; end if;

  update public.job_runs set last_run = null where name = 'analytics';
  delete from private.analytics_daily;
  perform private.run_due_jobs();
  if pg_temp.metric(today, 'dau') is distinct from 2 then raise exception 'the job did not run'; end if;

  perform pg_temp.as_user(boss);
  perform public.heartbeat();
  if not exists (select 1 from private.analytics_player_days where day = today and player = private.analytics_player(boss))
     or (select first_day from private.analytics_players where player = private.analytics_player(boss)) <> today - 40 then
    raise exception 'the heartbeat did not count the player';
  end if;
  delete from private.analytics_player_days where player = private.analytics_player(boss);
  delete from private.analytics_players where player = private.analytics_player(boss);
  perform public.report_crash(70, '1.0', 'iOS 18.2', 'iPhone16,1', 'crash', 'boom', '');

  perform pg_temp.as_user(ann);
  foreach who in array array['overview', 'funnel', 'retention', 'economy', 'store', 'errors'] loop
    perform pg_temp.fails(format('select public.admin_analytics_%s(30)', who), 'not_admin');
  end loop;
  perform pg_temp.as_user(boss);
  r := public.admin_analytics_overview(7);
  if (r ->> 'players')::int <> 2 or jsonb_array_length(r -> 'rows') < 5 then raise exception 'overview wrong: %', r; end if;
  r := public.admin_analytics_funnel(7);
  if jsonb_array_length(r -> 'steps') < 4 or jsonb_array_length(r -> 'quitPoints') < 1 then raise exception 'funnel read wrong: %', r; end if;
  r := public.admin_analytics_retention(7);
  if (r -> 'cohorts' -> 0 ->> 'd1')::int <> 1 or r -> 'cohorts' -> 0 ->> 'd7' is not null then raise exception 'retention read wrong: %', r; end if;
  if jsonb_array_length(public.admin_analytics_economy(7) -> 'rows') = 0 or jsonb_array_length(public.admin_analytics_store(7) -> 'rows') = 0
     or jsonb_array_length(public.admin_analytics_errors(7) -> 'rows') = 0 or jsonb_array_length(public.admin_analytics_errors(7) -> 'crashes') <> 1 then raise exception 'a panel is empty'; end if;

  update private.analytics_events set created_at = now() - interval '181 days' where name = 'day_timing';
  perform private.analytics_run();
  if exists (select 1 from private.analytics_events where name = 'day_timing') then raise exception 'old events kept'; end if;

  perform pg_temp.as_user(ben);
  for i in 1..10 loop
    perform set_config('ledger.gated', '', true);
    perform set_config('request.path', '/rpc/track_events', true);
    perform gate.online_gate();
  end loop;
  perform set_config('ledger.gated', '', true);
  perform set_config('request.path', '/rpc/track_events', true);
  perform pg_temp.fails('select gate.online_gate()', 'rate_limited');

  who := private.analytics_player(ann);
  delete from auth.users where id = ann;
  if exists (select 1 from private.analytics_events where player = who) or exists (select 1 from private.analytics_players where player = who)
     or exists (select 1 from private.analytics_funnel where player = who) then raise exception 'a deleted account left events'; end if;
end $$;

do $$
declare f text;
begin
  foreach f in array array['public.track_events(jsonb)', 'public.admin_analytics_overview(int)', 'public.admin_analytics_funnel(int)',
      'public.admin_analytics_retention(int)', 'public.admin_analytics_economy(int)', 'public.admin_analytics_store(int)', 'public.admin_analytics_errors(int)'] loop
    if has_function_privilege('anon', f, 'execute') then raise exception 'anon can run %', f; end if;
  end loop;
  if has_table_privilege('authenticated', 'private.analytics_events', 'select') or has_function_privilege('authenticated', 'private.analytics_run()', 'execute') then
    raise exception 'players can reach the raw events';
  end if;
end $$;
