create function private.pm_num(k text) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare v numeric;
begin
  select value into v from public.player_market_rules where key = k;
  if v is null then raise exception 'unknown_rule' using errcode = 'P0001'; end if;
  return v;
end $$;

create function private.pm_asset_list_valid(p jsonb, allowed text[]) returns boolean language plpgsql immutable set search_path = '' as $$
declare e jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'array' or jsonb_array_length(p) > 200 then return false; end if;
  for e in select * from jsonb_array_elements(p) loop
    if jsonb_typeof(e) <> 'object' or jsonb_typeof(e -> 'kind') <> 'string' or jsonb_typeof(e -> 'id') <> 'number' then return false; end if;
    if not (e ->> 'kind') = any (allowed) then return false; end if;
    if (e ->> 'id') !~ '^[0-9]{1,12}$' then return false; end if;
  end loop;
  return true;
end $$;

create function private.pm_asset_keys(p jsonb) returns text[] language sql immutable set search_path = '' as $$
  select coalesce(array_agg(distinct (e ->> 'kind') || ':' || (e ->> 'id')), '{}'::text[]) from jsonb_array_elements(coalesce(p, '[]'::jsonb)) e;
$$;

create function private.pm_subject(k text, g text) returns text language sql immutable set search_path = '' as $$
  select case when k = 'goods' then 'good:' || g else 'kind:' || k end;
$$;

create function private.pm_reference(cc text, subj text, declared numeric) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare win int := private.pm_num('reference.window')::int; need int := private.pm_num('reference.min_trades')::int; n int; med numeric; base numeric;
begin
  select count(*), percentile_cont(0.5) within group (order by r.unit_price) into n, med
    from (select unit_price from public.player_market_trades where country_code = cc and subject = subj order by created_at desc, id desc limit win) r;
  if n >= need then return med; end if;
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is not null then return base; end if;
  if declared is null or declared <= 0 then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  return declared;
end $$;

create function private.pm_in_band(price numeric, reference numeric) returns boolean language sql stable security definer set search_path = '' as $$
  select price >= reference * private.pm_num('band.low') - 0.005 and price <= reference * private.pm_num('band.high') + 0.005;
$$;

create function private.pm_fee(total numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select round(total * private.pm_num('fee.rate'), 2);
$$;

create function private.pm_transit_days(from_cc text, to_cc text, logistics boolean) returns int
language plpgsql stable security definer set search_path = '' as $$
declare a text; b text; days int;
begin
  if from_cc = to_cc then return private.pm_num('transit.domestic')::int; end if;
  select region into a from public.player_market_countries where code = from_cc;
  select region into b from public.player_market_countries where code = to_cc;
  if a is not null and a = b then days := private.pm_num('transit.near')::int;
  elsif (a = 'Europe' and b = 'Middle East') or (a = 'Middle East' and b = 'Europe') or (a = 'Americas' and b = 'Asia and Pacific') or (a = 'Asia and Pacific' and b = 'Americas') then days := private.pm_num('transit.regional')::int;
  else days := private.pm_num('transit.far')::int; end if;
  if logistics then days := greatest(private.pm_num('transit.domestic')::int, days - private.pm_num('transit.logistics_saved')::int); end if;
  return days;
end $$;

create function private.pm_note(uid uuid, amount numeric, cur text, kind text, ref text, label text, meta jsonb) returns void
language sql security definer set search_path = '' as $$
  select private.settle(uid, amount, cur, kind, left(ref, 80), left(label, 200), meta);
$$;

create function private.pm_listing_json(l public.player_market_listings) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'sellerID', l.seller_id, 'kind', l.kind, 'countryCode', l.country_code, 'currency', l.currency,
    'good', l.good, 'assets', l.assets, 'bundle', l.bundle, 'quantity', l.quantity, 'quantityListed', l.quantity_listed, 'unitPrice', l.unit_price,
    'leaseTermMonths', l.lease_term_months, 'status', l.status, 'createdAt', extract(epoch from l.created_at), 'expiresAt', extract(epoch from l.expires_at));
$$;

create function private.pm_lease_json(l public.player_market_leases) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'listingID', l.listing_id, 'building', l.building, 'landlordID', l.landlord_id, 'tenantID', l.tenant_id,
    'currency', l.currency, 'monthlyRent', l.monthly_rent, 'termMonths', l.term_months, 'periodsSettled', l.periods_settled,
    'missedPayments', l.missed_payments, 'arrears', l.arrears, 'noticeGivenBy', l.notice_given_by, 'endsAfterPeriods', l.ends_after_periods,
    'status', l.status, 'endReason', l.end_reason);
$$;

create function private.pm_expire_stale() returns int language plpgsql security definer set search_path = '' as $$
declare l public.player_market_listings; n int := 0;
begin
  for l in select * from public.player_market_listings where status = 'live' and expires_at <= now() order by expires_at limit 200 for update skip locked loop
    update public.player_market_listings set status = 'expired', closed_at = now() where id = l.id;
    perform private.pm_note(l.seller_id, 0, l.currency, 'pm_listing_expired', l.id::text || ':expired', 'Your listing expired.',
      jsonb_build_object('listingID', l.id, 'kind', l.kind, 'assets', l.assets, 'bundle', l.bundle, 'good', l.good, 'quantity', l.quantity, 'title', 'Listing expired', 'tone', 'n'));
    n := n + 1;
  end loop;
  return n;
end $$;

revoke all on function private.pm_num(text), private.pm_asset_list_valid(jsonb, text[]), private.pm_asset_keys(jsonb), private.pm_subject(text, text),
  private.pm_reference(text, text, numeric), private.pm_in_band(numeric, numeric), private.pm_fee(numeric), private.pm_transit_days(text, text, boolean),
  private.pm_note(uuid, numeric, text, text, text, text, jsonb), private.pm_listing_json(public.player_market_listings),
  private.pm_lease_json(public.player_market_leases), private.pm_expire_stale() from public, anon, authenticated;
