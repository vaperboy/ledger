CREATE OR REPLACE FUNCTION public.read_race(p_week integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', s.user_id, 'name', p.display_name, 'growth', private.race_average(s.growth, s.start_week, s.end_week),
                                        'weeks', greatest(0, coalesce(s.end_week - s.start_week, 0))) order by private.race_average(s.growth, s.start_week, s.end_week) desc, p.display_name)
      from public.friend_race_scores s
      join public.profiles p on p.id = s.user_id
     where s.week = p_week and s.user_id in (select private.friend_ids(uid)) and p.privacy <> 'private'), '[]'::jsonb);
end $function$;

create or replace function private.help_totals_at(p_at timestamptz) returns table (helper_id uuid, points bigint, helped bigint) language sql stable security definer set search_path = '' as $$
  select h.helper_id, sum(h.points), count(distinct h.helped_id) from public.help_points h
   where h.created_at <= p_at and h.created_at > p_at - make_interval(days => private.late_num('help.windowDays')::int)
     and not private.help_money_back(h.helper_id, h.helped_id, h.created_at - make_interval(days => private.late_num('sp.returnDays')::int))
   group by h.helper_id;
$$;
revoke all on function private.help_totals_at(timestamptz) from public, anon, authenticated;

create or replace function public.helpful_ranking(p_limit int default 50) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); res jsonb;
begin
  with ranked as (
    select t.helper_id, p.display_name, t.points, t.helped, rank() over (order by t.points desc) as place
      from private.help_totals() t join public.profiles p on p.id = t.helper_id and p.deleted_at is null
     where not private.is_blocked_between(uid, t.helper_id)),
  before as (
    select t.helper_id, rank() over (order by t.points desc) as place
      from private.help_totals_at(now() - interval '30 days') t join public.profiles p on p.id = t.helper_id and p.deleted_at is null
     where not private.is_blocked_between(uid, t.helper_id)),
  moved as (select r.*, (b.place - r.place)::int as moved from ranked r left join before b on b.helper_id = r.helper_id)
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object('player', helper_id, 'name', display_name, 'points', points, 'helped', helped, 'place', place, 'moved', moved, 'mine', helper_id = uid) order by place, display_name)
      from (select * from moved order by place, display_name limit least(100, greatest(1, coalesce(p_limit, 50)))) top), '[]'::jsonb),
    'mine', (select jsonb_build_object('points', points, 'helped', helped, 'place', place, 'moved', moved) from moved where helper_id = uid)) into res;
  return res;
end $$;

create function public.friends_not_counted() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
        need_weeks int := private.pm_num('board.min_game_weeks')::int;
        need_days int := private.pm_num('board.min_days')::int;
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('playerID', p.id, 'name', p.display_name, 'weeks', least(coalesce(e.weeks_played, 0), need_weeks), 'needWeeks', need_weeks,
                                        'days', least(floor(extract(epoch from now() - p.created_at) / 86400)::int, need_days), 'needDays', need_days)
                     order by coalesce(e.weeks_played, 0) desc, p.display_name)
      from public.profiles p left join public.leaderboard_entries e on e.user_id = p.id
     where p.id in (select private.friend_ids(uid)) and p.privacy <> 'private'
       and (coalesce(e.weeks_played, 0) < need_weeks or p.created_at > now() - make_interval(days => need_days))), '[]'::jsonb);
end $$;
revoke all on function public.friends_not_counted() from public, anon;
grant execute on function public.friends_not_counted() to authenticated;

create table public.race_stakes (
  week int not null,
  user_id uuid not null references public.profiles (id) on delete cascade,
  host_id uuid not null references public.profiles (id) on delete cascade,
  gold int not null check (gold > 0),
  joined_at timestamptz not null default clock_timestamp(),
  primary key (week, user_id)
);
create index race_stakes_host on public.race_stakes (week, host_id);
create index race_stakes_host_id on public.race_stakes (host_id);
create index race_stakes_user_id on public.race_stakes (user_id);
alter table public.race_stakes enable row level security;

create table public.race_pots (
  week int not null,
  host_id uuid not null references public.profiles (id) on delete cascade,
  winner_id uuid references public.profiles (id) on delete set null,
  gold int not null,
  paid_at timestamptz not null default now(),
  primary key (week, host_id)
);
create index race_pots_host_id on public.race_pots (host_id);
create index race_pots_winner_id on public.race_pots (winner_id);
alter table public.race_pots enable row level security;

create function private.race_stake_gold() returns int language sql immutable set search_path = '' as $$ select 10 $$;

