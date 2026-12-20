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
        lid uuid; r jsonb; off uuid; req uuid := gen_random_uuid(); sb numeric; bb numeric; fee numeric;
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
  if not exists (select 1 from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text and (e ->> 'ask')::numeric = 120000 and (e ->> 'share')::numeric = 1 and e #>> '{snapshot,trade}' = 'bakery') then
    raise exception 'listing not shown to a buyer: %', r;
  end if;
  perform pg_temp.as_user(s);
  if exists (select 1 from jsonb_array_elements(public.company_market() -> 'listings') e where e ->> 'id' = lid::text) then raise exception 'own listing shown in browse'; end if;
  if not exists (select 1 from jsonb_array_elements(public.company_market() -> 'mine') e where e ->> 'key' = 'seed1.C1') then raise exception 'mine missing'; end if;
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'own_listing');

  perform pg_temp.as_user(f);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'new_account');

  perform pg_temp.as_user(b);
  perform pg_temp.set_wallet(b, 50);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'insufficient_funds');
  perform pg_temp.set_wallet(b, 1000000);
  bb := private.money_balance(b);
  sb := private.money_balance(s);
  r := public.buy_company_listing(lid, req);
  off := (r ->> 'offerID')::uuid;
  fee := private.pm_fee(120000);
  if r ->> 'status' <> 'paid' or (r ->> 'repeated')::boolean then raise exception 'buy: %', r; end if;
  if bb - private.money_balance(b) <> 120000 then raise exception 'buyer must be debited the price once, was %', bb - private.money_balance(b); end if;
  if private.money_balance(s) <> sb then raise exception 'the seller must not be paid before the hand-over'; end if;
  if (select status from public.company_listings where id = lid) <> 'reserved' then raise exception 'listing not reserved'; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_release' and ref = off::text and amount = 0 and meta ->> 'listingKey' = 'seed1.C1') then
    raise exception 'seller was not told to hand over';
  end if;
  r := public.buy_company_listing(lid, req);
  if not (r ->> 'repeated')::boolean or (r ->> 'offerID')::uuid <> off or bb - private.money_balance(b) <> 120000 then raise exception 'the same request paid twice: %', r; end if;
  perform pg_temp.as_user(o);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 90000, 1, 1)$q$, 'handover_pending');
  if (select ask from public.company_listings where id = lid) <> 120000 then raise exception 'a reserved listing changed'; end if;
  update public.settlements set claimed_at = now() where recipient_id = s and kind = 'company_release' and ref = off::text;
  r := pg_temp.pub('seed1.C1', 100000, 90000, 1, 1);
  if r ->> 'status' <> 'reserved' or (select ask from public.company_listings where id = lid) <> 120000 then raise exception 'a reserved listing changed: %', r; end if;
  perform pg_temp.expect_error(format('select public.confirm_company_release(%L)', gen_random_uuid()), 'not_found');
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.confirm_company_release(%L)', off), 'not_found');
  perform pg_temp.expect_error(format('select public.fail_company_release(%L)', off), 'not_found');
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other');
        lid uuid; off uuid; r jsonb; sb numeric; bb numeric; fee numeric;
begin
  select id into lid from public.company_listings where owner_id = s and company_key = 'seed1.C1';
  select id into off from public.company_offers where listing_id = lid;
  fee := private.pm_fee(120000);
  perform pg_temp.as_user(s);
  sb := private.money_balance(s);
  r := public.confirm_company_release(off);
  if r ->> 'status' <> 'accepted' or (r ->> 'repeated')::boolean then raise exception 'confirm: %', r; end if;
  if private.money_balance(s) - sb <> 120000 - fee then raise exception 'seller must receive the price less the fee, got %', private.money_balance(s) - sb; end if;
  if (select status from public.company_listings where id = lid) <> 'sold' then raise exception 'listing not sold'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_purchase' and ref = off::text and meta #>> '{snapshot,trade}' = 'bakery' and (meta ->> 'price')::numeric = 120000) then
    raise exception 'buyer was not given the company';
  end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_sale' and ref = off::text) then raise exception 'seller sale not recorded'; end if;
  sb := private.money_balance(s);
  r := public.confirm_company_release(off);
  if not (r ->> 'repeated')::boolean or private.money_balance(s) <> sb then raise exception 'confirm paid twice: %', r; end if;
  perform pg_temp.expect_error(format('select public.fail_company_release(%L)', off), 'invalid_action');
  if (select count(*) from public.settlements where kind = 'company_purchase' and ref = off::text) <> 1 then raise exception 'two purchase records'; end if;
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C1', 100000, 100000, 1, 1)$q$, 'listing_closed');
  perform pg_temp.as_user(o);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');

  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  sb := private.money_balance(s);
  r := public.reverse_company_purchase(off);
  if r ->> 'status' <> 'reversed' then raise exception 'reverse: %', r; end if;
  if private.money_balance(b) - bb <> 120000 then raise exception 'buyer not refunded the price, got %', private.money_balance(b) - bb; end if;
  if sb - private.money_balance(s) <> 120000 - fee then raise exception 'seller must give back what it received, got %', sb - private.money_balance(s); end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_sale_reversed' and ref = off::text and meta #>> '{snapshot,trade}' = 'bakery') then
    raise exception 'seller was not told to take the company back';
  end if;
  r := public.reverse_company_purchase(off);
  if not (r ->> 'repeated')::boolean or private.money_balance(b) - bb <> 120000 then raise exception 'reversal refunded twice: %', r; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other');
        lid uuid; off uuid; r jsonb; sb numeric; bb numeric;
