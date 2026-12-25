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

create function pg_temp.fund(u uuid, amount numeric) returns void language sql as $$
  select private.money_post(private.money_wallet(u), amount - private.money_balance(u), 'test_fund', gen_random_uuid()::text);
$$;

create function pg_temp.brief(k uuid, budget numeric) returns jsonb language sql as $$
  select public.agency_brief_post(k, 'own.1', 'Corner Cafe', 'newCustomers', 'offices', budget);
$$;

do $$
declare
  buyer uuid := pg_temp.mk('Ann Buyer'); a1 uuid := pg_temp.mk('Ben Agency'); a2 uuid := pg_temp.mk('Cat Agency'); poor uuid := pg_temp.mk('Dan Poor');
  r jsonb; k uuid := gen_random_uuid(); pick text; first jsonb; second jsonb; price numeric; wb numeric; wa numeric; share numeric;
begin
  update public.profiles set level = 40;
  perform pg_temp.fund(buyer, 2000000);
  perform pg_temp.fund(poor, 10);

  perform pg_temp.as_user(buyer);
  r := pg_temp.brief(gen_random_uuid(), 100000);
  if jsonb_array_length(r -> 'bids') <> 0 then raise exception 'bids from nobody %', r; end if;

  perform pg_temp.as_user(a1);
  perform public.agency_publish('[{"key":"own.3","name":"North Ads","quality":80}]');
  perform pg_temp.as_user(a2);
  perform public.agency_publish('[{"key":"own.4","name":"South Ads","quality":20},{"key":"bad","name":"x","quality":1}]');
  if (select count(*) from public.agencies) <> 2 then raise exception 'publish'; end if;
  r := pg_temp.brief(gen_random_uuid(), 100000);
  if jsonb_array_length(r -> 'bids') <> 1 or r -> 'bids' -> 0 ->> 'agency' <> 'North Ads' then raise exception 'own agency answered itself %', r; end if;

  perform pg_temp.as_user(buyer);
  r := pg_temp.brief(k, 100000);
  if jsonb_array_length(r -> 'bids') <> 2 or not (pg_temp.brief(k, 100000) ->> 'repeated')::boolean then raise exception 'brief %', r; end if;
  first := r -> 'bids' -> 0; second := r -> 'bids' -> 1;
  price := (first ->> 'price')::numeric;
  if price > 100000 or price < 40000 or (second ->> 'price')::numeric > 100000 then raise exception 'outside budget %', r; end if;
  perform pg_temp.fails('select pg_temp.brief(gen_random_uuid(), 0)', 'invalid_request');
  if exists (select 1 from jsonb_array_elements(pg_temp.brief(gen_random_uuid(), 9000000) -> 'bids') e where (e ->> 'price')::numeric > 500000) then raise exception 'over the cap'; end if;
  perform pg_temp.fails(format('select public.agency_rate(%L, 5)', first ->> 'id'), 'not_found');

  wb := private.money_balance(buyer);
  r := public.agency_accept((first ->> 'id')::uuid, gen_random_uuid());
  if (r ->> 'repeated')::boolean then raise exception 'accept %', r; end if;
  if not (public.agency_accept((first ->> 'id')::uuid, gen_random_uuid()) ->> 'repeated')::boolean then raise exception 'paid twice'; end if;
  perform pg_temp.eq(private.money_balance(buyer), wb - price, 'money held');
  perform pg_temp.fails(format('select public.agency_accept(%L, gen_random_uuid())', second ->> 'id'), 'listing_closed');
  if exists (select 1 from public.settlements where kind = 'agency_fee') then raise exception 'paid before time'; end if;

  select agency_id into a1 from public.agency_orders where id = (first ->> 'id')::uuid;
  wa := private.money_balance(a1);
  share := round(price * 0.85, 2);
  perform public.agency_rate((first ->> 'id')::uuid, 4);
  if not (public.agency_rate((first ->> 'id')::uuid, 1) ->> 'repeated')::boolean then raise exception 'rated twice'; end if;
  perform pg_temp.eq(private.money_balance(a1), wa + share, 'agency paid once');
  perform pg_temp.eq((select count(*) from public.settlements where kind = 'agency_fee')::numeric, 1, 'one fee');
  r := pg_temp.brief(gen_random_uuid(), 100000);
  if not exists (select 1 from jsonb_array_elements(r -> 'bids') e where (e ->> 'ratings')::int = 1 and (e ->> 'rating')::numeric = 4) then raise exception 'rating shown %', r; end if;

  update public.player_market_rules set value = price + 1000 where key = 'agency.pair_cap';
  select e ->> 'id' into pick from jsonb_array_elements(r -> 'bids') e
    where (select agency_id from public.agency_orders where id = (e ->> 'id')::uuid) = a1;
  perform pg_temp.fails(format('select public.agency_accept(%L, gen_random_uuid())', pick), 'pair_limit');
  update public.player_market_rules set value = 750000 where key = 'agency.pair_cap';
  update public.player_market_rules set value = price + 1000 where key = 'agency.week_cap';
  perform pg_temp.fails(format('select public.agency_accept(%L, gen_random_uuid())', pick), 'sales_limit');
  update public.player_market_rules set value = 1000000 where key = 'agency.week_cap';

  r := public.agency_accept(pick::uuid, gen_random_uuid());
  update public.agency_orders set accepted_at = now() - interval '2 days' where id = pick::uuid;
  perform private.agency_pay_due();
  perform private.agency_pay_due();
  perform pg_temp.eq((select count(*) from public.settlements where kind = 'agency_fee')::numeric, 2, 'paid after the wait');

  perform pg_temp.as_user(poor);
  r := pg_temp.brief(gen_random_uuid(), 100000);
  perform pg_temp.fails(format('select public.agency_accept(%L, gen_random_uuid())', r -> 'bids' -> 0 ->> 'id'), 'insufficient_funds');

  perform pg_temp.as_user(buyer);
  wb := private.money_balance(buyer);
  r := pg_temp.brief(gen_random_uuid(), 50000);
  first := r -> 'bids' -> 0;
  perform public.agency_accept((first ->> 'id')::uuid, gen_random_uuid());
  delete from public.profiles where id = (select agency_id from public.agency_orders where id = (first ->> 'id')::uuid);
  perform pg_temp.eq(private.money_balance(buyer), wb, 'money back when the agency is gone');
end $$;
