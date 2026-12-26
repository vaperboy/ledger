create table private.auction_limits (
  auction_id uuid not null references public.auctions(id) on delete cascade,
  bidder_id uuid not null references public.profiles(id) on delete cascade,
  max_amount bigint not null check (max_amount >= 1),
  set_at timestamptz not null default clock_timestamp(),
  primary key (auction_id, bidder_id)
);
create index auction_limits_bidder on private.auction_limits (bidder_id);
alter table private.auction_limits enable row level security;

create or replace function private.auction_computer(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.auction_is_bot(uid) or coalesce(private.is_computer(uid), false);
$$;

create or replace function private.auction_can_hold(uid uuid, aid uuid, amount bigint) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  perform private.auction_cash_check(uid, aid, amount - coalesce((select h.amount from private.auction_holds h where h.auction_id = aid and h.bidder_id = uid), 0), 0);
  return true;
exception when sqlstate 'P0001' then
  return false;
end $$;

create or replace function private.auction_proxy_bid(a public.auctions, uid uuid, amount bigint) returns boolean language plpgsql security definer set search_path = '' as $$
declare lead public.auction_bids := private.auction_lead(a.id);
begin
  if a.ends_at - now() <= interval '60 seconds' and private.auction_computer(uid) and lead.id is not null and not private.auction_computer(lead.bidder_id) then
    return false;
  end if;
  if amount > private.auction_max(a.def_id) or private.linked(uid, a.seller_id) or private.is_blocked_between(uid, a.seller_id)
     or (select count(*) from public.auction_bids where auction_id = a.id and bidder_id = uid) >= 25 then
    return false;
  end if;
  if not private.auction_computer(uid) and not private.auction_can_hold(uid, a.id, amount) then
    return false;
  end if;
  insert into public.auction_bids (auction_id, bidder_id, amount) values (a.id, uid, amount);
  return true;
end $$;

create or replace function private.auction_proxy(aid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a public.auctions; lead public.auction_bids; best private.auction_limits; own private.auction_limits; placed boolean;
begin
  select * into a from public.auctions where id = aid;
  if not found or a.status <> 'live' or not a.cabinet or a.ends_at <= now() then return; end if;
  for turn in 1..6 loop
    lead := private.auction_lead(aid);
    exit when lead.id is null;
    select l.* into best from private.auction_limits l join public.profiles p on p.id = l.bidder_id and p.deleted_at is null
     where l.auction_id = aid and l.bidder_id <> lead.bidder_id and l.max_amount >= private.auction_minimum(a) order by l.max_amount desc, l.set_at limit 1;
    exit when not found;
    select * into own from private.auction_limits where auction_id = aid and bidder_id = lead.bidder_id;
    if not found or own.max_amount < private.auction_minimum(a) then
      placed := private.auction_proxy_bid(a, best.bidder_id, private.auction_minimum(a));
    elsif own.max_amount > best.max_amount or (own.max_amount = best.max_amount and own.set_at <= best.set_at) then
      perform private.auction_proxy_bid(a, best.bidder_id, best.max_amount);
      placed := private.auction_proxy_bid(a, lead.bidder_id, least(own.max_amount, best.max_amount + private.auction_raise(best.max_amount)));
      delete from private.auction_limits where auction_id = aid and bidder_id = best.bidder_id;
    else
      perform private.auction_proxy_bid(a, lead.bidder_id, own.max_amount);
      delete from private.auction_limits where auction_id = aid and bidder_id = lead.bidder_id;
      placed := private.auction_proxy_bid(a, best.bidder_id, least(best.max_amount, own.max_amount + private.auction_raise(own.max_amount)));
    end if;
    if not placed then delete from private.auction_limits where auction_id = aid and bidder_id = best.bidder_id; end if;
  end loop;
end $$;

create or replace function private.auction_answer_limits() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not new.buy_now then perform private.auction_proxy(new.auction_id); end if;
  return null;
end $$;

create trigger zz_auction_answer_limits after insert on public.auction_bids
  for each row when (pg_trigger_depth() = 0) execute function private.auction_answer_limits();

create or replace function public.set_auction_limit(p_auction uuid, p_limit bigint, p_cash bigint, p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; a public.auctions; lead public.auction_bids; least_allowed bigint; out jsonb;
begin
  perform private.require_free(uid, 'trade');
  perform private.auction_gate(uid);
  prev := private.store_request(uid, p_request, 'auction_limit', 30, 400);
  if prev is not null then return prev || private.auction_snapshot(uid); end if;
  a := private.auction_for_bid(uid, p_auction);
  lead := private.auction_lead(a.id);
  least_allowed := case when lead.bidder_id = uid then lead.amount else private.auction_minimum(a) end;
  if p_limit is null or p_limit < least_allowed then raise exception 'auction_low' using errcode = 'P0001'; end if;
  if p_limit > private.auction_max(a.def_id) then raise exception 'auction_value' using errcode = 'P0001'; end if;
  perform private.auction_cash_check(uid, a.id, p_limit - coalesce((select h.amount from private.auction_holds h where h.auction_id = a.id and h.bidder_id = uid), 0), p_cash);
  insert into private.auction_limits (auction_id, bidder_id, max_amount) values (a.id, uid, p_limit)
    on conflict (auction_id, bidder_id) do update set max_amount = excluded.max_amount, set_at = clock_timestamp();
  if lead.bidder_id is distinct from uid then
    insert into public.auction_bids (auction_id, bidder_id, amount) values (a.id, uid, least_allowed);
    if a.extensions < 12 and a.ends_at - now() <= interval '120 seconds' then
      update public.auctions set ends_at = ends_at + interval '15 seconds', extensions = extensions + 1 where id = a.id;
    end if;
  end if;
  out := jsonb_build_object('auctionID', a.id);
  perform private.store_done(uid, p_request, 'auction_limit', out);
  return out || private.auction_snapshot(uid);
end $$;

revoke all on function public.set_auction_limit(uuid, bigint, bigint, text) from public, anon;
grant execute on function public.set_auction_limit(uuid, bigint, bigint, text) to authenticated;

CREATE OR REPLACE FUNCTION private.auction_view(a auctions, viewer uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare lead public.auction_bids := private.auction_lead(a.id);
begin
  return jsonb_build_object('id', a.id, 'defID', a.def_id, 'serial', a.serial, 'seller', a.seller_id, 'startPrice', a.start_price,
    'reserve', case when a.seller_id = viewer then to_jsonb(a.reserve) else 'null'::jsonb end, 'hasReserve', a.reserve is not null,
    'reserveMet', a.reserve is null or (lead.id is not null and lead.amount >= a.reserve), 'buyNow', a.buy_now,
    'startsAt', extract(epoch from a.starts_at), 'endsAt', extract(epoch from a.ends_at), 'durationHours', a.duration_hours,
    'extensions', a.extensions, 'status', a.status, 'soldFor', a.sold_for, 'minimumBid', private.auction_minimum(a),
    'value', private.auction_value(a.def_id),
    'bidders', (select count(distinct b.bidder_id) from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.deleted_at is null
                 where b.auction_id = a.id),
    'myLimit', (select l.max_amount from private.auction_limits l where l.auction_id = a.id and l.bidder_id = viewer),
    'bids', coalesce((select jsonb_agg(jsonb_build_object('bidder', x.bidder_id, 'amount', x.amount, 'at', extract(epoch from x.placed_at)) order by x.id)
                        from (select b.* from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.deleted_at is null
                               where b.auction_id = a.id order by b.id desc limit 12) x), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION private.auction_for_bid(uid uuid, p_auction uuid)
 RETURNS auctions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.auctions;
begin
  select * into a from public.auctions where id = p_auction for update;
  if not found or not a.cabinet or private.is_blocked_between(uid, a.seller_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if a.status <> 'live' or a.ends_at <= now() then raise exception 'not_live' using errcode = 'P0001'; end if;
  if a.seller_id = uid then raise exception 'seller_cannot_bid' using errcode = 'P0001'; end if;
  if private.linked(uid, a.seller_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if (select count(*) from public.auction_bids where auction_id = a.id and bidder_id = uid) >= 25 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  if a.ends_at - now() <= interval '60 seconds' and private.auction_computer(uid)
     and exists (select 1 from private.auction_lead(a.id) l where l.id is not null and not private.auction_computer(l.bidder_id)) then
    raise exception 'not_live' using errcode = 'P0001';
  end if;
  return a;
end $function$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('set_auction_limit', 30, 600, true, true)
  on conflict (rpc) do nothing;
