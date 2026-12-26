create or replace function public.read_board_changes(p_scope text default 'global') returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); since date; own numeric; weeks_left int; days_left int;
begin
  if p_scope is null or p_scope not in ('global', 'city', 'country', 'friends') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  perform private.board_snapshot();
  select private.board_week_value(e.week_profit, e.weeks_played, p.created_at),
         greatest(0, private.pm_num('board.min_game_weeks')::int - coalesce(e.weeks_played, 0)),
         greatest(0, ceil(extract(epoch from (p.created_at + make_interval(days => private.pm_num('board.min_days')::int) - now())) / 86400)::int)
    into own, weeks_left, days_left
    from public.profiles p left join public.leaderboard_entries e on e.user_id = p.id where p.id = uid;
  select max(week) into since from public.board_positions where taken_at <= now() - interval '7 days' and taken_at > now() - interval '21 days';
  if since is null then return jsonb_build_object('netWorth', '{}'::jsonb, 'tradingResult', '{}'::jsonb, 'weekProfit', '{}'::jsonb, 'mine', own, 'weeksLeft', weeks_left, 'daysLeft', days_left); end if;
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
      'mine', own, 'weeksLeft', weeks_left, 'daysLeft', days_left));
end $$;
