create function public.player_market_create(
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
    if p_good is not null or p_bundle is not null or qty <> 1 or not private.pm_asset_list_valid(assets, array['equipment', 'vehicle']) or jsonb_array_length(assets) = 0 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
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
  reference := private.pm_reference(p_country, subj, p_base_price);
  if not private.pm_in_band(price, reference) then raise exception 'outside_band' using errcode = 'P0001', detail = round(reference, 2)::text; end if;
  insert into public.player_market_listings (seller_id, request_id, kind, country_code, currency, good, assets, bundle, asset_keys, base_price, quantity_listed, quantity, unit_price, lease_term_months, expires_at)
    values (uid, p_request_id, p_kind, p_country, cur, p_good, assets, p_bundle, keys, case when p_base_price > 0 then round(p_base_price, 2) end, qty, qty, price,
            case when p_kind = 'buildingForRent' then p_lease_term_months end, now() + make_interval(days => private.pm_num('listing.days')::int))
    returning * into l;
  return private.pm_listing_json(l);
end $$;

create function public.player_market_renew(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings;
begin
  select * into l from public.player_market_listings where id = p_listing and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.expires_at <= now() then raise exception 'listing_expired' using errcode = 'P0001'; end if;
  update public.player_market_listings set expires_at = now() + make_interval(days => private.pm_num('listing.days')::int), renewed_at = now() where id = l.id returning * into l;
  return private.pm_listing_json(l);
end $$;

create function public.player_market_withdraw(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings;
begin
  select * into l from public.player_market_listings where id = p_listing and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status = 'live' then
    update public.player_market_listings set status = 'withdrawn', closed_at = now() where id = l.id returning * into l;
  end if;
  return private.pm_listing_json(l);
end $$;

create function public.player_market_expire() returns int language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return private.pm_expire_stale();
end $$;

create function public.player_market_reference_price(p_country text, p_subject text, p_base_price numeric default null) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_country is null or p_country !~ '^[A-Z]{2}$' or p_subject is null or char_length(p_subject) not between 3 and 80 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  return private.pm_reference(p_country, p_subject, p_base_price);
end $$;

revoke all on function public.player_market_create(text, text, text, jsonb, int, numeric, int, jsonb, numeric, uuid), public.player_market_renew(uuid),
  public.player_market_withdraw(uuid), public.player_market_expire(), public.player_market_reference_price(text, text, numeric) from public, anon;
grant execute on function public.player_market_create(text, text, text, jsonb, int, numeric, int, jsonb, numeric, uuid), public.player_market_renew(uuid),
  public.player_market_withdraw(uuid), public.player_market_expire(), public.player_market_reference_price(text, text, numeric) to authenticated;
