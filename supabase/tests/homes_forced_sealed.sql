\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(cc text default 'NO', money numeric default 20000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, 'Placer ' || left(u::text, 8), true, cc, now() - interval '40 days', now());
  if money > 0 then perform pg_temp.fund(u, money); end if;
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['auction', 'bid', 'property']);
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

create function pg_temp.end_now(k text, l uuid) returns void language plpgsql as $$
begin
  if k = 'home' then update public.home_listings set ends_at = now() - interval '1 second' where id = l;
  else update public.player_market_listings set ends_at = now() - interval '1 second' where id = l;
  end if;
end $$;

create function pg_temp.status(k text, l uuid) returns text language sql as $$
  select case when k = 'home' then (select status from public.home_listings where id = l) else (select status from public.player_market_listings where id = l) end;
$$;

create function pg_temp.money() returns numeric language sql as $$
  select (select coalesce(sum(private.money_balance(id)), 0) from public.profiles where display_name like 'Placer %')
       + (select coalesce(sum(held), 0) from public.private_offers where kind in ('home', 'plot', 'building'))
       + (select coalesce(sum(price * 0.04), 0) from public.home_listings where status = 'sold')
       + (select coalesce(sum(fee), 0) from public.player_market_trades)
       + (select coalesce(sum(b.amount), 0) from private.sealed_bids b join private.sealed_lots l on l.id = b.lot_id where l.done_at is null)
       + (select coalesce(sum(amount), 0) from public.treasury_entries where kind in ('sale_forfeit', 'sealed_sale'));
$$;

create function pg_temp.free(p_skip int default 0, p_kind text default 'emptyPlot') returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.kind = p_kind and not p.starter
     and coalesce(to_jsonb(p) ->> 'role', '') not in ('home', 'public')
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.base_price, p.id offset p_skip limit 1;
$$;

create function pg_temp.holder(money numeric default 20000000000) returns uuid language plpgsql as $$
declare u uuid := pg_temp.mk('NO', 0);
begin
  update public.city_rules set value = 0 where key = 'sealedBids';
  perform pg_temp.as_user(u);
  perform pg_temp.fund(u, 20000000000);
  perform public.city_buy(gen_random_uuid(), pg_temp.free(0));
  update public.city_rules set value = 1 where key = 'sealedBids';
  perform private.money_post(private.money_wallet(u), money - private.money_balance(u), 'test_set', 'set:' || u::text);
  return u;
end $$;

create function pg_temp.note(u uuid) returns jsonb language sql as $$
  select meta from public.settlements where recipient_id = u and kind = 'repossession' order by created_at desc limit 1;
$$;