begin
  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C2', 50000, 50000, 1, 1) ->> 'id')::uuid;
  update public.company_listings set held_at = now() - interval '3 days' where id = lid;
  perform pg_temp.as_user(b);
  if exists (select 1 from jsonb_array_elements(public.company_market() -> 'listings') e where e ->> 'id' = lid::text) then raise exception 'a stale listing is shown'; end if;
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'stale_holding');
  perform pg_temp.as_user(s);
  perform pg_temp.pub('seed1.C2', 50000, 50000, 1, 1);
  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  off := (public.buy_company_listing(lid, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.as_user(s);
  sb := private.money_balance(s);
  perform pg_temp.expect_error(format('select public.buy_company_listing(%L, %L)', lid, gen_random_uuid()), 'listing_closed');
  r := public.fail_company_release(off);
  if r ->> 'status' <> 'refunded' then raise exception 'fail: %', r; end if;
  if private.money_balance(b) <> bb then raise exception 'buyer not made whole after a failed hand-over'; end if;
  if private.money_balance(s) <> sb then raise exception 'seller was charged for a failed hand-over'; end if;
  if (select status from public.company_listings where id = lid) <> 'withdrawn' then raise exception 'listing must close'; end if;
  r := public.fail_company_release(off);
  if not (r ->> 'repeated')::boolean or private.money_balance(b) <> bb then raise exception 'refunded twice'; end if;
  r := public.confirm_company_release(off);
  if r ->> 'status' <> 'refunded' or private.money_balance(s) <> sb then raise exception 'a refunded sale was paid out: %', r; end if;
  if exists (select 1 from public.settlements where kind = 'company_purchase' and ref = off::text) then raise exception 'a refunded sale was delivered'; end if;

  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C3', 50000, 50000, 1, 1) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  off := (public.buy_company_listing(lid, gen_random_uuid()) ->> 'offerID')::uuid;
  update public.company_offers set created_at = now() - interval '6 days' where id = off;
  perform pg_temp.as_user(o);
  perform public.company_market();
  if (select status from public.company_offers where id = off) <> 'refunded' or private.money_balance(b) <> bb then raise exception 'a held payment was not returned when the seller stayed silent'; end if;
  if exists (select 1 from public.settlements where recipient_id = s and kind = 'company_release' and ref = off::text and claimed_at is null) then raise exception 'a stale hand-over stayed open'; end if;
  perform pg_temp.as_user(s);
  r := public.confirm_company_release(off);
  if r ->> 'status' <> 'refunded' then raise exception 'a refunded payment could be confirmed: %', r; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; off uuid;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C4', 40000, 40000, 0.25, 0.25)$q$, 'not_held');
  lid := (pg_temp.pub('seed1.C4', 40000, 40000, 0.25, 0.5) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  off := (public.buy_company_listing(lid, gen_random_uuid()) ->> 'offerID')::uuid;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other');
        lid uuid; off uuid; r jsonb; sb numeric; fee numeric;
begin
  select id into lid from public.company_listings where owner_id = s and company_key = 'seed1.C4';
  select id into off from public.company_offers where listing_id = lid;
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub('seed1.C4', 40000, 40000, 0.25, 0.5)$q$, 'handover_pending');
  update public.settlements set claimed_at = now() where recipient_id = s and kind = 'company_release' and ref = off::text;
  sb := private.money_balance(s);
  fee := private.pm_fee(40000);
  r := public.confirm_company_release(off);
  if private.money_balance(s) - sb <> 40000 - fee then raise exception 'share proceeds wrong'; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_stake_sale' and (meta ->> 'share')::numeric = 0.25) then raise exception 'seller stake sale not settled'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_stake_purchase' and meta ->> 'offerID' = off::text and (meta ->> 'share')::numeric = 0.25) then raise exception 'buyer stake not settled'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.reverse_company_purchase(%L)', off), 'invalid_action');
  perform pg_temp.as_user(s);
  r := pg_temp.pub('seed1.C4', 40000, 40000, 0.2, 0.25);
  if r ->> 'status' <> 'open' then raise exception 'a share with more to sell cannot list again: %', r; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); lid uuid; r jsonb; off uuid; bb numeric;
begin
  perform pg_temp.as_user(s);
  lid := (pg_temp.pub('seed1.C5', 30000, 30000, 1, 1) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  r := public.run_once('buy-company-001', 'buy_company_listing', jsonb_build_object('listing', lid), 'device-buyer-01');
  off := (r ->> 'offerID')::uuid;
  if r ->> 'status' <> 'paid' or bb - private.money_balance(b) <> 30000 then raise exception 'buy through the dispatcher: %', r; end if;
  r := public.run_once('buy-company-001', 'buy_company_listing', jsonb_build_object('listing', lid), 'device-buyer-01');
  if (r ->> 'replayed')::boolean is not true or bb - private.money_balance(b) <> 30000 then raise exception 'a replayed buy paid twice: %', r; end if;
  perform pg_temp.as_user(s);
  r := public.run_once('confirm-company-01', 'confirm_company_release', jsonb_build_object('offer', off), 'device-seller-01');
  if r ->> 'status' <> 'accepted' then raise exception 'confirm through the dispatcher: %', r; end if;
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
