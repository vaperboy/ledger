\ir fixtures/market.sql
\ir fixtures/town.sql

do $$
declare t uuid; t2 uuid; ann uuid := pg_temp.mk('Ann Money'); cash numeric; board public.leaderboard_entries;
begin
  perform pg_temp.world();
  t := pg_temp.resident(0); t2 := pg_temp.resident(1);
  if private.town_cash(t) <> 20000 then raise exception 'first allowance %', private.town_cash(t); end if;
  if private.town_grant(t) <> 0 or private.town_week() <> 0 then raise exception 'allowance twice in a week'; end if;
  update private.town_ledger set week = week - 7 where user_id = t;
  update private.computer_players set cash = 195000 / private.town_fx(t) where user_id = t;
  if private.town_grant(t) <> 5000 then raise exception 'the ceiling does not hold'; end if;
  if private.town_pay(t, 250000, 'paid', ann) or private.town_pay(t, 30001, 'paid', ann) then raise exception 'paid past the cash or the weekly cap'; end if;
  if not private.town_pay(t, 20000, 'paid', ann) or private.town_pay(t2, 15000, 'paid', ann) then raise exception 'the cap for one player is not shared'; end if;
  if not private.town_pay(t2, 10000, 'paid', ann) then raise exception 'what is left under the cap must pass'; end if;
  cash := private.town_cash(t);
  perform private.town_earn(t, 700, ann);
  if private.town_cash(t) <> cash + 700 then raise exception 'earnings lost'; end if;
  select * into board from public.leaderboard_entries where user_id = t;
  if board.net_worth <> private.town_cash(t) or board.trading_result <> -19300 then raise exception 'boards % %', board.net_worth, board.trading_result; end if;
  update private.computer_players set paused = true where user_id = t2;
  update private.town_ledger set week = week - 7 where user_id = t2;
  if private.town_grant(t2) <> 0 then raise exception 'a paused one was paid'; end if;
end $$;
