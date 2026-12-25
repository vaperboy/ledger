create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text, lvl int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, level, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, lvl, now());
  return u;
end $$;
create temp table h_cast (k text primary key, id uuid);
insert into h_cast values ('s', pg_temp.mk_player('Hold Seller', 'NO', 10)), ('a', pg_temp.mk_player('Hold Anna', 'NO', 10)),
                          ('b', pg_temp.mk_player('Hold Bo', 'US', 10)), ('s2', pg_temp.mk_player('Hold Second', 'NO', 10));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from h_cast where k = $1 $$;
\ir fixtures/market.sql
\ir fixtures/fund.sql
select pg_temp.fund_all();
select pg_temp.set_wallet(id, 10000) from h_cast;
insert into private.auction_ticks (key, at) values ('fill', now() + interval '1 day');
create function pg_temp.bal(k text) returns numeric language sql as $$ select private.money_balance(pg_temp.id(k)) $$;
create function pg_temp.expect(k text, want numeric, what text) returns void language plpgsql as $$
begin
  if pg_temp.bal(k) <> want then raise exception '%: % has % not %', what, k, pg_temp.bal(k), want; end if;
end $$;
create function pg_temp.list(k text, d text, serial int, start bigint, reserve bigint, buy bigint) returns uuid language plpgsql as $$
begin
  perform private.cabinet_add(pg_temp.id(k), d, serial, 'found', 'box');
  perform pg_temp.as_user(pg_temp.id(k));
  return (public.list_auction(d, serial, start, reserve, buy, 6, gen_random_uuid()::text) ->> 'auctionID')::uuid;
end $$;
create function pg_temp.bid(k text, aid uuid, amount bigint) returns void language plpgsql as $$
begin
  perform pg_temp.as_user(pg_temp.id(k));
  perform public.place_bid(aid, amount, 1000000, gen_random_uuid()::text);
end $$;
create function pg_temp.done(aid uuid) returns void language plpgsql as $$
begin
  update public.auctions set ends_at = now() - interval '1 second' where id = aid;
  perform private.settle_due_auctions();
  perform private.settle_due_auctions();
end $$;

do $$
declare x uuid; y uuid; before numeric; msg text;
begin
  x := pg_temp.list('s', 'abacus', 41, 1500, null, null);
  perform pg_temp.bid('a', x, 1500);
  perform pg_temp.expect('a', 8500, 'a bid is not set aside');
  if (select count(*) from public.settlements where recipient_id = pg_temp.id('a') and kind = 'property_hold' and amount = -1500 and (meta ->> 'amount')::numeric = 1500) <> 1 then
    raise exception 'the game is not told about the held money';
  end if;
  perform pg_temp.bid('b', x, 1700);
  perform pg_temp.expect('a', 10000, 'an outbid bidder keeps money held');
  perform pg_temp.expect('b', 8300, 'the new leader is not held');
  perform pg_temp.done(x);
  perform pg_temp.expect('b', 8300, 'the winner was not charged exactly once');
  perform pg_temp.expect('s', 10000 + 1700 - private.auction_fee(1700), 'the seller was not paid exactly once');
  if exists (select 1 from private.auction_holds) then raise exception 'a hold was left after the sale'; end if;

  perform pg_temp.set_wallet(pg_temp.id('a'), 2000);
  x := pg_temp.list('s', 'abacus', 42, 1500, 3000, null);
  perform pg_temp.bid('a', x, 1500);
  begin
    perform private.money_post(private.money_wallet(pg_temp.id('a')), -1500, 'st_spend', 'spend-after-bid', null, '{}');
    raise exception 'money behind a bid could be spent';
  exception when others then
    if sqlerrm <> 'insufficient_funds' then raise; end if;
  end;
  perform pg_temp.done(x);
  perform pg_temp.expect('a', 2000, 'the reserve was not met and the money did not come back once');

  perform pg_temp.set_wallet(pg_temp.id('a'), 300000);
  perform pg_temp.set_wallet(pg_temp.id('b'), 300000);
  x := pg_temp.list('s', 'seal', 43, 60000, null, 200000);
  perform pg_temp.bid('a', x, 60000);
  perform pg_temp.as_user(pg_temp.id('b'));
  perform public.buy_now(x, 1000000, gen_random_uuid()::text);
  perform pg_temp.expect('a', 300000, 'buy-now left the earlier bid held');
  perform pg_temp.expect('b', 100000, 'buy-now did not take the price once');

  x := pg_temp.list('s2', 'abacus', 44, 1500, null, null);
  perform pg_temp.bid('a', x, 1500);
  perform pg_temp.bid('b', x, 1700);
  perform private.acct_settle(pg_temp.id('s2'));
  perform pg_temp.expect('a', 300000, 'seller deletion stranded an outbid hold');
  perform pg_temp.expect('b', 100000, 'seller deletion stranded the leading hold');
  if exists (select 1 from private.auction_holds) then raise exception 'a hold was left after account deletion'; end if;

  x := pg_temp.list('s', 'abacus', 45, 1500, null, null);
  perform pg_temp.bid('a', x, 1500);
  perform pg_temp.bid('b', x, 1700);
  perform private.acct_settle(pg_temp.id('b'));
  perform pg_temp.expect('b', 100000, 'the leaving bidder did not get the hold back');
  perform pg_temp.expect('a', 298500, 'the bid that leads again is not set aside');
  delete from public.auctions where id = x;
  perform pg_temp.expect('a', 300000, 'removing an auction stranded the hold');
end $$;
