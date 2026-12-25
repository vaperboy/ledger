create function private.sale_deliverable(p_kind text, p_listing uuid, p_buyer uuid, p_price numeric) returns boolean language plpgsql security definer set search_path = '' as $$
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
    and not exists (select 1 from public.blocks b where b.blocker_id = m.seller_id and b.blocked_id = p_buyer)
    and not exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id
      where h.owner_id = m.seller_id and h.asset_kind || ':' || h.item_id = any (m.asset_keys)
        and (exists (select 1 from private.road_takings t where t.place_id = h.place_id and t.status in ('offered', 'accepted', 'sued'))
          or (p.starter and ((h.source <> 'saved' and h.since > now() - make_interval(days => private.late_num('new.resaleDays')::int)) or not private.is_new_player(p_buyer)))));
exception when raise_exception then return false;
end $$;
revoke all on function private.sale_deliverable(text, uuid, uuid, numeric) from public, anon, authenticated;

create function private.sale_keep_promised_home() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.home_listings h where h.seller_id = new.seller_id and new.asset_keys && array['building:' || h.building_id]
      and (h.status = 'agreed' or (h.status = 'open' and h.leader_offer is not null and h.bid >= coalesce(h.reserve, h.price)))) then
    raise exception 'listed_elsewhere' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function private.sale_keep_promised_home() from public, anon, authenticated;
create trigger sale_keep_promised_home before insert on public.player_market_listings for each row execute function private.sale_keep_promised_home();

CREATE OR REPLACE FUNCTION private.sale_close(p_kind text, p_listing uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s private.sale_subject := private.sale_get(p_kind, p_listing); o public.private_offers;
begin
  if s.status = 'agreed' and s.due_at <= now() then
    select * into o from public.private_offers where id = s.leader for update;
    if found and not private.sale_deliverable(p_kind, p_listing, o.buyer_id, s.bid) then
      perform private.offer_release(o.id);
      update public.private_offers set status = 'declined', answered_at = now() where id = o.id;
      perform private.sale_tell(o.buyer_id, o.id, 'closed', 'The sale could not go through', 'Your money for ' || s.title || ' is back.', 'n');
      perform private.sale_put(p_kind, p_listing, s.method, 'withdrawn', null, null, null, null);
      return;
    end if;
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
    exception when raise_exception or unique_violation or check_violation or not_null_violation then
      perform private.sale_reset(p_kind, p_listing, 'The sale could not go through');
    end;
  elsif s.ends_at + make_interval(hours => private.pm_num('sale.seller_hours')::int) <= now() then
    perform private.sale_reset(p_kind, p_listing, 'The seller did not take the highest bid');
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.sale_repossess(p_kind text, p_item bigint, p_country text, p_request uuid, p_package jsonb DEFAULT NULL::jsonb, p_design text DEFAULT NULL::text, p_city text DEFAULT NULL::text, p_title text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); made uuid; v numeric; ends timestamptz; price numeric;
begin
  if p_kind is null or p_kind not in ('home', 'plot', 'building') or p_item is null or p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('pm_create:' || uid::text, 0));
  if p_kind = 'home' then
    select id into made from public.home_listings where seller_id = uid and building_id = p_item and forced and (status in ('open', 'agreed') or request_id = p_request) limit 1;
  else
    select id into made from public.player_market_listings where seller_id = uid and forced and asset_keys && array[p_kind || ':' || p_item]
      and (status in ('live', 'agreed') or request_id = p_request) limit 1;
  end if;
  if made is not null then return jsonb_build_object('listingID', made, 'kind', p_kind, 'duplicate', true); end if;
  perform private.require_free(uid, 'trade');
  if not exists (select 1 from public.player_holdings where owner_id = uid and kind = case p_kind when 'plot' then 'plot' else 'building' end and item_id = p_item) then
    raise exception 'not_held' using errcode = 'P0001';
  end if;
  if char_length(p_package::text) > 40000 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  if p_kind = 'home' then
    if exists (select 1 from public.home_listings where seller_id = uid and request_id = p_request) then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    v := private.home_value(uid, p_item, p_design, p_country);
    update public.home_listings set status = 'withdrawn' where seller_id = uid and building_id = p_item and status = 'open' and not forced;
    made := (public.home_list(p_request, p_item, p_design, p_country, p_city, p_title, round(v, 2), p_package) ->> 'id')::uuid;
    price := round(v * private.pm_num('sale.forced_share'), 2);
    ends := now() + make_interval(hours => private.pm_num('sale.auction_hours')::int);
    update public.home_listings set forced = true, method = 'auction', price = price_of.p, reserve = price_of.p, ends_at = ends, expires_at = ends + interval '7 days'
      from (select price as p) price_of where id = made;
  else
    made := private.sale_force_place(uid, p_kind, p_item, p_country, 0, p_request);
    if p_package is not null and p_package ->> 'k' = p_kind and jsonb_typeof(p_package -> 'd') = 'object' then
      update public.player_market_listings set package = p_package where id = made;
    end if;
  end if;
  return jsonb_build_object('listingID', made, 'kind', p_kind, 'duplicate', false);
end $function$;

CREATE OR REPLACE FUNCTION public.sale_list_place(p_request uuid, p_kind text, p_item bigint, p_country text, p_price numeric, p_package jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); made uuid;
begin
  if p_kind is null or p_kind not in ('plot', 'building') or p_item is null or p_request is null or p_package is null or jsonb_typeof(p_package) <> 'object'
     or p_package ->> 'k' is distinct from p_kind or char_length(p_package::text) > 40000 or jsonb_typeof(p_package -> 'd') is distinct from 'object' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  made := (public.player_market_create(case p_kind when 'plot' then 'plot' else 'buildingForSale' end, p_country, null,
    jsonb_build_array(jsonb_build_object('kind', p_kind, 'id', p_item)), 1, p_price, null, null, p_price, p_request) ->> 'id')::uuid;
  update public.player_market_listings set package = p_package where id = made and seller_id = uid and package is null;
  return (select private.pm_listing_json(l) from public.player_market_listings l where l.id = made);
end $function$;
