insert into public.player_market_rules (key, value, minimum, maximum) values
  ('sale.round_hours', 24, 1, 168),
  ('sale.auction_hours', 48, 1, 168),
  ('sale.extend_minutes', 60, 1, 1440),
  ('sale.seller_hours', 24, 1, 168),
  ('sale.pay_hours', 48, 1, 168),
  ('sale.deposit', 0.1, 0, 1),
  ('sale.offer_days', 7, 1, 30)
on conflict (key) do nothing;

create table private.sale_customs (country_code text primary key, method text not null check (method in ('offers', 'round', 'auction')));
insert into private.sale_customs (country_code, method) values
  ('NO', 'round'), ('SE', 'round'), ('DK', 'round'), ('FI', 'round'), ('IS', 'round'), ('AU', 'auction'), ('NZ', 'auction');
revoke all on private.sale_customs from public, anon, authenticated;

alter table public.home_listings add column method text not null default 'offers' check (method in ('offers', 'round', 'auction', 'private'));
alter table public.home_listings add column to_id uuid references public.profiles (id) on delete cascade;
alter table public.home_listings add column reserve numeric(18, 2) check (reserve > 0);
alter table public.home_listings add column bid numeric(18, 2) check (bid > 0);
alter table public.home_listings add column leader_offer uuid references public.private_offers (id) on delete set null;
alter table public.home_listings add column ends_at timestamptz;
alter table public.home_listings add column due_at timestamptz;
alter table public.home_listings drop constraint home_listings_status_check;
alter table public.home_listings add constraint home_listings_status_check check (status in ('open', 'agreed', 'sold', 'withdrawn', 'expired'));
drop index public.home_listings_open;
create unique index home_listings_open on public.home_listings (seller_id, building_id) where status in ('open', 'agreed');
create index home_listings_to on public.home_listings (to_id) where to_id is not null;
create index home_listings_leader on public.home_listings (leader_offer) where leader_offer is not null;
create index home_listings_due on public.home_listings (ends_at) where status = 'open' and ends_at is not null;

alter table public.private_offers drop constraint private_offers_kind_check;
alter table public.private_offers add constraint private_offers_kind_check check (kind in ('company', 'business', 'home', 'plot', 'building'));
alter table public.private_offers drop constraint private_offers_status_check;
alter table public.private_offers add constraint private_offers_status_check check (status in ('open', 'countered', 'agreed', 'won', 'accepted', 'declined', 'withdrawn', 'expired'));
alter table public.private_offers add column max_amount numeric(18, 2) check (max_amount > 0);
alter table public.private_offers add column request_id uuid;
create unique index private_offers_request on public.private_offers (buyer_id, request_id) where request_id is not null;
drop policy private_offers_party on public.private_offers;
create policy private_offers_party on public.private_offers for select to authenticated
  using (buyer_id = (select auth.uid()) or (seller_id = (select auth.uid()) and max_amount is null));

do $$
declare def text; marker text;
begin
  def := pg_get_functiondef('public.answer_private_offer(uuid, text, numeric, jsonb)'::regprocedure);
  marker := 'where id = p_offer and (buyer_id = uid or seller_id = uid);';
  if position(marker in def) = 0 then raise exception 'answer_private_offer changed'; end if;
  execute replace(def, marker, 'where id = p_offer and kind in (''company'', ''business'') and (buyer_id = uid or seller_id = uid);');
  def := pg_get_functiondef('public.read_private_offers()'::regprocedure);
  marker := 'where (o.buyer_id = uid or o.seller_id = uid)';
  if position(marker in def) = 0 then raise exception 'read_private_offers changed'; end if;
  execute replace(def, marker, 'where o.kind in (''company'', ''business'') and (o.buyer_id = uid or o.seller_id = uid)');
end $$;

create type private.sale_subject as (
  seller uuid, title text, asking numeric, currency text, country text, method text, status text, to_id uuid, reserve numeric, bid numeric, leader uuid,
  ends_at timestamptz, due_at timestamptz, expires_at timestamptz
);

create function private.sale_get(p_kind text, p_listing uuid) returns private.sale_subject language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject;
begin
  if p_kind = 'home' then
    select seller_id, title, price, currency, country_code, method, status, to_id, reserve, bid, leader_offer, ends_at, due_at, expires_at
      into s from public.home_listings where id = p_listing for update;
  end if;
  if s.seller is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  return s;
end $$;

