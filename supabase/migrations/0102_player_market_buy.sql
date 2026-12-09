create function public.player_market_buy(p_listing uuid, p_request_id uuid, p_quantity int default null, p_logistics boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := private.require_player();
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
begin
  perform private.require_free(uid, 'trade');
  if p_request_id is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into t from public.player_market_trades where buyer_id = uid and request_id = p_request_id;
  if found then
    return jsonb_build_object('tradeID', t.id, 'listingID', t.listing_id, 'quantity', t.quantity, 'unitPrice', t.unit_price, 'total', t.total, 'fee', t.fee, 'transitDays', t.transit_days, 'duplicate', true);
  end if;
  perform private.pm_expire_stale();
  select * into l from public.player_market_listings where id = p_listing for update;
  if not found or private.is_blocked_between(uid, l.seller_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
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
  reference := private.pm_reference(l.country_code, subj, l.base_price);
  if not private.pm_in_band(l.unit_price, reference) then raise exception 'outside_band' using errcode = 'P0001', detail = round(reference, 2)::text; end if;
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
    values (l.id, l.seller_id, uid, p_request_id, l.kind, l.country_code, subj, qty, l.unit_price, total, fee, days) returning * into t;
  perform private.pm_note(l.seller_id, total - fee, l.currency, 'pm_sale', t.id::text || ':sale',
    buyer_name || ' bought from you for ' || private.market_money(total, l.currency) || '.',
    jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'kind', l.kind, 'good', l.good, 'assets', l.assets, 'bundle', l.bundle, 'quantity', qty,
      'unitPrice', l.unit_price, 'gross', total, 'fee', fee, 'buyer', buyer_name, 'countryCode', l.country_code, 'title', 'Sold', 'tone', 'good'));
  perform private.pm_note(uid, 0, l.currency, 'pm_purchase', t.id::text || ':buy',
    'You bought from ' || seller_name || ' for ' || private.market_money(total, l.currency) || '.',
    jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'kind', l.kind, 'good', l.good, 'assets', l.assets, 'bundle', l.bundle, 'quantity', qty,
      'unitPrice', l.unit_price, 'price', total, 'seller', seller_name, 'fromCountryCode', l.country_code, 'toCountryCode', coalesce(buyer_cc, l.country_code),
      'transitDays', days, 'title', 'Bought', 'tone', 'good'));
  if l.kind = 'buildingForSale' then
    for moved in update public.player_market_leases set landlord_id = uid where landlord_id = l.seller_id and building_key = l.asset_keys[1] and status = 'active' and tenant_id <> uid returning * loop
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
  return jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'quantity', qty, 'unitPrice', l.unit_price, 'total', total, 'fee', fee, 'transitDays', days, 'duplicate', false);
end $$;

revoke all on function public.player_market_buy(uuid, uuid, int, boolean) from public, anon;
grant execute on function public.player_market_buy(uuid, uuid, int, boolean) to authenticated;
