create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now() - interval '40 days', 'NO', now());
  perform pg_temp.as_user(u);
  return u;
end $$;

create function pg_temp.sync(wk int, cash numeric) returns numeric language sql as $$
  select (public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', cash, 'netWorth', 1, 'gameWeek', wk, 'graceWeek', 0)) ->> 'cash')::numeric;
$$;

do $$
declare u uuid; start numeric; one numeric; got numeric; again numeric;
begin
  u := pg_temp.mk('Sam Same Week');
  start := pg_temp.sync(0, 190000);
  got := pg_temp.sync(0, 100000000);
  one := got - start;
  if one > 0.015 * start + 20000 + 1 then raise exception 'a week paid more than its allowance: %', one; end if;
  again := pg_temp.sync(0, 100000000);
  if again <> got then raise exception 'the same week paid twice: % then %', got, again; end if;
  again := pg_temp.sync(0, got - 5000);
  if again <> got - 5000 then raise exception 'spending must be booked: %', again; end if;
  again := pg_temp.sync(0, again + 5000);
  if again <> got then raise exception 'money spent this week can come back this week: %', again; end if;
  again := pg_temp.sync(1, 100000000);
  if again <= got or again - got > 0.015 * got + 20000 + 1 then raise exception 'a new week pays one new allowance: % then %', got, again; end if;
end $$;

do $$
declare u uuid; start numeric; got numeric; more numeric; nextday numeric;
begin
  update public.player_market_rules set value = 5 where key = 'week.per_day';
  if not found then raise exception 'the daily ceiling of weeks must be a tuning value'; end if;
  u := pg_temp.mk('Wes Jumps');
  start := pg_temp.sync(0, 190000);
  got := pg_temp.sync(1000, 100000000);
  if got - start > 6 * (0.015 * start + 20000) + 1 then raise exception 'more weeks than the daily ceiling were paid: %', got - start; end if;
  if got - start < 5 * 20000 then raise exception 'weeks under the ceiling must be paid: %', got - start; end if;
  more := pg_temp.sync(2000, 100000000);
  if more <> got then raise exception 'the ceiling is per real day, not per call: % then %', got, more; end if;
  update public.player_accounts set week_day = week_day - 1 where owner_id = u;
  nextday := pg_temp.sync(2005, 100000000);
  if nextday <= more then raise exception 'a new real day accepts weeks again: %', nextday; end if;
  update public.player_market_rules set value = 1040 where key = 'week.per_day';
end $$;

do $$
declare u uuid; start numeric; used numeric; got numeric; again numeric; pack numeric := 636000;
begin
  u := pg_temp.mk('Bo Buys');
  start := pg_temp.sync(0, 190000);
  used := pg_temp.sync(0, 100000000);
  insert into public.money_claims (id, user_id, kind, pack_id, gold, day) values ('fair-claim-0001', u, 'pack', 'mountain', 530, 1);
  got := pg_temp.sync(0, used + pack);
  if got <> used + pack then raise exception 'bought money must arrive in full: % of %', got - used, pack; end if;
  again := pg_temp.sync(0, got + pack);
  if again <> got then raise exception 'bought money must arrive only once: %', again - got; end if;
  insert into public.money_claims (id, user_id, kind, amount, day) values ('fair-claim-0002', u, 'prize', 5000, 1);
  got := pg_temp.sync(0, again + 7000);
  if got <> again + 7000 then raise exception 'prize money must arrive in full: %', got - again; end if;
end $$;

do $$
declare u uuid; got numeric;
begin
  u := pg_temp.mk('Gus Guest');
  got := pg_temp.sync(2000, 100000000);
  if got > 190000 + 1040 * (20000 + 0.015 * 190000) + 1 or got <= 190000 then raise exception 'a late first report is accepted with capped pay: %', got; end if;
  if (select game_week from public.player_accounts where owner_id = u) <> 2000 then raise exception 'the week of a late first report is kept'; end if;
end $$;
