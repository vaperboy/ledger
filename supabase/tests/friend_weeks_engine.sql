create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, week int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code) values (u, nm, true, now() - interval '40 days', 'NO');
  insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week, game_week, updated_at) values (u, 'NOK', 0, 0, 0, week, now());
  return u;
end $$;

create function pg_temp.play(u uuid, weeks int, growth numeric, units numeric) returns void language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  perform public.submit_race_score(private.friend_week(), 0);
  perform public.submit_goal_units(private.friend_week(), 0);
  update public.player_accounts set game_week = game_week + weeks where owner_id = u;
  perform public.submit_race_score(private.friend_week(), growth);
  perform public.submit_goal_units(private.friend_week(), units);
end $$;

do $$
declare a uuid := pg_temp.mk('Second Save', 100); b uuid := pg_temp.mk('Honest Hana', 5); wk int := private.friend_week(); r jsonb;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  perform pg_temp.as_user(a);
  begin
    perform public.submit_race_score(wk, 0.9, 3);
    raise exception 'a stale save sent growth';
  exception when others then
    if sqlerrm <> 'stale_week' then raise; end if;
  end;
  begin
    perform public.submit_goal_units(wk, 900, 99);
    raise exception 'a stale save sent units';
  exception when others then
    if sqlerrm <> 'stale_week' then raise; end if;
  end;
  perform public.submit_race_score(wk, 0.9, 100);
  perform pg_temp.as_user(b);
  perform public.submit_race_score(wk, 0.1, 5);
  r := public.read_race(wk);
  if (r #>> '{0,growth}')::numeric <> 0 then raise exception 'growth without a played week counts: %', r; end if;
  update public.player_accounts set game_week = 7 where owner_id = b;
  perform public.submit_race_score(wk, 0.1);
  if private.challenge_score(b, 'growth', wk) <> 0.025 or private.challenge_score(a, 'growth', wk) <> 0 then raise exception 'per week growth'; end if;
end $$;
