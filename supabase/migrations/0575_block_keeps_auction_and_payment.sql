create or replace function private.sale_bound(p_kind text, p_listing uuid, p_buyer uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.private_offers o where o.kind = p_kind and o.target = p_listing::text and o.buyer_id = p_buyer)
    and coalesce(case when p_kind = 'home' then (select method from public.home_listings where id = p_listing)
      else (select method from public.player_market_listings where id = p_listing) end in ('round', 'auction'), false);
$$;

CREATE OR REPLACE FUNCTION private.sale_parties(p_seller uuid, p_buyer uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_seller = p_buyer or private.linked(p_seller, p_buyer) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  perform private.company_seen(p_buyer);
  if private.same_device(p_seller, p_buyer) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(p_seller, p_buyer) and coalesce(current_setting('ledger.bound_sale', true), '') <> p_seller::text || p_buyer::text then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.home_listings o where o.status = 'sold' and o.sold_at > now() - make_interval(days => private.pm_num('home.pair_days')::int)
              and ((o.seller_id = p_seller and o.buyer_id = p_buyer) or (o.seller_id = p_buyer and o.buyer_id = p_seller))) then
    raise exception 'pair_limit' using errcode = 'P0001';
  end if;
  if (select count(*) from public.home_listings o where o.seller_id = p_seller and o.status = 'sold' and o.sold_at > now() - interval '7 days') >= private.pm_num('home.sales_week') then
    raise exception 'sales_limit' using errcode = 'P0001';
  end if;
end $function$;

