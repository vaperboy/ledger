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

insert into public.player_market_base_prices (country_code, subject, price)
select c, s, p from (values ('NO'), ('DE'), ('FR'), ('US')) cc (c)
cross join (values ('good:flour', 10), ('good:bread', 3), ('good:milk', 3), ('good:salt', 2), ('model:eq.oven', 1500)) b (s, p)
on conflict (country_code, subject) do update set price = excluded.price;
insert into public.player_market_base_prices (country_code, subject, price)
select 'FR', 'good:g' || g, 1 from generate_series(1, 60) g
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare l jsonb; l2 jsonb; lid uuid; req uuid := gen_random_uuid();
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  l := public.player_market_create('goods', 'NO', 'flour', '[]', 100, 10, null, null, 10, req);
  lid := (l ->> 'id')::uuid;
  if l ->> 'status' <> 'live' or (l ->> 'unitPrice')::numeric <> 10 or l ->> 'currency' <> 'NOK' then raise exception 'listing wrong %', l; end if;
  if (select expires_at - created_at from public.player_market_listings where public.player_market_listings.id = lid) <> interval '28 days' then raise exception 'listing should last 28 days'; end if;
  l2 := public.player_market_create('goods', 'NO', 'flour', '[]', 100, 10, null, null, 10, req);
  if l2 ->> 'id' <> l ->> 'id' or (select count(*) from public.player_market_listings where seller_id = pg_temp.id('seller')) <> 1 then raise exception 'retry made a second listing'; end if;

  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 4.99, null, null, 10)', 'goods', 'NO', 'flour', '[]'), 'outside_band');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 20.01, null, null, 10)', 'goods', 'NO', 'flour', '[]'), 'outside_band');
  perform public.player_market_create('goods', 'NO', 'flour', '[]', 5, 5, null, null, 10);
  perform public.player_market_create('goods', 'NO', 'flour', '[]', 5, 20, null, null, 10);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 10, null, null, 10)', 'goods', 'NO', 'sugar', '[]'), 'no_reference_price');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 5, 10, null, null, 10)', 'goods', 'NO', '[]'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 0, 10, null, null, 10)', 'goods', 'NO', 'flour', '[]'), 'invalid_quantity');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 0, null, null, 10)', 'goods', 'NO', 'flour', '[]'), 'invalid_price');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 10, null, null, 10)', 'goods', 'XX', 'flour', '[]'), 'invalid_country');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 10, null, null, 10)', 'ship', 'NO', 'flour', '[]'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 5, 10, null, null, 10)', 'goods', 'NO', 'flour', '[{"kind":"building","id":1}]'), 'invalid_listing');
end $$;

