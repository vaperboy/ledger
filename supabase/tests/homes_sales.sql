\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;


create function pg_temp.list(k bigint, c text default 'NO') returns uuid language sql as $$
  select (public.home_list(gen_random_uuid(), k, 'nordic.4', c, 'oslo', 'Home ' || k, 6000000, '{"buildingID":1}'::jsonb) ->> 'id')::uuid;
$$;

create function pg_temp.money() returns numeric language sql as $$
  select (select coalesce(sum(private.money_balance(id)), 0) from public.profiles where display_name like '%Sale')
       + (select coalesce(sum(held), 0) from public.private_offers where kind = 'home')
       + (select coalesce(sum(price * 0.04), 0) from public.home_listings where status = 'sold')
       + (select coalesce(sum(amount), 0) from public.treasury_entries where kind = 'sale_forfeit');
$$;

create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;

create function pg_temp.balance(u uuid, want numeric, what text) returns void language plpgsql as $$
begin
  if private.money_balance(u) <> want then raise exception '%: % instead of %', what, private.money_balance(u), want; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Sale'); ben uuid := pg_temp.mk('Ben Sale'); cat uuid := pg_temp.mk('Cat Sale'); dan uuid := pg_temp.mk('Dan Sale'); eve uuid := pg_temp.mk('Eve Sale'); fred uuid := pg_temp.mk('Fred Sale'); gil uuid := pg_temp.mk('Gil Sale');
  r jsonb; l1 uuid; l2 uuid; l3 uuid; l4 uuid; l5 uuid; l6 uuid; l7 uuid; o uuid; k uuid; total numeric; m numeric; t timestamptz; n int;
