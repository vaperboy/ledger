create table if not exists public.board_positions (
  user_id uuid not null references public.profiles (id) on delete cascade,
  week date not null,
  kind text not null check (kind in ('netWorth', 'tradingResult')),
  place int not null check (place > 0),
  taken_at timestamptz not null default now(),
  primary key (user_id, week, kind)
);
create index if not exists board_positions_week on public.board_positions (week, kind);
alter table public.board_positions enable row level security;
revoke all on public.board_positions from anon, authenticated;

create or replace function private.board_rows(uid uuid, p_scope text) returns table (user_id uuid, name text, game_week int, worth_nok numeric, trading_nok numeric)
language sql stable security definer set search_path = '' as $$
  select e.user_id, p.display_name, e.game_week,
         e.net_worth * private.market_fx(private.country_currency(p.country_code)),
         e.trading_result * private.market_fx(private.country_currency(p.country_code))
    from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
   where p.deleted_at is null and p.adult_confirmed
     and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
     and e.net_worth * private.market_fx(private.country_currency(p.country_code)) <= private.board_const('review_nok')
     and case
           when p_scope = 'all' then p.privacy <> 'private'
           when e.user_id = uid then true
           when private.is_blocked_between(uid, e.user_id) then false
           when p_scope = 'friends' then p.privacy <> 'private' and e.user_id in (select private.friend_ids(uid))
           when p.privacy <> 'public' then false
           when p_scope = 'global' then true
           when p_scope = 'country' then p.country_code = (select m.country_code from public.profiles m where m.id = uid)
           when p_scope = 'city' then exists (select 1 from public.companies_public c join public.companies_public mine on lower(mine.city) = lower(c.city)
                                               where c.owner_id = e.user_id and mine.owner_id = uid and mine.city <> '')
           else false
         end;
$$;

create or replace function private.board_snapshot(p_now timestamptz default now()) returns int language plpgsql security definer set search_path = '' as $$
declare w date := date_trunc('week', p_now at time zone 'utc')::date; made int;
begin
  perform pg_advisory_xact_lock(hashtextextended('board_snapshot', 0));
  if exists (select 1 from public.board_positions where week = w) then return 0; end if;
  insert into public.board_positions (user_id, week, kind, place, taken_at)
    select r.user_id, w, 'netWorth', row_number() over (order by r.worth_nok desc, r.name, r.user_id), p_now from private.board_rows(null, 'all') r
    union all
    select r.user_id, w, 'tradingResult', row_number() over (order by r.trading_nok desc, r.name, r.user_id), p_now from private.board_rows(null, 'all') r;
  get diagnostics made = row_count;
  delete from public.board_positions where week < w - 35;
  return made;
end $$;

create or replace function public.read_friend_leaderboard() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); my_fx numeric;
begin
  select private.market_fx(private.country_currency(country_code)) into my_fx from public.profiles where id = uid;
  return coalesce((select jsonb_agg(jsonb_build_object('playerID', r.user_id, 'name', r.name, 'week', r.game_week,
                                                       'netWorth', round(r.worth_nok / my_fx, 2), 'tradingResult', round(r.trading_nok / my_fx, 2)))
                     from private.board_rows(uid, 'friends') r where r.user_id <> uid), '[]'::jsonb);
end $$;

create or replace function public.read_board_changes(p_scope text default 'global') returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); since date;
begin
  if p_scope is null or p_scope not in ('global', 'city', 'country', 'friends') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  perform private.board_snapshot();
  select max(week) into since from public.board_positions where taken_at <= now() - interval '7 days' and taken_at > now() - interval '21 days';
  if since is null then return jsonb_build_object('netWorth', '{}'::jsonb, 'tradingResult', '{}'::jsonb); end if;
  return (with rows as (select * from private.board_rows(uid, p_scope)),
    both_kinds as (
      select b.kind, r.user_id, b.place,
             case when b.kind = 'netWorth' then r.worth_nok else r.trading_nok end as value, r.name
        from rows r join public.board_positions b on b.user_id = r.user_id and b.week = since),
    ranked as (
      select kind, user_id,
             rank() over (partition by kind order by place) - row_number() over (partition by kind order by value desc, name, user_id) as moved
        from both_kinds)
    select jsonb_build_object(
      'netWorth', coalesce((select jsonb_object_agg(user_id, moved) from ranked where kind = 'netWorth'), '{}'::jsonb),
      'tradingResult', coalesce((select jsonb_object_agg(user_id, moved) from ranked where kind = 'tradingResult'), '{}'::jsonb)));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('read_friend_leaderboard', 30, 1000, false, false), ('read_board_changes', 30, 1000, false, false)
on conflict (rpc) do nothing;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-board-week', '5 * * * 1', 'select private.board_snapshot()');
  end if;
exception when others then
  raise notice 'pg_cron could not be scheduled: %', sqlerrm;
end $$;

revoke all on function private.board_rows(uuid, text), private.board_snapshot(timestamptz) from public, anon, authenticated;
revoke execute on function public.read_friend_leaderboard(), public.read_board_changes(text) from public, anon;
grant execute on function public.read_friend_leaderboard(), public.read_board_changes(text) to authenticated;
