create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at, level) values (u, nm, true, 'NO', now() - interval '60 days', now(), 40);
  perform pg_temp.as_user(u);
  perform public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', 200000, 'netWorth', 200000, 'gameWeek', 1, 'graceWeek', 0), '[]'::jsonb);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;

create function pg_temp.publish(b bigint, rent numeric) returns uuid language sql as $$
  select (public.home_rent_publish(gen_random_uuid(), b, 'nordic.4', 'NO', 'oslo', 'Centre', 'Pine Lane 4', rent) ->> 'id')::uuid;
$$;

create function pg_temp.age(l uuid, periods int) returns void language sql as $$
  update public.player_market_leases set started_at = started_at - periods * make_interval(days => private.pm_num('lease.period_days')::int) where id = l;
$$;

create function pg_temp.fund(u uuid, amount numeric) returns void language sql as $$
  select private.money_post(private.money_wallet(u), amount - private.money_balance(u), 'test_fund', gen_random_uuid()::text);
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Landlord'); ben uuid := pg_temp.mk('Ben Tenant'); eve uuid := pg_temp.mk('Eve Agent');
  lid uuid; lid2 uuid; made uuid; r jsonb; rent numeric := 33000; wa numeric; we numeric;
begin
  update public.profiles set level = 40;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ann, 'building', 1, 1, 6000000), (ann, 'building', 2, 1, 6000000);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (eve, 'own.1', 'Fjord Homes', 'estate', 'Oslo', 'NO');
  perform pg_temp.fund(ann, 1000000);
  perform pg_temp.fund(ben, 1000000);

  perform pg_temp.as_user(ann);
  lid := pg_temp.publish(1, rent);
  r := public.city_agent_list(lid);
  if not (r ->> 'letting')::boolean or (r ->> 'letMonths')::int <> 1 or jsonb_array_length(r -> 'agents') <> 1 then raise exception 'list %', r; end if;
  made := public.city_agent_ask(lid, eve, 'own.1');
  perform pg_temp.fails(format('select public.city_agent_ask(%L, %L, ''own.1'')', lid, eve), 'already_called');

  perform pg_temp.as_user(eve);
  r := public.city_agent_jobs();
  if jsonb_array_length(r) <> 1 or not (r -> 0 ->> 'let')::boolean then raise exception 'jobs %', r; end if;
  perform public.city_agent_answer(made, true);

  perform pg_temp.as_user(ann);
  r := public.city_agent_page(lid, eve, 'own.1');
  if (r ->> 'listed')::int <> 1 or not (r -> 'homes' -> 0 ->> 'let')::boolean then raise exception 'page %', r; end if;

  wa := private.money_balance(ann);
  we := private.money_balance(eve);
  perform pg_temp.as_user(ben);
  perform public.player_market_start_lease(lid, gen_random_uuid());
  set constraints all immediate;
  perform pg_temp.eq(private.money_balance(ann), wa + rent - rent, 'first month less the fee of one month');
  perform pg_temp.eq(private.money_balance(eve), we + rent, 'agent paid one month');
  if (select status from public.city_agent_mandates where id = made) <> 'sold' then raise exception 'not marked done'; end if;

  perform pg_temp.as_user(ann);
  lid2 := pg_temp.publish(2, rent);
  if (select (a ->> 'deals')::int from jsonb_array_elements(public.city_agent_list(lid2) -> 'agents') a) <> 1 then raise exception 'not known for it'; end if;

  update public.money_accounts set currency = 'JPY' where owner_kind = 'player' and owner_id = ann;
  update public.money_accounts set currency = 'USD' where owner_kind = 'player' and owner_id = eve;
  perform pg_temp.fund(eve, 1000);
  update public.money_accounts set currency = 'USD' where owner_kind = 'player' and owner_id = eve;
  if private.wallet_currency(ann) <> 'JPY' or private.wallet_currency(eve) <> 'USD' then raise exception 'wallet currencies not set'; end if;
  made := public.city_agent_ask(lid2, eve, 'own.1');
  perform pg_temp.as_user(eve);
  perform public.city_agent_answer(made, true);
  wa := private.money_balance(ann);
  we := private.money_balance(eve);
  perform pg_temp.as_user(ben);
  perform public.player_market_start_lease(lid2, gen_random_uuid());
  set constraints all immediate;
  perform pg_temp.eq(private.money_balance(ann), wa + rent - rent, 'a yen wallet pays one month of game money');
  perform pg_temp.eq(private.money_balance(eve), we + rent, 'a dollar wallet is paid one month of game money');
  if (select fee from public.city_agent_mandates where id = made) <> rent then raise exception 'fee converted'; end if;
end $$;