do $$
declare l jsonb; sid uuid := pg_temp.id('seller');
begin
  perform pg_temp.as_user(sid);
  l := public.player_market_create('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":7},{"kind":"vehicle","id":8}]', 1, 3000, null, null, 3000);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, ''eq.oven'', %L, 1, 1000, null, null, 1000)', 'equipmentOrVehicle', 'NO', '[{"kind":"vehicle","id":8}]'), 'already_listed');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, ''eq.oven'', %L, 1, 1000, null, null, 1000)', 'equipmentOrVehicle', 'NO', '[{"kind":"building","id":8}]'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, ''eq.oven'', %L, 2, 1000, null, null, 1000)', 'equipmentOrVehicle', 'NO', '[{"kind":"equipment","id":9}]'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, ''eq.oven'', %L, 1, 1000, null, null, 1000)', 'equipmentOrVehicle', 'NO', '[]'), 'invalid_listing');

  perform public.player_market_create('buildingForSale', 'NO', null, '[{"kind":"building","id":1}]', 1, 500000, null, null, 500000);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 500000, 12, null, 500000)', 'buildingForRent', 'NO', '[{"kind":"building","id":1}]'), 'already_listed');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 5000, null, null, 5000)', 'buildingForRent', 'NO', '[{"kind":"building","id":2}]'), 'missing_lease_term');
  perform public.player_market_create('buildingForRent', 'NO', null, '[{"kind":"building","id":2}]', 1, 5000, 12, null, 5000);
  perform public.player_market_create('plot', 'NO', null, '[{"kind":"plot","id":3}]', 1, 90000, null, null, 90000);
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 90000, null, null, 90000)', 'plot', 'NO', '[{"kind":"building","id":3}]'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 90000, null, null, 90000)', 'wholeBusiness', 'NO', '[]'), 'missing_bundle');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 90000, null, %L, 90000)', 'wholeBusiness', 'NO', '[]', '{"buildings":[],"equipment":[]}'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 90000, null, %L, 90000)', 'wholeBusiness', 'NO', '[]', '{"buildings":[{"kind":"building","id":1}]}'), 'already_listed');
  l := public.player_market_create('wholeBusiness', 'NO', null, '[]', 1, 250000, null, '{"buildings":[{"kind":"building","id":10}],"equipment":[{"kind":"equipment","id":11}],"staffContracts":[{"kind":"employmentContract","id":12}],"leaseIDs":[],"loanIDs":[]}', 250000);
  if l ->> 'kind' <> 'wholeBusiness' then raise exception 'business not listed'; end if;
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, null, %L, 1, 250000, null, %L, 250000)', 'wholeBusiness', 'NO', '[]', '{"buildings":[{"kind":"building","id":13}],"leaseIDs":["00000000-0000-0000-0000-000000000001"]}'), 'lease_not_held_by_seller');
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); l jsonb; lid uuid; r jsonb; n int;
begin
  perform pg_temp.as_user(sid);
  l := public.player_market_create('goods', 'DE', 'bread', '[]', 10, 3, null, null, 3);
  lid := (l ->> 'id')::uuid;
  update public.player_market_listings set expires_at = now() + interval '1 day' where public.player_market_listings.id = lid;
  r := public.player_market_renew(lid);
  if (select expires_at from public.player_market_listings where public.player_market_listings.id = lid) < now() + interval '27 days' then raise exception 'renew did not extend'; end if;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform pg_temp.expect_error(format('select public.player_market_renew(%L)', lid), 'not_found');
  perform pg_temp.expect_error(format('select public.player_market_withdraw(%L)', lid), 'not_found');
  perform pg_temp.as_user(sid);
  r := public.player_market_withdraw(lid);
  if r ->> 'status' <> 'withdrawn' then raise exception 'withdraw failed'; end if;
  r := public.player_market_withdraw(lid);
  if r ->> 'status' <> 'withdrawn' then raise exception 'withdraw not repeatable'; end if;
  perform pg_temp.expect_error(format('select public.player_market_renew(%L)', lid), 'listing_expired');

  l := public.player_market_create('goods', 'DE', 'bread', '[]', 10, 3, null, null, 3);
  lid := (l ->> 'id')::uuid;
  update public.player_market_listings set expires_at = now() - interval '1 minute' where public.player_market_listings.id = lid;
  perform pg_temp.expect_error(format('select public.player_market_renew(%L)', lid), 'listing_expired');
  n := public.player_market_expire();
  if n < 1 or (select status from public.player_market_listings where public.player_market_listings.id = lid) <> 'expired' then raise exception 'expiry sweep failed'; end if;
  if not exists (select 1 from public.settlements where recipient_id = sid and kind = 'pm_listing_expired' and ref = lid::text || ':expired') then raise exception 'no expiry notice'; end if;
  if public.player_market_expire() <> 0 then raise exception 'sweep should be repeatable'; end if;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); i int; n int;
begin
  perform pg_temp.as_user(sid);
  for i in 1..60 loop
    begin
      perform public.player_market_create('goods', 'FR', 'g' || i, '[]', 1, 1, null, null, 1);
    exception when others then
      if sqlerrm <> 'too_many_listings' then raise; end if;
      exit;
    end;
  end loop;
  select count(*) into n from public.player_market_listings where seller_id = sid and status = 'live';
  if n <> 60 then raise exception 'live listings capped at %', n; end if;
  perform pg_temp.expect_error(format('select public.player_market_create(%L, %L, %L, %L, 1, 1, null, null, 1)', 'goods', 'FR', 'extra', '[]'), 'too_many_listings');
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); n int;
begin
  perform pg_temp.as_user(pg_temp.id('buyer'));
  set local role authenticated;
  select count(*) into n from public.player_market_listings;
  if n = 0 then raise exception 'live listings should be public'; end if;
  if exists (select 1 from public.player_market_listings where status <> 'live') then raise exception 'closed listings of others visible'; end if;
  reset role;
  perform pg_temp.as_user(sid);
  set local role authenticated;
  if not exists (select 1 from public.player_market_listings where status = 'withdrawn') then raise exception 'owner cannot see own closed listings'; end if;
  reset role;
end $$;
