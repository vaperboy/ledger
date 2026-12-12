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

create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Paula78')), ('buyer', pg_temp.mk_player('Kari Nord')), ('other', pg_temp.mk_player('Ola Berg'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

create function pg_temp.rent_listing(landlord uuid, building int, rent numeric, term int) returns uuid language plpgsql as $$
begin
  perform pg_temp.as_user(landlord);
  return (public.player_market_create('buildingForRent', 'NO', null, jsonb_build_array(jsonb_build_object('kind', 'building', 'id', building)), 1, rent, term, null, rent) ->> 'id')::uuid;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); oid uuid := pg_temp.id('other'); lid uuid; lease jsonb; again jsonb; req uuid := gen_random_uuid(); n numeric;
begin
  lid := pg_temp.rent_listing(sid, 1, 2000, 6);
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', lid, gen_random_uuid()), 'own_listing');
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select public.player_market_buy(%L, %L)', lid, gen_random_uuid()), 'use_lease');
  lease := public.player_market_start_lease(lid, req);
  if lease ->> 'status' <> 'active' or (lease ->> 'periodsSettled')::int <> 1 or (lease ->> 'termMonths')::int <> 6 or (lease ->> 'monthlyRent')::numeric <> 2000 or (lease ->> 'missedPayments')::int <> 0 then raise exception 'lease wrong %', lease; end if;
  again := public.player_market_start_lease(lid, req);
  if again ->> 'id' <> lease ->> 'id' or not (again ->> 'duplicate')::boolean then raise exception 'retry not idempotent'; end if;
  if (select count(*) from public.player_market_leases) <> 1 then raise exception 'second lease made'; end if;
  select amount into n from public.settlements where recipient_id = sid and kind = 'pm_rent';
  if n <> 2000 then raise exception 'first month rent must reach landlord without a fee, got %', n; end if;
  if (select count(*) from public.settlements where recipient_id = bid and kind = 'pm_lease_started' and amount = 0) <> 1 then raise exception 'tenant settlement missing'; end if;
  if (select status from public.player_market_listings where id = lid) <> 'sold' then raise exception 'rent listing should close'; end if;
  perform pg_temp.as_user(oid);
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', lid, gen_random_uuid()), 'listing_expired');
  perform pg_temp.expect_error(format('select public.player_market_pay_rent(%L, 2, 2000)', lease ->> 'id'), 'not_found');
  perform pg_temp.expect_error(format('select public.player_market_evict(%L)', lease ->> 'id'), 'not_found');
  perform pg_temp.expect_error(format('select public.player_market_lease_notice(%L)', lease ->> 'id'), 'not_found');
end $$;

create function pg_temp.age_lease(lid uuid, periods int) returns void language sql as $$
  update public.player_market_leases set started_at = started_at - make_interval(days => periods * private.pm_num('lease.period_days')::int) where id = lid;
$$;

create function pg_temp.set_cash(u uuid, amount numeric) returns void language sql as $$
  insert into public.player_accounts (owner_id, currency, cash, net_worth) values (u, 'NOK', amount, amount)
  on conflict (owner_id) do update set cash = excluded.cash, net_worth = excluded.net_worth;