CREATE OR REPLACE FUNCTION private.sale_people(p_seller uuid, p_buyer uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_seller = p_buyer or private.linked(p_seller, p_buyer) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  perform private.company_seen(p_buyer);
  if private.same_device(p_seller, p_buyer) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(p_seller, p_buyer) and coalesce(current_setting('ledger.bound_sale', true), '') <> p_seller::text || p_buyer::text then raise exception 'not_found' using errcode = 'P0001'; end if;
end $function$;

CREATE OR REPLACE FUNCTION private.sale_visible(p_kind text, p_listing uuid, uid uuid)
 RETURNS private.sale_subject
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s private.sale_subject;
begin
  perform private.sale_close(p_kind, p_listing);
  s := private.sale_get(p_kind, p_listing);
  if s.seller <> uid then
    if private.is_blocked_between(uid, s.seller) and not private.sale_bound(p_kind, p_listing, uid) then
      raise exception 'not_found' using errcode = 'P0001';
    end if;
    if s.method = 'private' and s.to_id is distinct from uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  end if;
  return s;
end $function$;

CREATE OR REPLACE FUNCTION public.sale_bid(p_kind text, p_listing uuid, p_max numeric, p_request uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if private.sale_bound(p_kind, p_listing, uid) then perform set_config('ledger.bound_sale', s.seller::text || uid::text, true); end if;
  perform private.sale_may(p_kind, s.seller, uid);
  perform set_config('ledger.bound_sale', '', true);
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
end $function$;

CREATE OR REPLACE FUNCTION private.pm_buy_as(p_buyer uuid, p_listing uuid, p_request_id uuid, p_quantity integer DEFAULT NULL::integer, p_logistics boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := p_buyer;
  l public.player_market_listings;
  t public.player_market_trades;
  buyer_cc text;
  qty int;
  total numeric;
  fee numeric;
  days int := 0;
  reference numeric;
  subj text;
  seller_name text;
  buyer_name text;
  moved public.player_market_leases;
  lease_id text;
  asset_count int := 1;
  seller_cp boolean;
  buyer_cp boolean := private.is_computer(uid);
  moved_key text;
  new_id bigint;
  k text;
  mapping jsonb := '[]'::jsonb;
  held_value numeric;
  net numeric;
begin
  
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  if p_request_id is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if not private.is_computer(uid) and (select count(*) from public.player_market_trades where buyer_id = uid and created_at > now() - interval '1 hour') >= private.pm_num('rate.buy_hour') then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  select * into t from public.player_market_trades where buyer_id = uid and request_id = p_request_id;
  if found then
    return jsonb_build_object('tradeID', t.id, 'listingID', t.listing_id, 'quantity', t.quantity, 'unitPrice', t.unit_price, 'total', t.total, 'fee', t.fee, 'transitDays', t.transit_days, 'duplicate', true);
  end if;
  perform private.pm_expire_stale();
  select * into l from public.player_market_listings where id = p_listing for update;
  if not found or (private.is_blocked_between(uid, l.seller_id) and not private.sale_bound(case l.kind when 'plot' then 'plot' else 'building' end, l.id, uid)) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.expires_at <= now() or l.quantity <= 0 then raise exception 'listing_expired' using errcode = 'P0001'; end if;
  if l.seller_id = uid or private.linked(uid, l.seller_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if l.kind = 'buildingForRent' then raise exception 'use_lease' using errcode = 'P0001'; end if;
  if l.kind = 'goods' then
    qty := coalesce(p_quantity, l.quantity);
    if qty <= 0 or qty > l.quantity then raise exception 'quantity_unavailable' using errcode = 'P0001'; end if;
  else
    qty := l.quantity;
    if p_quantity is not null and p_quantity <> qty then raise exception 'quantity_unavailable' using errcode = 'P0001'; end if;
  end if;
  subj := private.pm_subject(l.kind, l.good);
  if l.kind in ('goods', 'equipmentOrVehicle') then
    reference := private.pm_reference_server(l.country_code, subj, l.age_years);
  else
    reference := private.pm_holdings_reference(l.seller_id, l.kind, l.asset_keys);
  end if;
  if l.kind = 'equipmentOrVehicle' then asset_count := jsonb_array_length(l.assets); reference := reference * asset_count; end if;
  if not l.forced and not private.pm_in_band(l.unit_price, reference) then raise exception 'outside_band' using errcode = 'P0001', detail = round(reference, 2)::text; end if;
  total := round(l.unit_price * qty, 2);
  fee := private.pm_fee(total);
  select country_code into buyer_cc from public.profiles where id = uid;
  if l.kind in ('goods', 'equipmentOrVehicle') then days := private.pm_transit_days(l.country_code, coalesce(buyer_cc, l.country_code), coalesce(p_logistics, false)); end if;
  seller_name := private.display_name(l.seller_id);
  buyer_name := private.display_name(uid);
  update public.player_market_listings set quantity = quantity - qty,
    status = case when quantity - qty = 0 then 'sold' else status end,
    closed_at = case when quantity - qty = 0 then now() else closed_at end where id = l.id;
  insert into public.player_market_trades (listing_id, seller_id, buyer_id, request_id, kind, country_code, subject, quantity, unit_price, total, fee, transit_days)
    values (l.id, l.seller_id, uid, p_request_id, l.kind, l.country_code, subj, qty, round(l.unit_price / asset_count, 2), total, fee, days) returning * into t;
  seller_cp := private.is_computer(l.seller_id);
  net := total - fee;
  if not buyer_cp then
    perform private.debit_player(uid, total, private.wallet_currency(uid), 'pm_buy', t.id::text, jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'seller', l.seller_id));
  end if;
  if not seller_cp then
    perform private.credit_player(l.seller_id, net, private.wallet_currency(l.seller_id), 'pm_sell', t.id::text, null, jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'buyer', uid, 'fee', fee));
  end if;
  if l.kind = 'goods' then
    select coalesce(sum(h.value) / nullif(sum(h.quantity), 0), 0) into held_value from public.player_holdings h where h.owner_id = l.seller_id and h.kind = 'stockLot' and h.good = l.good;
    perform private.holding_take_stock(l.seller_id, l.good, qty);
    if not buyer_cp then perform private.holding_give_stock(uid, l.good, qty, round(held_value * qty, 2), t.id); end if;
  else
    foreach k in array l.asset_keys loop
      new_id := private.holding_move_asset(l.seller_id, case when buyer_cp then null else uid end, split_part(k, ':', 1), split_part(k, ':', 2)::bigint, t.id);
      mapping := mapping || jsonb_build_array(jsonb_build_object('kind', split_part(k, ':', 1), 'oldID', split_part(k, ':', 2)::bigint, 'newID', new_id));
    end loop;
  end if;
  perform private.pm_note(l.seller_id, case when seller_cp then net else 0 end, l.currency, 'pm_sale', t.id::text || ':sale',
    buyer_name || ' bought from you for ' || private.market_money(total, l.currency) || '.',
    jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'kind', l.kind, 'good', l.good, 'assets', l.assets, 'bundle', l.bundle, 'quantity', qty,
      'unitPrice', l.unit_price, 'gross', total, 'fee', fee, 'net', net, 'buyer', buyer_name, 'countryCode', l.country_code, 'title', 'Sold', 'tone', 'good', 'paidToAccount', not seller_cp));
  perform private.pm_note(uid, 0, l.currency, 'pm_purchase', t.id::text || ':buy',
    'You bought from ' || seller_name || ' for ' || private.market_money(total, l.currency) || '.',
    jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'kind', l.kind, 'good', l.good, 'assets', l.assets, 'bundle', l.bundle, 'quantity', qty,
      'unitPrice', l.unit_price, 'price', total, 'seller', seller_name, 'fromCountryCode', l.country_code, 'toCountryCode', coalesce(buyer_cc, l.country_code),
      'transitDays', days, 'package', l.package, 'title', 'Bought', 'tone', 'good', 'paidFromAccount', not buyer_cp, 'assetIDs', mapping));
  if l.kind = 'buildingForSale' then
    for moved in update public.player_market_leases set landlord_id = uid, building_key = coalesce((select 'building:' || (m ->> 'newID') from jsonb_array_elements(mapping) m where m ->> 'oldID' = split_part(l.asset_keys[1], ':', 2) limit 1), building_key) where landlord_id = l.seller_id and building_key = l.asset_keys[1] and status = 'active' and tenant_id <> uid returning * loop
      perform private.pm_note(moved.tenant_id, 0, moved.currency, 'pm_lease_transferred', moved.id::text || ':landlord:' || t.id::text, 'Your landlord changed.',
        jsonb_build_object('leaseID', moved.id, 'landlordID', uid, 'title', 'New landlord', 'tone', 'n'));
    end loop;
  elsif l.kind = 'wholeBusiness' and l.bundle ? 'leaseIDs' then
    for lease_id in select jsonb_array_elements_text(l.bundle -> 'leaseIDs') loop
      update public.player_market_leases set tenant_id = uid where id = lease_id::uuid and tenant_id = l.seller_id and status = 'active' and landlord_id <> uid returning * into moved;
      if found then
        perform private.pm_note(moved.landlord_id, 0, moved.currency, 'pm_lease_transferred', moved.id::text || ':tenant:' || t.id::text, 'Your tenant changed.',
          jsonb_build_object('leaseID', moved.id, 'tenantID', uid, 'title', 'New tenant', 'tone', 'n'));
      end if;
    end loop;
  end if;
  if not buyer_cp then perform private.refresh_level(uid); end if;
  if not seller_cp then perform private.refresh_level(l.seller_id); end if;
  return jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'quantity', qty, 'unitPrice', l.unit_price, 'total', total, 'fee', fee, 'transitDays', days, 'duplicate', false);
