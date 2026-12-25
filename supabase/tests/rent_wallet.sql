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
\ir fixtures/market.sql
insert into mb values ('uk', pg_temp.mk_player('Una Kent', 'UK')), ('no', pg_temp.mk_player('Nina Nord', 'NO'));
select pg_temp.sync(pg_temp.id('uk'), 148987.34, 'GBP', 1);
select pg_temp.sync(pg_temp.id('no'), 190000, 'NOK', 1);
update public.money_accounts set balance = 100000 where owner_kind = 'player';
update public.profiles set level = 40;

create or replace function private.rent_by_clock(uid uuid) returns boolean language sql stable set search_path = '' as $$ select true $$;

do $$
declare s uuid := pg_temp.id('uk'); b uuid := pg_temp.id('no'); lid uuid; lease jsonb; wb numeric; ws numeric;
begin
  insert into public.player_market_base_prices (country_code, subject, price) values ('UK', 'buildingForRent:shop', 2000) on conflict do nothing;
  perform pg_temp.as_user(s);
  lid := (pg_temp.pmc('buildingForRent', 'UK', null, jsonb_build_array(jsonb_build_object('kind', 'building', 'id', 1)), 1, 2000, 6, null, 2000) ->> 'id')::uuid;
  perform pg_temp.fund(b);
  wb := private.money_balance(b);
  ws := private.money_balance(s);
  perform pg_temp.as_user(b);
  lease := pg_temp.psl(lid, gen_random_uuid());
  perform pg_temp.eq(private.money_balance(b), wb - 2000, 'a tenant abroad pays the rent in game money');
  perform pg_temp.eq(private.money_balance(s), ws + 2000, 'the landlord gets the rent in game money');
  update public.player_market_leases set started_at = started_at - make_interval(days => private.pm_num('lease.period_days')::int);
  perform pg_temp.as_user(b);
  perform public.player_market_pay_rent((lease ->> 'id')::uuid, 2, 2000);
  perform pg_temp.eq(private.money_balance(b), wb - 4000, 'the second month');
  perform pg_temp.eq(private.money_balance(s), ws + 4000, 'the second month received');
  perform pg_temp.eq(private.pm_rent_cash(b, 'GBP'), wb - 4000, 'what a tenant can pay rent with');
end $$;
