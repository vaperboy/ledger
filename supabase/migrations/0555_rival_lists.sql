create or replace function public.city_companies(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cc text := upper(trim(coalesce(p_country, '')));
begin
  if cc !~ '^[A-Z]{2}$' then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'city_companies', 120);
  return coalesce((select jsonb_agg(x.row || jsonb_build_object('rank', x.n) order by x.n) from (
    select row_number() over (order by private.is_computer(c.owner_id), c.price_level, md5(c.owner_id::text || ':' || c.company_key)) as n,
           jsonb_build_object('id', md5(c.owner_id::text || ':' || c.company_key), 'name', c.name, 'owner', p.display_name, 'trade', c.trade, 'city', c.city,
             'countryCode', c.country, 'size', case c.health::text when 'thriving' then 1.3 when 'healthy' then 1.1 when 'growing' then 1.1 when 'steady' then 1.1 when 'tight' then 0.9 when 'struggling' then 0.7 else 1 end,
             'priceLevel', c.price_level,
             'placeID', (select min(h.place_id) from public.city_holds h where h.owner_id = c.owner_id and h.company_key = c.company_key)) as row
      from public.companies_public c join public.profiles p on p.id = c.owner_id
     where c.country = cc and c.owner_id <> uid and p.deleted_at is null and not p.is_bot and not private.is_blocked_between(uid, c.owner_id)
       and (p.privacy = 'public' or exists (select 1 from public.city_holds h where h.owner_id = c.owner_id and h.company_key = c.company_key))
     order by n limit 500) x), '[]'::jsonb);
end $$;

create or replace function public.market_competitors(p_trade text, p_city text, p_country text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); tr text := trim(coalesce(p_trade, '')); town text := trim(coalesce(p_city, ''));
        cc text := upper(trim(coalesce(p_country, '')));
begin
  if char_length(tr) not between 1 and 40 or char_length(town) > 60 or cc !~ '^[A-Z]{2}$' then raise exception 'invalid_market' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'market_competitors', 400);
  return coalesce((select jsonb_agg(private.market_competitor_json(uid, x.c, x.p, x.near) order by x.near desc, x.fake, x.price, x.id)
    from (select c, p, lower(c.city) = lower(town) as near, private.is_computer(c.owner_id) as fake, c.price_level as price,
                 md5(c.owner_id::text || ':' || c.company_key) as id
            from public.companies_public c join public.profiles p on p.id = c.owner_id
           where p.deleted_at is null and c.owner_id <> uid and lower(c.trade) = lower(tr) and c.country = cc
             and not private.is_blocked_between(uid, c.owner_id)
           order by lower(c.city) = lower(town) desc, private.is_computer(c.owner_id), c.price_level, md5(c.owner_id::text || ':' || c.company_key)
           limit 30) x), '[]'::jsonb);
end $$;
