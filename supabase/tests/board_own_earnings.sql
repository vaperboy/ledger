create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

do $$
declare u uuid := gen_random_uuid(); got numeric;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code) values (u, 'Parked Pia', true, now() - interval '40 days', 'NO');
  insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week, game_week, updated_at) values (u, 'NOK', 0, 0, 0, 30, now());
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values (u, 3000, 3000, 30);
  select week_profit into got from public.leaderboard_entries where user_id = u;
  if got <> 100 then raise exception 'start: %', got; end if;
  update public.leaderboard_entries set net_worth = 9000, trading_result = 9000 where user_id = u;
  select week_profit into got from public.leaderboard_entries where user_id = u;
  if got <> 100 then raise exception 'money while standing still lifted the board: %', got; end if;
  perform pg_temp.as_user(u);
  perform public.publish_company_earned(1500);
  select week_profit into got from public.leaderboard_entries where user_id = u;
  if got <> 50 then raise exception 'only company earnings count: %', got; end if;
  perform public.publish_company_earned(999999999);
  select week_profit into got from public.leaderboard_entries where user_id = u;
  if got <> 300 then raise exception 'the server figure stays the ceiling: %', got; end if;
  update public.player_accounts set game_week = 60 where owner_id = u;
  update public.leaderboard_entries set trading_result = 9000 where user_id = u;
  select week_profit into got from public.leaderboard_entries where user_id = u;
  if got <> 150 then raise exception 'new weeks are counted: %', got; end if;
  if not exists (select 1 from private.gate_rules where rpc = 'publish_company_earned') then raise exception 'no gate'; end if;
end $$;
