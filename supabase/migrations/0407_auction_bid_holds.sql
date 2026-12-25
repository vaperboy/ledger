create table private.auction_holds (
  auction_id uuid primary key,
  bidder_id uuid not null,
  bid_id bigint not null,
  amount bigint not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index auction_holds_bidder on private.auction_holds (bidder_id);

create or replace function private.auction_release(aid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare h private.auction_holds; nm text;
begin
  delete from private.auction_holds where auction_id = aid returning * into h;
  if h.auction_id is null or not exists (select 1 from public.profiles where id = h.bidder_id) then return; end if;
  select private.auction_item_name(a.def_id) into nm from public.auctions a where a.id = aid;
  perform private.settle(h.bidder_id, h.amount, private.wallet_currency(h.bidder_id), 'property_release', aid::text || ':' || h.bid_id::text,
    'Auction: held money back' || coalesce(' for ' || nm, ''), jsonb_build_object('amount', h.amount, 'auctionID', aid));
end $$;

create or replace function private.auction_hold_sync(aid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a public.auctions; lead public.auction_bids; h private.auction_holds;
begin
  select * into a from public.auctions where id = aid;
  if a.id is not null then lead := private.auction_lead(aid); end if;
  select * into h from private.auction_holds where auction_id = aid for update;
  if h.auction_id is not null then
    if a.id is not null and a.status = 'live' and lead.id = h.bid_id then return; end if;
    perform private.auction_release(aid);
  end if;
  if a.id is null or a.status <> 'live' or not a.cabinet or lead.id is null then return; end if;
  if private.is_computer(lead.bidder_id) or private.auction_is_bot(lead.bidder_id) or not private.wallet_can_pay(lead.bidder_id, lead.amount, 'NOK') then return; end if;
  insert into private.auction_holds (auction_id, bidder_id, bid_id, amount) values (aid, lead.bidder_id, lead.id, lead.amount);
  perform private.settle(lead.bidder_id, -lead.amount, private.wallet_currency(lead.bidder_id), 'property_hold', aid::text || ':' || lead.id::text,
    'Auction bid: ' || private.auction_item_name(a.def_id), jsonb_build_object('amount', lead.amount, 'auctionID', aid));
end $$;

create or replace function private.auction_bid_holds() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.auction_hold_sync(case when tg_op = 'DELETE' then old.auction_id else new.auction_id end);
  return null;
end $$;

create or replace function private.auction_end_holds() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.auction_release(old.id);
  return case when tg_op = 'DELETE' then old else new end;
end $$;

create trigger auction_bids_hold after insert or delete on public.auction_bids
  for each row execute function private.auction_bid_holds();
create trigger auctions_end_hold after update of status on public.auctions
  for each row when (old.status = 'live' and new.status <> 'live') execute function private.auction_end_holds();
create trigger auctions_delete_hold before delete on public.auctions
  for each row execute function private.auction_end_holds();

create or replace function private.auction_committed(uid uuid, skip uuid)
 returns table (total bigint, n integer) language sql stable security definer set search_path = '' as $$
  select coalesce(sum(l.amount) filter (where h.auction_id is null), 0)::bigint, count(*)::int
    from public.auctions a cross join lateral private.auction_lead(a.id) l
    left join private.auction_holds h on h.auction_id = a.id and h.bid_id = l.id
   where a.status = 'live' and a.id is distinct from skip and l.bidder_id = uid
     and exists (select 1 from public.auction_bids b where b.auction_id = a.id and b.bidder_id = uid);
$$;

create or replace function private.auction_finish(aid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a public.auctions; lead public.auction_bids; v_fee bigint; nm text; done text[] := '{}'; meta jsonb;
begin
  select * into a from public.auctions where id = aid for update;
  if not found or a.status <> 'live' then return; end if;
  perform private.auction_release(a.id);
  if not a.cabinet then
    update public.auctions set status = 'cancelled', closed_at = now() where id = a.id;
    update public.artifact_pieces set in_auction = null where in_auction = a.id;
    return;
  end if;
  lead := private.auction_lead(a.id);
  nm := private.auction_item_name(a.def_id);
  meta := jsonb_build_object('auctionID', a.id, 'defID', a.def_id, 'serial', a.serial);
  if lead.id is not null and (a.reserve is null or lead.amount >= a.reserve) and not private.linked(a.seller_id, lead.bidder_id) and private.wallet_can_pay(lead.bidder_id, lead.amount, 'NOK') then
    v_fee := private.auction_fee(lead.amount);
    update public.auctions set status = 'sold', sold_for = lead.amount, winner_id = lead.bidder_id, fee = v_fee, closed_at = now(), ends_at = least(ends_at, now())
     where id = a.id;
    perform private.auction_pay(lead.bidder_id, -lead.amount, 'auction_win', a.id::text || ':win', 'Won at auction: ' || nm, meta);
    perform private.auction_pay(a.seller_id, lead.amount - v_fee, 'auction_sale', a.id::text || ':sale', 'Sold at auction: ' || nm,
      meta || jsonb_build_object('fee', v_fee));
    if not private.auction_is_bot(lead.bidder_id) then
      done := private.cabinet_add(lead.bidder_id, a.def_id, a.serial, 'acquired', 'auction');
      insert into public.auction_notices (user_id, auction_id, role, status, price, fee, currency, completed)
        values (lead.bidder_id, a.id, 'winner', 'sold', lead.amount, v_fee, a.currency, coalesce(done, '{}'));
    end if;
    if not private.auction_is_bot(a.seller_id) then
      insert into public.auction_notices (user_id, auction_id, role, status, price, fee, currency)
        values (a.seller_id, a.id, 'seller', 'sold', lead.amount, v_fee, a.currency);
    end if;
  else
    update public.auctions set status = 'unsold', closed_at = now() where id = a.id;
    if not private.auction_is_bot(a.seller_id) then
      perform private.cabinet_add(a.seller_id, a.def_id, a.serial, a.origin, a.source);
      insert into public.auction_notices (user_id, auction_id, role, status, price, currency)
        values (a.seller_id, a.id, 'seller', 'unsold', coalesce(lead.amount, a.start_price), a.currency);
    end if;
    if lead.id is not null and not private.auction_is_bot(lead.bidder_id) then
      insert into public.auction_notices (user_id, auction_id, role, status, price, currency) values (lead.bidder_id, a.id, 'bidder', 'unsold', lead.amount, a.currency);
    end if;
  end if;
end $$;

revoke all on function private.auction_release(uuid), private.auction_hold_sync(uuid), private.auction_bid_holds(), private.auction_end_holds() from public, anon, authenticated;

do $$
declare r record;
begin
  for r in select a.id from public.auctions a where a.status = 'live' and a.cabinet order by a.ends_at loop
    perform private.auction_hold_sync(r.id);
  end loop;
end $$;
