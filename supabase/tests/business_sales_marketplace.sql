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

create function pg_temp.mk_player(nm text, cc text default 'NO', age_days int default 40) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - make_interval(days => age_days), cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Sela Seller')), ('buyer', pg_temp.mk_player('Bram Buyer')), ('other', pg_temp.mk_player('Ola Other')),
  ('fresh', pg_temp.mk_player('Fay Fresh', 'NO', 1));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
select pg_temp.set_wallet(pg_temp.id('seller'), 1000000);
select pg_temp.set_wallet(pg_temp.id('buyer'), 1000000);
select pg_temp.set_wallet(pg_temp.id('other'), 1000000);
select pg_temp.set_wallet(pg_temp.id('fresh'), 1000000);

create function pg_temp.pub(p_key text, p_value numeric, p_ask numeric, p_share numeric, p_own numeric) returns jsonb language sql as $$
  select public.publish_company_listing(p_key, 'Sela Bakery', 'bakery', 'NO', 'NOK', p_value, p_ask, 14,
    '{"name":"Sela Bakery","trade":"bakery","city":"Oslo","country":"NO","size":1.2,"rev":300000,"profit":40000,"staff":4,"rep":55,"weeks":120}'::jsonb, p_share, p_own);
$$;


do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other'); f uuid := pg_temp.id('fresh');
        lid uuid; r jsonb; off uuid; req uuid := gen_random_uuid(); sb numeric; bb numeric; fee numeric; tax numeric; tb numeric;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 250000, 1, 1)$q$, 'outside_band');
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 100000, 1, 0.8)$q$, 'not_held');
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 100000, 0.5, 0.505)$q$, 'not_held');
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 100000, 0, 1)$q$, 'invalid_listing');
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000000000, 100000, 1, 1)$q$, 'invalid_listing');
  r := pg_temp.pub('seed1.C1', 100000, 120000, 1, 1);
  lid := (r ->> 'id')::uuid;
  if r ->> 'status' <> 'open' then raise exception 'publish: %', r; end if;
  perform pg_temp.as_user(b);
  r := public.company_market();
  if not exists (select 1 from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text and (e ->> 'ask')::numeric = 120000 and (e ->> 'share')::numeric = 1
                 and e #>> '{snapshot,trade}' = 'bakery' and (e ->> 'transferTaxRate')::numeric = 0.02 and (e ->> 'feeRate')::numeric = private.pm_num('fee.rate')) then
    raise exception 'listing not shown to a buyer the moment it was accepted: %', r;
  end if;
  perform pg_temp.as_user(s);
  if exists (select 1 from jsonb_array_elements(public.company_market() -> 'listings') e where e ->> 'id' = lid::text) then raise exception 'own listing shown in browse'; end if;
  if not exists (select 1 from jsonb_array_elements(public.company_market() -> 'mine') e where e ->> 'key' = 'seed1.C1' and e ->> 'status' = 'open') then raise exception 'mine missing'; end if;
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'own_listing');

  perform pg_temp.as_user(f);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'new_account');

  perform pg_temp.as_user(b);
  perform pg_temp.set_wallet(b, 120500);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'insufficient_funds');
  perform pg_temp.set_wallet(b, 1000000);
  update public.profiles set last_seen_at = now() - interval '30 days' where id = s;
  bb := private.money_balance(b);
  sb := private.money_balance(s);
  tb := coalesce((select balance from public.treasuries where country_code = 'NO'), 0);
  r := public.buy_company_listing(lid, req);
  off := (r ->> 'offerID')::uuid;
  fee := private.pm_fee(120000);
  tax := round(120000 * 0.02, 2);
  if r ->> 'status' <> 'accepted' or (r ->> 'repeated')::boolean then raise exception 'buy: %', r; end if;
  if (r ->> 'transferTax')::numeric <> tax or (r ->> 'fee')::numeric <> fee or r #>> '{snapshot,trade}' <> 'bakery' or r ->> 'name' <> 'Sela Bakery' then raise exception 'buy answer: %', r; end if;
  if bb - private.money_balance(b) <> 120000 + tax then raise exception 'buyer must pay the price and the transfer tax once, was %', bb - private.money_balance(b); end if;
  if private.money_balance(s) - sb <> 120000 - fee then raise exception 'a seller who is offline must still be paid the price less the fee at once, got %', private.money_balance(s) - sb; end if;
  if (select balance from public.treasuries where country_code = 'NO') - tb <> tax then raise exception 'transfer tax must reach the treasury of the seller country'; end if;
  if (select status from public.company_listings where id = lid) <> 'sold' then raise exception 'listing not sold at once'; end if;
  if (select status from public.company_offers where id = off) <> 'accepted' then raise exception 'offer not final'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_purchase' and ref = off::text and meta #>> '{snapshot,trade}' = 'bakery'
                 and (meta ->> 'price')::numeric = 120000 and (meta ->> 'transferTax')::numeric = tax) then raise exception 'buyer was not given the company'; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_sale' and ref = off::text and meta ->> 'listingKey' = 'seed1.C1'
                 and (meta ->> 'fee')::numeric = fee and (meta ->> 'received')::numeric = 120000 - fee and meta ->> 'buyer' = 'Bram Buyer') then raise exception 'seller sale not recorded'; end if;
  if exists (select 1 from public.settlements where kind = 'company_release') then raise exception 'a hand-over was asked of the seller'; end if;
  r := public.buy_company_listing(lid, req);
  if not (r ->> 'repeated')::boolean or (r ->> 'offerID')::uuid <> off or bb - private.money_balance(b) <> 120000 + tax or r #>> '{snapshot,trade}' <> 'bakery' then raise exception 'the same request paid twice: %', r; end if;
  perform pg_temp.as_user(o);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 100000, 1, 1)$q$, 'listing_closed');
  r := public.withdraw_company_listing('seed1.C1');
  if r ->> 'status' <> 'sold' or (select status from public.company_listings where id = lid) <> 'sold' then raise exception 'a sold listing was withdrawn: %', r; end if;
  if not exists (select 1 from jsonb_array_elements(public.company_market() -> 'mine') e where e ->> 'key' = 'seed1.C1' and e ->> 'status' = 'sold') then raise exception 'mine must tell a sale'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');
