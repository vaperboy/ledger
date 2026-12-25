\ir fixtures/market.sql
\ir fixtures/town.sql

do $$
declare ann uuid := pg_temp.mk('Ann Bids'); t uuid; a uuid := gen_random_uuid(); msg text;
begin
  perform pg_temp.world();
  t := pg_temp.resident(0);
  if private.town_late_bid(ann, now(), t) or private.town_late_bid(t, now() + interval '5 minutes', ann) or private.town_late_bid(t, now(), null) or private.town_late_bid(t, now(), pg_temp.resident(1)) then
    raise exception 'guard too wide';
  end if;
  if not private.town_late_bid(t, now() + interval '30 seconds', ann) then raise exception 'guard too narrow'; end if;
  insert into public.auctions (id, def_id, serial, seller_id, start_price, ends_at, duration_hours, currency)
    values (a, 'late', 1, pg_temp.mk('Ann Sells'), 100, now() + interval '30 seconds', 1, 'NOK');
  insert into public.auction_bids (auction_id, bidder_id, amount) values (a, ann, 100);
  begin
    insert into public.auction_bids (auction_id, bidder_id, amount) values (a, t, 200);
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'bid_too_late' then raise exception 'a late bid passed: %', msg; end if;
end $$;
