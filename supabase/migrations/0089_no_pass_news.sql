create or replace function private.post_event(uid uuid, k public.player_event_kind, p_trade text, p_city text, p_company text, p_count int, p_other text, p_club text, p_key text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if k = 'seasonMilestone' then return; end if;
  if not private.publishes(uid) then return; end if;
  insert into public.player_events (player_id, kind, trade, city, company, count, other_name, club, dedupe_key) values (uid, k, p_trade, p_city, p_company, p_count, p_other, p_club, p_key)
    on conflict do nothing;
end $$;
revoke all on function private.post_event(uuid, public.player_event_kind, text, text, text, int, text, text, text) from public, anon, authenticated;

create or replace function private.bot_events(b public.bots, p public.profiles, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare c public.companies_public; kind int; n int; other text; club text; m bigint;
begin
  if abs(hashtext(p.id::text || ':' || hour_key)) % 1000 >= 45 then return; end if;
  select * into c from public.companies_public where owner_id = p.id order by company_key limit 1;
  kind := abs(hashtext(p.id::text || 'k' || hour_key)) % 5;
  if kind = 0 then
    n := 2 + (p.game_week / 40) % 10;
    perform private.post_event(p.id, 'branchMilestone', c.trade, c.city, c.name, n, null, null, 'bot:branch:' || n);
  elsif kind = 1 then
    perform private.post_event(p.id, 'wentViral', c.trade, c.city, c.name, null, null, null, 'bot:viral:' || (p.game_week / 120));
  elsif kind = 2 then
    m := (array[100, 500, 1000, 5000, 10000, 20000])[1 + least(5, p.game_week / 90)];
    perform private.post_event(p.id, 'supplierMilestone', c.trade, c.city, c.name, m::int, null, null, 'bot:supply:' || m);
  elsif kind = 3 then
    select cp.name into other from public.companies_public cp join public.bots ob on ob.user_id = cp.owner_id and ob.active
     where cp.owner_id <> p.id order by hashtext(cp.owner_id::text || hour_key::text) limit 1;
    if other is not null then perform private.post_event(p.id, 'acquisition', c.trade, c.city, c.name, null, other, null, 'bot:acq:' || other); end if;
  else
    select name into club from public.association_clubs order by hashtext(id || p.id::text) limit 1;
    if club is not null then perform private.post_event(p.id, 'newAssociation', null, null, null, null, null, club, 'bot:club:' || club); end if;
  end if;
end $$;
revoke all on function private.bot_events(public.bots, public.profiles, bigint) from public, anon, authenticated;

create or replace function public.record_player_event(p_kind public.player_event_kind, p_trade text default null, p_city text default null, p_company text default null,
  p_count int default null, p_other text default null) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_kind not in ('branchMilestone', 'acquisition') then raise exception 'not_reportable' using errcode = 'P0001'; end if;
  if p_kind = 'branchMilestone' and (p_count is null or p_count < 2 or p_count > 1000 or (p_company is null and p_trade is null)) then raise exception 'invalid_event' using errcode = 'P0001'; end if;
  if p_kind = 'acquisition' and (p_other is null or (p_company is null and p_trade is null)) then raise exception 'invalid_event' using errcode = 'P0001'; end if;
  if (select count(*) from public.player_events where player_id = uid and created_at > now() - interval '1 day') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  perform private.post_event(uid, p_kind, p_trade, p_city, p_company, p_count, p_other, null, p_kind || ':' || coalesce(p_company, p_trade, '') || ':' || coalesce(p_other, '') || ':' || coalesce(p_count::text, ''));
end $$;
revoke execute on function public.record_player_event(public.player_event_kind, text, text, text, int, text) from public, anon, authenticated;

create or replace function public.news_feed(p_filter text default 'everyone', p_limit int default 50) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); my_country text; my_trades text[];
begin
  if p_filter not in ('everyone', 'friends', 'myTrade', 'myCountry') then raise exception 'invalid_filter' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  select coalesce(array_agg(lower(trade)), '{}') into my_trades from public.companies_public where owner_id = uid;
  return coalesce((select jsonb_agg(r.j order by r.at desc) from (
    select e.created_at as at, jsonb_build_object('id', e.id, 'kind', e.kind, 'playerID', p.id, 'playerName', p.display_name, 'countryCode', p.country_code,
        'audience', case p.privacy when 'public' then 'everyone' else 'friends' end, 'day', floor(extract(epoch from e.created_at) / 86400)::int,
        'trade', e.trade, 'city', e.city, 'company', e.company, 'count', e.count, 'otherName', e.other_name, 'club', e.club,
        'isFriend', private.are_friends(uid, p.id), 'namesVisible', p.id = uid or private.are_friends(uid, p.id)) as j
      from (select * from public.player_events where kind <> 'seasonMilestone' order by created_at desc limit 500) e
      join public.profiles p on p.id = e.player_id and p.deleted_at is null
     where (p.id = uid
            or (not private.is_blocked_between(uid, p.id)
                and (p.privacy = 'public' or (p.privacy = 'friends' and private.are_friends(uid, p.id)))))
       and (p_filter = 'everyone'
            or (p_filter = 'friends' and (p.id = uid or private.are_friends(uid, p.id)))
            or (p_filter = 'myTrade' and lower(e.trade) = any (my_trades))
            or (p_filter = 'myCountry' and p.country_code = my_country))
     order by e.created_at desc
     limit greatest(1, least(coalesce(p_limit, 50), 100))) r), '[]'::jsonb);
end $$;
revoke execute on function public.news_feed(text, int) from public, anon;
grant execute on function public.news_feed(text, int) to authenticated;

delete from public.player_events where kind = 'seasonMilestone';