end $$;

do $$
begin
  if to_regprocedure('public.confirm_company_release(uuid)') is not null or to_regprocedure('public.fail_company_release(uuid)') is not null
     or to_regprocedure('public.reverse_company_purchase(uuid)') is not null then
    raise exception 'the hand-over functions must be gone';
  end if;
  if exists (select 1 from pg_constraint where conrelid = 'public.company_listings'::regclass and pg_get_constraintdef(oid) like '%4000%') then raise exception 'snapshot limit is still 4000'; end if;
  if exists (select 1 from private.gate_rules where rpc in ('confirm_company_release', 'fail_company_release')) then raise exception 'hand-over gates remain'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; r jsonb; sb numeric; bb numeric; fee numeric; tax numeric; tb numeric; off uuid;
begin
  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C2', 50000, 50000, 1, 1) ->> 'id')::uuid;
  update public.profiles set last_seen_at = now() - interval '10 days' where id = s;
  insert into public.country_policy (country_code, transfer_tax) values ('NO', 0.05) on conflict (country_code) do update set transfer_tax = 0.05;
  perform pg_temp.as_user(b);
  if not exists (select 1 from jsonb_array_elements(public.company_market() -> 'listings') e where e ->> 'id' = lid::text and (e ->> 'transferTaxRate')::numeric = 0.05) then
    raise exception 'an offline seller listing must show, with the country transfer tax';
  end if;
  bb := private.money_balance(b);
  sb := private.money_balance(s);
  tb := (select balance from public.treasuries where country_code = 'NO');
  fee := private.pm_fee(50000);
  tax := round(50000 * 0.05, 2);
  r := public.buy_company_listing(lid, gen_random_uuid());
  if bb - private.money_balance(b) <> 50000 + tax or private.money_balance(s) - sb <> 50000 - fee or (select balance from public.treasuries where country_code = 'NO') - tb <> tax then
    raise exception 'sale at the policy tax rate: %', r;
  end if;

  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C3', 30000, 30000, 1, 1) ->> 'id')::uuid;
  r := public.withdraw_company_listing('seed1.C3');
  if r ->> 'status' <> 'withdrawn' then raise exception 'withdraw: %', r; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');
  if exists (select 1 from jsonb_array_elements(public.company_market() -> 'listings') e where e ->> 'id' = lid::text) then raise exception 'a withdrawn listing is shown'; end if;
  perform pg_temp.as_user(s);
  r := pg_temp.pub('seed1.C3', 30000, 30000, 1, 1);
  if r ->> 'status' <> 'open' or (select status from public.company_listings where id = lid) <> 'open' then raise exception 'a withdrawn business must list again: %', r; end if;
  r := public.renew_company_listing('seed1.C3', 20);
  if r ->> 'status' <> 'open' or (select expires_at from public.company_listings where id = lid) < now() + interval '19 days' then raise exception 'renew: %', r; end if;
  perform pg_temp.expect_error($q$select public.renew_company_listing('seed1.C3', 99)$q$, 'invalid_listing');

  update public.company_listings set expires_at = now() - interval '1 minute' where id = lid;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');
  perform pg_temp.as_user(s);
  if not exists (select 1 from jsonb_array_elements(public.company_market() -> 'mine') e where e ->> 'key' = 'seed1.C3' and e ->> 'status' = 'withdrawn') then
    raise exception 'an expired listing must come back to its seller as withdrawn';
  end if;
  delete from public.country_policy where country_code = 'NO';
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; off uuid; r jsonb; sb numeric; fee numeric;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C4', 40000, 40000, 0.25, 0.25)$q$, 'not_held');
  lid := (pg_temp.pub('seed1.C4', 40000, 40000, 0.25, 0.5) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  sb := private.money_balance(s);
  fee := private.pm_fee(40000);
  r := public.buy_company_listing(lid, gen_random_uuid());
  off := (r ->> 'offerID')::uuid;
  if private.money_balance(s) - sb <> 40000 - fee then raise exception 'share proceeds wrong'; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_stake_sale' and (meta ->> 'share')::numeric = 0.25) then raise exception 'seller stake sale not settled'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_stake_purchase' and meta ->> 'offerID' = off::text and (meta ->> 'share')::numeric = 0.25) then raise exception 'buyer stake not settled'; end if;
  perform pg_temp.as_user(s);
  r := pg_temp.pub('seed1.C4', 40000, 40000, 0.2, 0.25);
  if r ->> 'status' <> 'open' then raise exception 'a share with more to sell cannot list again: %', r; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; r jsonb; bb numeric; tax numeric;
