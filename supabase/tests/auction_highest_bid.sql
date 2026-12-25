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

create function pg_temp.limit_to(k text, aid uuid, amount bigint) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(pg_temp.id(k));
  return public.set_auction_limit(aid, amount, 1000000, gen_random_uuid()::text);
end $$;
create function pg_temp.leads(aid uuid, k text, amount bigint, what text) returns void language plpgsql as $$
declare l public.auction_bids := private.auction_lead(aid);
begin
  if l.bidder_id is distinct from pg_temp.id(k) or l.amount <> amount then raise exception '%: % at %', what, (select display_name from public.profiles where id = l.bidder_id), l.amount; end if;
end $$;

do $$
declare x uuid; seen jsonb; row jsonb;
begin
  x := pg_temp.list('s', 'abacus', 51, 1000, null, null);
  seen := pg_temp.limit_to('a', x, 3000);
  perform pg_temp.leads(x, 'a', 1000, 'a limit does not start with the smallest bid');
  perform pg_temp.expect('a', 9000, 'only the standing bid is held, not the limit');
  select v into row from jsonb_array_elements(seen -> 'auctions') v where v ->> 'id' = x::text;
  if (row ->> 'myLimit')::bigint <> 3000 or (row ->> 'bidders')::int <> 1 then raise exception 'snapshot: %', row; end if;

  perform pg_temp.bid('b', x, 2000);
  perform pg_temp.leads(x, 'a', 2020, 'the limit did not answer in the smallest step');
  perform pg_temp.expect('b', 10000, 'the outbid player keeps money held');
  perform pg_temp.expect('a', 7980, 'the new standing bid is not held');

  perform pg_temp.limit_to('a', x, 4000);
  if (select count(*) from public.auction_bids where auction_id = x and bidder_id = pg_temp.id('a')) <> 2 then raise exception 'a player bid against themselves'; end if;

  seen := private.auction_snapshot(pg_temp.id('b'));
  select v into row from jsonb_array_elements(seen -> 'auctions') v where v ->> 'id' = x::text;
  if row -> 'myLimit' <> 'null'::jsonb or (row ->> 'bidders')::int <> 2 then raise exception 'another player sees the limit: %', row; end if;

  perform pg_temp.limit_to('b', x, 6000);
  perform pg_temp.leads(x, 'b', 4040, 'the higher limit does not win one step above the lower');
  if exists (select 1 from private.auction_limits where auction_id = x and bidder_id = pg_temp.id('a')) then raise exception 'a beaten limit stayed'; end if;

  perform pg_temp.limit_to('a', x, 6000);
  perform pg_temp.leads(x, 'b', 6000, 'an equal limit does not go to the one set first');

  x := pg_temp.list('s', 'abacus', 52, 1000, null, null);
  perform pg_temp.limit_to('a', x, 5000);
  perform pg_temp.set_wallet(pg_temp.id('a'), 0);
  perform pg_temp.bid('b', x, 2000);
  perform pg_temp.leads(x, 'b', 2000, 'a limit was raised without the money');

  x := pg_temp.list('s', 'abacus', 54, 1000, null, null);
  perform pg_temp.set_wallet(pg_temp.id('a'), 3000);
  perform pg_temp.set_wallet(pg_temp.id('b'), 10000);
  perform pg_temp.bid('a', x, 1000);
  perform pg_temp.limit_to('a', x, 3000);
  perform pg_temp.bid('b', x, 2500);
  perform pg_temp.leads(x, 'a', 2525, 'held money did not count towards the leader''s own limit');

  x := pg_temp.list('s', 'abacus', 53, 1000, null, null);
  perform pg_temp.set_wallet(pg_temp.id('a'), 10000);
  perform pg_temp.bid('b', x, 1000);
  update public.auctions set ends_at = now() + interval '30 seconds' where id = x;
  update public.profiles set is_bot = true where id = pg_temp.id('s2');
  begin
    perform pg_temp.limit_to('s2', x, 3000);
    raise exception 'a computer company bid against a player in the last minute';
  exception when sqlstate 'P0001' then
    if sqlerrm not in ('not_live', 'auction_level') then raise; end if;
  end;
  perform pg_temp.limit_to('a', x, 3000);
  perform pg_temp.leads(x, 'a', 1010, 'a player cannot bid in the last minute');
  if (select ends_at - now() < interval '40 seconds' from public.auctions where id = x) then raise exception 'a late bid did not add time'; end if;

  perform pg_temp.done(x);
  if exists (select 1 from private.auction_holds where auction_id = x) then raise exception 'a hold was left after the sale'; end if;
end $$;
