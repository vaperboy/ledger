create table private.analytics_salt (
  singleton boolean primary key default true check (singleton),
  salt text not null
);
insert into private.analytics_salt (salt) values (gen_random_uuid()::text || gen_random_uuid()::text);

create table private.analytics_names (name text primary key);
insert into private.analytics_names (name) values
  ('session_start'), ('session_end'),
  ('funnel_start'), ('funnel_face'), ('funnel_name'), ('funnel_country'), ('funnel_company'), ('funnel_next_day'), ('funnel_first_sale'),
  ('tutorial_step'), ('tutorial_done'),
  ('week_snapshot'), ('bankruptcy'), ('decision_answered'), ('decision_expired'),
  ('store_view'), ('purchase_start'), ('purchase_done'), ('purchase_fail'), ('gold_spend'),
  ('server_error'), ('slow_screen'), ('day_timing');

create table private.analytics_events (
  id bigint generated always as identity primary key,
  player text not null,
  session uuid not null,
  name text not null,
  props jsonb not null default '{}'::jsonb check (octet_length(props::text) <= 600),
  build int not null,
  day date not null,
  client_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index analytics_events_day on private.analytics_events (day, name);
create index analytics_events_player on private.analytics_events (player);
create index analytics_events_created on private.analytics_events (created_at);

create table private.analytics_players (
  player text primary key,
  first_day date not null,
  last_day date not null
);
create index analytics_players_first on private.analytics_players (first_day);

create table private.analytics_player_days (
  day date not null,
  player text not null,
  primary key (day, player)
);
create index analytics_player_days_player on private.analytics_player_days (player);

create table private.analytics_funnel (
  player text not null,
  step text not null,
  reached_at timestamptz not null,
  primary key (player, step)
);

create table private.analytics_daily (
  day date not null,
  metric text not null,
  key text not null default '',
  value numeric not null,
  primary key (day, metric, key)
);

alter table private.analytics_salt enable row level security;
alter table private.analytics_names enable row level security;
alter table private.analytics_events enable row level security;
alter table private.analytics_players enable row level security;
alter table private.analytics_player_days enable row level security;
alter table private.analytics_funnel enable row level security;
alter table private.analytics_daily enable row level security;

create function private.analytics_today() returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'utc')::date;
$$;

create function private.analytics_player(uid uuid) returns text language sql stable security definer set search_path = '' as $$
  select encode(sha256(convert_to(s.salt || uid::text, 'UTF8')), 'hex') from private.analytics_salt s;
$$;

