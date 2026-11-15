-- Market competitors also carry the owner's shared look (avatar and profile backdrop), so the app can draw the real player's portrait.
create or replace function private.market_competitor_json(viewer uuid, c public.companies_public, p public.profiles, near boolean) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare shown boolean; salt int := abs(hashtext(c.owner_id::text || c.company_key));
begin
  shown := p.privacy = 'public' or (p.privacy = 'friends' and private.are_friends(viewer, p.id));
  return jsonb_build_object(
    'id', md5(c.owner_id::text || ':' || c.company_key),
    'name', c.name, 'trade', c.trade, 'city', c.city, 'countryCode', c.country, 'health', c.health, 'sameCity', near,
    'priceLevel', case when p.is_bot then salt % 3 - 1 else c.price_level end,
    'staff', case when p.is_bot then 2 + salt % 28 else c.staff end,
    'owner', case when shown then jsonb_build_object('id', p.id, 'code', p.code, 'displayName', p.display_name, 'avatarColour', p.avatar_colour,
                                                    'avatarLook', p.avatar_look)
                  else 'null'::jsonb end);
end $$;

revoke execute on function private.market_competitor_json(uuid, public.companies_public, public.profiles, boolean) from public, anon, authenticated;
