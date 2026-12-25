create function private.town_late_bid(p_bidder uuid, p_ends timestamptz, p_leader uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_computer(p_bidder) and p_leader is not null and not private.is_computer(p_leader) and p_ends is not null and p_ends <= now() + interval '1 minute';
$$;

create function private.town_auction_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare ends timestamptz; lead uuid;
begin
  select ends_at into ends from public.auctions where id = new.auction_id;
  select bidder_id into lead from public.auction_bids where auction_id = new.auction_id and not private.is_computer(bidder_id) order by amount desc limit 1;
  if private.town_late_bid(new.bidder_id, ends, lead) then raise exception 'bid_too_late' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger town_auction_guard before insert on public.auction_bids for each row execute function private.town_auction_guard();

create function private.town_sealed_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare ends timestamptz; lead uuid;
begin
  select closes_at into ends from private.sealed_lots where id = new.lot_id;
  select bidder_id into lead from private.sealed_bids where lot_id = new.lot_id and not private.is_computer(bidder_id) limit 1;
  if private.town_late_bid(new.bidder_id, ends, lead) then raise exception 'bid_too_late' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger town_sealed_guard before insert on private.sealed_bids for each row execute function private.town_sealed_guard();

create function private.town_round_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject; lead uuid;
begin
  if new.max_amount is null or not private.is_computer(new.buyer_id) then return new; end if;
  s := private.sale_get(new.kind, new.target::uuid);
  select buyer_id into lead from public.private_offers where id = s.leader;
  if private.town_late_bid(new.buyer_id, s.ends_at, lead) then raise exception 'bid_too_late' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger town_round_guard before insert on public.private_offers for each row execute function private.town_round_guard();

create function private.town_jobs() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.town_seed();
  perform private.town_week();
  perform private.town_post_jobs();
  perform private.town_answer();
  perform private.town_bid();
  perform private.town_rent();
end $$;

create or replace function private.city_jobs() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_expire();
  perform private.city_bill();
  perform private.city_grow_due();
  perform private.town_jobs();
  perform private.city_fill();
end $$;

revoke all on function private.town_late_bid(uuid, timestamptz, uuid), private.town_auction_guard(), private.town_sealed_guard(), private.town_round_guard(), private.town_jobs() from public, anon, authenticated;