create function private.sale_put(p_kind text, p_listing uuid, p_method text, p_status text, p_bid numeric, p_leader uuid, p_ends timestamptz, p_due timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_kind = 'home' then
    update public.home_listings set method = p_method, status = p_status, bid = p_bid, leader_offer = p_leader, ends_at = p_ends, due_at = p_due,
      expires_at = greatest(expires_at, coalesce(p_ends, p_due, expires_at) + interval '7 days')
     where id = p_listing;
  end if;
end $$;

create function private.sale_value(p_kind text, p_listing uuid) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare l public.home_listings;
begin
  if p_kind <> 'home' then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.home_listings where id = p_listing;
  return private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
end $$;

create function private.sale_in_band(p_price numeric, p_value numeric) returns boolean language sql stable security definer set search_path = '' as $$
  select p_price >= p_value * private.pm_num('home.band_low') - 0.005 and p_price <= p_value * private.pm_num('home.band_high') + 0.005;
$$;

create function private.sale_parties(p_seller uuid, p_buyer uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_seller = p_buyer or private.linked(p_seller, p_buyer) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  perform private.company_seen(p_buyer);
  if private.same_device(p_seller, p_buyer) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(p_seller, p_buyer) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.home_listings o where o.status = 'sold' and o.sold_at > now() - make_interval(days => private.pm_num('home.pair_days')::int)
              and ((o.seller_id = p_seller and o.buyer_id = p_buyer) or (o.seller_id = p_buyer and o.buyer_id = p_seller))) then
    raise exception 'pair_limit' using errcode = 'P0001';
  end if;
  if (select count(*) from public.home_listings o where o.seller_id = p_seller and o.status = 'sold' and o.sold_at > now() - interval '7 days') >= private.pm_num('home.sales_week') then
    raise exception 'sales_limit' using errcode = 'P0001';
  end if;
end $$;

create function private.sale_tell(p_user uuid, p_offer uuid, p_event text, p_title text, p_body text, p_tone text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null or private.is_computer(p_user) or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then return; end if;
  perform private.pm_note(p_user, 0, private.wallet_currency(p_user), 'offer_note', 'sale:' || p_offer::text || ':' || p_event, p_body,
    jsonb_build_object('title', p_title, 'tone', p_tone, 'offerID', p_offer));
  perform private.push_to(p_user, 'bid', p_title, private.push_safe(p_body, 'Open Marketplace to see it.'), 'sale:' || p_offer::text || ':' || p_event,
    case when exists (select 1 from public.private_offers where id = p_offer and seller_id = p_user) then 'mylistings' else 'marketplace' end);
end $$;

create function private.sale_hold(p_offer uuid, p_amount numeric) returns void language plpgsql security definer set search_path = '' as $$
declare o public.private_offers;
begin
  if p_amount <= 0 then return; end if;
  select * into o from public.private_offers where id = p_offer for update;
  if not private.is_computer(o.buyer_id) and private.money_balance(o.buyer_id) < p_amount then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.settle(o.buyer_id, -p_amount, private.wallet_currency(o.buyer_id), 'property_hold', o.id::text || ':' || (o.holds + 1),
    'Money held for ' || o.title, jsonb_build_object('offerID', o.id, 'amount', p_amount));
  update public.private_offers set held = p_amount, holds = holds + 1 where id = o.id;
end $$;

create or replace function private.offer_release(p_offer uuid) returns void language plpgsql security definer set search_path = '' as $$
declare o public.private_offers;
begin
  select * into o from public.private_offers where id = p_offer for update;
  if not found or o.held <= 0 then return; end if;
  if o.kind in ('home', 'plot', 'building') then
    if exists (select 1 from public.profiles where id = o.buyer_id) then
      perform private.settle(o.buyer_id, o.held, private.wallet_currency(o.buyer_id), 'property_release', o.id::text || ':' || o.holds,
        'Your money for ' || o.title || ' is back', jsonb_build_object('offerID', o.id, 'amount', o.held));
    end if;
  else
    perform private.money_post(private.money_wallet(o.buyer_id), o.held, 'offer_release', o.id::text || ':' || o.holds, null, jsonb_build_object('offerID', o.id));
  end if;
  update public.private_offers set held = 0 where id = o.id;
end $$;

create or replace function private.offer_expire() returns int language plpgsql security definer set search_path = '' as $$
declare o public.private_offers; n int := 0;
begin
  for o in select * from public.private_offers x
            where x.status in ('open', 'countered', 'agreed')
              and (x.expires_at <= now() or x.seller_id is null
                   or exists (select 1 from public.profiles p where p.id in (x.buyer_id, x.seller_id) and p.deleted_at is not null)
                   or (x.max_amount is null and private.is_blocked_between(x.buyer_id, x.seller_id))
                   or (x.kind = 'business' and not exists (select 1 from public.company_listings l where l.id::text = x.target and l.status = 'open')))
            for update skip locked loop
    perform private.offer_close(o.id, 'expired');
    perform private.offer_tell(o.buyer_id, o.id, 'expired', 'Your offer ended', 'Your offer for ' || o.title || ' ended. The money is back in your account.', 'n');
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function private.offer_on_block() returns trigger language plpgsql security definer set search_path = '' as $$
declare o public.private_offers;
begin
  for o in select * from public.private_offers
            where status in ('open', 'countered', 'agreed') and max_amount is null
              and ((buyer_id = new.blocker_id and seller_id = new.blocked_id) or (buyer_id = new.blocked_id and seller_id = new.blocker_id)) for update loop
    perform private.offer_close(o.id, 'expired');
  end loop;
  return new;
end $$;

create function private.sale_drop_offers(p_kind text, p_listing uuid, p_why text) returns void language plpgsql security definer set search_path = '' as $$
declare o record;
begin
  for o in select id, buyer_id, title from public.private_offers
            where kind = p_kind and target = p_listing::text and status in ('open', 'countered', 'agreed', 'won') order by id for update loop
    perform private.offer_release(o.id);
    update public.private_offers set status = 'declined', answered_at = now() where id = o.id;
    perform private.sale_tell(o.buyer_id, o.id, 'closed', p_why, 'Your money for ' || o.title || ' is back.', 'n');
  end loop;
end $$;

create function private.sale_on_home_closed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    perform private.sale_drop_offers('home', old.id, 'The home was taken off sale');
    return old;
  end if;
  if old.status in ('open', 'agreed') and new.status not in ('open', 'agreed') then
    perform private.sale_drop_offers('home', new.id, case when new.status = 'sold' then 'Sold to another player' else 'The home was taken off sale' end);
  end if;
  return new;
end $$;
create trigger sale_on_home_closed after update of status on public.home_listings for each row execute function private.sale_on_home_closed();
create trigger sale_on_home_deleted before delete on public.home_listings for each row execute function private.sale_on_home_closed();

create function private.sale_one_per_building() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.home_listings where seller_id = new.seller_id and building_id = new.building_id and status = 'agreed') then
    raise exception 'already_listed' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger sale_one_per_building before insert on public.home_listings for each row execute function private.sale_one_per_building();

create function private.sale_no_let_while_agreed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.design is not null and new.asset_keys is not null and exists (select 1 from public.home_listings l
       where l.seller_id = new.seller_id and l.status = 'agreed' and new.asset_keys && array['building:' || l.building_id]) then
    raise exception 'listed_elsewhere' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger sale_no_let_while_agreed before update of design on public.player_market_listings for each row execute function private.sale_no_let_while_agreed();

create function private.sale_transfer(p_kind text, p_listing uuid, p_buyer uuid, p_price numeric, p_request uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.home_listings; fee numeric; v numeric;
begin
  if p_kind <> 'home' then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.home_listings where id = p_listing for update;
  if not found or l.status not in ('open', 'agreed') then raise exception 'gone' using errcode = 'P0001'; end if;
  v := private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
  if not private.sale_in_band(p_price, v) then raise exception 'outside_band' using errcode = 'P0001', detail = round(v, 2)::text; end if;
  if private.home_listed_elsewhere(l.seller_id, l.building_id) then raise exception 'gone' using errcode = 'P0001'; end if;
  if not private.is_computer(p_buyer) and private.money_balance(p_buyer) < p_price then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  fee := round(p_price * private.pm_num('home.fee'), 2);
  update public.home_listings set status = 'sold', price = p_price, buyer_id = p_buyer, buy_request_id = p_request, sold_at = now() where id = l.id returning * into l;
  delete from public.player_holdings where owner_id = l.seller_id and kind = 'building' and item_id = l.building_id;
  delete from public.home_shows where owner_id = l.seller_id and home_key = 'b' || l.building_id;
  perform private.settle(p_buyer, -p_price, private.wallet_currency(p_buyer), 'home_buy', l.id::text || ':buy', 'You bought ' || l.title,
    jsonb_build_object('homeListingID', l.id, 'price', p_price));
  perform private.settle(l.seller_id, p_price - fee, private.wallet_currency(l.seller_id), 'home_sale', l.id::text || ':sale', 'You sold ' || l.title,
    jsonb_build_object('homeListingID', l.id, 'buildingID', l.building_id, 'price', p_price, 'fee', fee));
end $$;

create or replace function public.home_buy(p_listing uuid, p_request_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings; own uuid;
begin
  perform private.require_free(uid, 'trade');
  if p_listing is null or p_request_id is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into l from public.home_listings where id = p_listing for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status = 'sold' and l.buyer_id = uid and l.buy_request_id = p_request_id then return private.home_json(l) || jsonb_build_object('duplicate', true); end if;
  if l.method = 'private' and l.seller_id <> uid and l.to_id is distinct from uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform private.sale_parties(l.seller_id, uid);
  if l.status <> 'open' or l.expires_at < now() then raise exception 'gone' using errcode = 'P0001'; end if;
  if l.method in ('round', 'auction') then raise exception 'bidding' using errcode = 'P0001'; end if;
  for own in select id from public.private_offers where buyer_id = uid and kind = 'home' and target = l.id::text and status in ('open', 'countered') loop
    perform private.offer_release(own);
    update public.private_offers set status = 'accepted', answered_at = now() where id = own;
  end loop;
  perform private.sale_transfer('home', l.id, uid, l.price, p_request_id);
  select * into l from public.home_listings where id = p_listing;
  return private.home_json(l) || jsonb_build_object('duplicate', false);
end $$;

create function private.sale_start_round(p_kind text, p_listing uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject := private.sale_get(p_kind, p_listing); top public.private_offers; second numeric; o record;
        ends timestamptz := now() + make_interval(hours => private.pm_num('sale.round_hours')::int); price numeric;
begin
  select * into top from public.private_offers where kind = p_kind and target = p_listing::text and status in ('open', 'countered') order by amount desc, created_at, id limit 1 for update;
  select max(amount) into second from public.private_offers where kind = p_kind and target = p_listing::text and status in ('open', 'countered') and id <> top.id;
  price := least(top.amount, second + private.auction_step(floor(second)::bigint));
  for o in select id, buyer_id, title from public.private_offers where kind = p_kind and target = p_listing::text and status in ('open', 'countered') and id <> top.id for update loop
    perform private.offer_release(o.id);
    update public.private_offers set status = 'declined', answered_at = now() where id = o.id;
    perform private.sale_tell(o.buyer_id, o.id, 'outbid', 'You were outbid', 'Others want ' || o.title || ' too. There is a bidding round now.', 'n');
  end loop;
  update public.private_offers set status = 'open', counter = null, max_amount = amount,
    expires_at = ends + make_interval(hours => private.pm_num('sale.seller_hours')::int) + interval '1 day' where id = top.id;
  perform private.sale_put(p_kind, p_listing, 'round', 'open', price, top.id, ends, null);
  perform private.sale_tell(s.seller, top.id, 'round', 'Bidding round', 'Two or more want ' || s.title || '. Bidding is open.', 'good');
end $$;

create function private.sale_award(p_kind text, p_listing uuid, p_request uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject := private.sale_get(p_kind, p_listing); o public.private_offers; due timestamptz; down numeric;
begin
  select * into o from public.private_offers where id = s.leader for update;
  if not found or o.status <> 'open' then raise exception 'gone' using errcode = 'P0001'; end if;
  perform private.offer_release(o.id);
  if s.method = 'auction' then
    due := now() + make_interval(hours => private.pm_num('sale.pay_hours')::int);
    down := round(s.bid * private.pm_num('sale.deposit'), 2);
    perform private.sale_hold(o.id, down);
    update public.private_offers set status = 'won', amount = s.bid, expires_at = due where id = o.id;
    perform private.sale_put(p_kind, p_listing, s.method, 'agreed', s.bid, s.leader, s.ends_at, due);
    perform private.sale_tell(o.buyer_id, o.id, 'won', 'You won the auction', 'Pay the rest for ' || o.title || ' in time or lose the down payment.', 'good');
    perform private.sale_tell(s.seller, o.id, 'won', 'Auction ended', s.title || ' has a winner who now pays the rest.', 'good');
  else
    update public.private_offers set status = 'accepted', amount = s.bid, answered_at = now() where id = o.id;
    perform private.sale_transfer(p_kind, p_listing, o.buyer_id, s.bid, p_request);
    perform private.sale_tell(o.buyer_id, o.id, 'accepted', 'You won the bidding', o.title || ' is yours.', 'good');
  end if;
end $$;

create function private.sale_reset(p_kind text, p_listing uuid, p_why text) returns void language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject := private.sale_get(p_kind, p_listing);
begin
  perform private.sale_drop_offers(p_kind, p_listing, p_why);
  if s.method = 'round' then perform private.sale_put(p_kind, p_listing, 'offers', 'open', null, null, null, null);
  else perform private.sale_put(p_kind, p_listing, s.method, 'withdrawn', null, null, null, null);
  end if;
end $$;

create function private.sale_close(p_kind text, p_listing uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject := private.sale_get(p_kind, p_listing); o public.private_offers;
begin
  if s.status = 'agreed' and s.due_at <= now() then
    select * into o from public.private_offers where id = s.leader for update;
    if found and o.held > 0 then
      perform private.treasury_post(s.country, o.held, 'sale_forfeit', o.id::text);
      update public.private_offers set held = 0 where id = o.id;
    end if;
    update public.private_offers set status = 'declined', answered_at = now() where id = s.leader;
    perform private.sale_tell(o.buyer_id, o.id, 'forfeit', 'Down payment lost', 'The rest for ' || s.title || ' was not paid in time.', 'bad');
    perform private.sale_put(p_kind, p_listing, s.method, 'withdrawn', null, null, null, null);
    return;
  end if;
  if s.status <> 'open' or s.method not in ('round', 'auction') or s.ends_at is null or s.ends_at > now() then return; end if;
  if s.leader is null then
    perform private.sale_reset(p_kind, p_listing, 'No bids');
  elsif s.bid >= coalesce(s.reserve, s.asking) then
    begin
      perform private.sale_award(p_kind, p_listing, s.leader);
    exception when others then
      if sqlerrm not in ('gone', 'not_held', 'outside_band', 'insufficient_funds', 'wrong_design') then raise; end if;
      perform private.sale_reset(p_kind, p_listing, 'The sale could not go through');
    end;
  elsif s.ends_at + make_interval(hours => private.pm_num('sale.seller_hours')::int) <= now() then
    perform private.sale_reset(p_kind, p_listing, 'The seller did not take the highest bid');
  end if;
end $$;

create function private.sales_tick() returns int language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select id from public.home_listings
            where (status = 'open' and ends_at <= now()) or (status = 'agreed' and due_at <= now()) order by coalesce(due_at, ends_at) limit 100 loop
    perform private.sale_close('home', r.id);
    n := n + 1;
  end loop;
  return n;
end $$;

create function private.sale_view(p_kind text, p_listing uuid, uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject := private.sale_get(p_kind, p_listing); v numeric; mine public.private_offers; top public.private_offers; selling boolean; price numeric;
begin
  selling := s.seller = uid;
  begin v := private.sale_value(p_kind, p_listing); exception when others then v := null; end;
  select * into mine from public.private_offers where buyer_id = uid and kind = p_kind and target = p_listing::text order by (status in ('open', 'countered', 'won')) desc, created_at desc, holds desc limit 1;
  if s.leader is not null then select * into top from public.private_offers where id = s.leader; end if;
  price := s.bid;
  return jsonb_build_object('listingID', p_listing, 'title', s.title, 'method', s.method, 'status', s.status, 'selling', selling, 'asking', s.asking,
    'custom', coalesce((select method from private.sale_customs where country_code = s.country), 'offers'),
    'low', round(v * private.pm_num('home.band_low'), 2), 'high', round(v * private.pm_num('home.band_high'), 2),
    'bid', s.bid, 'leading', top.buyer_id is not distinct from uid, 'myMax', case when top.buyer_id = uid then top.max_amount end,
    'nextBid', case when s.method in ('round', 'auction') then
       case when s.bid is null then case when s.method = 'auction' then s.asking else round(v * private.pm_num('home.band_low'), 2) end
            else s.bid + private.auction_step(floor(s.bid)::bigint) end end,
    'belowReserve', case when selling and s.leader is not null then s.bid < coalesce(s.reserve, s.asking) end,
    'reserve', case when selling then s.reserve end,
    'secondsLeft', case when s.status = 'open' and s.ends_at is not null then greatest(0, ceil(extract(epoch from s.ends_at - now()))) end,
    'paySecondsLeft', case when s.status = 'agreed' and (selling or top.buyer_id = uid) then greatest(0, ceil(extract(epoch from s.due_at - now()))) end,
    'restToPay', case when s.status = 'agreed' and top.buyer_id = uid then s.bid - top.held end,
    'mine', case when mine.id is not null and mine.status in ('open', 'countered') and mine.max_amount is null
                 then jsonb_build_object('id', mine.id, 'amount', mine.amount, 'counter', mine.counter, 'status', mine.status) end,
    'offers', case when selling then coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', private.display_name(o.buyer_id), 'amount', o.amount,
                        'counter', o.counter, 'status', o.status) order by o.amount desc, o.created_at)
                  from public.private_offers o where o.kind = p_kind and o.target = p_listing::text and o.status in ('open', 'countered') and o.max_amount is null), '[]'::jsonb)
              else '[]'::jsonb end);
end $$;

create function private.sale_visible(p_kind text, p_listing uuid, uid uuid) returns private.sale_subject language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject;
begin
  perform private.sale_close(p_kind, p_listing);
  s := private.sale_get(p_kind, p_listing);
  if s.seller <> uid then
    if private.is_blocked_between(uid, s.seller) and not exists (select 1 from public.private_offers where id = s.leader and buyer_id = uid) then
      raise exception 'not_found' using errcode = 'P0001';
    end if;
    if s.method = 'private' and s.to_id is distinct from uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  end if;
  return s;
end $$;

create function public.sale_state(p_kind text, p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  perform private.sale_visible(p_kind, p_listing, uid);
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create function public.sale_choose(p_kind text, p_listing uuid, p_method text, p_to uuid default null, p_reserve numeric default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject; custom text; v numeric; ends timestamptz;
begin
  perform private.require_free(uid, 'trade');
  if p_method is null or p_method not in ('offers', 'round', 'auction', 'private') or p_kind <> 'home' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  s := private.sale_get(p_kind, p_listing);
  if s.seller <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if s.status <> 'open' then raise exception 'gone' using errcode = 'P0001'; end if;
  if s.method = p_method and s.to_id is not distinct from p_to and s.reserve is not distinct from p_reserve then return private.sale_view(p_kind, p_listing, uid); end if;
  if s.leader is not null or exists (select 1 from public.private_offers where kind = p_kind and target = p_listing::text and status in ('open', 'countered')) then
    raise exception 'has_bids' using errcode = 'P0001';
  end if;
  v := private.sale_value(p_kind, p_listing);
  select method into custom from private.sale_customs where country_code = s.country;
  if p_method in ('round', 'auction') and custom is distinct from p_method then raise exception 'not_the_custom' using errcode = 'P0001'; end if;
  if p_reserve is not null and not private.sale_in_band(p_reserve, v) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if p_method = 'private' then
    if p_to is null or not exists (select 1 from public.profiles where id = p_to and deleted_at is null) or private.is_computer(p_to) then
      raise exception 'not_found' using errcode = 'P0001';
    end if;
    perform private.sale_parties(uid, p_to);
  elsif p_to is not null then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  ends := case p_method when 'round' then now() + make_interval(hours => private.pm_num('sale.round_hours')::int)
                        when 'auction' then now() + make_interval(hours => private.pm_num('sale.auction_hours')::int) end;
  update public.home_listings set to_id = p_to, reserve = case when p_method in ('round', 'auction') then coalesce(round(p_reserve, 2), price) end where id = p_listing;
  perform private.sale_put(p_kind, p_listing, p_method, 'open', null, null, ends, null);
  if p_method = 'private' then
    perform private.sale_tell(p_to, p_listing, 'private', 'A home for you', private.display_name(uid) || ' offers you ' || s.title || ' in private.', 'good');
  end if;
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create function public.sale_offer(p_kind text, p_listing uuid, p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject; o public.private_offers; prev public.private_offers; price numeric; made uuid;
begin
  perform private.require_free(uid, 'trade');
  if p_amount is null or p_amount <= 0 or p_amount > 1250000000 or p_request is null then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  select * into o from public.private_offers where buyer_id = uid and request_id = p_request;
  if found then return private.sale_view(p_kind, p_listing, uid) || jsonb_build_object('duplicate', true); end if;
  perform private.supply_limit(uid, 'sale_offer', 30);
  s := private.sale_visible(p_kind, p_listing, uid);
  if s.status <> 'open' or s.expires_at <= now() then raise exception 'gone' using errcode = 'P0001'; end if;
  if s.method not in ('offers', 'private') then raise exception 'bidding' using errcode = 'P0001'; end if;
  perform private.sale_parties(s.seller, uid);
  price := round(p_amount, 2);
  if not private.sale_in_band(price, private.sale_value(p_kind, p_listing)) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  select * into prev from public.private_offers where buyer_id = uid and kind = p_kind and target = p_listing::text and status in ('open', 'countered') for update;
  if prev.id is not null then
    perform private.offer_release(prev.id);
    update public.private_offers set status = 'withdrawn', answered_at = now() where id = prev.id;
  end if;
  if (select count(*) from public.private_offers where buyer_id = uid and status in ('open', 'countered', 'agreed')) >= 10 then raise exception 'too_many_offers' using errcode = 'P0001'; end if;
  insert into public.private_offers (buyer_id, seller_id, kind, target, title, currency, amount, expires_at, request_id)
    values (uid, s.seller, p_kind, p_listing::text, s.title, s.currency, price, least(s.expires_at, now() + make_interval(days => private.pm_num('sale.offer_days')::int)), p_request)
    returning id into made;
  perform private.sale_hold(made, price);
  perform private.sale_tell(s.seller, made, 'new', 'New offer', private.display_name(uid) || ' made an offer for ' || s.title || '.', 'good');
  if s.method = 'offers' and (select count(*) from public.private_offers where kind = p_kind and target = p_listing::text and status in ('open', 'countered')) >= 2 then
    perform private.sale_start_round(p_kind, p_listing);
  end if;
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create function public.sale_bid(p_kind text, p_listing uuid, p_max numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject; lead public.private_offers; top numeric; price numeric; v numeric; start numeric; made uuid;
        share numeric; ends timestamptz; extend interval := make_interval(mins => private.pm_num('sale.extend_minutes')::int); wins boolean := true;
begin
  perform private.require_free(uid, 'trade');
  if p_max is null or p_max <= 0 or p_max > 1250000000 or p_request is null then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  if exists (select 1 from public.private_offers where buyer_id = uid and request_id = p_request) then
    return private.sale_view(p_kind, p_listing, uid) || jsonb_build_object('duplicate', true);
  end if;
  perform private.supply_limit(uid, 'sale_bid', 60);
  s := private.sale_visible(p_kind, p_listing, uid);
  if s.status <> 'open' or s.ends_at is null or s.ends_at <= now() then raise exception 'closed' using errcode = 'P0001'; end if;
  if s.method not in ('round', 'auction') then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  perform private.sale_parties(s.seller, uid);
  v := private.sale_value(p_kind, p_listing);
  top := round(p_max, 2);
  if not private.sale_in_band(top, v) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  share := case when s.method = 'auction' then private.pm_num('sale.deposit') else 1 end;
  if s.leader is not null then select * into lead from public.private_offers where id = s.leader for update; end if;
  if private.money_balance(uid) + (case when lead.buyer_id = uid then lead.held else 0 end) < round(top * share, 2) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  if lead.id is null then
    start := case when s.method = 'auction' then s.asking else round(v * private.pm_num('home.band_low'), 2) end;
    if top < start then raise exception 'bid_too_low' using errcode = 'P0001'; end if;
    price := start;
  elsif lead.buyer_id = uid then
    if top <= lead.max_amount then raise exception 'bid_too_low' using errcode = 'P0001'; end if;
    price := s.bid;
  else
    if top < s.bid + private.auction_step(floor(s.bid)::bigint) then raise exception 'bid_too_low' using errcode = 'P0001'; end if;
    if top > lead.max_amount then
      price := least(top, lead.max_amount + private.auction_step(floor(lead.max_amount)::bigint));
    else
      price := least(lead.max_amount, top + private.auction_step(floor(top)::bigint));
      wins := false;
    end if;
  end if;
  ends := case when s.ends_at - now() < extend then now() + extend else s.ends_at end;
  if not wins then
    perform private.sale_put(p_kind, p_listing, s.method, 'open', price, s.leader, ends, null);
    update public.private_offers set expires_at = ends + make_interval(hours => private.pm_num('sale.seller_hours')::int) + interval '1 day' where id = s.leader;
    return private.sale_view(p_kind, p_listing, uid) || jsonb_build_object('outbid', true);
  end if;
  if lead.id is not null then
    perform private.offer_release(lead.id);
    update public.private_offers set status = 'declined', answered_at = now() where id = lead.id;
    if lead.buyer_id <> uid then perform private.sale_tell(lead.buyer_id, lead.id, 'outbid', 'You were outbid', 'Someone bid more for ' || s.title || '.', 'n'); end if;
  end if;
  insert into public.private_offers (buyer_id, seller_id, kind, target, title, currency, amount, max_amount, expires_at, request_id)
    values (uid, s.seller, p_kind, p_listing::text, s.title, s.currency, price, top, ends + make_interval(hours => private.pm_num('sale.seller_hours')::int) + interval '1 day', p_request)
    returning id into made;
  perform private.sale_hold(made, round(top * share, 2));
  perform private.sale_put(p_kind, p_listing, s.method, 'open', price, made, ends, null);
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create function public.sale_answer(p_offer uuid, p_action text, p_counter numeric default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.private_offers; s private.sale_subject; selling boolean; price numeric; lid uuid;
begin
  if p_offer is null or p_action is null or p_action not in ('accept', 'decline', 'counter', 'accept_counter', 'decline_counter', 'withdraw') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  select * into o from public.private_offers where id = p_offer and kind in ('home', 'plot', 'building') and max_amount is null and (buyer_id = uid or seller_id = uid);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  lid := o.target::uuid;
  perform pg_advisory_xact_lock(hashtextextended('sale.' || lid::text, 0));
  s := private.sale_get(o.kind, lid);
  select * into o from public.private_offers where id = p_offer for update;
  selling := o.seller_id = uid;
  if selling <> (p_action in ('accept', 'decline', 'counter')) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.max_amount is not null or not (case p_action
       when 'accept' then o.status = 'open'
       when 'decline' then o.status in ('open', 'countered')
       when 'counter' then o.status = 'open' and o.counter is null
       when 'withdraw' then o.status in ('open', 'countered')
       else o.status = 'countered' end) or o.expires_at <= now() then
    return private.sale_view(o.kind, lid, uid) || jsonb_build_object('repeated', true);
  end if;
  if p_action in ('decline', 'withdraw', 'decline_counter') then
    perform private.offer_release(o.id);
    update public.private_offers set status = case when p_action = 'withdraw' then 'withdrawn' else 'declined' end, answered_at = now() where id = o.id;
    if selling then perform private.sale_tell(o.buyer_id, o.id, 'declined', 'Offer declined', 'Your money for ' || o.title || ' is back.', 'n');
    else perform private.sale_tell(o.seller_id, o.id, 'withdrawn', 'Offer taken back', 'An offer for ' || o.title || ' is gone.', 'n');
    end if;
  else
    perform private.require_free(uid, 'trade');
    if s.status <> 'open' or s.method not in ('offers', 'private') then raise exception 'gone' using errcode = 'P0001'; end if;
    perform private.sale_parties(o.seller_id, o.buyer_id);
    if p_action = 'counter' then
      price := round(p_counter, 2);
      if price is null or price <= o.amount or not private.sale_in_band(price, private.sale_value(o.kind, lid)) then raise exception 'outside_band' using errcode = 'P0001'; end if;
      update public.private_offers set status = 'countered', counter = price where id = o.id;
      perform private.sale_tell(o.buyer_id, o.id, 'countered', 'Another price', 'The seller asks another price for ' || o.title || '.', 'good');
    else
      price := case when p_action = 'accept_counter' then o.counter else o.amount end;
      perform private.offer_release(o.id);
      update public.private_offers set status = 'accepted', amount = price, answered_at = now() where id = o.id;
      perform private.sale_transfer(o.kind, lid, o.buyer_id, price, o.id);
      perform private.sale_tell(o.buyer_id, o.id, 'accepted', 'Offer accepted', o.title || ' is yours.', 'good');
    end if;
  end if;
  return private.sale_view(o.kind, lid, uid);
end $$;

create function public.sale_seller(p_kind text, p_listing uuid, p_action text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject;
begin
  if p_action is null or p_action not in ('accept', 'refuse') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  perform private.sale_close(p_kind, p_listing);
  s := private.sale_get(p_kind, p_listing);
  if s.seller <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if s.status <> 'open' or s.method not in ('round', 'auction') or s.leader is null then return private.sale_view(p_kind, p_listing, uid) || jsonb_build_object('repeated', true); end if;
  if s.bid >= coalesce(s.reserve, s.asking) then raise exception 'binding' using errcode = 'P0001'; end if;
  if p_action = 'refuse' then
    perform private.sale_reset(p_kind, p_listing, 'The seller refused the bids');
  else
    perform private.require_free(uid, 'trade');
    perform private.sale_award(p_kind, p_listing, s.leader);
  end if;
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create function public.sale_pay(p_kind text, p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject; o public.private_offers;
begin
  perform private.require_free(uid, 'trade');
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  perform private.sale_close(p_kind, p_listing);
  s := private.sale_get(p_kind, p_listing);
  select * into o from public.private_offers where kind = p_kind and target = p_listing::text and buyer_id = uid and status in ('won', 'accepted') and max_amount is not null
    order by created_at desc, holds desc limit 1 for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status = 'accepted' and s.status = 'sold' then return private.sale_view(p_kind, p_listing, uid) || jsonb_build_object('repeated', true); end if;
  if o.status <> 'won' or s.status <> 'agreed' then raise exception 'closed' using errcode = 'P0001'; end if;
  perform private.offer_release(o.id);
  update public.private_offers set status = 'accepted', answered_at = now() where id = o.id;
  perform private.sale_transfer(p_kind, p_listing, uid, s.bid, o.id);
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create or replace function public.home_withdraw(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings;
begin
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  select * into l from public.home_listings where id = p_listing and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status = 'open' and l.method in ('round', 'auction') and l.leader_offer is not null and l.bid >= coalesce(l.reserve, l.price) then
    raise exception 'binding' using errcode = 'P0001';
  end if;
  update public.home_listings set status = 'withdrawn' where id = p_listing and status = 'open' returning * into l;
  select * into l from public.home_listings where id = p_listing;
  return private.home_json(l);
end $$;

create or replace function private.home_json(l public.home_listings) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'buildingID', l.building_id, 'class', l.class, 'design', l.design, 'countryCode', l.country_code, 'city', l.city, 'title', l.title,
    'price', l.price, 'value', l.value, 'status', l.status, 'seller', private.display_name(l.seller_id), 'mine', l.seller_id = auth.uid(), 'package', l.package,
    'method', l.method, 'bid', l.bid);
$$;

create or replace function public.home_browse(p_country text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.home_json(x) order by x.created_at desc) from
    (select * from public.home_listings l where l.status = 'open' and l.expires_at > now() and l.seller_id <> uid
       and (l.method <> 'private' or l.to_id = uid)
       and (p_country is null or l.country_code = p_country or l.to_id = uid) and not private.is_blocked_between(uid, l.seller_id)
     order by (l.to_id = uid) desc nulls last, l.created_at desc limit 50) x), '[]'::jsonb);
end $$;

create or replace function public.home_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r record;
begin
  for r in select distinct l.id from public.home_listings l left join public.private_offers o on o.kind = 'home' and o.target = l.id::text
            where (l.seller_id = uid or o.buyer_id = uid) and ((l.status = 'open' and l.ends_at <= now()) or (l.status = 'agreed' and l.due_at <= now())) loop
    perform private.sale_close('home', r.id);
  end loop;
  return coalesce((select jsonb_agg(private.home_json(x) order by x.created_at desc) from
    (select * from public.home_listings h where (h.seller_id = uid and h.status in ('open', 'agreed', 'sold')) or (h.buyer_id = uid and h.status = 'sold' and h.bought_building_id is null)
        or exists (select 1 from public.private_offers o where o.kind = 'home' and o.target = h.id::text and o.buyer_id = uid and o.status in ('open', 'countered', 'won') and h.status in ('open', 'agreed'))
     order by h.created_at desc limit 50) x), '[]'::jsonb);
end $$;

do $$
declare f text;
begin
  foreach f in array array['sale_state(text, uuid)', 'sale_choose(text, uuid, text, uuid, numeric)', 'sale_offer(text, uuid, numeric, uuid)', 'sale_bid(text, uuid, numeric, uuid)',
    'sale_answer(uuid, text, numeric)', 'sale_seller(text, uuid, text)', 'sale_pay(text, uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'private' and p.proname like 'sale\_%' or n.nspname = 'private' and p.proname = 'sales_tick' loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-sales', '*/5 * * * *', 'select private.sales_tick()');
  end if;
exception when others then
  raise notice 'pg_cron could not be scheduled: %', sqlerrm;
end $$;
