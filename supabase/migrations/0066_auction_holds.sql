-- Auction bids hold money. The money lives in the player's save, so the server counts the hold itself: the cash the app reports
-- is the balance before holds, and a bid must fit in it together with every other auction the bidder leads (private.auction_committed).
-- A hold ends with the lead: being outbid, a sale, a failed reserve or a cancel all leave the leading-bid count at once, and only the
-- winner's settlement moves money.
-- Two bids sent together on different auctions could both read the same free balance, so the check now serialises per bidder.

create or replace function private.auction_cash_check(uid uuid, aid uuid, amount bigint, cash bigint) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare c record;
begin
  perform pg_advisory_xact_lock(hashtextextended('auction_hold:' || uid::text, 0));
  select * into c from private.auction_committed(uid, aid);
  if c.n >= 10 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  if cash is null or cash < 0 or amount + c.total > cash then raise exception 'auction_cash' using errcode = 'P0001'; end if;
end $$;
