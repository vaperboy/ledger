-- Auctions between players: listing holds the piece, bids are checked against cash, outbid players owe nothing, buy-now,
-- reserve, the close job pays once, cancel rules, self and linked bids refused, signed-out callers refused, repeated
-- requests change nothing, and the world collectors fill a thin market without bidding above market value.

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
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
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text, lvl int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, level, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, lvl, now());
  return u;
end $$;

create temp table ao_cast (k text primary key, id uuid);
insert into ao_cast values ('s', pg_temp.mk_player('Sella Nord', 'NO', 10)), ('b1', pg_temp.mk_player('Bram Wells', 'UK', 12)),
                           ('b2', pg_temp.mk_player('Bea Stone', 'US', 9)), ('alt', pg_temp.mk_player('Sella Two', 'NO', 9)),
                           ('new', pg_temp.mk_player('Newcomer', 'NO', 3));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from ao_cast where k = $1 $$;
\ir fixtures/market.sql
\ir fixtures/fund.sql
select pg_temp.fund_all();
create function pg_temp.rq() returns text language sql as $$ select gen_random_uuid()::text $$;
create function pg_temp.has(k text, d text, s int) returns boolean language sql as $$
  select exists (select 1 from public.store_cabinet where user_id = pg_temp.id(k) and def_id = d and serial = s);
$$;
create function pg_temp.paid(k text, knd text) returns table (n int, total numeric, cur text) language sql as $$
  select count(*)::int, coalesce(sum(amount), 0), max(currency) from public.settlements where recipient_id = pg_temp.id(k) and kind = knd;
$$;
-- No world collectors in the first part: the fill only runs when asked to below.
insert into private.auction_ticks (key, at) values ('fill', now() + interval '1 day');

do $$
declare s uuid := pg_temp.id('s');
begin
  update public.profiles set link_key = (select link_key from public.profiles where id = s) where id = pg_temp.id('alt');
  perform private.cabinet_add(s, 'abacus', 7, 'found', 'box');
  perform private.cabinet_add(s, 'abacus', 8, 'found', 'box');
  perform private.cabinet_add(s, 'abacus', 9, 'acquired', 'gift');
  perform private.cabinet_add(s, 'strongbox', 2, 'found', 'pass');
  perform private.cabinet_add(s, 'seal', 3, 'found', 'box');
  perform private.cabinet_add(s, 'scales', 5, 'bought', 'shelf');
  perform private.cabinet_add(s, 'rope', 4, 'found', 'import_late');
  perform private.cabinet_add(pg_temp.id('new'), 'rope', 1, 'found', 'box');
end $$;

-- Only signed-in players reach the calls.
do $$
declare fn text;
begin
  foreach fn in array array['public.auctions_snapshot()', 'public.list_auction(text, int, bigint, bigint, bigint, int, text)',
                            'public.place_bid(uuid, bigint, bigint, text)', 'public.buy_now(uuid, bigint, text)', 'public.cancel_auction(uuid, text)'] loop
    if has_function_privilege('anon', fn, 'execute') then raise exception 'anon may call %', fn; end if;
    if not has_function_privilege('authenticated', fn, 'execute') then raise exception 'a player may not call %', fn; end if;
  end loop;
  perform pg_temp.as_user(null);
  perform pg_temp.expect_error('select public.auctions_snapshot()', 'not_signed_in');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 1000, null, null, 6, ''' || pg_temp.rq() || ''')', 'not_signed_in');
end $$;