create function private.race_stake_open() returns boolean language sql stable security definer set search_path = '' as $$
  select (((now() at time zone 'utc')::date - date '0001-01-01') + 1) % 7 < 3;
$$;

create function private.race_stake_host(uid uuid, wk int) returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select s.host_id from public.race_stakes s where s.week = wk and s.user_id = uid),
    (select s.host_id from public.race_stakes s where s.week = wk and s.host_id = s.user_id and s.host_id in (select private.friend_ids(uid)) order by s.joined_at limit 1));
$$;

create function private.race_stake_pot(wk int, host uuid, uid uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('week', wk, 'entrants', count(*), 'gold', coalesce(sum(s.gold), 0), 'joined', coalesce(bool_or(s.user_id = uid), false),
           'paid', exists (select 1 from public.race_pots p where p.week = wk and p.host_id = host),
           'winner', (select p.winner_id from public.race_pots p where p.week = wk and p.host_id = host),
           'names', coalesce(jsonb_agg(private.display_name(s.user_id) order by s.joined_at), '[]'::jsonb))
    from public.race_stakes s where s.week = wk and s.host_id = host;
$$;
revoke all on function private.race_stake_gold(), private.race_stake_open(), private.race_stake_host(uuid, int), private.race_stake_pot(int, uuid, uuid) from public, anon, authenticated;

create function public.read_race_stake(p_week int default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := coalesce(p_week, private.friend_week()); host uuid;
begin
  host := private.race_stake_host(uid, wk);
  return private.race_stake_pot(wk, host, uid) || jsonb_build_object('stake', private.race_stake_gold(), 'open', wk = private.friend_week() and private.race_stake_open(), 'me', uid);
end $$;

create function public.join_race_stake(p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week(); host uuid; prev jsonb; stake int := private.race_stake_gold();
begin
  perform private.require_linked(uid);
  perform pg_advisory_xact_lock(hashtextextended('race_stake:' || wk::text, 0));
  prev := private.store_request(uid, p_request, 'race_stake', 10, 40);
  if prev is not null then return public.read_race_stake(wk) || jsonb_build_object('state', private.store_state_for(uid)); end if;
  if not private.race_stake_open() then raise exception 'not_live' using errcode = 'P0001'; end if;
  if exists (select 1 from public.race_stakes where week = wk and user_id = uid) then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  host := coalesce(private.race_stake_host(uid, wk), uid);
  if exists (select 1 from public.race_stakes s where s.week = wk and s.host_id = host and (private.linked(uid, s.user_id) or private.same_device(uid, s.user_id))) then
    raise exception 'linked_account' using errcode = 'P0001';
  end if;
  perform private.look_can_pay(uid, stake);
  perform private.store_spend(uid, stake, 'race_stake', wk::text);
  insert into public.race_stakes (week, user_id, host_id, gold) values (wk, uid, host, stake);
  perform private.store_done(uid, p_request, 'race_stake', jsonb_build_object('week', wk));
  return public.read_race_stake(wk) || jsonb_build_object('state', private.store_state_for(uid));
end $$;

create function public.claim_race_stake(p_week int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
        host uuid; pot int; winner uuid;
begin
  if p_week is null or p_week >= open_week then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  select host_id into host from public.race_stakes where week = p_week and user_id = uid;
  if host is null then raise exception 'no_reward' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('race_stake:' || p_week::text, 0));
  if exists (select 1 from public.race_pots where week = p_week and host_id = host) then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  select sum(gold) into pot from public.race_stakes where week = p_week and host_id = host;
  select s.user_id into winner from public.race_stakes s
    join public.profiles p on p.id = s.user_id and p.deleted_at is null
    left join public.friend_race_scores f on f.user_id = s.user_id and f.week = s.week
   where s.week = p_week and s.host_id = host
   order by coalesce(private.race_average(f.growth, f.start_week, f.end_week), -1) desc, s.joined_at limit 1;
  insert into public.race_pots (week, host_id, winner_id, gold) values (p_week, host, winner, pot);
  perform private.store_credit(winner, pot, 'race_pot', p_week::text);
  return jsonb_build_object('gold', case when winner = uid then pot else 0 end, 'winner', winner, 'state', private.store_state_for(uid));
end $$;

revoke all on function public.read_race_stake(int), public.join_race_stake(text), public.claim_race_stake(int) from public, anon;
grant execute on function public.read_race_stake(int), public.join_race_stake(text), public.claim_race_stake(int) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('join_race_stake', 10, 40, true, true), ('claim_race_stake', 20, 200, true, true)
  on conflict (rpc) do nothing;
