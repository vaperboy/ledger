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

create or replace function private.rent_by_clock(uid uuid) returns boolean language sql stable set search_path = '' as $$ select true $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Landlord'); ben uuid := pg_temp.mk('Ben Tenant'); cat uuid := pg_temp.mk('Cat Third');
  lid uuid; lease uuid; r jsonb; row jsonb; k uuid := gen_random_uuid(); wa numeric; wb numeric; rent numeric := 33000;
begin
  update public.profiles set level = 40;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ann, 'building', 1, 1, 6000000), (ann, 'building', 2, 1, 6000000);
  perform pg_temp.fund(ann, 1000000);
  perform pg_temp.fund(ben, 1000000);
  perform pg_temp.fund(cat, 10);

  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select pg_temp.publish(1, 900000)', 'outside_band');
  perform pg_temp.fails('select pg_temp.publish(1, 100)', 'outside_band');
  lid := pg_temp.publish(1, rent);
  perform pg_temp.fails(format('select public.player_market_start_lease(%L, gen_random_uuid())', lid), 'own_listing');

  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.player_market_start_lease(%L, gen_random_uuid())', lid), 'insufficient_funds');

  perform pg_temp.as_user(ben);
  wa := private.money_balance(ann);
  wb := private.money_balance(ben);
  lease := (public.player_market_start_lease(lid, k) ->> 'id')::uuid;
  if not (public.player_market_start_lease(lid, k) ->> 'duplicate')::boolean then raise exception 'signed twice'; end if;
  perform pg_temp.eq(private.money_balance(ben), wb - rent, 'first month paid');
  perform pg_temp.eq(private.money_balance(ann), wa + rent, 'first month received');
  r := public.home_leases();
  row := r -> 0;
  if jsonb_array_length(r) <> 1 or not (row ->> 'tenant')::boolean or row ->> 'design' <> 'nordic.4' or (row ->> 'buildingID')::int <> 1 or row ->> 'title' <> 'Pine Lane 4' then raise exception 'tenant view %', r; end if;
  perform public.home_share('r7', '{"title":"Pine Lane 4"}');
  perform pg_temp.fails('select pg_temp.publish(1, 33000)', 'not_held');
  perform pg_temp.fails('select public.home_terms(1, ''nordic.4'', ''NO'')', 'not_held');
  perform pg_temp.fails(format('select public.player_market_evict(%L)', lease), 'not_found');

  perform pg_temp.as_user(cat);
  perform pg_temp.fund(cat, 1000000);
  perform pg_temp.fails(format('select public.player_market_start_lease(%L, gen_random_uuid())', lid), 'listing_expired');
  if jsonb_array_length(public.home_leases()) <> 0 then raise exception 'a stranger sees the lease'; end if;

  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select pg_temp.publish(1, 33000)', 'already_leased');
  perform pg_temp.fails(format('select public.home_list(gen_random_uuid(), 1, ''nordic.4'', ''NO'', ''oslo'', ''Home'', 6000000, ''{}''::jsonb)'), 'listed_elsewhere');
  perform pg_temp.fails(format('select public.player_market_evict(%L)', lease), 'eviction_not_allowed');
  r := public.home_leases();
  if (r -> 0 ->> 'tenant')::boolean or r -> 0 ->> 'otherName' <> 'Ben Tenant' then raise exception 'landlord view %', r; end if;

  perform pg_temp.age(lease, 1);
  wa := private.money_balance(ann);
  wb := private.money_balance(ben);
  r := public.home_leases();
  perform pg_temp.eq(private.money_balance(ben), wb - rent, 'second month paid by the server clock');
  perform pg_temp.eq(private.money_balance(ann), wa + rent, 'second month received');
  perform pg_temp.eq((r -> 0 ->> 'periodsPaid')::numeric, 2, 'months paid');

  perform pg_temp.fund(ben, 0);
  perform pg_temp.age(lease, 1);
  r := public.home_leases();
  perform pg_temp.eq((r -> 0 ->> 'missed')::numeric, 1, 'one missed');
  perform pg_temp.eq((r -> 0 ->> 'arrears')::numeric, rent, 'owed');
  perform pg_temp.age(lease, 1);
  r := public.home_leases();
  if not (r -> 0 ->> 'evictable')::boolean then raise exception 'not evictable %', r; end if;
  r := public.player_market_evict(lease);
  if r ->> 'status' <> 'ended' or r ->> 'endReason' <> 'evicted' then raise exception 'evict %', r; end if;
  if (public.home_leases() -> 0 ->> 'active')::boolean then raise exception 'still active'; end if;

  perform pg_temp.as_user(ben);
  lid := null;
  perform pg_temp.as_user(ann);
  lid := pg_temp.publish(2, rent);
  perform pg_temp.as_user(ben);
  perform pg_temp.fund(ben, 1000000);
  perform pg_temp.fails(format('select public.player_market_start_lease(%L, gen_random_uuid())', lid), 'rent_owed');
  perform pg_temp.as_user(cat);
  lease := (public.player_market_start_lease(lid, gen_random_uuid()) ->> 'id')::uuid;
  perform pg_temp.age(lease, 11);
  perform public.home_leases();
  if (select status from public.player_market_leases where id = lease) <> 'active' then raise exception 'ended early'; end if;
  wb := private.money_balance(cat);
  perform pg_temp.age(lease, 1);
  perform public.home_leases();
  if (select status from public.player_market_leases where id = lease) <> 'ended' then raise exception 'term did not end it'; end if;
  perform pg_temp.eq(private.money_balance(cat), wb, 'nothing charged after the term');
  perform pg_temp.eq((select periods_settled from public.player_market_leases where id = lease), 12, 'twelve months');
  perform pg_temp.as_user(ann);
  lid := pg_temp.publish(2, rent);
  perform pg_temp.as_user(cat);
  perform pg_temp.fund(cat, 1000000);
  lease := (public.player_market_start_lease(lid, gen_random_uuid()) ->> 'id')::uuid;
  perform public.player_market_lease_notice(lease);
  if not exists (select 1 from jsonb_array_elements(public.home_leases()) x where x ->> 'id' = lease::text and (x ->> 'noticeGiven')::boolean) then raise exception 'notice not shown'; end if;
  perform pg_temp.fails(format('select public.player_market_lease_notice(%L)', lease), 'notice_already_given');
  wb := private.money_balance(cat);
  perform pg_temp.age(lease, 1);
  perform public.home_leases();
  perform pg_temp.eq(private.money_balance(cat), wb - rent, 'one last month after notice');
  perform pg_temp.age(lease, 1);
  perform public.home_leases();
  if (select status from public.player_market_leases where id = lease) <> 'ended' then raise exception 'one month notice did not end it'; end if;
  perform pg_temp.eq(private.money_balance(cat), wb - rent, 'nothing after the notice month');
  perform pg_temp.age(lease, 3);
  perform public.home_leases();
  perform pg_temp.eq(private.money_balance(cat), wb - rent, 'nothing after the notice month');
end $$;
