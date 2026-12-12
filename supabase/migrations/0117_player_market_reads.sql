create function public.player_market_browse(p_country text default null, p_kind text default null, p_limit int default 200) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); out jsonb;
begin
  if p_country is not null and p_country !~ '^[A-Z]{2}$' then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  if p_kind is not null and p_kind not in ('goods', 'equipmentOrVehicle', 'buildingForSale', 'buildingForRent', 'plot', 'wholeBusiness') then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  perform private.pm_expire_stale();
  select coalesce(jsonb_agg(x.j order by x.unit_price, x.created_at, x.id), '[]'::jsonb) into out from (
    select l.id, l.unit_price, l.created_at,
           private.pm_listing_json(l) || jsonb_build_object('sellerName', private.display_name(l.seller_id), 'mine', l.seller_id = uid,
             'computer', exists (select 1 from private.computer_players c where c.user_id = l.seller_id)) as j
      from public.player_market_listings l
     where l.status = 'live' and l.expires_at > now() and l.quantity > 0
       and (p_country is null or l.country_code = p_country) and (p_kind is null or l.kind = p_kind)
       and (l.seller_id = uid or not private.is_blocked_between(uid, l.seller_id))
     order by l.unit_price, l.created_at, l.id
     limit least(greatest(coalesce(p_limit, 200), 1), 300)) x;
  return out;
end $$;

create function public.player_market_mine() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.pm_expire_stale();
  return jsonb_build_object(
    'listings', coalesce((select jsonb_agg(private.pm_listing_json(l) order by l.created_at, l.id) from public.player_market_listings l where l.seller_id = uid and l.status = 'live'), '[]'::jsonb),
    'leases', coalesce((select jsonb_agg(private.pm_lease_json(r) order by r.started_at, r.id) from public.player_market_leases r where r.status = 'active' and (r.landlord_id = uid or r.tenant_id = uid)), '[]'::jsonb));
end $$;

revoke all on function public.player_market_browse(text, text, int), public.player_market_mine() from public, anon;
grant execute on function public.player_market_browse(text, text, int), public.player_market_mine() to authenticated;
