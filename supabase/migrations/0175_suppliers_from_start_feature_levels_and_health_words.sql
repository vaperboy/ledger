delete from public.feature_levels where feature in (
-- feature_levels:removed:begin
  'suppliers'
-- feature_levels:removed:end
);

alter type public.company_health add value if not exists 'tight';
alter type public.company_health add value if not exists 'healthy';
alter type public.company_health add value if not exists 'setup';

create or replace function public.market_competitors(p_trade text, p_city text, p_country text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); tr text := trim(coalesce(p_trade, '')); town text := trim(coalesce(p_city, ''));
        cc text := upper(trim(coalesce(p_country, '')));
begin
  if char_length(tr) not between 1 and 40 or char_length(town) > 60 or cc !~ '^[A-Z]{2}$' then raise exception 'invalid_market' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'market_competitors', 400);
  return coalesce((select jsonb_agg(private.market_competitor_json(uid, x.c, x.p, x.near) order by x.near desc, x.rank desc, x.nm)
    from (select c, p, lower(c.city) = lower(town) as near, c.name as nm,
                 case c.health::text when 'thriving' then 5 when 'healthy' then 4 when 'growing' then 4 when 'steady' then 3 when 'tight' then 2
                                     when 'new' then 1 when 'setup' then 1 else 0 end as rank
            from public.companies_public c join public.profiles p on p.id = c.owner_id
           where p.deleted_at is null and c.owner_id <> uid and lower(c.trade) = lower(tr) and c.country = cc
             and not private.is_blocked_between(uid, c.owner_id)
           order by lower(c.city) = lower(town) desc, c.updated_at desc
           limit 30) x), '[]'::jsonb);
end $$;
