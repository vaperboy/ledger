alter table public.player_market_listings add column method text not null default 'offers' check (method in ('offers', 'round', 'auction', 'private'));
alter table public.player_market_listings add column to_id uuid references public.profiles (id) on delete cascade;
alter table public.player_market_listings add column reserve numeric(18, 2) check (reserve > 0);
alter table public.player_market_listings add column top_bid numeric(18, 2) check (top_bid > 0);
alter table public.player_market_listings add column leader_offer uuid references public.private_offers (id) on delete set null;
alter table public.player_market_listings add column ends_at timestamptz;
alter table public.player_market_listings add column due_at timestamptz;
alter table public.player_market_listings add column forced boolean not null default false;
alter table public.player_market_listings drop constraint player_market_listings_status_check;
alter table public.player_market_listings add constraint player_market_listings_status_check check (status in ('live', 'agreed', 'sold', 'withdrawn', 'expired'));
create index player_market_listings_sale on public.player_market_listings (status, ends_at, due_at) where ends_at is not null;
create index player_market_listings_to on public.player_market_listings (to_id) where to_id is not null;
create index player_market_listings_leader on public.player_market_listings (leader_offer) where leader_offer is not null;
alter table public.home_listings add column forced boolean not null default false;
alter table public.player_market_listings add column package jsonb check (package is null or (jsonb_typeof(package) = 'object' and pg_column_size(package) <= 40000));

