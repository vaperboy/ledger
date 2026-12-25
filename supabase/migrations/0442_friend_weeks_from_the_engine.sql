drop function public.submit_race_score(int, numeric);
drop function public.submit_goal_units(int, numeric);

create function private.friend_week_fresh(uid uuid, p_game_week int) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_game_week < (select game_week from public.player_accounts where owner_id = uid) then raise exception 'stale_week' using errcode = 'P0001'; end if;
end $$;
revoke all on function private.friend_week_fresh(uuid, int) from public, anon, authenticated;

create function public.submit_race_score(p_week int, p_growth numeric, p_game_week int default null) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week();
        open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
begin
  if p_week is null or p_growth is null or p_growth <> p_growth or p_week < open_week or p_week > wk + 3 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform private.friend_week_fresh(uid, p_game_week);
  insert into public.friend_race_scores (user_id, week, growth) values (uid, p_week, round(least(100, greatest(-1, p_growth)), 4))
    on conflict (user_id, week) do update set growth = excluded.growth, updated_at = now();
end $$;

create function public.submit_goal_units(p_week int, p_units numeric, p_game_week int default null) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week();
        open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
begin
  if p_week is null or p_units is null or p_units <> p_units or p_week < open_week or p_week > wk + 3 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform private.friend_week_fresh(uid, p_game_week);
  insert into public.friend_goal_units (user_id, week, units) values (uid, p_week, round(least(1000000, greatest(0, p_units))))
    on conflict (user_id, week) do update set units = greatest(public.friend_goal_units.units, excluded.units), updated_at = now();
end $$;
revoke all on function public.submit_race_score(int, numeric, int), public.submit_goal_units(int, numeric, int) from public, anon, authenticated;
grant execute on function public.submit_race_score(int, numeric, int), public.submit_goal_units(int, numeric, int) to authenticated;

create or replace function private.race_average(growth numeric, start_week int, end_week int) returns numeric language sql immutable set search_path = '' as $$
  select case when end_week is null or end_week = start_week then 0 else round(growth / greatest(1, coalesce(end_week - start_week, 1)), 4) end;
$$;