$$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); lid uuid; r jsonb; cid uuid;
begin
  select id into cid from public.player_market_leases limit 1;
  perform pg_temp.as_user(bid);
  r := public.player_market_pay_rent(cid, 2, 2000);
  if not (r ->> 'duplicate')::boolean or (r ->> 'periodsSettled')::int <> 1 then raise exception 'rent must not be paid before it is due %', r; end if;
  r := public.player_market_pay_rent(cid, 120, 1000000);
  if (select count(*) from public.settlements where recipient_id = sid and kind = 'pm_rent') <> 1 then raise exception 'claiming a later period must not credit the landlord'; end if;
  if (select sum(amount) from public.settlements where recipient_id = bid and kind = 'pm_rent_paid') <> -2000 then raise exception 'first rent must be taken from the tenant'; end if;
  perform pg_temp.age_lease(cid, 1);
  r := public.player_market_pay_rent(cid, 2, 1);
  if (r ->> 'periodsSettled')::int <> 2 or (r ->> 'duplicate')::boolean then raise exception 'rent not settled when due %', r; end if;
  r := public.player_market_pay_rent(cid, 2, 2000);
  if not (r ->> 'duplicate')::boolean then raise exception 'repeat should be a duplicate'; end if;
  if (select count(*) from public.settlements where recipient_id = sid and kind = 'pm_rent') <> 2 then raise exception 'landlord paid twice for one month'; end if;
  if (select sum(amount) from public.settlements where recipient_id = sid and kind = 'pm_rent') <> 4000 then raise exception 'rent amount comes from the lease, not from the caller'; end if;
  if (select sum(amount) from public.settlements where recipient_id = bid and kind = 'pm_rent_paid') <> -4000 then raise exception 'tenant must be charged what the landlord receives'; end if;
  perform pg_temp.age_lease(cid, 3);
  r := public.player_market_pay_rent(cid, 3, 0);
  if (r ->> 'periodsSettled')::int <> 5 then raise exception 'three due months settle together %', r; end if;
  if (select sum(amount) from public.settlements where recipient_id = sid and kind = 'pm_rent') <> 10000 then raise exception 'rent follows the clock only'; end if;
  perform pg_temp.set_cash(bid, 500);
  perform pg_temp.age_lease(cid, 1);
  r := public.player_market_pay_rent(cid, 6, 0);
  if (r ->> 'arrears')::numeric <> 1500 or (r ->> 'missedPayments')::int <> 1 then raise exception 'short cash should leave arrears %', r; end if;
  if not exists (select 1 from public.settlements where recipient_id = bid and kind = 'pm_rent_short') then raise exception 'tenant not told'; end if;
  perform pg_temp.as_user(sid);
  r := public.player_market_record_missed_rent(cid, 7);
  if not (r ->> 'duplicate')::boolean or (r ->> 'missedPayments')::int <> 1 then raise exception 'landlord cannot make a month count as missed %', r; end if;
  perform pg_temp.expect_error(format('select public.player_market_evict(%L)', cid), 'eviction_not_allowed');
  perform pg_temp.set_cash(bid, 3500);
  perform pg_temp.age_lease(cid, 1);
  r := public.player_market_record_missed_rent(cid, 7);
  if (r ->> 'arrears')::numeric <> 0 or (r ->> 'missedPayments')::int <> 0 then raise exception 'full payment should clear arrears and the missed count %', r; end if;
  perform pg_temp.set_cash(bid, 0);
  perform pg_temp.age_lease(cid, 2);
  r := public.player_market_record_missed_rent(cid, 8);
  if (r ->> 'arrears')::numeric <> 4000 or (r ->> 'missedPayments')::int <> 2 then raise exception 'two unpaid months wrong %', r; end if;
  if not exists (select 1 from public.settlements where recipient_id = sid and kind = 'pm_rent_missed') then raise exception 'landlord not told'; end if;
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select public.player_market_evict(%L)', cid), 'not_found');
  perform pg_temp.as_user(sid);
  r := public.player_market_evict(cid);
  if r ->> 'status' <> 'ended' or r ->> 'endReason' <> 'evicted' then raise exception 'eviction failed %', r; end if;
  if (select count(*) from public.settlements where kind = 'pm_lease_ended' and recipient_id in (sid, bid)) <> 2 then raise exception 'both sides should be told'; end if;
  r := public.player_market_evict(cid);
  if r ->> 'status' <> 'ended' then raise exception 'evict not repeatable'; end if;
  perform pg_temp.as_user(bid);
  r := public.player_market_pay_rent(cid, 9, 2000);
  if not (r ->> 'duplicate')::boolean then raise exception 'ended lease takes no more rent'; end if;
  lid := pg_temp.rent_listing(sid, 1, 2100, 6);
  if lid is null then raise exception 'building should be rentable again after the lease ended'; end if;
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', lid, gen_random_uuid()), 'rent_owed');
  perform pg_temp.set_cash(bid, 5000);
  perform public.player_market_mine();
  if (select arrears from public.player_market_leases where id = cid) <> 0 then raise exception 'owed rent should be collected when the tenant has the money'; end if;
  perform pg_temp.set_cash(bid, 100);
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', lid, gen_random_uuid()), 'insufficient_funds');
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); oid uuid := pg_temp.id('other'); lid uuid; lease jsonb; r jsonb; cid uuid;
begin
  lid := pg_temp.rent_listing(sid, 2, 1000, 3);
  perform pg_temp.as_user(oid);
  lease := public.player_market_start_lease(lid, gen_random_uuid());
  cid := (lease ->> 'id')::uuid;
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 1000, 3, null, 1000)', 'buildingForRent', 'NO', '[{"kind":"building","id":2}]'), 'already_leased');
  perform pg_temp.as_user(oid);
  r := public.player_market_lease_notice(cid);
  if r ->> 'noticeGivenBy' <> 'tenant' or (r ->> 'endsAfterPeriods')::int <> 3 then raise exception 'notice inside the term runs to the term end %', r; end if;
  perform pg_temp.expect_error(format('select public.player_market_lease_notice(%L)', cid), 'notice_already_given');
  perform pg_temp.age_lease(cid, 1);
  r := public.player_market_pay_rent(cid, 2, 1000);
  if r ->> 'status' <> 'active' then raise exception 'lease ended too early'; end if;
  perform pg_temp.age_lease(cid, 1);
  r := public.player_market_pay_rent(cid, 3, 1000);
  if r ->> 'status' <> 'ended' or r ->> 'endReason' <> 'noticeElapsed' then raise exception 'lease should end when the notice runs out %', r; end if;
  if not exists (select 1 from public.settlements where recipient_id = sid and kind = 'pm_lease_notice') then raise exception 'landlord not told of notice'; end if;

  lid := pg_temp.rent_listing(sid, 3, 1000, 2);
  perform pg_temp.as_user(oid);
  lease := public.player_market_start_lease(lid, gen_random_uuid());
  cid := (lease ->> 'id')::uuid;
  perform pg_temp.age_lease(cid, 3);
  r := public.player_market_pay_rent(cid, 4, 1000);
  if (r ->> 'periodsSettled')::int <> 4 then raise exception 'due months not settled %', r; end if;
  perform pg_temp.as_user(sid);
  r := public.player_market_lease_notice(cid);
  if (r ->> 'endsAfterPeriods')::int <> 5 then raise exception 'notice after the term needs one more month %', r; end if;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); oid uuid := pg_temp.id('other'); lid uuid; lease jsonb; r jsonb; cid uuid; bundle jsonb; bl jsonb;
