insert into public.player_market_rules (key, value, minimum, maximum) values
  ('pass.xp_per_day', 120, 0, 10000),
  ('pass.xp_once', 2000, 0, 100000)
on conflict (key) do nothing;

create function private.pass_xp_allowed(n int) returns int language sql stable security definer set search_path = '' as $$
  select (private.pm_num('pass.xp_once') + greatest(1, private.utc_today() - private.season_start(n) + 1) * private.pm_num('pass.xp_per_day'))::int;
$$;
revoke all on function private.pass_xp_allowed(int) from public, anon, authenticated;

create or replace function private.pass_tier_ceiling(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(7000, greatest(0, coalesce(p_reported, 0))); kept int; xp int; bonus int;
        days int := greatest(1, (private.utc_today() - private.season_start(n)) + 1); paced int;
begin
  if private.is_admin(uid) then return 50; end if;
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) > 1 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  bonus := coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0);
  paced := (days * 200 + ceil(days / 7.0)::int * 120 + ceil(days / 30.0)::int * 240) / 180;
  xp := least(coalesce(kept, 0), private.pass_xp_allowed(n)) + bonus * 140;
  return least(50, xp / 140, paced + bonus);
end $$;

create or replace function private.pass_bonus_reached(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(100000, greatest(0, coalesce(p_reported, 0))); kept int; bought int; allowed int;
        days int := greatest(1, (private.utc_today() - private.season_start(n)) + 1);
begin
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) between 2 and 99 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  bought := least(50, coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0));
  allowed := case when private.is_admin(uid) then 100000
                  else (days * 200 + ceil(days / 7.0)::int * 120 + ceil(days / 30.0)::int * 240) * 140 / 180 end;
  return greatest(0, least(coalesce(kept, 0), allowed, case when private.is_admin(uid) then 100000 else private.pass_xp_allowed(n) end) + bought * 140 - 7000) / private.store_setting('passBonusXP');
end $$;
