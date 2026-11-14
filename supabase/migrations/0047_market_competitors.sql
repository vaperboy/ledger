-- Market competitors: the companies of other players in a trade and a country, nearest city first, with how they price
-- and how big they are. Read-only for game data; each call is counted against a daily cap.

-- How a company prices against its market (-1 cheaper, 0 about the market, 1 dearer) and its staff, sent with progress.
alter table public.companies_public add column if not exists price_level smallint not null default 0 check (price_level between -1 and 1);
alter table public.companies_public add column if not exists staff int not null default 0 check (staff between 0 and 100000);
create index if not exists companies_public_trade_country on public.companies_public (lower(trade), country);

-- Same as before, and also keeps each company's price level and staff when the app sends them.
create or replace function public.share_progress(p_level int default null, p_badges text[] default null, p_game_week int default null,
                                                 p_trades_completed int default null, p_companies jsonb default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); c jsonb; b text; cur public.profiles; behind boolean;
begin
  select * into cur from public.profiles where id = uid and deleted_at is null for update;
  if not found then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if p_level is not null and p_level not between 0 and 1000 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_game_week is not null and p_game_week < 0 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_trades_completed is not null and p_trades_completed < 0 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_badges is not null then
    if cardinality(p_badges) > 64 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
    foreach b in array p_badges loop
      if b is null or char_length(b) not between 1 and 40 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
    end loop;
  end if;
  if p_companies is not null then
    if jsonb_typeof(p_companies) <> 'array' or jsonb_array_length(p_companies) > 50 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
    for c in select * from jsonb_array_elements(p_companies) loop
      if coalesce(c->>'id', '') = '' or coalesce(c->>'name', '') = ''
         or not ((c->>'health') = any (enum_range(null::public.company_health)::text[]))
         or coalesce(c->>'priceLevel', '0') !~ '^-?[01]$' or coalesce(c->>'staff', '0') !~ '^[0-9]{1,5}$' then
        raise exception 'invalid_progress' using errcode = 'P0001';
      end if;
    end loop;
  end if;
  behind := p_game_week is not null and p_game_week < cur.game_week;
  update public.profiles set
      level = greatest(level, coalesce(p_level, level)),
      badges = case when p_badges is null then badges else array(select distinct x from unnest(badges || p_badges) x order by x limit 64) end,
      game_week = greatest(game_week, coalesce(p_game_week, game_week)),
      trades_completed = greatest(trades_completed, coalesce(p_trades_completed, trades_completed))
   where id = uid;
  if p_companies is not null and not behind then
    delete from public.companies_public where owner_id = uid;
    insert into public.companies_public (owner_id, company_key, name, trade, city, country, health, price_level, staff)
      select uid, e->>'id', e->>'name', coalesce(e->>'trade', ''), coalesce(e->>'city', ''), coalesce(e->>'countryCode', 'US'),
             (e->>'health')::public.company_health, coalesce((e->>'priceLevel')::smallint, 0), coalesce((e->>'staff')::int, 0)
        from jsonb_array_elements(p_companies) e;
  end if;
  return private.profile_json(uid, uid);
end $$;

-- One competitor as the app reads it. The owner is named only when their privacy lets this viewer see them.
create function private.market_competitor_json(viewer uuid, c public.companies_public, p public.profiles, near boolean) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare shown boolean; salt int := abs(hashtext(c.owner_id::text || c.company_key));
begin
  shown := p.privacy = 'public' or (p.privacy = 'friends' and private.are_friends(viewer, p.id));
  return jsonb_build_object(
    'id', md5(c.owner_id::text || ':' || c.company_key),
    'name', c.name, 'trade', c.trade, 'city', c.city, 'countryCode', c.country, 'health', c.health, 'sameCity', near,
    -- World-run owners never send figures, so theirs are drawn from the company itself and stay the same between calls.
    'priceLevel', case when p.is_bot then salt % 3 - 1 else c.price_level end,
    'staff', case when p.is_bot then 2 + salt % 28 else c.staff end,
    'owner', case when shown then jsonb_build_object('id', p.id, 'code', p.code, 'displayName', p.display_name, 'avatarColour', p.avatar_colour)
                  else 'null'::jsonb end);
end $$;

-- The companies of other players in this trade and country, nearest city first. While the world keeps fake players and a market
-- has fewer than six, their owners fill it with companies made from the trade and the city; nothing is written.
create function public.market_competitors(p_trade text, p_city text, p_country text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); tr text := trim(coalesce(p_trade, '')); town text := trim(coalesce(p_city, ''));
        cc text := upper(trim(coalesce(p_country, ''))); res jsonb; n int; fill jsonb;
begin
  if char_length(tr) not between 1 and 40 or char_length(town) > 60 or cc !~ '^[A-Z]{2}$' then raise exception 'invalid_market' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'market_competitors', 400);
  select coalesce(jsonb_agg(private.market_competitor_json(uid, x.c, x.p, x.near) order by x.near desc, x.rank desc, x.nm), '[]'::jsonb), count(*)
    into res, n
    from (select c, p, lower(c.city) = lower(town) as near, c.name as nm,
                 case c.health when 'thriving' then 4 when 'growing' then 3 when 'steady' then 2 when 'new' then 1 else 0 end as rank
            from public.companies_public c join public.profiles p on p.id = c.owner_id
           where p.deleted_at is null and c.owner_id <> uid and lower(c.trade) = lower(tr) and c.country = cc
             and not private.is_blocked_between(uid, c.owner_id)
           order by lower(c.city) = lower(town) desc, c.updated_at desc
           limit 30) x;
  if n < 6 and town <> '' and not private.fakes_removed() then
    select coalesce(jsonb_agg(f.j order by f.k), '[]'::jsonb) into fill
      from (select private.market_competitor_json(uid,
                     row(p.id, left('m-' || md5(lower(tr) || ':' || lower(town) || ':' || cc), 40), left(coalesce(nullif(split_part(p.display_name, ' ', 2), ''), p.display_name) || ' ' || tr, 40),
                         tr, town, cc, (array['steady','growing','thriving','steady','new'])[1 + abs(hashtext(p.id::text || tr)) % 5]::public.company_health,
                         now(), 0, 0)::public.companies_public, p, true) as j,
                   hashtext(p.id::text || lower(tr) || lower(town)) as k
              from public.profiles p
             where p.is_bot and p.deleted_at is null and p.country_code = cc
               and not exists (select 1 from public.companies_public o where o.owner_id = p.id and lower(o.trade) = lower(tr) and o.country = cc)
             order by hashtext(p.id::text || lower(tr) || lower(town))
             limit greatest(0, least(6 - n, 1 + abs(hashtext(lower(tr) || lower(town))) % 4))) f;
    res := res || fill;
  end if;
  return res;
end $$;

revoke execute on all functions in schema public from public, anon;
revoke execute on function private.market_competitor_json(uuid, public.companies_public, public.profiles, boolean) from public, anon, authenticated;
grant execute on function public.market_competitors(text, text, text), public.share_progress(int, text[], int, int, jsonb) to authenticated;
