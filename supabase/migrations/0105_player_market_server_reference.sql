do $$
declare c record;
begin
  for c in select conname from pg_constraint where conrelid = 'public.player_market_listings'::regclass and contype = 'c'
            and pg_get_constraintdef(oid) like '%good IS NULL%' and pg_get_constraintdef(oid) like '%quantity_listed = 1%' loop
    execute format('alter table public.player_market_listings drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.player_market_listings add constraint player_market_listings_single_unit check (kind = 'goods' or quantity_listed = 1);
alter table public.player_market_listings add constraint player_market_listings_model_key check ((kind in ('goods', 'equipmentOrVehicle')) = (good is not null));

create or replace function private.pm_subject(k text, g text) returns text language sql immutable set search_path = '' as $$
  select case when k = 'goods' then 'good:' || g when k = 'equipmentOrVehicle' then 'model:' || g else 'kind:' || k end;
$$;

create function private.pm_reference_server(cc text, subj text) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare win int := private.pm_num('reference.window')::int; need int := private.pm_num('reference.min_trades')::int; n int; med numeric; base numeric;
begin
  select count(*), percentile_cont(0.5) within group (order by r.unit_price) into n, med
    from (select unit_price from public.player_market_trades where country_code = cc and subject = subj order by created_at desc, id desc limit win) r;
  if n >= need then return med; end if;
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is null then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  return base;
end $$;
revoke all on function private.pm_reference_server(text, text) from public, anon, authenticated;

create or replace function public.player_market_create(
  p_kind text, p_country text, p_good text, p_assets jsonb, p_quantity int, p_unit_price numeric,
  p_lease_term_months int default null, p_bundle jsonb default null, p_base_price numeric default null, p_request_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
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
begin
  perform private.require_free(uid, 'trade');
  perform pg_advisory_xact_lock(hashtextextended('pm_create:' || uid::text, 0));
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
    if p_good is null or p_good !~ '^[A-Za-z0-9_.:-]{1,64}$' or p_bundle is not null or qty <> 1 or not private.pm_asset_list_valid(assets, array['equipment', 'vehicle']) or jsonb_array_length(assets) = 0 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    keys := private.pm_asset_keys(assets);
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
    reference := private.pm_reference_server(p_country, subj);
  else
    reference := private.pm_reference(p_country, subj, p_base_price);
  end if;
  if p_kind = 'equipmentOrVehicle' then reference := reference * jsonb_array_length(assets); end if;
  if not private.pm_in_band(price, reference) then raise exception 'outside_band' using errcode = 'P0001', detail = round(reference, 2)::text; end if;
  insert into public.player_market_listings (seller_id, request_id, kind, country_code, currency, good, assets, bundle, asset_keys, base_price, quantity_listed, quantity, unit_price, lease_term_months, expires_at)
    values (uid, p_request_id, p_kind, p_country, cur, p_good, assets, p_bundle, keys, case when p_kind not in ('goods', 'equipmentOrVehicle') and p_base_price > 0 then round(p_base_price, 2) end, qty, qty, price,
            case when p_kind = 'buildingForRent' then p_lease_term_months end, now() + make_interval(days => private.pm_num('listing.days')::int))
    returning * into l;
  return private.pm_listing_json(l);
end $$;


create or replace function public.player_market_buy(p_listing uuid, p_request_id uuid, p_quantity int default null, p_logistics boolean default false)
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
  asset_count int := 1;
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
  if l.kind in ('goods', 'equipmentOrVehicle') then
    reference := private.pm_reference_server(l.country_code, subj);
  else
    reference := private.pm_reference(l.country_code, subj, l.base_price);
  end if;
  if l.kind = 'equipmentOrVehicle' then asset_count := jsonb_array_length(l.assets); reference := reference * asset_count; end if;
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

