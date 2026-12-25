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

create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Paula78')), ('buyer', pg_temp.mk_player('Kari Nord'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

create function pg_temp.rent_listing(landlord uuid, building int, rent numeric, term int) returns uuid language plpgsql as $$
begin
  perform pg_temp.as_user(landlord);
  return (pg_temp.pmc('buildingForRent', 'NO', null, jsonb_build_array(jsonb_build_object('kind', 'building', 'id', building)), 1, rent, term, null, rent) ->> 'id')::uuid;
end $$;

create function pg_temp.age_lease(lid uuid, periods int) returns void language sql as $$
  update public.player_market_leases set started_at = started_at - make_interval(days => periods * private.pm_num('lease.period_days')::int) where id = lid;
$$;

create or replace function private.rent_by_clock(uid uuid) returns boolean language sql stable set search_path = '' as $$ select true $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); lid uuid; lease jsonb; cid uuid; i int; total numeric; booked jsonb; first_run int; second_run int;
begin
  lid := pg_temp.rent_listing(sid, 7, 1000000, 600);
  perform pg_temp.as_user(bid);
  lease := pg_temp.psl(lid, gen_random_uuid());
  cid := (lease ->> 'id')::uuid;
  for i in 2 .. 120 loop
    perform public.player_market_pay_rent(cid, i, 1000000);
  end loop;
  select sum(amount) into total from public.settlements where recipient_id = sid and kind = 'pm_rent';
  if total <> 1000000 then raise exception 'spamming periods must not speed rent up, landlord got %', total; end if;
  perform public.player_market_record_missed_rent(cid, 2);
  select sum(amount) into total from public.settlements where recipient_id = sid and kind = 'pm_rent';
  if total <> 1000000 then raise exception 'missed rent calls must not speed rent up, landlord got %', total; end if;
  perform pg_temp.age_lease(cid, 2);
  first_run := private.pm_settle_all_due();
  second_run := private.pm_settle_all_due();
  select sum(amount) into total from public.settlements where recipient_id = sid and kind = 'pm_rent';
  if first_run <> 1 or second_run <> 0 or total <> 3000000 then raise exception 'job should settle exactly the two due months once: % % %', first_run, second_run, total; end if;
  perform pg_temp.age_lease(cid, 1);
  update public.job_runs set last_run = null where name = 'rent';
  if private.run_due_jobs() < 1 then raise exception 'rent job did not run'; end if;
  select sum(amount) into total from public.settlements where recipient_id = sid and kind = 'pm_rent';
  if total <> 4000000 then raise exception 'job run should have settled the next month, landlord got %', total; end if;
  perform pg_temp.age_lease(cid, 1);
  perform pg_temp.as_user(sid);
  booked := public.reserve_settlements('device-rent-clock-1');
  select sum(amount) into total from public.settlements where recipient_id = sid and kind = 'pm_rent';
  if total <> 5000000 then raise exception 'reading settlements should settle due rent, landlord got %', total; end if;
  if not exists (select 1 from jsonb_array_elements(booked) e where e ->> 'kind' = 'pm_rent' and (e ->> 'accountAmount')::numeric = 1000000 and (e ->> 'amount')::numeric = 0) then raise exception 'landlord should see rent received'; end if;
  perform pg_temp.as_user(bid);
  booked := public.reserve_settlements('device-rent-clock-2');
  if (select sum((e ->> 'accountAmount')::numeric) from jsonb_array_elements(booked) e where e ->> 'kind' = 'pm_rent_paid') <> -5000000 then raise exception 'tenant should see the rent paid as a debit'; end if;
end $$;
