create or replace function private.auction_fill() returns int language plpgsql security definer set search_path = '' as $$
declare r public.auctions; lead public.auction_bids; ended int := 0;
begin
  for r in select a.* from public.auctions a join public.profiles p on p.id = a.seller_id and p.is_bot
            where a.status = 'live' for update of a skip locked loop
    lead := private.auction_lead(r.id);
    continue when lead.id is not null and not private.auction_is_bot(lead.bidder_id);
    update public.auctions set status = 'cancelled', closed_at = now() where id = r.id;
    ended := ended + 1;
  end loop;
  return ended;
end $$;

select private.auction_fill();
