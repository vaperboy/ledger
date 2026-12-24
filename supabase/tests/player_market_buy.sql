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
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); l jsonb; lid uuid; r jsonb; r2 jsonb; req uuid := gen_random_uuid(); n numeric;
begin
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'flour', '[]', 100, 10, null, null, 10);
  lid := (l ->> 'id')::uuid;

  perform pg_temp.as_user(bid);
  r := pg_temp.pmb(lid, req, 40);
  if (r ->> 'total')::numeric <> 400 or (r ->> 'fee')::numeric <> 12 or (r ->> 'transitDays')::int <> 1 or (r ->> 'duplicate')::boolean then raise exception 'buy result wrong %', r; end if;
  r2 := pg_temp.pmb(lid, req, 40);
  if r2 ->> 'tradeID' <> r ->> 'tradeID' or not (r2 ->> 'duplicate')::boolean then raise exception 'retry not idempotent %', r2; end if;
  if (select quantity from public.player_market_listings where id = lid) <> 60 then raise exception 'partial buy should leave 60'; end if;
  if (select count(*) from public.settlements where kind = 'pm_sale' and recipient_id = sid) <> 1 then raise exception 'seller settled more than once'; end if;
  select amount into n from public.settlements where kind = 'pm_sale' and recipient_id = sid;
  if n <> 0 then raise exception 'sale settlement carries no money, got %', n; end if;
  if private.money_balance(sid) <> 388 then raise exception 'seller account should hold 388, got %', private.money_balance(sid); end if;
  if (select sum(e.delta) from public.money_entries e join public.money_accounts a on a.id = e.account_id where a.owner_id = bid and e.kind = 'pm_buy') <> -400 then raise exception 'buyer account should be debited 400 once'; end if;
  if (select count(*) from public.settlements where kind = 'pm_purchase' and recipient_id = bid and meta ->> 'good' = 'flour' and (meta ->> 'quantity')::int = 40) <> 1 then raise exception 'buyer settlement missing'; end if;
  if (select amount from public.settlements where kind = 'pm_purchase' and recipient_id = bid) <> 0 then raise exception 'buyer settlement should carry no money'; end if;

  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 61)', lid, gen_random_uuid()), 'quantity_unavailable');
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 0)', lid, gen_random_uuid()), 'quantity_unavailable');
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, null, 1)', lid), 'invalid_request');

  r := pg_temp.pmb(lid, gen_random_uuid(), null);
  if (r ->> 'quantity')::int <> 60 or (select status from public.player_market_listings where id = lid) <> 'sold' then raise exception 'rest of listing not sold'; end if;
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', lid, gen_random_uuid()), 'listing_expired');

  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'flour', '[]', 10, 10, null, null, 10);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', l ->> 'id', gen_random_uuid()), 'own_listing');
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); l jsonb; lid uuid; r jsonb; ref numeric;
begin
  perform pg_temp.as_user(sid);
  perform pg_temp.as_user(bid);
  if public.player_market_reference_price('NO', 'good:flour', 999) <> 10 then raise exception 'two trades should still use the base price'; end if;
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'flour', '[]', 100, 10, null, null, 10);
  lid := (l ->> 'id')::uuid;
  perform pg_temp.as_user(bid);
  perform pg_temp.pmb(lid, gen_random_uuid(), 1);
  if (select count(*) from public.player_market_trades where subject = 'good:flour') <> 3 then raise exception 'trades not recorded'; end if;
  if public.player_market_reference_price('NO', 'good:flour', 999) <> 10 then raise exception 'three trades at 10 give 10'; end if;
  insert into public.player_market_trades (seller_id, buyer_id, kind, country_code, subject, quantity, unit_price, total, fee, created_at)
    select case g % 3 when 0 then sid when 1 then bid else pg_temp.id('other') end, case g % 3 when 0 then bid when 1 then pg_temp.id('other') else sid end,
           'goods', 'NO', 'good:flour', 1, 14, 14, 0, now() + (g || ' seconds')::interval from generate_series(1, 20) g;
  if public.player_market_reference_price('NO', 'good:flour', 999) <> 10 then raise exception 'a goods price follows the market price, not the last trades'; end if;
  perform pg_temp.as_user(sid);
  perform pg_temp.expect_error(format('select pg_temp.pmc(%L, %L, %L, %L, 5, 4.99, null, null, 10)', 'goods', 'NO', 'flour', '[]'), 'outside_band');
  perform pg_temp.pmc('goods', 'NO', 'flour', '[]', 5, 5, null, null, 10);
  perform pg_temp.pmc('goods', 'NO', 'flour', '[]', 5, 20, null, null, 10);
  perform pg_temp.expect_error(format('select pg_temp.pmc(%L, %L, %L, %L, 5, 20.01, null, null, 10)', 'goods', 'NO', 'flour', '[]'), 'outside_band');
  if public.player_market_reference_price('SE', 'good:flour', 5) <> 10.23 then raise exception 'other countries keep their own price'; end if;
  update public.player_market_base_prices set price = 8 where country_code = 'SE' and subject = 'good:flour';
  if public.player_market_reference_price('SE', 'good:flour', 5) <> 8 then raise exception 'server base price should win over declared'; end if;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); oid uuid := pg_temp.id('other'); l jsonb; lid uuid; r jsonb; req uuid := gen_random_uuid();