-- Listing rules, the piece held while on sale, and a repeated request.
create temp table ao_ids (k text primary key, id uuid);
do $$
declare s uuid := pg_temp.id('s'); r jsonb; r2 jsonb; req text := pg_temp.rq(); aid uuid;
begin
  perform pg_temp.as_user(pg_temp.id('new'));
  perform pg_temp.expect_error('select public.list_auction(''rope'', 1, 1000, null, null, 6, ''' || pg_temp.rq() || ''')', 'auction_level');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 99, 1000, null, null, 6, ''' || pg_temp.rq() || ''')', 'not_yours');
  perform pg_temp.expect_error('select public.list_auction(''scales'', 5, 1000, null, null, 6, ''' || pg_temp.rq() || ''')', 'auction_bound');
  perform pg_temp.expect_error('select public.list_auction(''rope'', 4, 1000, null, null, 6, ''' || pg_temp.rq() || ''')', 'auction_bound');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 6001, null, null, 6, ''' || pg_temp.rq() || ''')', 'auction_value');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 1000, 900, null, 6, ''' || pg_temp.rq() || ''')', 'invalid_reserve');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 1000, null, 1000, 6, ''' || pg_temp.rq() || ''')', 'invalid_listing');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 1000, null, null, 5, ''' || pg_temp.rq() || ''')', 'invalid_listing');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 0, null, null, 6, ''' || pg_temp.rq() || ''')', 'start_price_too_low');
  r := public.list_auction('abacus', 7, 1500, null, null, 6, req);
  aid := (r ->> 'auctionID')::uuid;
  if pg_temp.has('s', 'abacus', 7) then raise exception 'the listed piece is still in the cabinet'; end if;
  if r -> 'state' -> 'cabinet' -> 'items' @> '[{"defID":"abacus","serial":7}]' then raise exception 'the store state still shows it'; end if;
  if not exists (select 1 from jsonb_array_elements(r -> 'auctions') e where e ->> 'id' = aid::text and e ->> 'seller' = s::text) then raise exception 'not in the list: %', r; end if;
  r2 := public.list_auction('abacus', 7, 1500, null, null, 6, req);
  if r2 ->> 'auctionID' <> aid::text or (select count(*) from public.auctions where seller_id = s) <> 1 then raise exception 'a repeated listing listed twice'; end if;
  insert into ao_ids values ('a1', aid);
end $$;

-- Bids: self and linked refused, minimum, market cap, cash check, outbid owes nothing, already leading, repeated bid.
do $$
declare a1 uuid := (select id from ao_ids where k = 'a1'); b1 uuid := pg_temp.id('b1'); b2 uuid := pg_temp.id('b2'); r jsonb; req text := pg_temp.rq(); c record;
begin
  perform pg_temp.as_user(pg_temp.id('s'));
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 1500, 100000, ''' || pg_temp.rq() || ''')', 'seller_cannot_bid');
  perform pg_temp.as_user(pg_temp.id('alt'));
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 1500, 100000, ''' || pg_temp.rq() || ''')', 'linked_account');
  perform pg_temp.as_user(b1);
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 1499, 100000, ''' || pg_temp.rq() || ''')', 'auction_low');
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 6001, 100000, ''' || pg_temp.rq() || ''')', 'auction_value');
  perform pg_temp.set_wallet(b1, 10);
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 1500, 1000, ''' || pg_temp.rq() || ''')', 'auction_cash');
  perform pg_temp.set_wallet(b1, 1000000000);
  r := public.place_bid(a1, 1500, 10000, req);
  if (select count(*) from public.auction_bids where auction_id = a1) <> 1 then raise exception 'bid not placed'; end if;
  r := public.place_bid(a1, 1500, 10000, req);
  if (select count(*) from public.auction_bids where auction_id = a1) <> 1 then raise exception 'a repeated bid bid twice'; end if;
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 1700, 10000, ''' || pg_temp.rq() || ''')', 'already_leading');
  perform pg_temp.as_user(b2);
  perform pg_temp.expect_error('select public.place_bid(''' || a1 || ''', 1500, 100000, ''' || pg_temp.rq() || ''')', 'auction_low');
  r := public.place_bid(a1, 1600, 100000, pg_temp.rq());
  -- The reserve stays hidden from bidders and the viewer is named.
  if r ->> 'me' <> b2::text or (r -> 'names' ->> b1::text) <> 'Bram Wells' then raise exception 'snapshot misses me or names: %', r; end if;
  -- Outbid: nothing was ever taken, and the promise is free again.
  select * into c from private.auction_committed(b1, null);
  if c.total <> 0 or c.n <> 0 then raise exception 'outbid bidder still has cash promised: %', c; end if;
  if exists (select 1 from public.settlements where recipient_id in (b1, b2) and kind like 'auction%') then raise exception 'money moved before the end'; end if;
  if not exists (select 1 from public.push_outbox where user_id = b1) and exists (select 1 from public.device_tokens where user_id = b1) then raise exception 'no outbid push'; end if;
end $$;

-- The close job pays the seller once and gives the piece to the winner; a second run changes nothing.
do $$
declare a1 uuid := (select id from ao_ids where k = 'a1'); r jsonb; p record;
begin
  update public.auctions set ends_at = now() - interval '1 second' where id = a1;
  perform private.settle_due_auctions();
  perform private.settle_due_auctions();
  if (select status::text from public.auctions where id = a1) <> 'sold' then raise exception 'did not sell'; end if;
  if not pg_temp.has('b2', 'abacus', 7) or (select origin from public.store_cabinet where user_id = pg_temp.id('b2') and def_id = 'abacus' and serial = 7) <> 'acquired' then
    raise exception 'winner did not get the piece';
  end if;
  select * into p from pg_temp.paid('s', 'auction_sale');
  if p.n <> 1 or p.total <> 1440 or p.cur <> 'NOK' then raise exception 'seller not paid once less the fee: %', p; end if;
  select * into p from pg_temp.paid('b2', 'auction_win');
  if p.n <> 1 or p.total <> round(-1600 / 10.7, 2) or p.cur <> 'USD' then raise exception 'winner not charged once in dollars: %', p; end if;
  if exists (select 1 from public.settlements where recipient_id = pg_temp.id('b1') and kind like 'auction%') then raise exception 'outbid player was charged'; end if;
  perform pg_temp.as_user(pg_temp.id('s'));
  r := public.auctions_snapshot();
  if jsonb_array_length(r -> 'settled') <> 1 or r -> 'settled' -> 0 ->> 'role' <> 'seller' or (r -> 'settled' -> 0 ->> 'fee')::int <> 160 then raise exception 'seller result: %', r -> 'settled'; end if;
  r := public.auctions_snapshot();
  if jsonb_array_length(r -> 'settled') <> 0 then raise exception 'a result shown twice'; end if;
  if not exists (select 1 from jsonb_array_elements(r -> 'auctions') e where e ->> 'id' = a1::text and e ->> 'status' = 'sold') then raise exception 'ended auction not in the list'; end if;
  if not exists (select 1 from public.player_activity where player_id = pg_temp.id('s') and kind = 'auctionSold' and label = 'Boxwood abacus') then raise exception 'sale not in the news'; end if;
end $$;

-- Reserve not met: nobody pays and the piece comes back as it was.
do $$
declare s uuid := pg_temp.id('s'); aid uuid; r jsonb;
begin
  perform pg_temp.as_user(s);
  aid := (public.list_auction('strongbox', 2, 20000, 30000, null, 1, pg_temp.rq()) ->> 'auctionID')::uuid;
  perform pg_temp.as_user(pg_temp.id('b1'));
  r := public.place_bid(aid, 20000, 50000, pg_temp.rq());
  if not exists (select 1 from jsonb_array_elements(r -> 'auctions') e where e ->> 'id' = aid::text and e -> 'reserve' = 'null'::jsonb
                                                                        and (e ->> 'hasReserve')::boolean and not (e ->> 'reserveMet')::boolean) then
    raise exception 'reserve shown wrong to a bidder: %', r -> 'auctions';
  end if;
  update public.auctions set ends_at = now() - interval '1 second' where id = aid;
  perform private.settle_due_auctions();
  if (select status::text from public.auctions where id = aid) <> 'unsold' then raise exception 'sold below the reserve'; end if;
  if (select origin || '/' || source from public.store_cabinet where user_id = s and def_id = 'strongbox' and serial = 2) <> 'found/pass' then raise exception 'piece not back as it was'; end if;
  if exists (select 1 from public.settlements where ref like aid::text || '%') then raise exception 'money moved on an unsold auction'; end if;
  if not exists (select 1 from public.auction_notices where auction_id = aid and role = 'bidder' and user_id = pg_temp.id('b1')) then raise exception 'bidder not told'; end if;
end $$;

-- Buy-now ends the auction at once at the seller's price; the earlier bidder owes nothing.
do $$
declare s uuid := pg_temp.id('s'); aid uuid; r jsonb; p record;
begin
  perform pg_temp.as_user(s);
  aid := (public.list_auction('seal', 3, 60000, null, 200000, 24, pg_temp.rq()) ->> 'auctionID')::uuid;
  perform pg_temp.as_user(pg_temp.id('b1'));
  perform public.place_bid(aid, 60000, 1000000, pg_temp.rq());
  perform pg_temp.as_user(pg_temp.id('b2'));
  perform pg_temp.set_wallet(pg_temp.id('b2'), 10);
  perform pg_temp.expect_error('select public.buy_now(''' || aid || ''', 100000, ''' || pg_temp.rq() || ''')', 'auction_cash');
  perform pg_temp.set_wallet(pg_temp.id('b2'), 1000000000);
  r := public.buy_now(aid, 1000000, pg_temp.rq());
  if (select status::text || ':' || sold_for || ':' || winner_id from public.auctions where id = aid) <> 'sold:200000:' || pg_temp.id('b2') then raise exception 'buy-now did not end it'; end if;
  if not pg_temp.has('b2', 'seal', 3) then raise exception 'buyer has no piece'; end if;
  select * into p from pg_temp.paid('s', 'auction_sale');
  if p.n <> 2 or p.total <> 1440 + 180000 then raise exception 'seller not paid for the buy-now: %', p; end if;
  if exists (select 1 from public.settlements where recipient_id = pg_temp.id('b1') and kind like 'auction%') then raise exception 'outbid player charged'; end if;
  perform pg_temp.as_user(pg_temp.id('b1'));
  perform pg_temp.expect_error('select public.buy_now(''' || aid || ''', 1000000, ''' || pg_temp.rq() || ''')', 'not_live');
end $$;

-- Cancel: only the seller, only without bids; the piece comes back once. A bid near the end adds fifteen seconds.
do $$
declare s uuid := pg_temp.id('s'); a8 uuid; a9 uuid; req text := pg_temp.rq(); e0 timestamptz;
begin
  perform pg_temp.as_user(s);
  a8 := (public.list_auction('abacus', 8, 1000, null, null, 1, pg_temp.rq()) ->> 'auctionID')::uuid;
  a9 := (public.list_auction('abacus', 9, 1000, null, null, 1, pg_temp.rq()) ->> 'auctionID')::uuid;
  perform pg_temp.as_user(pg_temp.id('b1'));
  perform pg_temp.expect_error('select public.buy_now(''' || a8 || ''', 100000, ''' || pg_temp.rq() || ''')', 'auction_no_buy_now');
  update public.auctions set ends_at = now() + interval '60 seconds' where id = a8 returning ends_at into e0;
  perform public.place_bid(a8, 1000, 100000, pg_temp.rq());
  if (select ends_at - e0 from public.auctions where id = a8) <> interval '15 seconds' or (select extensions from public.auctions where id = a8) <> 1 then
    raise exception 'late bid did not extend';
  end if;
  perform pg_temp.expect_error('select public.cancel_auction(''' || a9 || ''', ''' || pg_temp.rq() || ''')', 'not_found');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error('select public.cancel_auction(''' || a8 || ''', ''' || pg_temp.rq() || ''')', 'has_bids');
  perform public.cancel_auction(a9, req);
  perform public.cancel_auction(a9, req);
  if (select status::text from public.auctions where id = a9) <> 'cancelled' or not pg_temp.has('s', 'abacus', 9) then raise exception 'cancel did not return the piece'; end if;
  if (select origin from public.store_cabinet where user_id = s and def_id = 'abacus' and serial = 9) <> 'acquired' then raise exception 'origin changed'; end if;
  perform pg_temp.expect_error('select public.cancel_auction(''' || a9 || ''', ''' || pg_temp.rq() || ''')', 'not_live');
end $$;

-- World collectors: a thin market fills with look-alike pieces, and their bids stay at or below market value.
do $$
declare s uuid := pg_temp.id('s'); real_a uuid; i int; w record; worst numeric;
begin
  perform setseed(0.48);
  perform pg_temp.as_user(s);
  perform private.cabinet_add(s, 'lantern', 11, 'found', 'box');
  real_a := (public.list_auction('lantern', 11, 3000, null, null, 1, pg_temp.rq()) ->> 'auctionID')::uuid;
  update public.auctions set ends_at = now() + interval '4 minutes' where id = real_a;
  for i in 1..60 loop
    update private.auction_ticks set at = now() - interval '1 hour' where key = 'fill';
    perform private.auction_fill();
  end loop;
  if (select count(*) from public.bots where collector) < 12 then raise exception 'collectors missing'; end if;
  if (select count(*) from public.auctions a join public.profiles p on p.id = a.seller_id and p.is_bot where a.status = 'live') < 6 then raise exception 'market not filled'; end if;
  if exists (select 1 from public.auctions a join public.profiles p on p.id = a.seller_id and p.is_bot
              where a.start_price < private.auction_value(a.def_id) * 0.88 or a.start_price > private.auction_value(a.def_id) * 1.2
                 or a.buy_now > private.auction_max(a.def_id) or a.reserve > private.auction_value(a.def_id) * 2) then
    raise exception 'world listing priced outside the market';
  end if;
  if not exists (select 1 from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.is_bot) then raise exception 'collectors never bid'; end if;
  select max(b.amount::numeric / private.auction_value(a.def_id)) into worst
    from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.is_bot join public.auctions a on a.id = b.auction_id;
  if worst > 1 then raise exception 'a collector bid above market value: %', worst; end if;
  if exists (select 1 from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.is_bot join public.auctions a on a.id = b.auction_id
              where a.seller_id = b.bidder_id) then
    raise exception 'a collector bid on its own listing';
  end if;
  -- A real buyer can win a world piece; nothing is paid to the world seller.
  perform pg_temp.as_user(pg_temp.id('b1'));
  select a.* into w from public.auctions a join public.profiles p on p.id = a.seller_id and p.is_bot
   where a.status = 'live' and a.buy_now is null and a.reserve is null order by a.start_price limit 1;
  if w.id is not null then
    perform public.place_bid(w.id, private.auction_minimum((select x from public.auctions x where x.id = w.id)), 10000000, pg_temp.rq());
    update public.auctions set ends_at = now() - interval '1 second' where id = w.id;
    -- Hold the collectors back so the real bid stays on top.
    update private.auction_ticks set at = now() + interval '1 day' where key = 'fill';
    perform private.settle_due_auctions();
    if not pg_temp.has('b1', w.def_id, w.serial) then raise exception 'real buyer did not get the world piece'; end if;
    if exists (select 1 from public.settlements where recipient_id = w.seller_id) then raise exception 'a collector was paid'; end if;
  end if;
  -- With the fake players removed, their listings without bids end and nothing new is listed.
  insert into public.world_flags (key, value) values ('fakes_removed', 'true'::jsonb) on conflict (key) do update set value = 'true'::jsonb;
  perform private.auction_fill();
  if exists (select 1 from public.auctions a join public.profiles p on p.id = a.seller_id and p.is_bot
              where a.status = 'live' and (private.auction_lead(a.id)).id is null) then
    raise exception 'world listings still on sale after fakes were removed';
  end if;
end $$;
