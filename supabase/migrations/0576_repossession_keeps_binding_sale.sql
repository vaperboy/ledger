CREATE OR REPLACE FUNCTION public.sale_repossess(p_kind text, p_item bigint, p_country text, p_request uuid, p_package jsonb DEFAULT NULL::jsonb, p_design text DEFAULT NULL::text, p_city text DEFAULT NULL::text, p_title text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); made uuid; v numeric; ends timestamptz; price numeric; own record; asset text;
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
  asset := case p_kind when 'plot' then 'plot:' else 'building:' end || p_item;
  for own in
    select h.id from public.home_listings h where p_kind <> 'plot' and h.seller_id = uid and h.building_id = p_item and not h.forced and h.status in ('open', 'agreed')
    union
    select l.id from public.player_market_listings l where l.seller_id = uid and not l.forced and l.asset_keys && array[asset] and l.status in ('live', 'agreed')
    order by 1
  loop
    perform pg_advisory_xact_lock(hashtextextended('sale.' || own.id::text, 0));
  end loop;
  if exists (select 1 from public.home_listings h where p_kind = 'home' and h.seller_id = uid and h.building_id = p_item and not h.forced
        and (h.status = 'agreed' or (h.status = 'open' and h.method in ('round', 'auction') and h.leader_offer is not null and h.bid >= coalesce(h.reserve, h.price))))
     or exists (select 1 from public.player_market_listings l where p_kind <> 'home' and l.seller_id = uid and not l.forced and l.asset_keys && array[asset]
        and (l.status = 'agreed' or (l.status = 'live' and l.method in ('round', 'auction') and l.leader_offer is not null and l.top_bid >= coalesce(l.reserve, l.unit_price)))) then
    raise exception 'binding' using errcode = 'P0001';
  end if;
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
