CREATE OR REPLACE FUNCTION public.player_market_create(p_kind text, p_country text, p_good text, p_assets jsonb, p_quantity integer, p_unit_price numeric, p_lease_term_months integer DEFAULT NULL::integer, p_bundle jsonb DEFAULT NULL::jsonb, p_base_price numeric DEFAULT NULL::numeric, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := private.require_player();
  l public.player_market_listings;
  cur text;
  keys text[];
  assets jsonb := coalesce(p_assets, '[]'::jsonb);
  qty int := coalesce(p_quantity, 1);
  price numeric;
  reference numeric;
  subj text;
  lease_id text;
  age numeric := 0;
begin
  perform private.require_free(uid, 'trade');
  perform pg_advisory_xact_lock(hashtextextended('pm_create:' || uid::text, 0));
  if not private.is_computer(uid) then
    if (select count(*) from public.player_market_listings where seller_id = uid and created_at > now() - interval '1 hour') >= private.pm_num('rate.create_hour') then raise exception 'rate_limited' using errcode = 'P0001'; end if;
    if (select count(*) from public.player_market_listings where seller_id = uid and status = 'withdrawn' and closed_at > now() - interval '1 hour') >= private.pm_num('rate.withdraw_hour') then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  end if;
  if p_request_id is not null then
    select * into l from public.player_market_listings where seller_id = uid and request_id = p_request_id;
    if found then return private.pm_listing_json(l); end if;
  end if;
  perform private.pm_expire_stale();
  if p_kind is null or p_kind not in ('goods', 'equipmentOrVehicle', 'buildingForSale', 'buildingForRent', 'plot', 'wholeBusiness') then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  select currency into cur from public.player_market_countries where code = p_country;
  if cur is null then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  if p_unit_price is null or p_unit_price <= 0 or p_unit_price > 1000000000000 then raise exception 'invalid_price' using errcode = 'P0001'; end if;
  price := round(p_unit_price, 2);
  if price <= 0 then raise exception 'invalid_price' using errcode = 'P0001'; end if;
  if qty <= 0 or qty > 1000000000 then raise exception 'invalid_quantity' using errcode = 'P0001'; end if;
  if p_kind = 'goods' then
    if p_good is null or p_good !~ '^[A-Za-z0-9_.:-]{1,64}$' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if jsonb_array_length(assets) > 0 or p_bundle is not null then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    keys := '{}';
  elsif p_kind = 'equipmentOrVehicle' then
    if p_good is null or p_good !~ '^[A-Za-z0-9_.:-]{1,64}$' or qty <> 1 or not private.pm_asset_list_valid(assets, array['equipment', 'vehicle']) or jsonb_array_length(assets) = 0 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if p_bundle is not null then
      if jsonb_typeof(p_bundle) <> 'object' or exists (select 1 from jsonb_object_keys(p_bundle) k where k <> 'ageYears') or (p_bundle ? 'ageYears' and jsonb_typeof(p_bundle -> 'ageYears') <> 'number') then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
      age := least(30, greatest(0, round((p_bundle ->> 'ageYears')::numeric, 2)));
    end if;
    keys := private.pm_asset_keys(assets);
    if cardinality(keys) <> jsonb_array_length(assets) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  elsif p_kind in ('buildingForSale', 'buildingForRent') then
    if p_good is not null or p_bundle is not null or qty <> 1 or not private.pm_asset_list_valid(assets, array['building']) or jsonb_array_length(assets) <> 1 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if p_kind = 'buildingForRent' and (p_lease_term_months is null or p_lease_term_months < 1 or p_lease_term_months > 600) then raise exception 'missing_lease_term' using errcode = 'P0001'; end if;
    keys := private.pm_asset_keys(assets);
    if p_kind = 'buildingForRent' and exists (select 1 from public.player_market_leases where landlord_id = uid and building_key = keys[1] and status = 'active') then raise exception 'already_leased' using errcode = 'P0001'; end if;
  elsif p_kind = 'plot' then
    if p_good is not null or p_bundle is not null or qty <> 1 or not private.pm_asset_list_valid(assets, array['plot']) or jsonb_array_length(assets) <> 1 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    keys := private.pm_asset_keys(assets);
  else
    if p_good is not null or jsonb_array_length(assets) > 0 or qty <> 1 or p_bundle is null or jsonb_typeof(p_bundle) <> 'object' then raise exception 'missing_bundle' using errcode = 'P0001'; end if;
    if pg_column_size(p_bundle) > 40000 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if not private.pm_asset_list_valid(coalesce(p_bundle -> 'buildings', '[]'::jsonb), array['building'])
       or not private.pm_asset_list_valid(coalesce(p_bundle -> 'equipment', '[]'::jsonb), array['equipment', 'vehicle'])
       or not private.pm_asset_list_valid(coalesce(p_bundle -> 'staffContracts', '[]'::jsonb), array['employmentContract']) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    keys := private.pm_asset_keys(coalesce(p_bundle -> 'buildings', '[]'::jsonb) || coalesce(p_bundle -> 'equipment', '[]'::jsonb) || coalesce(p_bundle -> 'staffContracts', '[]'::jsonb));
    if coalesce(array_length(keys, 1), 0) = 0 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if cardinality(keys) <> jsonb_array_length(coalesce(p_bundle -> 'buildings', '[]'::jsonb)) + jsonb_array_length(coalesce(p_bundle -> 'equipment', '[]'::jsonb))
       + jsonb_array_length(coalesce(p_bundle -> 'staffContracts', '[]'::jsonb)) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if p_bundle ? 'leaseIDs' then
      if jsonb_typeof(p_bundle -> 'leaseIDs') <> 'array' or jsonb_array_length(p_bundle -> 'leaseIDs') > 50 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
      for lease_id in select jsonb_array_elements_text(p_bundle -> 'leaseIDs') loop
        if lease_id !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
        if not exists (select 1 from public.player_market_leases where id = lease_id::uuid and tenant_id = uid and status = 'active') then raise exception 'lease_not_held_by_seller' using errcode = 'P0001'; end if;
      end loop;
    end if;
  end if;
  if exists (select 1 from public.player_market_listings where seller_id = uid and status = 'live' and asset_keys && keys) then raise exception 'already_listed' using errcode = 'P0001'; end if;
  if (select count(*) from public.player_market_listings where seller_id = uid and status = 'live') >= private.pm_num('listing.max_live') then raise exception 'too_many_listings' using errcode = 'P0001'; end if;
  subj := private.pm_subject(p_kind, p_good);
  if p_kind in ('goods', 'equipmentOrVehicle') then
    reference := private.pm_reference_server(p_country, subj, age);
  else
    reference := private.pm_holdings_reference(uid, p_kind, keys);
  end if;
  if p_kind = 'equipmentOrVehicle' then reference := reference * jsonb_array_length(assets); end if;
  if not private.pm_in_band(price, reference) then raise exception 'outside_band' using errcode = 'P0001', detail = round(reference, 2)::text; end if;
  insert into public.player_market_listings (seller_id, request_id, kind, country_code, currency, good, assets, bundle, asset_keys, age_years, base_price, quantity_listed, quantity, unit_price, lease_term_months, expires_at)
    values (uid, p_request_id, p_kind, p_country, cur, p_good, assets, case when p_kind = 'equipmentOrVehicle' then null else p_bundle end, keys, age, case when p_kind not in ('goods', 'equipmentOrVehicle') and p_base_price > 0 then round(p_base_price, 2) end, qty, qty, price,
            case when p_kind = 'buildingForRent' then p_lease_term_months end, now() + make_interval(days => private.pm_num('listing.days')::int))
    returning * into l;
  return private.pm_listing_json(l);
end $function$;

CREATE OR REPLACE FUNCTION public.player_market_buy(p_listing uuid, p_request_id uuid, p_quantity integer DEFAULT NULL::integer, p_logistics boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform private.require_free(uid, 'trade');
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  if p_request_id is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if not private.is_computer(uid) and (select count(*) from public.player_market_trades where buyer_id = uid and created_at > now() - interval '1 hour') >= private.pm_num('rate.buy_hour') then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  select * into t from public.player_market_trades where buyer_id = uid and request_id = p_request_id;
  if found then
    return jsonb_build_object('tradeID', t.id, 'listingID', t.listing_id, 'quantity', t.quantity, 'unitPrice', t.unit_price, 'total', t.total, 'fee', t.fee, 'transitDays', t.transit_days, 'duplicate', true);
  end if;
  perform private.pm_expire_stale();
  select * into l from public.player_market_listings where id = p_listing for update;
  if not found or private.is_blocked_between(uid, l.seller_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.expires_at <= now() or l.quantity <= 0 then raise exception 'listing_expired' using errcode = 'P0001'; end if;
  if l.seller_id = uid or private.linked(uid, l.seller_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if l.kind in ('plot', 'buildingForSale') then
    if l.method = 'private' and l.to_id is distinct from uid then raise exception 'not_found' using errcode = 'P0001'; end if;
    if l.method in ('round', 'auction') then raise exception 'bidding' using errcode = 'P0001'; end if;
    if private.same_device(l.seller_id, uid) then raise exception 'same_device' using errcode = 'P0001'; end if;
    perform private.sale_release_mine(case l.kind when 'plot' then 'plot' else 'building' end, l.id, uid);
  end if;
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
  if l.kind = 'equipmentOrVehicle' then asset_count := jsonb_array_length(l.assets); if asset_count <> cardinality(l.asset_keys) then raise exception 'listing_expired' using errcode = 'P0001'; end if; reference := reference * asset_count; end if;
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
      'transitDays', days, 'package', l.package, 'title', 'Bought', 'tone', 'good', 'paidFromAccount', not buyer_cp, 'ageYears', l.age_years, 'assetIDs', mapping));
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
