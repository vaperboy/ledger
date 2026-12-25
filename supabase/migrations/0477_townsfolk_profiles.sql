create or replace function private.profile_json(viewer uuid, target uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.profiles; rel text; is_self boolean; is_friend boolean; see_level boolean; see_detail boolean; see_companies boolean; see_presence boolean;
        places int; story text;
        n int; comps jsonb;
begin
  select * into p from public.profiles where id = target and deleted_at is null;
  if not found then return null; end if;
  rel := private.relation(viewer, target);
  is_self := rel = 'you'; is_friend := rel = 'friend';
  see_level := is_self or p.privacy in ('public', 'friends');
  see_detail := is_self or p.privacy = 'public' or (p.privacy = 'friends' and is_friend);
  see_companies := is_self or (is_friend and p.privacy <> 'private');
  see_presence := is_self or (is_friend and p.privacy <> 'private');
  see_presence := see_presence and not private.is_computer(target);
  select count(*) into n from public.companies_public where owner_id = target;
  select count(*) into places from public.city_holds where owner_id = target;
  select 'Trades in ' || x.city || ': ' || string_agg(x.trade, ', ' order by x.trade) || '.' into story from (
    select distinct c.city, lower(c.trade) as trade from public.city_holds h join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
     where h.owner_id = target and c.city <> '') x
   group by x.city order by count(*) desc, x.city limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('id', company_key, 'name', name, 'trade', trade, 'city', city,
           'countryCode', country, 'health', health) order by name), '[]'::jsonb) into comps
    from public.companies_public where owner_id = target;
  return jsonb_build_object(
    'id', p.id, 'code', p.code, 'avatarIcon', p.avatar_icon, 'avatarLook', p.avatar_look, 'displayName', p.display_name, 'avatarColour', p.avatar_colour, 'countryCode', p.country_code,
    'level', case when see_level then to_jsonb(p.level) else 'null'::jsonb end,
    'badges', case when see_level then to_jsonb(p.badges) else '[]'::jsonb end,
    'privacy', case p.privacy when 'public' then 'everyone' when 'friends' then 'friends' else 'onlyMe' end,
    'companyCount', case when see_detail then to_jsonb(n) else 'null'::jsonb end,
    'companies', case when see_companies then comps else 'null'::jsonb end,
    'gameWeek', case when see_detail then to_jsonb(p.game_week) else 'null'::jsonb end,
    'tradesCompleted', case when see_detail then to_jsonb(p.trades_completed) else 'null'::jsonb end,
    'lastSeen', case when see_presence and p.last_seen_at is not null then to_jsonb(extract(epoch from p.last_seen_at)) else 'null'::jsonb end,
    'placesHeld', case when see_level then to_jsonb(places) else 'null'::jsonb end,
    'about', case when see_level then to_jsonb(story) else 'null'::jsonb end,
    'relation', rel);
end $$;

create function public.city_companies(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cc text := upper(trim(coalesce(p_country, '')));
begin
  if cc !~ '^[A-Z]{2}$' then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'city_companies', 120);
  return coalesce((select jsonb_agg(x.row order by x.id) from (
    select md5(c.owner_id::text || ':' || c.company_key) as id,
           jsonb_build_object('id', md5(c.owner_id::text || ':' || c.company_key), 'name', c.name, 'owner', p.display_name, 'trade', c.trade, 'city', c.city,
             'countryCode', c.country, 'size', case c.health::text when 'thriving' then 1.3 when 'healthy' then 1.1 when 'growing' then 1.1 when 'steady' then 1.1 when 'tight' then 0.9 when 'struggling' then 0.7 else 1 end) as row
      from public.companies_public c join public.profiles p on p.id = c.owner_id
     where c.country = cc and c.owner_id <> uid and p.deleted_at is null and not p.is_bot and not private.is_blocked_between(uid, c.owner_id)
       and (p.privacy = 'public' or exists (select 1 from public.city_holds h where h.owner_id = c.owner_id and h.company_key = c.company_key))
     order by md5(c.owner_id::text || ':' || c.company_key) limit 500) x), '[]'::jsonb);
end $$;

revoke execute on function public.city_companies(text) from public, anon;
grant execute on function public.city_companies(text) to authenticated;
