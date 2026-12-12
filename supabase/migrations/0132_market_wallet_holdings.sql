insert into public.player_market_rules (key, value, minimum, maximum) values
  ('rate.create_hour', 100, 1, 1000),
  ('rate.withdraw_hour', 100, 1, 1000),
  ('rate.buy_hour', 300, 1, 5000),
  ('reference.min_pairs', 3, 1, 20),
  ('reference.drift_low', 0.7, 0.1, 1),
  ('reference.drift_high', 1.4, 1, 10),
  ('fee.minimum', 0.01, 0, 100),
  ('rent.value_share', 0.0055, 0.0001, 0.1)
on conflict (key) do nothing;
update public.player_market_rules set value = 1 where key = 'holdings.enforce';

create or replace function private.pm_fee(total numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select least(total, greatest(private.pm_num('fee.minimum'), round(total * private.pm_num('fee.rate'), 2)));
$$;

create function private.pm_clean_median(cc text, subj text) returns table (n int, pairs int, med numeric)
language sql stable security definer set search_path = '' as $$
  select count(*)::int, count(distinct (r.seller_id, r.buyer_id))::int, percentile_cont(0.5) within group (order by r.unit_price)
    from (select t.unit_price, t.seller_id, t.buyer_id from public.player_market_trades t
           where t.country_code = cc and t.subject = subj and t.seller_id is not null and t.buyer_id is not null
             and (private.is_computer(t.seller_id) or private.is_computer(t.buyer_id) or not private.linked(t.seller_id, t.buyer_id))
           order by t.created_at desc, t.id desc limit private.pm_num('reference.window')::int) r;
$$;

create or replace function private.pm_reference(cc text, subj text, declared numeric) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare need int := private.pm_num('reference.min_trades')::int; s record; base numeric;
begin
  if subj like 'model:%' and exists (select 1 from public.player_market_base_prices where country_code = cc and subject = subj) then return private.pm_reference_server(cc, subj, 0); end if;
  select * into s from private.pm_clean_median(cc, subj);
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is not null then
    if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then
      return least(base * private.pm_num('reference.drift_high'), greatest(base * private.pm_num('reference.drift_low'), s.med));
    end if;
    return base;
  end if;
  if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then return s.med; end if;
  if declared is null or declared <= 0 then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  return declared;
end $$;

create or replace function private.pm_reference_server(cc text, subj text, age numeric default 0) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare need int := private.pm_num('reference.min_trades')::int; s record; base numeric; eff numeric;
begin
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is null then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  eff := base;
  if subj like 'model:%' then
    eff := base * private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), least(30, coalesce(age, 0)));
  end if;
  select * into s from private.pm_clean_median(cc, subj);
  if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then
    if subj like 'model:%' then
      return least(base * private.pm_num('used.base_factor') * private.pm_num('reference.drift_high'),
                   greatest(base * private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), 30) * private.pm_num('reference.drift_low'), s.med));
    end if;
    return least(eff * private.pm_num('reference.drift_high'), greatest(eff * private.pm_num('reference.drift_low'), s.med));
  end if;
  return eff;
end $$;

create function private.pm_holdings_reference(seller uuid, p_kind text, keys text[]) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare total numeric := 0; k text; v numeric;
begin
  foreach k in array keys loop
    select h.value into v from public.player_holdings h where h.owner_id = seller and h.kind = split_part(k, ':', 1) and h.item_id = split_part(k, ':', 2)::bigint;
    if v is null then raise exception 'not_held' using errcode = 'P0001'; end if;
    total := total + v;
  end loop;
  if p_kind = 'buildingForRent' then total := round(total * private.pm_num('rent.value_share'), 2); end if;
  if total <= 0 then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  return total;
end $$;

create or replace function private.listing_holdings_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare held bigint; listed bigint; k text;
begin
  if private.pm_num('holdings.enforce') < 1 then return new; end if;
  if new.kind = 'goods' then
    select coalesce(sum(h.quantity), 0) into held from public.player_holdings h where h.owner_id = new.seller_id and h.kind = 'stockLot' and h.good = new.good;
    select coalesce(sum(l.quantity), 0) into listed from public.player_market_listings l where l.seller_id = new.seller_id and l.status = 'live' and l.kind = 'goods' and l.good = new.good and l.id <> new.id;
    if new.quantity > held - listed then raise exception 'not_held' using errcode = 'P0001'; end if;
  else
    foreach k in array new.asset_keys loop
      if not exists (select 1 from public.player_holdings h where h.owner_id = new.seller_id and h.kind = split_part(k, ':', 1) and h.item_id = split_part(k, ':', 2)::bigint) then
        raise exception 'not_held' using errcode = 'P0001';
      end if;
    end loop;
  end if;
  return new;
end $$;

create or replace function private.cp_claim_and_sync_sales(c private.computer_players, t0 timestamptz) returns numeric language plpgsql security definer set search_path = '' as $$
declare gained numeric := 0; l public.player_market_listings; k text;
begin
  with s as (update public.settlements set claimed_at = now() where recipient_id = c.user_id and claimed_at is null returning amount)
  select coalesce(sum(amount), 0) into gained from s;
  for l in select * from public.player_market_listings where seller_id = c.user_id and status = 'sold' and kind in ('equipmentOrVehicle', 'buildingForSale') loop
    foreach k in array l.asset_keys loop
      delete from private.computer_player_assets where user_id = c.user_id and kind = split_part(k, ':', 1) and item_id = split_part(k, ':', 2)::bigint;
    end loop;
  end loop;
  return gained;
end $$;

revoke all on function private.pm_clean_median(text, text), private.pm_holdings_reference(uuid, text, text[]) from public, anon, authenticated;

create or replace function public.player_market_create(p_kind text, p_country text, p_good text, p_assets jsonb, p_quantity integer, p_unit_price numeric, p_lease_term_months integer default null, p_bundle jsonb default null, p_base_price numeric default null, p_request_id uuid default null)
 returns jsonb language plpgsql security definer set search_path = '' as $$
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
end $$;

create or replace function public.player_market_buy(p_listing uuid, p_request_id uuid, p_quantity integer default null, p_logistics boolean default false)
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
    perform private.debit_player(uid, total, l.currency, 'pm_buy', t.id::text, jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'seller', l.seller_id));
  end if;
  if not seller_cp then
    perform private.credit_player(l.seller_id, net, l.currency, 'pm_sell', t.id::text, null, jsonb_build_object('tradeID', t.id, 'listingID', l.id, 'buyer', uid, 'fee', fee));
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
      'transitDays', days, 'title', 'Bought', 'tone', 'good', 'paidFromAccount', not buyer_cp, 'assetIDs', mapping));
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
end $$;