create function private.analytics_num(v jsonb) returns numeric language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(v) = 'number' then (v #>> '{}')::numeric end;
$$;

create function private.analytics_props_ok(p jsonb) returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if p is null or jsonb_typeof(p) <> 'object' or octet_length(p::text) > 600 then return false; end if;
  if (select count(*) from jsonb_object_keys(p)) > 12 then return false; end if;
  return not exists (
    select 1 from jsonb_each(p) kv
     where char_length(kv.key) > 24
        or jsonb_typeof(kv.value) not in ('number', 'string', 'boolean')
        or (jsonb_typeof(kv.value) = 'string' and char_length(kv.value #>> '{}') > 200)
        or (jsonb_typeof(kv.value) = 'number' and abs((kv.value #>> '{}')::numeric) > 1e18));
end $$;

create function private.analytics_seen(uid uuid, d date) returns void language plpgsql security definer set search_path = '' as $$
declare who text := private.analytics_player(uid); joined date;
begin
  select least(d, (p.created_at at time zone 'utc')::date) into joined from public.profiles p where p.id = uid;
  insert into private.analytics_players as a (player, first_day, last_day) values (who, coalesce(joined, d), d)
    on conflict (player) do update set first_day = least(a.first_day, excluded.first_day), last_day = greatest(a.last_day, excluded.last_day);
  insert into private.analytics_player_days (day, player) values (d, who) on conflict do nothing;
end $$;

create function public.track_events(batch jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := private.require_user();
  who text; e jsonb; props jsonb; n text; mark text; sent timestamptz; d date; accepted int := 0; rejected int := 0;
begin
  if batch is null or jsonb_typeof(batch) <> 'array' or jsonb_array_length(batch) > 50 or octet_length(batch::text) > 65536 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  who := private.analytics_player(uid);
  for e in select value from jsonb_array_elements(batch) loop
    n := e ->> 'name';
    props := coalesce(e -> 'props', '{}'::jsonb);
    if jsonb_typeof(e) <> 'object'
       or not exists (select 1 from private.analytics_names a where a.name = n)
       or coalesce(e ->> 'session', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or not coalesce(private.analytics_num(e -> 'build') between 0 and 1000000, false)
       or not private.analytics_props_ok(props) then
      rejected := rejected + 1;
      continue;
    end if;
    sent := case when private.analytics_num(e -> 'at') between extract(epoch from now() - interval '7 days') and extract(epoch from now() + interval '5 minutes')
                 then to_timestamp((private.analytics_num(e -> 'at'))::double precision) else now() end;
    d := (sent at time zone 'utc')::date;
    insert into private.analytics_events (player, session, name, props, build, day, client_at)
      values (who, (e ->> 'session')::uuid, n, props, private.analytics_num(e -> 'build')::int, d, sent);
    perform private.analytics_seen(uid, d);
    mark := case when n like 'funnel\_%' or n = 'tutorial_done' then n
                 when n = 'tutorial_step' and props ->> 'step' ~ '^[A-Za-z]{1,32}$' then 'tutorial_' || (props ->> 'step') end;
    if mark is not null then
      insert into private.analytics_funnel as f (player, step, reached_at) values (who, mark, sent)
        on conflict (player, step) do update set reached_at = least(f.reached_at, excluded.reached_at);
    end if;
    accepted := accepted + 1;
  end loop;
  return jsonb_build_object('accepted', accepted, 'rejected', rejected);
end $$;

create function private.analytics_rollup_day(d date) returns void language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from private.analytics_daily where day = d and metric not in ('cohort', 'return_d1', 'return_d7', 'return_d30');

  insert into private.analytics_daily (day, metric, value)
    select d, 'dau', count(*) from private.analytics_player_days where day = d
    union all select d, 'new_players', count(*) from private.analytics_players where first_day = d
    union all select d, 'sessions', count(distinct session) from private.analytics_events where day = d;

  insert into private.analytics_daily (day, metric, value)
    select d, m.metric, m.value from (
      select percentile_cont(0.5) within group (order by s.seconds) as p50, avg(s.seconds) as mean
        from (select session, max(private.analytics_num(props -> 'seconds')) as seconds from private.analytics_events
               where day = d and name = 'session_end' group by session) s where s.seconds is not null) q
      cross join lateral (values ('session_seconds_p50', q.p50::numeric), ('session_seconds_avg', round(q.mean, 1))) m (metric, value)
     where m.value is not null;

  insert into private.analytics_daily (day, metric, key, value)
    select d, 'funnel', f.step, count(*) from private.analytics_funnel f
      join private.analytics_players p on p.player = f.player and p.first_day = d
     where exists (select 1 from private.analytics_funnel s where s.player = f.player and s.step = 'funnel_start')
     group by f.step;

  insert into private.analytics_daily (day, metric, key, value)
    select d, 'quit_point', last.step, count(*) from (
      select distinct on (f.player) f.player, f.step from private.analytics_funnel f
        join private.analytics_players p on p.player = f.player and p.first_day = d
       where exists (select 1 from private.analytics_funnel s where s.player = f.player and s.step = 'funnel_start')
       order by f.player, f.reached_at desc, f.step desc) last
     group by last.step;

  insert into private.analytics_daily (day, metric, value)
    select d, 'week_snapshots', count(*) from private.analytics_events where day = d and name = 'week_snapshot'
    union all select d, 'bankruptcies', count(*) from private.analytics_events where day = d and name = 'bankruptcy'
    union all select d, 'decisions_answered', count(*) from private.analytics_events where day = d and name = 'decision_answered'
    union all select d, 'decisions_expired', coalesce(sum(private.analytics_num(props -> 'count')), 0) from private.analytics_events where day = d and name = 'decision_expired';

  insert into private.analytics_daily (day, metric, value)
    select d, x.field || '_' || q.label, round(q.value::numeric, 2) from (values ('profit'), ('cash'), ('level'), ('net_worth'), ('companies')) x (field)
      cross join lateral (
        select v.label, v.value from (
          select percentile_cont(0.25) within group (order by private.analytics_num(e.props -> x.field)) as p25,
                 percentile_cont(0.5) within group (order by private.analytics_num(e.props -> x.field)) as p50,
                 percentile_cont(0.75) within group (order by private.analytics_num(e.props -> x.field)) as p75
            from private.analytics_events e where e.day = d and e.name = 'week_snapshot') a
          cross join lateral (values ('p25', a.p25), ('p50', a.p50), ('p75', a.p75)) v (label, value)
         where v.value is not null) q;

  insert into private.analytics_daily (day, metric, key, value)
    select d, 'trade', t.trade, count(distinct w.player) from (
      select distinct on (player) player, props ->> 'trades' as trades from private.analytics_events
       where day = d and name = 'week_snapshot' order by player, client_at desc) w
      cross join lateral unnest(string_to_array(w.trades, ',')) t (trade)
     where t.trade <> ''
     group by t.trade;

  insert into private.analytics_daily (day, metric, key, value)
    select d, name, coalesce(props ->> case name when 'store_view' then 'screen' when 'gold_spend' then 'kind' else 'product' end, ''), count(*)
      from private.analytics_events where day = d and name in ('store_view', 'purchase_start', 'purchase_done', 'purchase_fail', 'gold_spend')
     group by 1, 2, 3;

  insert into private.analytics_daily (day, metric, value)
    select d, 'store_visitors', count(distinct player) from private.analytics_events where day = d and name = 'store_view'
    union all select d, 'buyers', count(distinct player) from private.analytics_events where day = d and name = 'purchase_done'
    union all select d, 'gold_spent', coalesce(sum(private.analytics_num(props -> 'price')), 0) from private.analytics_events where day = d and name = 'gold_spend';

  insert into private.analytics_daily (day, metric, key, value)
    select d, 'server_error', coalesce(props ->> 'call', '') || ':' || coalesce(props ->> 'kind', ''), sum(greatest(1, coalesce(private.analytics_num(props -> 'count'), 1)))
      from private.analytics_events where day = d and name = 'server_error'
     group by 3;

  insert into private.analytics_daily (day, metric, key, value)
    select d, m.metric, q.screen, m.value from (
      select coalesce(props ->> 'screen', '') as screen, count(*)::numeric as n,
             percentile_cont(0.5) within group (order by private.analytics_num(props -> 'ms'))::numeric as p50,
             percentile_cont(0.95) within group (order by private.analytics_num(props -> 'ms'))::numeric as p95
        from private.analytics_events where day = d and name = 'slow_screen' group by 1) q
      cross join lateral (values ('slow_screen', q.n), ('slow_screen_ms_p50', round(q.p50)), ('slow_screen_ms_p95', round(q.p95))) m (metric, value)
     where m.value is not null;

  insert into private.analytics_daily (day, metric, value)
    select d, x.field || '_' || v.label, round(v.value::numeric) from (values ('compute_ms'), ('total_ms')) x (field)
      cross join lateral (
        select percentile_cont(0.5) within group (order by private.analytics_num(e.props -> x.field)) as p50,
               percentile_cont(0.95) within group (order by private.analytics_num(e.props -> x.field)) as p95
          from private.analytics_events e where e.day = d and e.name = 'day_timing') a
      cross join lateral (values ('p50', a.p50), ('p95', a.p95)) v (label, value)
     where v.value is not null;

  insert into private.analytics_daily (day, metric, value)
    select d, 'cohort', count(*) from private.analytics_players where first_day = d
    on conflict (day, metric, key) do update set value = excluded.value;

  foreach n in array array[1, 7, 30] loop
    insert into private.analytics_daily (day, metric, value)
      select d - n, 'return_d' || n, count(a.player) from private.analytics_players p
        left join private.analytics_player_days a on a.player = p.player and a.day = d
       where p.first_day = d - n
       group by p.first_day
      on conflict (day, metric, key) do update set value = excluded.value;
  end loop;
end $$;

create function private.analytics_run() returns void language plpgsql security definer set search_path = '' as $$
declare today date := private.analytics_today(); i int;
begin
  for i in reverse 7..0 loop
    perform private.analytics_rollup_day(today - i);
  end loop;
  delete from private.analytics_events where created_at < now() - interval '180 days';
  delete from private.analytics_player_days where day < today - 180;
  delete from private.analytics_funnel f using private.analytics_players p where p.player = f.player and p.last_day < today - 180;
  delete from private.analytics_players where last_day < today - 180;
end $$;

create function private.analytics_forget() returns trigger language plpgsql security definer set search_path = '' as $$
declare who text := private.analytics_player(old.id);
begin
  delete from private.analytics_events where player = who;
  delete from private.analytics_player_days where player = who;
  delete from private.analytics_funnel where player = who;
  delete from private.analytics_players where player = who;
  return old;
end $$;
create trigger analytics_forget after delete on auth.users for each row execute function private.analytics_forget();

do $$
declare
  jobs text := pg_get_functiondef('private.run_due_jobs()'::regprocedure);
  marker text := $a$      elsif j.name = 'computer_players' then perform private.cp_run_all();$a$;
begin
  if position(marker in jobs) = 0 then raise exception 'run_due_jobs has changed: the computer players branch was not found'; end if;
  execute replace(jobs, marker, marker || E'\n      elsif j.name = ''analytics'' then perform private.analytics_run();');
end $$;
insert into public.job_runs (name, every) values ('analytics', interval '6 hours') on conflict (name) do nothing;

do $$
declare
  beat text := pg_get_functiondef('public.heartbeat()'::regprocedure);
  marker text := $a$  perform private.run_due_jobs();$a$;
begin
  if position(marker in beat) = 0 then raise exception 'heartbeat has changed: the job call was not found'; end if;
  execute replace(beat, marker, E'  perform private.analytics_seen(uid, private.analytics_today());\n' || marker);
end $$;

create function private.analytics_from(p_days int) returns date language sql stable set search_path = '' as $$
  select private.analytics_today() - (greatest(1, least(coalesce(p_days, 30), 365)) - 1);
$$;

create function private.analytics_rows(p_days int, p_metrics text[]) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('day', a.day, 'metric', a.metric, 'key', a.key, 'value', a.value) order by a.day, a.metric, a.key), '[]'::jsonb)
    from private.analytics_daily a where a.day >= private.analytics_from(p_days) and a.metric = any (p_metrics);
$$;

create function public.admin_analytics_overview(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object(
    'from', private.analytics_from(p_days),
    'players', (select count(*) from private.analytics_players),
    'rows', private.analytics_rows(p_days, array['dau', 'new_players', 'sessions', 'session_seconds_p50', 'session_seconds_avg']));
end $$;

create function public.admin_analytics_funnel(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object(
    'from', private.analytics_from(p_days),
    'steps', coalesce((select jsonb_agg(jsonb_build_object('step', s.key, 'players', s.n) order by s.n desc, s.key)
                         from (select key, sum(value) as n from private.analytics_daily
                                where metric = 'funnel' and day >= private.analytics_from(p_days) group by key) s), '[]'::jsonb),
    'quitPoints', coalesce((select jsonb_agg(jsonb_build_object('step', s.key, 'players', s.n) order by s.n desc, s.key)
                              from (select key, sum(value) as n from private.analytics_daily
                                     where metric = 'quit_point' and day >= private.analytics_from(p_days) group by key) s), '[]'::jsonb),
    'rows', private.analytics_rows(p_days, array['funnel']));
end $$;

create function public.admin_analytics_retention(p_days int default 60) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin(); today date := private.analytics_today();
begin
  return jsonb_build_object(
    'from', private.analytics_from(p_days),
    'cohorts', coalesce((
      select jsonb_agg(jsonb_build_object('day', c.day, 'size', c.value,
          'd1', case when c.day + 1 <= today then coalesce((select value from private.analytics_daily r where r.day = c.day and r.metric = 'return_d1'), 0) end,
          'd7', case when c.day + 7 <= today then coalesce((select value from private.analytics_daily r where r.day = c.day and r.metric = 'return_d7'), 0) end,
          'd30', case when c.day + 30 <= today then coalesce((select value from private.analytics_daily r where r.day = c.day and r.metric = 'return_d30'), 0) end)
        order by c.day)
        from private.analytics_daily c where c.metric = 'cohort' and c.value > 0 and c.day >= private.analytics_from(p_days)), '[]'::jsonb));
end $$;

create function public.admin_analytics_economy(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object('from', private.analytics_from(p_days), 'rows', private.analytics_rows(p_days, array[
    'week_snapshots', 'profit_p25', 'profit_p50', 'profit_p75', 'cash_p25', 'cash_p50', 'cash_p75', 'level_p25', 'level_p50', 'level_p75',
    'net_worth_p25', 'net_worth_p50', 'net_worth_p75', 'companies_p25', 'companies_p50', 'companies_p75',
    'bankruptcies', 'decisions_answered', 'decisions_expired', 'trade']));
end $$;

create function public.admin_analytics_store(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object('from', private.analytics_from(p_days), 'rows', private.analytics_rows(p_days, array[
    'store_view', 'store_visitors', 'purchase_start', 'purchase_done', 'purchase_fail', 'buyers', 'gold_spend', 'gold_spent']));
end $$;

create function public.admin_analytics_errors(p_days int default 14) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object('from', private.analytics_from(p_days),
    'crashes', coalesce((select jsonb_agg(jsonb_build_object('day', c.day, 'kind', c.kind, 'value', c.n) order by c.day, c.kind)
                           from (select (created_at at time zone 'utc')::date as day, kind, count(*) as n from private.crash_reports
                                  where created_at >= private.analytics_from(p_days) group by 1, 2) c), '[]'::jsonb),
    'rows', private.analytics_rows(p_days, array[
    'server_error', 'slow_screen', 'slow_screen_ms_p50', 'slow_screen_ms_p95', 'compute_ms_p50', 'compute_ms_p95', 'total_ms_p50', 'total_ms_p95']));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('track_events', 10, 500, false, false);

revoke all on function private.analytics_today(), private.analytics_player(uuid), private.analytics_seen(uuid, date), private.analytics_num(jsonb), private.analytics_props_ok(jsonb),
  private.analytics_rollup_day(date), private.analytics_run(), private.analytics_forget(), private.analytics_from(int), private.analytics_rows(int, text[])
  from public, anon, authenticated;
revoke execute on function public.track_events(jsonb), public.admin_analytics_overview(int), public.admin_analytics_funnel(int),
  public.admin_analytics_retention(int), public.admin_analytics_economy(int), public.admin_analytics_store(int), public.admin_analytics_errors(int)
  from public, anon, authenticated;
grant execute on function public.track_events(jsonb), public.admin_analytics_overview(int), public.admin_analytics_funnel(int),
  public.admin_analytics_retention(int), public.admin_analytics_economy(int), public.admin_analytics_store(int), public.admin_analytics_errors(int)
  to authenticated;