begin
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) select ann, 'building', g, 1, 6000000 from generate_series(1, 9) g;
  perform pg_temp.fund(ben, 20000000); perform pg_temp.fund(cat, 20000000); perform pg_temp.fund(dan, 20000000); perform pg_temp.fund(eve, 100); perform pg_temp.fund(fred, 20000000); perform pg_temp.fund(gil, 20000000);
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(cat::text, '-', '') || replace(cat::text, '-', ''), cat, 'production', '{bid}');
  total := pg_temp.money();

  perform pg_temp.as_user(ann);
  l1 := pg_temp.list(1);
  perform pg_temp.fails(format('select public.sale_offer(''home'', %L, 6000000, %L)', l1, gen_random_uuid()), 'own_listing');
  perform pg_temp.fails(format('select public.sale_choose(''home'', %L, ''auction'')', l1), 'not_the_custom');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.sale_offer(''home'', %L, 1, %L)', l1, gen_random_uuid()), 'outside_band');
  perform pg_temp.fails(format('select public.sale_offer(''home'', %L, 9000000, %L)', l1, gen_random_uuid()), 'outside_band');
  perform pg_temp.fails(format('select public.sale_choose(''home'', %L, ''round'')', l1), 'not_found');
  perform pg_temp.as_user(eve);
  perform pg_temp.fails(format('select public.sale_offer(''home'', %L, 5500000, %L)', l1, gen_random_uuid()), 'insufficient_funds');

  perform pg_temp.as_user(ben);
  k := gen_random_uuid();
  r := public.sale_offer('home', l1, 5500000, k);
  r := public.sale_offer('home', l1, 5500000, k);
  if not (r ->> 'duplicate')::boolean then raise exception 'offer twice %', r; end if;
  perform pg_temp.balance(ben, 14500000, 'offer held once');
  o := (r -> 'mine' ->> 'id')::uuid;
  if jsonb_array_length(public.read_private_offers()) <> 0 then raise exception 'home offer in company offers'; end if;
  perform pg_temp.fails(format('select public.answer_private_offer(%L, ''withdraw'')', o), 'not_found');
  perform pg_temp.fails(format('select public.sale_answer(%L, ''accept'')', o), 'not_found');
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.sale_answer(%L, ''withdraw'')', o), 'not_found');
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.sale_answer(%L, ''counter'', 8000000)', o), 'outside_band');
  r := public.sale_answer(o, 'counter', 5900000);
  if r -> 'offers' -> 0 ->> 'status' <> 'countered' then raise exception 'counter %', r; end if;
  perform pg_temp.as_user(ben);
  r := public.sale_answer(o, 'accept_counter');
  r := public.sale_answer(o, 'accept_counter');
  if r ->> 'status' <> 'sold' or not (r ->> 'repeated')::boolean then raise exception 'counter taken %', r; end if;
  perform pg_temp.balance(ben, 14100000, 'paid the counter');
  perform pg_temp.balance(ann, 5664000, 'seller got price less fee');
  perform pg_temp.eq(pg_temp.money(), total, 'money after offers');

  perform pg_temp.as_user(ann);
  l2 := pg_temp.list(2);
  perform pg_temp.as_user(cat);
  r := public.sale_offer('home', l2, 6000000, gen_random_uuid());
  if r ->> 'method' <> 'offers' then raise exception 'one buyer started a round %', r; end if;
  update public.private_offers set created_at = now() - interval '1 minute' where buyer_id = cat and status = 'open';
  perform pg_temp.as_user(dan);
  r := public.sale_offer('home', l2, 6000000, gen_random_uuid());
  if r ->> 'method' <> 'round' or (r ->> 'leading')::boolean or (r ->> 'bid')::numeric <> 6000000 then raise exception 'two at the same price %', r; end if;
  perform pg_temp.balance(dan, 20000000, 'second offer back');
  perform pg_temp.balance(cat, 14000000, 'first stays held');
  perform pg_temp.fails(format('select public.sale_offer(''home'', %L, 6000000, %L)', l2, gen_random_uuid()), 'bidding');
  perform pg_temp.fails(format('select public.home_buy(%L, %L)', l2, gen_random_uuid()), 'bidding');
  perform pg_temp.fails(format('select public.sale_bid(''home'', %L, 6000000, %L)', l2, gen_random_uuid()), 'bid_too_low');
  k := gen_random_uuid();
  r := public.sale_bid('home', l2, 6600000, k);
  if not (r ->> 'leading')::boolean or (r ->> 'myMax')::numeric <> 6600000 or (r ->> 'bid')::numeric >= 6600000 then raise exception 'highest bid %', r; end if;
  r := public.sale_bid('home', l2, 6600000, k);
  if not (r ->> 'duplicate')::boolean then raise exception 'bid twice'; end if;
  perform pg_temp.balance(dan, 13400000, 'maximum held once');
  perform pg_temp.balance(cat, 20000000, 'outbid gets everything back');
  if not exists (select 1 from public.push_outbox where user_id = cat and category = 'bid' and title = 'You were outbid' and page = 'marketplace') then raise exception 'no push'; end if;
  perform pg_temp.as_user(cat);
  r := public.sale_bid('home', l2, 6500000, gen_random_uuid());
  if not (r ->> 'outbid')::boolean or (r ->> 'leading')::boolean or (r ->> 'myMax') is not null or (r ->> 'bid')::numeric <> 6600000 then raise exception 'automatic bid %', r; end if;
  perform pg_temp.balance(cat, 20000000, 'a beaten bid holds nothing');
  perform pg_temp.as_user(ann);
  r := public.sale_state('home', l2);
  if (r ->> 'myMax') is not null or jsonb_array_length(r -> 'offers') <> 0 or r::text like '%Dan Sale%' then raise exception 'seller sees bidder %', r; end if;
  perform pg_temp.fails(format('select public.home_withdraw(%L)', l2), 'binding');
  perform pg_temp.fails(format('select public.sale_seller(''home'', %L, ''refuse'')', l2), 'binding');
  update public.home_listings set ends_at = now() + interval '1 minute' where id = l2;
  perform pg_temp.as_user(cat);
  r := public.sale_bid('home', l2, 7000000, gen_random_uuid());
  select ends_at into t from public.home_listings where id = l2;
  if t < now() + interval '59 minutes' then raise exception 'late bid did not extend %', t; end if;
  perform pg_temp.eq(pg_temp.money(), total, 'money while bidding');
  update public.home_listings set ends_at = now() - interval '1 second' where id = l2;
  perform pg_temp.fails(format('select public.sale_bid(''home'', %L, 7200000, %L)', l2, gen_random_uuid()), 'closed');
  select private.sales_tick() into n;
  if (select status from public.home_listings where id = l2) <> 'sold' or (select buyer_id from public.home_listings where id = l2) <> cat then raise exception 'round not settled'; end if;
  select price into m from public.home_listings where id = l2;
  perform pg_temp.balance(cat, 20000000 - m, 'winner pays the bid, not the maximum');
  perform pg_temp.balance(dan, 20000000, 'loser whole');
  perform pg_temp.eq(pg_temp.money(), total, 'money after the round');
  perform private.sales_tick();
  perform pg_temp.eq(pg_temp.money(), total, 'money after a second tick');

  perform pg_temp.as_user(ann);
  l3 := pg_temp.list(3);
  perform public.sale_choose('home', l3, 'round', null, 7000000);
  perform pg_temp.as_user(dan);
  r := public.sale_bid('home', l3, 6000000, gen_random_uuid());
  if (r ->> 'reserve') is not null then raise exception 'reserve shown %', r; end if;
  update public.home_listings set ends_at = now() - interval '1 second' where id = l3;
  perform pg_temp.as_user(ann);
  r := public.sale_seller('home', l3, 'refuse');
  if r ->> 'status' <> 'open' or r ->> 'method' <> 'offers' then raise exception 'refused %', r; end if;
  perform pg_temp.balance(dan, 20000000, 'refused bid back');

  perform public.sale_choose('home', l3, 'private', dan);
  perform pg_temp.as_user(ben);
  if exists (select 1 from jsonb_array_elements(public.home_browse('NO')) x where x ->> 'id' = l3::text) then raise exception 'private shown'; end if;
  perform pg_temp.fails(format('select public.home_buy(%L, %L)', l3, gen_random_uuid()), 'not_found');
  perform pg_temp.fails(format('select public.sale_offer(''home'', %L, 6000000, %L)', l3, gen_random_uuid()), 'not_found');
  perform pg_temp.as_user(dan);
  if not exists (select 1 from jsonb_array_elements(public.home_browse('NO')) x where x ->> 'id' = l3::text) then raise exception 'private hidden from the named buyer'; end if;
  perform public.sale_offer('home', l3, 5500000, gen_random_uuid());
  perform pg_temp.as_user(ann);
  perform public.home_withdraw(l3);
  perform pg_temp.balance(dan, 20000000, 'withdrawn listing refunds');
  perform pg_temp.eq(pg_temp.money(), total, 'money after private sale');

  update private.sale_customs set method = 'auction' where country_code = 'NO';
  l4 := pg_temp.list(4);
  perform public.sale_choose('home', l4, 'auction', null, 5500000);
  perform pg_temp.as_user(dan);
  r := public.sale_bid('home', l4, 6200000, gen_random_uuid());
  if (r ->> 'bid')::numeric <> 6000000 then raise exception 'auction start %', r; end if;
  perform pg_temp.balance(dan, 19380000, 'ten percent of the highest bid held');
  update public.home_listings set ends_at = now() - interval '1 second' where id = l4;
  r := public.sale_state('home', l4);
  if r ->> 'status' <> 'agreed' or (r ->> 'restToPay')::numeric <> 5400000 then raise exception 'won %', r; end if;
  perform pg_temp.balance(dan, 19400000, 'ten percent of the price held');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.sale_pay(''home'', %L)', l4), 'not_found');
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select pg_temp.list(%s)', 4), 'already_listed');
  perform public.home_withdraw(l4);
  if (select status from public.home_listings where id = l4) <> 'agreed' then raise exception 'withdrew a won auction'; end if;
  perform pg_temp.as_user(dan);
  r := public.sale_pay('home', l4);
  r := public.sale_pay('home', l4);
  if r ->> 'status' <> 'sold' then raise exception 'paid %', r; end if;
  perform pg_temp.balance(dan, 14000000, 'paid in full once');
  perform pg_temp.eq(pg_temp.money(), total, 'money after the auction');

  perform pg_temp.as_user(ann);
  l5 := pg_temp.list(5);
  perform public.sale_choose('home', l5, 'auction');
  perform pg_temp.as_user(fred);
  perform public.sale_bid('home', l5, 6000000, gen_random_uuid());
  update public.home_listings set ends_at = now() - interval '1 second' where id = l5;
  perform private.sales_tick();
  update public.home_listings set due_at = now() - interval '1 second' where id = l5;
  perform private.sales_tick();
  perform private.sales_tick();
  if (select status from public.home_listings where id = l5) <> 'withdrawn' or not exists (select 1 from public.player_holdings where owner_id = ann and item_id = 5) then raise exception 'forfeit'; end if;
  perform pg_temp.balance(fred, 19400000, 'down payment lost');
  perform pg_temp.fails(format('select public.sale_pay(''home'', %L)', l5), 'not_found');
  perform pg_temp.eq(pg_temp.money(), total, 'money after the forfeit');

  perform pg_temp.as_user(ann);
  l6 := pg_temp.list(6);
  perform pg_temp.as_user(eve);
  perform pg_temp.fund(eve, 7000000);
  total := pg_temp.money();
  perform public.sale_offer('home', l6, 6000000, gen_random_uuid());
  perform pg_temp.as_user(ann);
  insert into public.blocks (blocker_id, blocked_id) values (ann, eve);
  perform pg_temp.balance(eve, 7000000, 'block returns the offer');
  l7 := pg_temp.list(7);
  perform pg_temp.as_user(gil);
  perform public.sale_offer('home', l7, 6000000, gen_random_uuid());
  update public.private_offers set expires_at = now() - interval '1 second' where buyer_id = gil and status = 'open';
  m := private.money_balance(gil);
  perform private.offer_expire();
  perform pg_temp.balance(gil, m + 6000000, 'expired offer back');
  perform public.sale_offer('home', l7, 6000000, gen_random_uuid());
  delete from public.home_listings where id = l7;
  perform pg_temp.balance(gil, m + 6000000, 'deleted listing refunds');
  perform pg_temp.eq(pg_temp.money(), total, 'money at the end');

  if has_function_privilege('authenticated', 'private.sales_tick()', 'execute') or has_function_privilege('anon', 'public.sale_bid(text, uuid, numeric, uuid)', 'execute') then
    raise exception 'open functions';
  end if;
end $$;