do $$
declare def text; a text; b text;
begin
  def := pg_get_functiondef('public.player_market_buy(uuid, uuid, integer, boolean)'::regprocedure);
  a := 'FUNCTION public.player_market_buy(';
  if position(a in def) = 0 then raise exception 'player_market_buy changed: name'; end if;
  def := replace(def, a, 'FUNCTION private.pm_buy_as(p_buyer uuid, ');
  foreach a in array array['uid uuid := private.require_player();', 'perform private.require_free(uid, ''trade'');', 'if not private.pm_in_band(l.unit_price, reference) then'] loop
    if position(a in def) = 0 then raise exception 'player_market_buy changed: %', a; end if;
  end loop;
  def := replace(def, 'uid uuid := private.require_player();', 'uid uuid := p_buyer;');
  def := replace(def, 'perform private.require_free(uid, ''trade'');', '');
  def := replace(def, 'if not private.pm_in_band(l.unit_price, reference) then', 'if not l.forced and not private.pm_in_band(l.unit_price, reference) then');
  a := '''transitDays'', days, ''title'', ''Bought''';
  if position(a in def) = 0 then raise exception 'player_market_buy changed: note'; end if;
  def := replace(def, a, '''transitDays'', days, ''package'', l.package, ''title'', ''Bought''');
  execute def;

  def := pg_get_functiondef('private.holdings_reconcile(uuid, jsonb)'::regprocedure);
  a := 'l.seller_id = uid and l.status = ''live'' and l.asset_keys';
  if position(a in def) = 0 then raise exception 'holdings_reconcile changed'; end if;
  execute replace(def, a, 'l.seller_id = uid and l.status in (''live'', ''agreed'') and l.asset_keys');

  def := pg_get_functiondef('public.player_market_buy(uuid, uuid, integer, boolean)'::regprocedure);
  a := '''transitDays'', days, ''title'', ''Bought''';
  def := replace(def, a, '''transitDays'', days, ''package'', l.package, ''title'', ''Bought''');
  a := 'if l.kind = ''buildingForRent'' then raise exception ''use_lease''';
  if position(a in def) = 0 then raise exception 'player_market_buy changed: rent'; end if;
  def := replace(def, a, 'if l.kind in (''plot'', ''buildingForSale'') then
    if l.method = ''private'' and l.to_id is distinct from uid then raise exception ''not_found'' using errcode = ''P0001''; end if;
    if l.method in (''round'', ''auction'') then raise exception ''bidding'' using errcode = ''P0001''; end if;
    if private.same_device(l.seller_id, uid) then raise exception ''same_device'' using errcode = ''P0001''; end if;
    perform private.sale_release_mine(case l.kind when ''plot'' then ''plot'' else ''building'' end, l.id, uid);
  end if;
  ' || a);
  execute def;

  def := pg_get_functiondef('public.player_market_browse(text, text, integer)'::regprocedure);
  a := 'where l.status = ''live'' and l.expires_at > now() and l.quantity > 0';
  if position(a in def) = 0 then raise exception 'player_market_browse changed'; end if;
  execute replace(def, a, a || ' and (l.method <> ''private'' or l.seller_id = uid or l.to_id = uid)');

  def := pg_get_functiondef('private.pm_listing_json(public.player_market_listings)'::regprocedure);
  a := '''status'', l.status,';
  if position(a in def) = 0 then raise exception 'pm_listing_json changed'; end if;
  execute replace(def, a, a || ' ''method'', l.method, ''forced'', l.forced, ''title'', l.package ->> ''title'',');

  def := pg_get_functiondef('private.home_listed_elsewhere(uuid, bigint)'::regprocedure);
  a := 'm.status = ''live''';
  if position(a in def) = 0 then raise exception 'home_listed_elsewhere changed'; end if;
  execute replace(def, a, 'm.status in (''live'', ''agreed'')');

  def := pg_get_functiondef('private.city_listed(uuid, text, bigint)'::regprocedure);
  a := 'l.status = ''live''';
  if position(a in def) = 0 then raise exception 'city_listed changed'; end if;
  execute replace(def, a, 'l.status in (''live'', ''agreed'')');

  def := pg_get_functiondef('public.player_market_withdraw(uuid)'::regprocedure);
  a := 'if l.status = ''live'' then';
  if position(a in def) = 0 then raise exception 'player_market_withdraw changed'; end if;
  execute replace(def, a, 'if l.status = ''live'' and l.forced then raise exception ''forced_sale'' using errcode = ''P0001''; end if;
  if l.status = ''live'' and l.method in (''round'', ''auction'') and l.leader_offer is not null and l.top_bid >= coalesce(l.reserve, l.unit_price) then
    raise exception ''binding'' using errcode = ''P0001'';
  end if;
  ' || a);

  def := pg_get_functiondef('public.home_withdraw(uuid)'::regprocedure);
  a := 'if l.status = ''open'' and l.method';
  if position(a in def) = 0 then raise exception 'home_withdraw changed'; end if;
  execute replace(def, a, 'if l.status = ''open'' and l.forced then raise exception ''forced_sale'' using errcode = ''P0001''; end if;
  ' || a);
end $$;

create function private.sale_release_mine(p_kind text, p_listing uuid, p_buyer uuid) returns void language plpgsql security definer set search_path = '' as $$
declare own uuid;
begin
  for own in select id from public.private_offers where buyer_id = p_buyer and kind = p_kind and target = p_listing::text and status in ('open', 'countered') loop
    perform private.offer_release(own);
    update public.private_offers set status = 'accepted', answered_at = now() where id = own;
  end loop;
end $$;

create function private.sale_place_kind(k text) returns text language sql immutable set search_path = '' as $$
  select case k when 'plot' then 'plot' when 'buildingForSale' then 'building' end;
$$;

create function private.sale_forced(p_kind text, p_listing uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(case when p_kind = 'home' then (select forced from public.home_listings where id = p_listing)
    else (select forced from public.player_market_listings where id = p_listing) end, false);
$$;

create function private.sale_band(p_kind text, p_listing uuid, out low numeric, out high numeric) language plpgsql stable security definer set search_path = '' as $$
declare v numeric := private.sale_value(p_kind, p_listing); forced boolean := private.sale_forced(p_kind, p_listing);
begin
  low := v * case when forced then private.pm_num('sale.forced_share') when p_kind = 'home' then private.pm_num('home.band_low') else private.pm_num('band.low') end;
  high := v * case when p_kind = 'home' then private.pm_num('home.band_high') else private.pm_num('band.high') end;
end $$;

create function private.sale_fits(p_kind text, p_listing uuid, p_price numeric) returns boolean language sql stable security definer set search_path = '' as $$
  select p_price >= b.low - 0.005 and p_price <= b.high + 0.005 from private.sale_band(p_kind, p_listing) b;
$$;

create function private.sale_people(p_seller uuid, p_buyer uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_seller = p_buyer or private.linked(p_seller, p_buyer) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  perform private.company_seen(p_buyer);
  if private.same_device(p_seller, p_buyer) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(p_seller, p_buyer) then raise exception 'not_found' using errcode = 'P0001'; end if;
end $$;

create function private.sale_may(p_kind text, p_seller uuid, p_buyer uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_kind = 'home' then perform private.sale_parties(p_seller, p_buyer);
  else perform private.sale_people(p_seller, p_buyer);
  end if;
end $$;

insert into public.player_market_rules (key, value, minimum, maximum) values ('sale.forced_share', 0.75, 0.5, 1) on conflict (key) do nothing;

create or replace function private.sale_get(p_kind text, p_listing uuid) returns private.sale_subject language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject;
begin
  if p_kind = 'home' then
    select seller_id, title, price, currency, country_code, method, status, to_id, reserve, bid, leader_offer, ends_at, due_at, expires_at
      into s from public.home_listings where id = p_listing for update;
  elsif p_kind in ('plot', 'building') then
    select seller_id, case p_kind when 'plot' then 'Plot in ' else 'Building in ' end || country_code, unit_price, currency, country_code, method,
      case status when 'live' then 'open' else status end, to_id, reserve, top_bid, leader_offer, ends_at, due_at, expires_at
      into s from public.player_market_listings where id = p_listing and private.sale_place_kind(kind) = p_kind for update;
  end if;
  if s.seller is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  return s;
end $$;

create or replace function private.sale_put(p_kind text, p_listing uuid, p_method text, p_status text, p_bid numeric, p_leader uuid, p_ends timestamptz, p_due timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_kind = 'home' then
    update public.home_listings set method = p_method, status = p_status, bid = p_bid, leader_offer = p_leader, ends_at = p_ends, due_at = p_due,
      expires_at = greatest(expires_at, coalesce(p_ends, p_due, expires_at) + interval '7 days')
     where id = p_listing;
  else
    update public.player_market_listings set method = p_method, status = case p_status when 'open' then 'live' else p_status end, top_bid = p_bid, leader_offer = p_leader,
      ends_at = p_ends, due_at = p_due, expires_at = greatest(expires_at, coalesce(p_ends, p_due, expires_at) + interval '7 days'),
      closed_at = case when p_status in ('sold', 'withdrawn', 'expired') then now() else closed_at end
     where id = p_listing;
  end if;
end $$;

create or replace function private.sale_value(p_kind text, p_listing uuid) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare l public.home_listings; m public.player_market_listings;
begin
  if p_kind = 'home' then
    select * into l from public.home_listings where id = p_listing;
    return private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
  end if;
  select * into m from public.player_market_listings where id = p_listing and private.sale_place_kind(kind) = p_kind;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.pm_holdings_reference(m.seller_id, m.kind, m.asset_keys);
end $$;

create or replace function private.sale_drop_offers(p_kind text, p_listing uuid, p_why text) returns void language plpgsql security definer set search_path = '' as $$
declare o record;
begin
  for o in select id, buyer_id, title from public.private_offers
            where kind = p_kind and target = p_listing::text and status in ('open', 'countered', 'agreed', 'won') order by id for update loop
    update public.private_offers set seller_id = null where id = o.id and not exists (select 1 from public.profiles where id = seller_id);
    perform private.offer_release(o.id);
    update public.private_offers set status = 'declined', answered_at = now() where id = o.id;
    perform private.sale_tell(o.buyer_id, o.id, 'closed', p_why, 'Your money for ' || o.title || ' is back.', 'n');
  end loop;
end $$;

create function private.sale_on_place_closed() returns trigger language plpgsql security definer set search_path = '' as $$
declare k text := private.sale_place_kind(old.kind);
begin
  if tg_op = 'DELETE' then
    if k is not null then perform private.sale_drop_offers(k, old.id, 'The sale was taken off'); end if;
    return old;
  end if;
  if k is not null and old.status in ('live', 'agreed') and new.status not in ('live', 'agreed') then
    perform private.sale_drop_offers(k, new.id, case when new.status = 'sold' then 'Sold to another player' else 'The sale was taken off' end);
  end if;
  return new;
end $$;
create trigger sale_on_place_closed after update of status on public.player_market_listings for each row execute function private.sale_on_place_closed();
create trigger sale_on_place_deleted before delete on public.player_market_listings for each row execute function private.sale_on_place_closed();

create function private.sale_one_per_place() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.player_market_listings where seller_id = new.seller_id and status = 'agreed' and asset_keys && new.asset_keys) then
    raise exception 'already_listed' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger sale_one_per_place before insert on public.player_market_listings for each row execute function private.sale_one_per_place();

create or replace function private.sale_transfer(p_kind text, p_listing uuid, p_buyer uuid, p_price numeric, p_request uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.home_listings; fee numeric; v numeric; m public.player_market_listings;
begin
  if p_kind in ('plot', 'building') then
    select * into m from public.player_market_listings where id = p_listing and private.sale_place_kind(kind) = p_kind for update;
    if not found or m.status not in ('live', 'agreed') then raise exception 'gone' using errcode = 'P0001'; end if;
    if not private.sale_fits(p_kind, p_listing, p_price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    update public.player_market_listings set status = 'live', unit_price = round(p_price, 2), expires_at = greatest(expires_at, now() + interval '1 hour') where id = p_listing;
    perform private.pm_buy_as(p_buyer, p_listing, p_request);
    select * into m from public.player_market_listings where id = p_listing;
    if m.forced then perform private.sale_forced_place_done(m); end if;
    return;
  end if;
  if p_kind <> 'home' then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.home_listings where id = p_listing for update;
  if not found or l.status not in ('open', 'agreed') then raise exception 'gone' using errcode = 'P0001'; end if;
  v := private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
  if not private.sale_fits('home', p_listing, p_price) then raise exception 'outside_band' using errcode = 'P0001', detail = round(v, 2)::text; end if;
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

create or replace function private.sale_view(p_kind text, p_listing uuid, uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s private.sale_subject := private.sale_get(p_kind, p_listing); low numeric; high numeric; mine public.private_offers; top public.private_offers; selling boolean; price numeric;
begin
  selling := s.seller = uid;
  begin select b.low, b.high into low, high from private.sale_band(p_kind, p_listing) b; exception when others then low := null; end;
  select * into mine from public.private_offers where buyer_id = uid and kind = p_kind and target = p_listing::text order by (status in ('open', 'countered', 'won')) desc, created_at desc, holds desc limit 1;
  if s.leader is not null then select * into top from public.private_offers where id = s.leader; end if;
  price := s.bid;
  return jsonb_build_object('listingID', p_listing, 'title', s.title, 'method', s.method, 'status', s.status, 'selling', selling, 'asking', s.asking,
    'custom', coalesce((select method from private.sale_customs where country_code = s.country), 'offers'),
    'low', round(low, 2), 'high', round(high, 2), 'kind', p_kind, 'forced', private.sale_forced(p_kind, p_listing),
    'bid', s.bid, 'leading', top.buyer_id is not distinct from uid, 'myMax', case when top.buyer_id = uid then top.max_amount end,
    'nextBid', case when s.method in ('round', 'auction') then
       case when s.bid is null then case when s.method = 'auction' then s.asking else round(low, 2) end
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

create or replace function public.sale_choose(p_kind text, p_listing uuid, p_method text, p_to uuid default null, p_reserve numeric default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject; custom text; ends timestamptz;
begin
  perform private.require_free(uid, 'trade');
  if p_method is null or p_method not in ('offers', 'round', 'auction', 'private') or p_kind not in ('home', 'plot', 'building') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sale.' || p_listing::text, 0));
  s := private.sale_get(p_kind, p_listing);
  if s.seller <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if s.status <> 'open' then raise exception 'gone' using errcode = 'P0001'; end if;
  if private.sale_forced(p_kind, p_listing) then raise exception 'forced_sale' using errcode = 'P0001'; end if;
  if s.method = p_method and s.to_id is not distinct from p_to and s.reserve is not distinct from p_reserve then return private.sale_view(p_kind, p_listing, uid); end if;
  if s.leader is not null or exists (select 1 from public.private_offers where kind = p_kind and target = p_listing::text and status in ('open', 'countered')) then
    raise exception 'has_bids' using errcode = 'P0001';
  end if;
  select method into custom from private.sale_customs where country_code = s.country;
  if p_method in ('round', 'auction') and custom is distinct from p_method then raise exception 'not_the_custom' using errcode = 'P0001'; end if;
  if p_reserve is not null and not private.sale_fits(p_kind, p_listing, p_reserve) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if p_method = 'private' then
    if p_to is null or not exists (select 1 from public.profiles where id = p_to and deleted_at is null) or private.is_computer(p_to) then
      raise exception 'not_found' using errcode = 'P0001';
    end if;
    perform private.sale_may(p_kind, uid, p_to);
  elsif p_to is not null then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  ends := case p_method when 'round' then now() + make_interval(hours => private.pm_num('sale.round_hours')::int)
                        when 'auction' then now() + make_interval(hours => private.pm_num('sale.auction_hours')::int) end;
  if p_kind = 'home' then
    update public.home_listings set to_id = p_to, reserve = case when p_method in ('round', 'auction') then coalesce(round(p_reserve, 2), price) end where id = p_listing;
  else
    update public.player_market_listings set to_id = p_to, reserve = case when p_method in ('round', 'auction') then coalesce(round(p_reserve, 2), unit_price) end where id = p_listing;
  end if;
  perform private.sale_put(p_kind, p_listing, p_method, 'open', null, null, ends, null);
  if p_method = 'private' then
    perform private.sale_tell(p_to, p_listing, 'private', case p_kind when 'home' then 'A home for you' else 'A place for you' end, private.display_name(uid) || ' offers you ' || s.title || ' in private.', 'good');
  end if;
  return private.sale_view(p_kind, p_listing, uid);
end $$;

create or replace function public.sale_offer(p_kind text, p_listing uuid, p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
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
  perform private.sale_may(p_kind, s.seller, uid);
  price := round(p_amount, 2);
  if not private.sale_fits(p_kind, p_listing, price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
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

create or replace function public.sale_bid(p_kind text, p_listing uuid, p_max numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s private.sale_subject; lead public.private_offers; top numeric; price numeric; start numeric; made uuid;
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
  perform private.sale_may(p_kind, s.seller, uid);
  top := round(p_max, 2);
  if not private.sale_fits(p_kind, p_listing, top) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  share := case when s.method = 'auction' then private.pm_num('sale.deposit') else 1 end;
  if s.leader is not null then select * into lead from public.private_offers where id = s.leader for update; end if;
  if private.money_balance(uid) + (case when lead.buyer_id = uid then lead.held else 0 end) < round(top * share, 2) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  if lead.id is null then
    start := case when s.method = 'auction' then s.asking else round((select b.low from private.sale_band(p_kind, p_listing) b), 2) end;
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

create or replace function public.sale_answer(p_offer uuid, p_action text, p_counter numeric default null) returns jsonb language plpgsql security definer set search_path = '' as $$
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
    perform private.sale_may(o.kind, o.seller_id, o.buyer_id);
    if p_action = 'counter' then
      price := round(p_counter, 2);
      if price is null or price <= o.amount or not private.sale_fits(o.kind, lid, price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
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

create or replace function private.sales_tick() returns int language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select 'home' as kind, id, coalesce(due_at, ends_at) as at from public.home_listings
            where (status = 'open' and ends_at <= now()) or (status = 'agreed' and due_at <= now())
            union all
            select private.sale_place_kind(kind), id, coalesce(due_at, ends_at) from public.player_market_listings
            where private.sale_place_kind(kind) is not null and ((status = 'live' and ends_at <= now()) or (status = 'agreed' and due_at <= now()))
            order by at limit 100 loop
    perform pg_advisory_xact_lock(hashtextextended('sale.' || r.id::text, 0));
    perform private.sale_close(r.kind, r.id);
    n := n + 1;
  end loop;
  return n;
end $$;

create function public.sale_list_place(p_request uuid, p_kind text, p_item bigint, p_country text, p_price numeric, p_package jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made uuid;
begin
  if p_kind is null or p_kind not in ('plot', 'building') or p_item is null or p_request is null or p_package is null or jsonb_typeof(p_package) <> 'object'
     or p_package ->> 'k' is distinct from p_kind or jsonb_typeof(p_package -> 'd') is distinct from 'object' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  made := (public.player_market_create(case p_kind when 'plot' then 'plot' else 'buildingForSale' end, p_country, null,
    jsonb_build_array(jsonb_build_object('kind', p_kind, 'id', p_item)), 1, p_price, null, null, p_price, p_request) ->> 'id')::uuid;
  update public.player_market_listings set package = p_package where id = made and seller_id = uid and package is null;
  return (select private.pm_listing_json(l) from public.player_market_listings l where l.id = made);
end $$;
revoke all on function public.sale_list_place(uuid, text, bigint, text, numeric, jsonb) from public, anon;
grant execute on function public.sale_list_place(uuid, text, bigint, text, numeric, jsonb) to authenticated;

create function public.sale_places() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r record;
begin
  for r in select private.sale_place_kind(l.kind) as kind, l.id from public.player_market_listings l
            where private.sale_place_kind(l.kind) is not null and ((l.status = 'live' and l.ends_at <= now()) or (l.status = 'agreed' and l.due_at <= now()))
              and (l.seller_id = uid or exists (select 1 from public.private_offers o where o.target = l.id::text and o.buyer_id = uid)) loop
    perform private.sale_close(r.kind, r.id);
  end loop;
  return coalesce((select jsonb_agg(private.pm_listing_json(x) || jsonb_build_object('sellerName', private.display_name(x.seller_id), 'mine', x.seller_id = uid, 'computer', false) order by x.created_at desc) from
    (select * from public.player_market_listings l where private.sale_place_kind(l.kind) is not null and l.status in ('live', 'agreed')
       and (l.seller_id = uid or l.to_id = uid or exists (select 1 from public.private_offers o where o.kind in ('plot', 'building') and o.target = l.id::text and o.buyer_id = uid and o.status in ('open', 'countered', 'won')))
     order by l.created_at desc limit 50) x), '[]'::jsonb);
end $$;
revoke all on function public.sale_places() from public, anon;
grant execute on function public.sale_places() to authenticated;

do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'private' and (p.proname like 'sale\_%' or p.proname in ('sales_tick', 'pm_buy_as')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

drop function private.sale_in_band(numeric, numeric);
