create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

do $$
declare new_one uuid := gen_random_uuid(); fresh uuid := gen_random_uuid(); old_one uuid := gen_random_uuid(); r jsonb;
begin
  insert into auth.users (id, aud, role) select u, 'authenticated', 'authenticated' from unnest(array[new_one, fresh, old_one]) u;
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, privacy) values
    (new_one, 'Nia New', true, now() - interval '3 days', 'NO', 'public'),
    (fresh, 'Fred Fresh', true, now(), 'NO', 'public'),
    (old_one, 'Ola Old', true, now() - interval '40 days', 'NO', 'public');
  insert into public.leaderboard_entries (user_id, game_week, net_worth, trading_result, weeks_played, week_profit) values
    (new_one, 10, 1000, 100, 10, 10),
    (old_one, 30, 1000, 300, 30, 10);
  perform pg_temp.as_user(new_one);
  r := public.read_board_changes('global');
  if (r ->> 'weeksLeft')::int is distinct from 16 or (r ->> 'daysLeft')::int is distinct from 4 then raise exception 'distance to the profit board: %', r; end if;
  perform pg_temp.as_user(fresh);
  r := public.read_board_changes('global');
  if (r ->> 'weeksLeft')::int is distinct from 26 or (r ->> 'daysLeft')::int is distinct from 7 then raise exception 'distance before the first publish: %', r; end if;
  perform pg_temp.as_user(old_one);
  r := public.read_board_changes('global');
  if (r ->> 'weeksLeft')::int is distinct from 0 or (r ->> 'daysLeft')::int is distinct from 0 then raise exception 'distance for a counted player: %', r; end if;
end $$;