do $$
declare
  s uuid; a uuid; b uuid; c uuid; d uuid; l uuid; r jsonb; req uuid; total numeric; before_ numeric; p text; low bigint; item bigint := 500; k text; net numeric; got numeric;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(pg_temp.mk('NO', 0));
  perform public.city_browse('NO', 'oslo');

  foreach k in array array['home', 'plot', 'building'] loop
    item := item + 1;
    update private.sale_customs set method = 'auction' where country_code = 'NO';
    s := pg_temp.mk('US', 0); a := pg_temp.mk('NO'); total := pg_temp.money();
    insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (s, case k when 'plot' then 'plot' else 'building' end, item, 1, 6000000);
    perform pg_temp.as_user(s);
    req := gen_random_uuid();
    r := public.sale_repossess(k, item, 'NO', req, '{}'::jsonb, 'nordic.4', 'oslo', 'Home');
    l := (r ->> 'listingID')::uuid;
    if not (public.sale_repossess(k, item, 'NO', req, '{}'::jsonb, 'nordic.4', 'oslo', 'Home') ->> 'duplicate')::boolean then raise exception '% forced twice', k; end if;
    perform pg_temp.fails(format('select public.sale_choose(%L, %L, ''private'', %L)', k, l, a), 'forced_sale');
    if k = 'home' then perform pg_temp.fails(format('select public.home_withdraw(%L)', l), 'forced_sale');
    else perform pg_temp.fails(format('select public.player_market_withdraw(%L)', l), 'forced_sale'); end if;
    perform pg_temp.as_user(a);
    perform public.sale_bid(k, l, 4500000, gen_random_uuid());
    perform pg_temp.end_now(k, l);
    perform private.sales_tick();
    perform public.sale_pay(k, l);
    perform pg_temp.eq(private.money_balance(a), 15500000, k || ' forced price paid');
    net := 4500000 - round(4500000 * case k when 'home' then 0.04 else 0.03 end, 2);
    perform pg_temp.eq(private.money_balance(s), net, k || ' the rest goes to the former owner');
    if pg_temp.note(s) ->> 'outcome' <> 'sold' or (pg_temp.note(s) ->> 'itemID')::bigint <> item then raise exception '% sold note %', k, pg_temp.note(s); end if;
    perform pg_temp.eq(pg_temp.money(), total, k || ' money after forced sale');

    item := item + 1;
    s := pg_temp.mk('NO', 0);
    insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (s, case k when 'plot' then 'plot' else 'building' end, item, 1, 6000000);
    perform pg_temp.as_user(s);
    l := (public.sale_repossess(k, item, 'NO', gen_random_uuid(), '{}'::jsonb, 'nordic.4', 'oslo', 'Home') ->> 'listingID')::uuid;
    perform pg_temp.end_now(k, l);
    perform private.sales_tick();
    if pg_temp.status(k, l) <> 'withdrawn' or pg_temp.note(s) ->> 'outcome' <> 'unsold' then raise exception '% no bids %', k, pg_temp.note(s); end if;
    perform pg_temp.eq(private.money_balance(s), 0, k || ' nothing paid for no bids');
  end loop;

  a := pg_temp.holder(20000000000); b := pg_temp.holder(20000000000); c := pg_temp.holder(20000000000); d := pg_temp.holder(5);
  total := pg_temp.money();
  p := pg_temp.free(0);
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', p), 'sealed_bids');
  r := public.sealed_read('NO');
  select (x ->> 'minimum')::bigint into low from jsonb_array_elements(r) x where x ->> 'placeID' = p;
  if low is null or r::text like '%bidder%' then raise exception 'state land list %', r; end if;
  perform pg_temp.fails(format('select public.sealed_bid(%L, %s, gen_random_uuid())', p, low - 1), 'outside_band');
  perform pg_temp.fails(format('select public.sealed_bid(%L, %s, gen_random_uuid())', p, low * 4), 'outside_band');
  req := gen_random_uuid();
  perform public.sealed_bid(p, low, req);
  if not (public.sealed_bid(p, low, req) ->> 'duplicate')::boolean then raise exception 'sealed twice'; end if;
  perform pg_temp.fails(format('select public.sealed_bid(%L, %s, gen_random_uuid())', p, low * 2), 'already_bid');
  perform pg_temp.eq(private.money_balance(a), 20000000000 - low, 'sealed money held once');
  perform pg_temp.as_user(b);
  if (select x ->> 'myBid' from jsonb_array_elements(public.sealed_read('NO')) x where x ->> 'placeID' = p) is not null then raise exception 'a bid is not hidden'; end if;
  perform public.sealed_bid(p, low + 2000, gen_random_uuid());
  perform pg_temp.as_user(c);
  perform public.sealed_bid(p, low + 1000, gen_random_uuid());
  perform pg_temp.as_user(d);
  perform pg_temp.fails(format('select public.sealed_bid(%L, %s, gen_random_uuid())', p, low), 'insufficient_funds');
  update public.profiles set deleted_at = now() where id = b;
  update private.sealed_lots set closes_at = now() - interval '1 second' where place_id = p;
  perform private.sealed_tick();
  perform private.sealed_tick();
  if (select count(*) from public.push_outbox where title = 'Your sealed bid won') <> 1 or not exists (select 1 from public.push_outbox where title = 'Sealed bid not taken') then raise exception 'sealed result not told'; end if;
  if (select owner_id from public.city_holds where place_id = p) <> c then raise exception 'the highest valid bid did not win'; end if;
  perform pg_temp.eq(private.money_balance(a), 20000000000, 'sealed loser back');
  perform pg_temp.eq(private.money_balance(b), 20000000000, 'closed account back');
  perform pg_temp.eq(private.money_balance(c), 20000000000 - low - 1000, 'winner pays its own price');
  perform pg_temp.eq(pg_temp.money(), total, 'money after sealed bids');

  s := pg_temp.mk('NO', 0);
  perform pg_temp.fund(s, 20000000000);
  perform pg_temp.as_user(s);
  perform public.city_buy(gen_random_uuid(), pg_temp.free(1));
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', pg_temp.free(1)), 'sealed_bids');

  a := pg_temp.mk('NO'); perform pg_temp.fund(a, 20000000000);
  s := pg_temp.holder(0);
  select place_id into p from public.city_holds where owner_id = s;
  select base_price into low from public.city_places where id = p;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (s, 'plot', 900, 1, low);
  update public.city_holds set asset_kind = 'plot', item_id = 900, arrears = 1000, missed = 3, billed_until = now() - interval '1 second' where place_id = p;
  total := pg_temp.money();
  perform private.city_bill_one(p);
  select id into l from public.player_market_listings where seller_id = s and forced;
  if l is null or not exists (select 1 from public.city_holds where place_id = p and owner_id = s) then raise exception 'the tax office did not auction the place'; end if;
  select debt into got from public.player_market_listings where id = l;
  update private.sale_customs set method = 'auction' where country_code = 'NO';
  perform pg_temp.as_user(a);
  perform public.sale_bid('plot', l, round(low * 0.8, 2), gen_random_uuid());
  perform pg_temp.end_now('plot', l);
  perform private.sales_tick();
  perform public.sale_pay('plot', l);
  if (select owner_id from public.city_holds where place_id = p) <> a then raise exception 'the city place did not move'; end if;
  net := round(low * 0.75, 2) - round(round(low * 0.75, 2) * 0.03, 2);
  perform pg_temp.eq(private.money_balance(s), net - got, 'debt paid, rest to the former owner');
  perform pg_temp.eq(pg_temp.money() + got, total, 'money after the tax sale');
end $$;
