create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age int, worth numeric, weeks int, profit numeric) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, privacy) values (u, nm, true, now() - make_interval(days => age), 'NO', 'public');
  insert into public.leaderboard_entries (user_id, game_week, net_worth, trading_result, weeks_played, week_profit) values (u, weeks, worth, profit * weeks, weeks, profit);
  return u;
end $$;

do $$
declare me uuid; rich uuid; young uuid; few uuid; r jsonb; row jsonb; v numeric;
begin
  me := pg_temp.mk('Mia Maker', 40, 500000, 50, 9000);
  rich := pg_temp.mk('Rex Rich', 40, 9000000, 900, 1000);
  young := pg_temp.mk('Yan Young', 3, 800000, 40, 20000);
  few := pg_temp.mk('Fay Few', 40, 700000, 25, 30000);
  perform pg_temp.as_user(rich);
  r := public.read_leaderboards('global');
  select e into row from jsonb_array_elements(r) e where e ->> 'playerID' = me::text;
  if (row ->> 'weekProfit')::numeric <> 9000 then raise exception 'profit per game week missing from the board: %', row; end if;
  if exists (select 1 from jsonb_array_elements(r) e where e ->> 'playerID' in (young::text, few::text) and e ->> 'weekProfit' is not null) then
    raise exception 'ranked before 26 game weeks and 7 real days: %', r; end if;
  if (public.read_board_changes('global') ->> 'mine')::numeric <> 1000 then raise exception 'own figure missing'; end if;
  perform pg_temp.as_user(few);
  if public.read_board_changes('global') ->> 'mine' is not null then raise exception 'own figure shown before it counts'; end if;
  if (select count(*) from public.board_positions where kind = 'weekProfit') <> 2 then raise exception 'weekly places for the profit board'; end if;
end $$;

do $$
declare u uuid := gen_random_uuid(); e public.leaderboard_entries; nw numeric; funding numeric;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, 'Pia Publish', true, now() - interval '40 days', 'NO', now());
  perform pg_temp.as_user(u);
  perform public.sync_player_account('{"currency":"NOK","cash":190000,"netWorth":1,"gameWeek":0,"graceWeek":0}');
  perform public.sync_player_account('{"currency":"NOK","cash":700000,"netWorth":1,"gameWeek":40,"graceWeek":0}');
  insert into public.money_claims (id, user_id, kind, pack_id, gold, day) values ('fair-board-0001', u, 'pack', 'handful', 10, 1);
  update public.player_accounts set loan_total = 30000 where owner_id = u;
  perform public.publish_leaderboard(99999999, 99999999, 100000);
  select * into e from public.leaderboard_entries where user_id = u;
  nw := e.net_worth;
  if e.weeks_played <> 40 then raise exception 'weeks must come from the server: %', e.weeks_played; end if;
  if e.week_profit <> round((nw - 190000 - 10000 - 30000) / 40, 2) then raise exception 'profit per week must be worked out by the server, without bought or borrowed money: % %', e.week_profit, nw; end if;
end $$;
