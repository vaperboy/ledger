create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', cc, now(), 40);
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric, cur text, wk int, held text default '[]', extra jsonb default '{}') returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.sync_player_account(jsonb_build_object('currency', cur, 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0) || extra, held::jsonb);
end $$;
create temp table mb (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mb where k = $1 $$;
create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;
insert into mb values ('uk', pg_temp.mk_player('Una Kent', 'UK')), ('no', pg_temp.mk_player('Nina Nord', 'NO')), ('poor', pg_temp.mk_player('Per Poor', 'UK'));
select pg_temp.sync(pg_temp.id('uk'), 148987.34, 'GBP', 1);
select pg_temp.sync(pg_temp.id('no'), 190000, 'NOK', 1);
update public.profiles set level = 40, adult_confirmed = true, privacy = 'public';
insert into public.leaderboard_entries (user_id, game_week, net_worth, trading_result)
  values (pg_temp.id('uk'), 1, 100000, 1000), (pg_temp.id('no'), 1, 200000, 2000)
  on conflict (user_id) do update set net_worth = excluded.net_worth, trading_result = excluded.trading_result;

do $$
declare uk uuid := pg_temp.id('uk'); no uuid := pg_temp.id('no'); r jsonb;
begin
  perform pg_temp.as_user(no);
  r := public.read_leaderboards('global', 10);
  perform pg_temp.eq((select (e ->> 'netWorth')::numeric from jsonb_array_elements(r) e where e ->> 'playerID' = uk::text), 100000, 'another country is read as game money');
  perform pg_temp.as_user(uk);
  r := public.read_leaderboards('global', 10);
  perform pg_temp.eq((select (e ->> 'netWorth')::numeric from jsonb_array_elements(r) e where e ->> 'playerID' = no::text), 200000, 'and the other way');
end $$;

do $$
declare uk uuid := pg_temp.id('uk'); no uuid := pg_temp.id('no'); w numeric := private.money_balance(pg_temp.id('uk')); n numeric := private.money_balance(pg_temp.id('no'));
        cid uuid; office uuid; pounds numeric := 13.5443038;
begin
  perform public.record_conviction(uk, 'fraud'::public.conviction_kind, 'Late tax', 1000, 'GBP');
  perform pg_temp.eq(private.money_balance(uk), w - round(1000 * pounds, 2), 'a fine in pounds');
  select id into cid from public.convictions where player_id = uk;
  perform public.quash_conviction(cid);
  perform pg_temp.eq(private.money_balance(uk), w, 'the fine is returned in full');
  perform pg_temp.as_user(uk);
  office := (public.open_accountant_office('Kent Books', 'Leeds', 'GBP', 100) ->> 'id')::uuid;
  if office is null then select id into office from public.accountant_offices where owner_id = uk; end if;
  perform pg_temp.as_user(no);
  perform public.hire_accountant_office(office, 'own.1', 'GBP');
  perform pg_temp.eq(private.money_balance(no), n - round(100 * pounds, 2), 'the client pays the fee in pounds');
  perform pg_temp.eq(private.money_balance(uk), w + round(100 * pounds, 2), 'the office gets it');
end $$;

do $$
declare p uuid := pg_temp.id('poor'); left_over numeric;
begin
  perform pg_temp.sync(p, 148987.34, 'GBP', 1);
  update public.money_accounts set balance = 1000 where owner_kind = 'player' and owner_id = p;
  perform public.record_conviction(p, 'fraud'::public.conviction_kind, 'Big fine', 1000, 'GBP');
  perform pg_temp.eq(private.money_balance(p), 0, 'a fine takes what there is');
  select -amount into left_over from public.settlements where recipient_id = p and kind = 'conviction_fine' and currency = 'GBP' and amount <> 0 order by abs(amount) limit 1;
  perform pg_temp.eq(left_over, round((round(1000 * 13.5443038, 2) - 1000) / 13.5443038, 2), 'the rest is owed in pounds');
end $$;
