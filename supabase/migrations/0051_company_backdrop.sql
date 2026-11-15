-- A company's chosen banner is shared with its supplier listing, so a buyer sees it on the supplier's company card.
alter table public.supply_listings add column if not exists backdrop_id text not null default '' check (char_length(backdrop_id) <= 40);

create or replace function public.sync_supply_offers(p_offers jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o jsonb; l public.supply_listings; kept uuid[] := '{}'; key text; nm text; tr text; ln text; cur text;
        cap int; uv numeric; pt int; qt int; logo text; back text; town text; committed int; live int;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'offers', 300);
  if p_offers is null or jsonb_typeof(p_offers) <> 'array' or jsonb_array_length(p_offers) > 24 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  for o in select * from jsonb_array_elements(p_offers) loop
    if jsonb_typeof(o) <> 'object' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    key := o ->> 'companyKey'; nm := trim(coalesce(o ->> 'companyName', '')); tr := o ->> 'tradeID'; ln := o ->> 'lineID'; cur := o ->> 'currency';
    town := left(coalesce(o ->> 'city', ''), 60); logo := coalesce(o ->> 'logoID', ''); back := coalesce(o ->> 'backdropID', '');
    if key is null or key !~ '^[A-Za-z0-9._-]{1,64}$' or char_length(nm) not between 1 and 40 or private.name_problem(nm) is not null
       or cur is null or not exists (select 1 from private.supply_places() sp where sp.currency = cur) or char_length(logo) > 40 or char_length(back) > 40
       or coalesce(o ->> 'capacity', '') !~ '^[0-9]{1,7}$' or coalesce(o ->> 'priceTier', '1') !~ '^[0-2]$' or coalesce(o ->> 'qualityTier', '1') !~ '^[0-2]$'
       or (o ? 'unitValue' and jsonb_typeof(o -> 'unitValue') not in ('number', 'null')) then
      raise exception 'invalid_listing' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.supply_trade_lines t where t.trade_id = tr and t.line_id = ln) then raise exception 'not_supplied' using errcode = 'P0001'; end if;
    cap := (o ->> 'capacity')::int;
    if cap < 1 or cap > private.supply_player_capacity() then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    pt := coalesce(o ->> 'priceTier', '1')::int; qt := coalesce(o ->> 'qualityTier', '1')::int;
    uv := round(coalesce((o ->> 'unitValue')::numeric, private.supply_market_price(cur)), 2);
    if not private.supply_price_ok(uv, cur) then raise exception 'price_outside_market' using errcode = 'P0001'; end if;
    select * into l from public.supply_listings s where s.owner_id = uid and s.company_key = key and s.line_id = ln and not s.stopped for update;
    if found and l.id = any (kept) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if found and (l.trade_id <> tr or l.currency <> cur) then
      update public.supply_listings set stopped = true where id = l.id;
      perform private.supply_end_contracts(l.id, null, 'stopped');
      l := null;
    end if;
    if l.id is null then
      insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, price_tier, quality_tier, capacity_per_week,
          lead_days, min_order, terms_days, unit_value, currency, logo_id, backdrop_id)
        values (uid, key, nm, tr, town, '', ln, pt, qt, cap, private.supply_line_lead(ln), 1, 14, uv, cur, logo, back)
        returning * into l;
    else
      committed := private.supply_committed(l.id);
      select count(*) into live from public.supply_contracts k where k.listing_id = l.id and k.ended_at is null;
      -- A price is only touched when one is sent; running deals keep the price they were signed at.
      if not (o ? 'unitValue') or o -> 'unitValue' = 'null'::jsonb then uv := l.unit_value; end if;
      if not private.supply_price_ok(uv, cur) then uv := private.supply_market_price(cur); end if;
      update public.supply_listings set company_name = nm, city = town, quality_tier = qt, capacity_per_week = greatest(cap, committed, 1), logo_id = logo, backdrop_id = back,
          price_tier = pt, unit_value = uv, paused = false,
          price_changes = price_changes + case when live > 0 and (pt <> price_tier or uv <> unit_value) then live else 0 end
        where id = l.id returning * into l;
    end if;
    kept := kept || l.id;
  end loop;
  for l in select * from public.supply_listings s where s.owner_id = uid and not s.stopped and s.id <> all (kept) for update loop
    update public.supply_listings set stopped = true where id = l.id;
    perform private.supply_end_contracts(l.id, null, 'stopped');
  end loop;
  return coalesce((select jsonb_agg(private.supply_listing_json(s, uid) order by s.created_at, s.id)
                     from public.supply_listings s where s.owner_id = uid and not s.stopped), '[]'::jsonb);
end $$;

create or replace function private.supply_listing_json(l public.supply_listings, viewer uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.profiles;
begin
  select * into p from public.profiles where id = l.owner_id;
  return jsonb_build_object(
    'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'companyName', l.company_name,
    'companyKey', l.company_key, 'tradeID', l.trade_id, 'city', l.city, 'region', l.region, 'lineID', l.line_id,
    'priceTier', l.price_tier, 'qualityTier', l.quality_tier, 'capacityPerWeek', l.capacity_per_week, 'leadDays', l.lead_days,
    'minOrder', l.min_order, 'termsDays', l.terms_days, 'unitValue', l.unit_value, 'unitPrice', private.supply_unit_price(l),
    'currency', l.currency, 'logoID', l.logo_id, 'backdropID', l.backdrop_id,
    'linkKey', md5(p.link_key),
    'isFriend', private.are_friends(viewer, l.owner_id), 'paused', l.paused, 'stopped', l.stopped, 'expiresAt', l.expires_at,
    'committedUnits', private.supply_committed(l.id), 'effectiveCapacity', private.supply_effective_capacity(l),
    'availability', private.supply_availability(l, viewer, null), 'word', private.supply_word(l),
    'record', jsonb_build_object(
      'weeksTrading', l.weeks_trading, 'ordersTotal', l.orders_total, 'ordersOnTime', l.orders_on_time, 'unitsPromised', l.units_promised,
      'unitsDelivered', l.units_delivered, 'complaints', l.complaints, 'disputes', l.disputes, 'priceChanges', l.price_changes,
      'cleanWeeks', l.clean_weeks, 'deliveredTrend', l.delivered_trend, 'onTimeTrend', l.on_time_trend, 'lifetimeUnits', l.lifetime_units));
end $$;