end $function$;

CREATE OR REPLACE FUNCTION private.sale_deliverable(p_kind text, p_listing uuid, p_buyer uuid, p_price numeric)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.home_listings; m public.player_market_listings;
begin
  if p_kind = 'home' then
    select * into l from public.home_listings where id = p_listing;
    perform private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
    return private.sale_fits('home', p_listing, p_price) and not private.home_listed_elsewhere(l.seller_id, l.building_id)
      and not exists (select 1 from public.city_holds h where h.owner_id = l.seller_id and h.asset_kind = 'building' and h.item_id = l.building_id and private.venture_on(h.place_id));
  end if;
  select * into m from public.player_market_listings where id = p_listing;
  return private.sale_fits(p_kind, p_listing, p_price)
    and (private.sale_bound(p_kind, p_listing, p_buyer) or not exists (select 1 from public.blocks b where b.blocker_id = m.seller_id and b.blocked_id = p_buyer))
    and not exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id
      where h.owner_id = m.seller_id and h.asset_kind || ':' || h.item_id = any (m.asset_keys)
        and (exists (select 1 from private.road_takings t where t.place_id = h.place_id and t.status in ('offered', 'accepted', 'sued'))
          or (p.starter and ((h.source <> 'saved' and h.since > now() - make_interval(days => private.late_num('new.resaleDays')::int)) or not private.is_new_player(p_buyer)))));
exception when raise_exception then return false;
end $function$;

CREATE OR REPLACE FUNCTION public.sale_pay(p_kind text, p_listing uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if not private.sale_deliverable(p_kind, p_listing, uid, s.bid) then
    perform private.offer_release(o.id);
    update public.private_offers set status = 'declined', answered_at = now() where id = o.id;
    perform private.sale_tell(uid, o.id, 'closed', 'The sale could not go through', 'Your money for ' || s.title || ' is back.', 'n');
    perform private.sale_put(p_kind, p_listing, s.method, 'withdrawn', null, null, null, null);
    return private.sale_view(p_kind, p_listing, uid);
  end if;
  perform private.offer_release(o.id);
  update public.private_offers set status = 'accepted', answered_at = now() where id = o.id;
  perform private.sale_transfer(p_kind, p_listing, uid, s.bid, o.id);
  return private.sale_view(p_kind, p_listing, uid);
end $function$;

revoke all on function private.sale_bound(text, uuid, uuid) from public;
