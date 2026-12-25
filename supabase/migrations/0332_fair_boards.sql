insert into public.player_market_rules (key, value, minimum, maximum) values
  ('board.min_game_weeks', 26, 1, 1000),
  ('board.min_days', 7, 0, 365)
on conflict (key) do nothing;

alter table public.leaderboard_entries add column weeks_played int not null default 0, add column week_profit numeric(20, 2);
alter table public.board_positions drop constraint board_positions_kind_check,
  add constraint board_positions_kind_check check (kind in ('netWorth', 'tradingResult', 'weekProfit'));

create function private.board_week_profit() returns trigger language plpgsql security definer set search_path = '' as $$
declare acct public.player_accounts; bought numeric;
begin
  select * into acct from public.player_accounts where owner_id = new.user_id;
  if not found then return new; end if;
  bought := coalesce((select sum(case when c.kind = 'prize' then c.amount else private.claim_value(c) end) from public.money_claims c where c.user_id = new.user_id), 0);
  new.weeks_played := acct.game_week;
  new.week_profit := round((new.trading_result - bought - coalesce(acct.loan_total, 0)) / greatest(1, acct.game_week), 2);
  return new;
end $$;
create trigger board_week_profit before insert or update of trading_result on public.leaderboard_entries for each row execute function private.board_week_profit();

create function private.board_week_value(profit numeric, weeks int, joined timestamptz) returns numeric language sql stable security definer set search_path = '' as $$
  select case when weeks >= private.pm_num('board.min_game_weeks') and joined <= now() - make_interval(days => private.pm_num('board.min_days')::int) then profit end;
$$;
revoke all on function private.board_week_value(numeric, int, timestamptz) from public, anon, authenticated;

drop function private.board_rows(uuid, text);
create function private.board_rows(uid uuid, p_scope text) returns table (user_id uuid, name text, game_week int, worth numeric, trading numeric, per_week numeric)
language sql stable security definer set search_path = '' as $$
  select e.user_id, p.display_name, e.game_week,
         e.net_worth,
         e.trading_result,
         private.board_week_value(e.week_profit, e.weeks_played, p.created_at)
    from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
   where p.deleted_at is null and p.adult_confirmed
     and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
     and e.net_worth <= private.board_const('review_nok')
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
    select r.user_id, w, 'netWorth', row_number() over (order by r.worth desc, r.name, r.user_id), p_now from private.board_rows(null, 'all') r
    union all
    select r.user_id, w, 'tradingResult', row_number() over (order by r.trading desc, r.name, r.user_id), p_now from private.board_rows(null, 'all') r
    union all
    select r.user_id, w, 'weekProfit', row_number() over (order by r.per_week desc, r.name, r.user_id), p_now from private.board_rows(null, 'all') r where r.per_week is not null;
  get diagnostics made = row_count;
  delete from public.board_positions where week < w - 35;
  return made;
end $$;

create or replace function public.read_friend_leaderboard() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('playerID', r.user_id, 'name', r.name, 'week', r.game_week,
                                                       'netWorth', r.worth, 'tradingResult', r.trading, 'weekProfit', r.per_week))
                     from private.board_rows(uid, 'friends') r where r.user_id <> uid), '[]'::jsonb);
end $$;

create or replace function public.read_board_changes(p_scope text default 'global') returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); since date; own numeric;
begin
  if p_scope is null or p_scope not in ('global', 'city', 'country', 'friends') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  perform private.board_snapshot();
  select private.board_week_value(e.week_profit, e.weeks_played, p.created_at) into own
    from public.leaderboard_entries e join public.profiles p on p.id = e.user_id where e.user_id = uid;
  select max(week) into since from public.board_positions where taken_at <= now() - interval '7 days' and taken_at > now() - interval '21 days';
  if since is null then return jsonb_build_object('netWorth', '{}'::jsonb, 'tradingResult', '{}'::jsonb, 'weekProfit', '{}'::jsonb, 'mine', own); end if;
  return (with rows as (select * from private.board_rows(uid, p_scope)),
    kinds as (
      select b.kind, r.user_id, b.place,
             case b.kind when 'netWorth' then r.worth when 'tradingResult' then r.trading else r.per_week end as value, r.name
        from rows r join public.board_positions b on b.user_id = r.user_id and b.week = since),
    ranked as (
      select kind, user_id,
             rank() over (partition by kind order by place) - row_number() over (partition by kind order by value desc, name, user_id) as moved
        from kinds where value is not null)
    select jsonb_build_object(
      'netWorth', coalesce((select jsonb_object_agg(user_id, moved) from ranked where kind = 'netWorth'), '{}'::jsonb),
      'tradingResult', coalesce((select jsonb_object_agg(user_id, moved) from ranked where kind = 'tradingResult'), '{}'::jsonb),
      'weekProfit', coalesce((select jsonb_object_agg(user_id, moved) from ranked where kind = 'weekProfit'), '{}'::jsonb),
      'mine', own));
end $$;

create or replace function public.read_leaderboards(p_scope text default 'global', p_limit int default 300) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[];
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week, e.net_worth, e.trading_result,
             private.board_week_value(e.week_profit, e.weeks_played, p.created_at) as per_week
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and e.net_worth <= private.board_const('review_nok')
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n),
    c as (select * from visible where per_week is not null order by per_week desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result, 'weekProfit', x.per_week))
      from (select * from a union select * from b union select * from c) x), '[]'::jsonb);
end $$;

revoke all on function private.board_rows(uuid, text), private.board_week_profit() from public, anon, authenticated;