begin
  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C5', 30000, 30000, 1, 1) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  tax := round(30000 * private.transfer_tax_rate('NO'), 2);
  r := public.run_once('buy-company-001', 'buy_company_listing', jsonb_build_object('listing', lid), 'device-buyer-01');
  if r ->> 'status' <> 'accepted' or bb - private.money_balance(b) <> 30000 + tax then raise exception 'buy through the dispatcher: %', r; end if;
  r := public.run_once('buy-company-001', 'buy_company_listing', jsonb_build_object('listing', lid), 'device-buyer-01');
  if (r ->> 'replayed')::boolean is not true or bb - private.money_balance(b) <> 30000 + tax then raise exception 'a replayed buy paid twice: %', r; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; n int;
begin
  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C6', 20000, 20000, 1, 1) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  perform pg_temp.set_wallet(b, 100000);
  insert into public.player_market_rules (key, value, minimum, maximum) values ('company.rate_hour', 1, 1, 500) on conflict (key) do update set value = 1;
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'rate_limited');
  update public.player_market_rules set value = 20 where key = 'company.rate_hour';
end $$;

create table pg_temp.rls_seen (listings int, offers int);
grant all on pg_temp.rls_seen to authenticated;
select set_config('request.jwt.claim.sub', pg_temp.id('other')::text, true);
set local role authenticated;
insert into pg_temp.rls_seen select (select count(*) from public.company_listings), (select count(*) from public.company_offers);
reset role;
do $$
begin
  if exists (select 1 from pg_temp.rls_seen where listings <> 0 or offers <> 0) then raise exception 'a stranger reads listings or offers: %', (select row_to_json(x) from pg_temp.rls_seen x); end if;
end $$;
