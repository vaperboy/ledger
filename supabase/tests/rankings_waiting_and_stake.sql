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

create or replace function private.race_stake_open() returns boolean language sql stable security definer set search_path = '' as $$ select true $$;

do $$
declare a uuid := pg_temp.mk('Stake Anna', 10); b uuid := pg_temp.mk('Stake Bo', 10); c uuid := pg_temp.mk('Stake Cy', 3); d uuid := pg_temp.mk('Stake Dot', 3);
        wk int := private.friend_week(); past int := private.friend_week() - 2; r jsonb; u uuid;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted'), (a, c, 'accepted');
  foreach u in array array[a, b, c, d] loop
    perform private.wallet(u);
    update public.gold_wallets set balance = 50, debt = 0, held = 0 where user_id = u;
  end loop;

  perform pg_temp.as_user(a);
  r := public.join_race_stake('stake-request-a');
  r := public.join_race_stake('stake-request-a');
  if (select balance from public.gold_wallets where user_id = a) <> 40 then raise exception 'a repeated join paid twice'; end if;
  perform pg_temp.as_user(b);
  r := public.join_race_stake('stake-request-b');
  if (r ->> 'entrants')::int <> 2 or (r ->> 'gold')::int <> 20 then raise exception 'a friend does not join the standing pot: %', r; end if;
  perform pg_temp.as_user(c);
  r := public.join_race_stake('stake-request-c');
  if (r ->> 'gold')::int <> 30 then raise exception 'pot: %', r; end if;

  perform pg_temp.play(b, 10, 0.5, 0);
  r := public.read_race(wk);
  perform pg_temp.as_user(a);
  r := public.read_race(wk);
  if (r #>> '{0,weeks}')::int <> 10 then raise exception 'the race does not say how many weeks were grown: %', r; end if;

  begin
    perform public.claim_race_stake(wk);
    raise exception 'a running week was paid out';
  exception when sqlstate 'P0001' then if sqlerrm <> 'invalid_value' then raise; end if;
  end;

  update public.race_stakes set week = past where week = wk;
  insert into public.friend_race_scores (user_id, week, growth, start_week, end_week) values (a, past, 0.1, 0, 1), (c, past, 0.9, 0, 1);
  perform pg_temp.as_user(a);
  r := public.claim_race_stake(past);
  if (r ->> 'winner')::uuid <> c or (select balance from public.gold_wallets where user_id = c) <> 70 then raise exception 'the best average does not take the pot: %', r; end if;
  begin
    perform public.claim_race_stake(past);
    raise exception 'the pot was paid twice';
  exception when sqlstate 'P0001' then if sqlerrm <> 'already_claimed' then raise; end if;
  end;

  perform pg_temp.as_user(d);
  r := public.join_race_stake('stake-request-d');
  update public.race_stakes set week = past - 1 where week = wk;
  r := public.claim_race_stake(past - 1);
  if (select balance from public.gold_wallets where user_id = d) <> 50 then raise exception 'a pot with one player is not handed back'; end if;

  foreach u in array array[a, b, c] loop
    update public.gold_wallets set balance = 50 where user_id = u;
  end loop;
  insert into public.race_stakes (week, user_id, host_id, gold) values (past - 2, a, a, 10), (past - 2, b, a, 10);
  if private.race_stake_tick() <> 1 then raise exception 'the waiting pot was not settled'; end if;
  if (select balance from public.gold_wallets where user_id = a) <> 60 or (select balance from public.gold_wallets where user_id = b) <> 60 then
    raise exception 'a pot nobody can be ranked in is not handed back';
  end if;
  if private.race_stake_tick() <> 0 then raise exception 'a pot was settled twice'; end if;

  insert into public.race_stakes (week, user_id, host_id, gold) values (past - 3, a, a, 10), (past - 3, b, a, 10);
  insert into public.friend_race_scores (user_id, week, growth, start_week, end_week) values (a, past - 3, 0.2, 0, 4), (b, past - 3, 0.4, 0, 8);
  perform private.race_stake_tick();
  if (select balance from public.gold_wallets where user_id = a) <> 70 or (select balance from public.gold_wallets where user_id = b) <> 70 then
    raise exception 'a tie on average growth is not handed back';
  end if;

  update public.gold_wallets set balance = 5 where user_id = d;
  begin
    perform public.join_race_stake('stake-request-e');
    raise exception 'joined without the gold';
  exception when sqlstate 'P0001' then if sqlerrm not like 'not_enough_gold%' then raise; end if;
  end;

  update public.profiles set created_at = now() - interval '5 days', privacy = 'friends' where id = b;
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week, weeks_played) values (b, 0, 0, 18, 18);
  update public.leaderboard_entries set weeks_played = 18 where user_id = b;
  perform pg_temp.as_user(a);
  r := public.friends_not_counted();
  if not exists (select 1 from jsonb_array_elements(r) v where v ->> 'playerID' = b::text and (v ->> 'weeks')::int = 18 and (v ->> 'days')::int = 5
                  and (v ->> 'needWeeks')::int = 26 and (v ->> 'needDays')::int = 7) then
    raise exception 'the waiting friend is wrong: %', r;
  end if;
  if exists (select 1 from jsonb_array_elements(r) v where v ->> 'playerID' = d::text) then raise exception 'a stranger is listed'; end if;

  insert into public.help_points (helper_id, helped_id, kind, ref, points, created_at) values
    (a, d, 'stand', 'x1', 30, now() - interval '35 days'), (b, d, 'stand', 'x2', 20, now() - interval '35 days'), (b, c, 'buy', 'x3', 40, now() - interval '2 days');
  perform pg_temp.as_user(b);
  r := public.helpful_ranking();
  if (r #>> '{mine,place}')::int <> 1 or (r #>> '{mine,moved}')::int <> 1 then raise exception 'moves this month: %', r -> 'mine'; end if;

  insert into public.race_stakes (week, user_id, host_id, gold) values (past - 4, a, a, 10), (past - 4, b, a, 10), (past - 4, c, a, 10);
  insert into public.friend_race_scores (user_id, week, growth, start_week, end_week) values (b, past - 4, 0.1, 0, 1), (c, past - 4, 0.3, 0, 1);
  delete from auth.users where id = a;
  if (select count(*) from public.race_stakes where week = past - 4) <> 2 then raise exception 'the host leaving took the others'' stakes with them'; end if;
  perform private.race_stake_tick();
  if (select balance from public.gold_wallets where user_id = c) <> 70 then raise exception 'the pot is not paid after the host left'; end if;

end $$;