begin
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('equipmentOrVehicle', 'NO', 'eq.oven', '[{"kind":"equipment","id":5}]', 1, 2000, null, null, 2000);
  lid := (l ->> 'id')::uuid;
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 2)', lid, gen_random_uuid()), 'quantity_unavailable');
  r := pg_temp.pmb(lid, gen_random_uuid());
  if (r ->> 'fee')::numeric <> 60 or (r ->> 'total')::numeric <> 2000 then raise exception 'equipment fee wrong %', r; end if;

  update public.profiles set country_code = 'SE' where id = oid;
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'milk', '[]', 10, 3, null, null, 3);
  perform pg_temp.as_user(oid);
  r := pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid(), 1);
  if (r ->> 'transitDays')::int <> 3 then raise exception 'neighbouring region transit should be 3 days %', r; end if;
  update public.profiles set country_code = 'US' where id = oid;
  r := pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid(), 1);
  if (r ->> 'transitDays')::int <> 5 then raise exception 'far transit should be 5 days %', r; end if;
  r := pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid(), 1, true);
  if (r ->> 'transitDays')::int <> 4 then raise exception 'logistics should cut a day %', r; end if;
  update public.profiles set country_code = 'AE' where id = oid;
  r := pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid(), 1);
  if (r ->> 'transitDays')::int <> 4 then raise exception 'Europe to Middle East should be 4 days %', r; end if;

  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('plot', 'NO', null, '[{"kind":"plot","id":4}]', 1, 80000, null, null, 80000);
  perform pg_temp.as_user(oid);
  r := pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid());
  if (r ->> 'transitDays')::int <> 0 then raise exception 'buildings and plots do not ship'; end if;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); l jsonb; lid uuid; r jsonb;
begin
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'salt', '[]', 10, 2, null, null, 2);
  lid := (l ->> 'id')::uuid;
  update public.player_market_listings set expires_at = now() - interval '1 second' where id = lid;
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', lid, gen_random_uuid()), 'listing_expired');
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'salt', '[]', 10, 2, null, null, 2);
  lid := (l ->> 'id')::uuid;
  perform public.player_market_withdraw(lid);
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', lid, gen_random_uuid()), 'listing_expired');
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', gen_random_uuid(), gen_random_uuid()), 'not_found');
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('goods', 'NO', 'salt', '[]', 10, 2, null, null, 2);
  perform pg_temp.as_user(bid);
  update public.profiles set link_key = 'same' where id in (sid, bid);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', l ->> 'id', gen_random_uuid()), 'own_listing');
  update public.profiles set link_key = gen_random_uuid()::text where id in (sid, bid);
  insert into public.blocks (blocker_id, blocked_id) values (bid, sid);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L, 1)', l ->> 'id', gen_random_uuid()), 'not_found');
  delete from public.blocks;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); oid uuid := pg_temp.id('other'); l jsonb; lease jsonb; r jsonb;
begin
  perform pg_temp.as_user(bid);
  l := pg_temp.pmc('buildingForRent', 'NO', null, '[{"kind":"building","id":50}]', 1, 2000, 6, null, 2000);
  perform pg_temp.as_user(oid);
  lease := public.player_market_start_lease((l ->> 'id')::uuid, gen_random_uuid());
  perform pg_temp.as_user(bid);
  perform pg_temp.expect_error(format('select pg_temp.pmb(%L, %L)', l ->> 'id', gen_random_uuid()), 'listing_expired');
  l := pg_temp.pmc('buildingForSale', 'NO', null, '[{"kind":"building","id":50}]', 1, 300000, null, null, 300000);
  perform pg_temp.as_user(sid);
  r := pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid());
  if (select landlord_id from public.player_market_leases where id = (lease ->> 'id')::uuid) <> sid then raise exception 'the lease should follow the building to the buyer'; end if;
  if not exists (select 1 from public.settlements where recipient_id = oid and kind = 'pm_lease_transferred') then raise exception 'tenant not told'; end if;
  if (select fee from public.player_market_trades where id = (r ->> 'tradeID')::uuid) <> 9000 then raise exception 'building sale fee wrong'; end if;
end $$;