begin
  lid := pg_temp.rent_listing(oid, 20, 1500, 12);
  perform pg_temp.as_user(sid);
  lease := public.player_market_start_lease(lid, gen_random_uuid());
  cid := (lease ->> 'id')::uuid;
  bundle := jsonb_build_object('buildings', '[]'::jsonb, 'equipment', '[{"kind":"equipment","id":31}]'::jsonb, 'staffContracts', '[]'::jsonb, 'leaseIDs', jsonb_build_array(cid), 'loanIDs', '[]'::jsonb);
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 100000, null, %L, 100000)', 'wholeBusiness', 'NO', '[]', bundle::text), 'lease_not_held_by_seller');
  perform pg_temp.as_user(sid);
  bl := public.player_market_create('wholeBusiness', 'NO', null, '[]', 1, 100000, null, bundle, 100000);
  perform pg_temp.as_user(bid);
  r := public.player_market_buy((bl ->> 'id')::uuid, gen_random_uuid());
  if (select tenant_id from public.player_market_leases where id = cid) <> bid then raise exception 'the lease should move to the business buyer'; end if;
  if not exists (select 1 from public.settlements where recipient_id = oid and kind = 'pm_lease_transferred') then raise exception 'landlord not told'; end if;
  if (r ->> 'fee')::numeric <> 3000 then raise exception 'business fee wrong'; end if;
  perform pg_temp.age_lease(cid, 1);
  r := public.player_market_pay_rent(cid, 2, 1500);
  if (r ->> 'periodsSettled')::int <> 2 then raise exception 'new tenant should pay the rent'; end if;
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select public.player_market_pay_rent(%L, 3, 1500)', cid), 'not_found');
end $$;
