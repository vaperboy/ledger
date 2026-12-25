create or replace function public.submit_race_score(p_week int, p_growth numeric) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week();
        open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
begin
  if p_week is null or p_growth is null or p_growth <> p_growth or p_week < open_week or p_week > wk + 3 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  insert into public.friend_race_scores (user_id, week, growth) values (uid, p_week, round(least(100, greatest(-1, p_growth)), 4))
    on conflict (user_id, week) do update set growth = excluded.growth, updated_at = now();
end $$;

create or replace function public.submit_goal_units(p_week int, p_units numeric) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week();
        open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
begin
  if p_week is null or p_units is null or p_units <> p_units or p_week < open_week or p_week > wk + 3 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  insert into public.friend_goal_units (user_id, week, units) values (uid, p_week, round(least(1000000, greatest(0, p_units))))
    on conflict (user_id, week) do update set units = greatest(public.friend_goal_units.units, excluded.units), updated_at = now();
end $$;

do $$
declare src text := pg_get_functiondef('public.publish_company_listing(text,bigint,text,text,text,text,numeric,integer,jsonb,numeric,numeric,jsonb)'::regprocedure);
        kept text := $a$select max(o.bought_week) into bought from$a$;
        gate text := $a$coalesce(wk, 0) - bought < private.pm_num('company.rebuy_weeks') and$a$;
begin
  if position(kept in src) = 0 or position(gate in src) = 0 then raise exception 'publish_company_listing has changed'; end if;
  src := replace(src, kept, $a$select max(o.bought_week) filter (where o.answered_at > now() - private.weeks(private.pm_num('company.rebuy_weeks')::int)) into bought from$a$);
  src := replace(src, gate, '');
  execute src;
end $$;
