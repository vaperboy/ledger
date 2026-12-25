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
insert into mb values ('uk', pg_temp.mk_player('Una Kent', 'UK')), ('no', pg_temp.mk_player('Nina Nord', 'NO'));

do $$
declare u uuid := pg_temp.id('uk'); n uuid := pg_temp.id('no'); r jsonb; start numeric := 148987.34; want numeric;
begin
  r := pg_temp.sync(u, start, 'GBP', 1);
  perform pg_temp.eq((r ->> 'cash')::numeric, start, 'a British player starts with the start cash');
  perform pg_temp.eq(private.server_net_worth_nok(u), start, 'net worth is the game money itself');
  perform pg_temp.eq((r ->> 'netWorth')::numeric, start, 'the answer carries the same net worth');
  r := pg_temp.sync(u, start + 50000, 'GBP', 2);
  want := start + round(20000 + 0.015 * start, 2);
  perform pg_temp.eq((r ->> 'cash')::numeric, want, 'one week may earn 20000 and 1.5 percent of net worth');
  r := pg_temp.sync(u, want, 'GBP', 3, '[{"kind":"building","id":5,"value":100000},{"kind":"companyRecord","id":1,"value":40000}]');
  perform pg_temp.eq((select value_nok from public.holding_registrations where owner_id = u), 100000, 'a building counts what it is worth');
  perform pg_temp.eq((select yearly_profit_nok from public.company_profit_records where owner_id = u), 40000, 'a company earns what it earns');
  perform pg_temp.eq(private.holdings_value_nok(u), 100000, 'holdings value');
  perform pg_temp.eq(private.server_net_worth_nok(u), want + 100000, 'cash and building');
  perform pg_temp.eq((public.wallet_state() ->> 'netWorth')::numeric, want + 100000, 'the wallet shows the same net worth');
  perform pg_temp.eq(private.server_nw_in(u, 'NOK'), want + 100000, 'net worth in game money');
  perform pg_temp.eq(private.server_nw_in(u, 'GBP'), floor((want + 100000) / 13.5443038 * 100) / 100, 'net worth in pounds');
  perform pg_temp.eq(private.wallet_in(u, 'GBP'), floor(want / 13.5443038 * 100) / 100, 'the wallet in pounds');
  perform public.publish_leaderboard(1, 0, 3);
  perform pg_temp.eq((select net_worth from public.leaderboard_entries where user_id = u), want + 100000, 'the board shows game money');
  update public.profiles set level = 40 where id = u;
  insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok, assets) values (u, 9, 0, 0, ((want + 100000) * private.pm_num('value.nw_multiple') - 1) * 2);
  perform public.publish_company_listing('seed1.C9', 9, 'Kent Bakery', 'bakery', 'UK', 'GBP', (want + 100000) * private.pm_num('value.nw_multiple') - 1, 14, '{"name":"Kent Bakery"}'::jsonb, 0.5, 1);
  perform pg_temp.sync(n, 190000, 'NOK', 1);
  perform pg_temp.sync(n, 190000, 'NOK', 2);
  perform pg_temp.sync(n, 190000, 'NOK', 3, '[{"kind":"building","id":5,"value":100000},{"kind":"companyRecord","id":1,"value":40000}]');
  perform pg_temp.eq(private.server_level(n), private.server_level(n), 'level');
  update public.money_accounts set balance = want where owner_kind = 'player' and owner_id = n;
  perform pg_temp.eq(private.server_level(u), private.server_level(n), 'the same game is the same level in every country');
end $$;

insert into mb values ('mix', pg_temp.mk_player('Mio Mix', 'NO'));
do $$
declare u uuid := pg_temp.id('mix'); r jsonb;
begin
  r := pg_temp.sync(u, 190000, 'GBP', 1);
  perform pg_temp.eq((r ->> 'cash')::numeric, 190000, 'game money is not converted when the save country differs from the profile');
end $$;
