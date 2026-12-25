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
declare a uuid := pg_temp.mk('Fast Fred', 100); b uuid := pg_temp.mk('Slow Sia', 5); wk int := private.friend_week(); r jsonb;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  perform pg_temp.play(a, 10, 0.5, 2200);
  perform pg_temp.play(b, 1, 0.1, 600);
  perform pg_temp.as_user(b);
  r := public.read_race(wk);
  if (r #>> '{0,growth}')::numeric <> 0.05 then raise exception 'the race compares growth per game week: %', r; end if;
  r := public.read_goal_units(wk);
  if (r ->> 0)::numeric <> 200 then raise exception 'the shared goal counts units per game week: %', r; end if;
  if private.challenge_score(a, 'growth', wk) <> 0.05 or private.challenge_score(b, 'growth', wk) <> 0.025 then raise exception 'challenge growth per game week'; end if;
  if private.challenge_score(a, 'sales', wk) <> 200 or private.challenge_score(b, 'sales', wk) <> 300 then raise exception 'challenge sales per game week'; end if;
  if public.claim_friend_goal(wk) then raise exception 'a fast presser alone must not fill the shared goal'; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Gold Gus', 0); b uuid := pg_temp.mk('Gold Gry', 0); wk int := private.friend_week() - 1; r jsonb;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  insert into public.friend_race_scores (user_id, week, growth, start_week, end_week) values (a, wk, 0.5, 0, 50), (b, wk, 0.2, 0, 2);
  perform pg_temp.as_user(b);
  r := public.claim_race_gold(wk);
  if (r ->> 'place')::int <> 1 then raise exception 'race gold goes to the best week-average: %', r; end if;
end $$;
