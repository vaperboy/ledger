\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text default 'NO', age_days int default 40, week int default 100) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - make_interval(days => age_days), cc, now());
  insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week, game_week) values (u, 'NOK', 0, 0, 0, week)
    on conflict (owner_id) do update set game_week = week;
  perform pg_temp.set_wallet(u, 1000000);
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into cast_ids select k, pg_temp.mk_player(n) from (values ('seller', 'Sela Seller'), ('buyer', 'Bram Buyer'), ('other', 'Ola Other'), ('third', 'Tor Third')) v(k, n);
insert into cast_ids values ('fresh', pg_temp.mk_player('Fay Fresh', 'NO', 1));

create function pg_temp.company(owner uuid, cid int, profit numeric, assets numeric, debts numeric, first_week int default 10) returns void language sql as $$
  insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok, assets, debts) values (owner, cid, first_week, profit, assets, debts)
    on conflict (owner_id, company_id) do update set yearly_profit_nok = excluded.yearly_profit_nok, assets = excluded.assets, debts = excluded.debts, first_week = excluded.first_week;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (owner, 'equipment', cid * 100 + 1, 1, 100), (owner, 'employmentContract', cid * 100 + 2, 1, 0)
    on conflict (owner_id, kind, item_id) do nothing;
$$;

create function pg_temp.pack(cid int, debts numeric) returns jsonb language sql as $$
  select jsonb_build_object('company', jsonb_build_object('id', cid, 'name', 'Sela Bakery', 'inv', 500),
    'records', jsonb_build_array(jsonb_build_object('k', 'equipment', 'id', cid * 100 + 1, 'own', true, 'd', '{}'::jsonb),
                                 jsonb_build_object('k', 'employmentContract', 'id', cid * 100 + 2, 'own', true, 'd', '{}'::jsonb)),
    'loans', case when debts > 0 then jsonb_build_array(jsonb_build_object('bal', debts)) else '[]'::jsonb end,
    'bills', '[]'::jsonb, 'recv', '[]'::jsonb, 'contracts', '[]'::jsonb, 'leases', '[]'::jsonb, 'debts', debts);
$$;

create function pg_temp.pub(cid int, p_ask numeric, p_share numeric default 1, p_own numeric default 1, p_pack jsonb default null) returns jsonb language sql as $$
  select public.publish_company_listing('seed1.C' || cid, cid, 'Sela Bakery', 'bakery', 'NO', 'NOK', p_ask, 14,
    '{"name":"Sela Bakery","trade":"bakery","city":"Oslo","country":"NO","size":1.2,"rev":300000,"profit":40000,"staff":4,"rep":55,"weeks":120}'::jsonb, p_share, p_own,
    case when p_share >= 1 then coalesce(p_pack, pg_temp.pack(cid, coalesce((select debts from public.company_profit_records where owner_id = auth.uid() and company_id = cid), 0))) end);
$$;

create function pg_temp.open_listing(cid int, p_ask numeric default 100000) returns uuid language plpgsql as $$
begin
  perform pg_temp.company(auth.uid(), cid, 40000, 20000, 20000);
  return (pg_temp.pub(cid, p_ask) ->> 'id')::uuid;
end $$;

create function pg_temp.money() returns numeric language sql as $$
  select coalesce((select sum(balance) from public.money_accounts where owner_kind = 'player'), 0);
$$;

create function pg_temp.with(p jsonb, k text, v jsonb) returns jsonb language sql as $$ select jsonb_set(p, array[k], v) $$;

do $$
declare s uuid := pg_temp.id('seller');
begin
  perform pg_temp.as_user(s);
  perform pg_temp.company(s, 1, 40000, 20000, 20000);
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.with(pg_temp.with(pg_temp.pack(1, 20000), 'loans', '[{"bal":900000}]'), 'bills', '[{"k":"other","a":-900000}]'))$q$, 'company_invalid');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.with(pg_temp.pack(1, 20000), 'loans', '[{"bal":900000},{"bal":-900000}]'))$q$, 'company_invalid');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.with(pg_temp.pack(1, 20000), 'recv', '[{"a":900000},{"a":-900000}]'))$q$, 'company_invalid');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.with(pg_temp.pack(1, 20000), 'wage', '-5'))$q$, 'company_invalid');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.with(pg_temp.pack(1, 20000), 'wage', '500000'))$q$, 'hidden_debt');
  perform pg_temp.pub(1, 100000, 1, 1, pg_temp.with(pg_temp.with(pg_temp.with(pg_temp.pack(1, 20000), 'loans', '[{"bal":15000}]'), 'bills', '[{"k":"wages","a":5000}]'), 'wage', '5000'));
end $$;
