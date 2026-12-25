alter table private.city_rivalries add column a_days bigint[] not null default '{}', add column b_days bigint[] not null default '{}';
alter table public.player_market_listings add column bargain_company text check (bargain_company is null or char_length(bargain_company) between 1 and 40);

create or replace function private.rivalry_count(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r private.city_rivalries; d int; upto int; mine bigint; theirs bigint;
begin
  select * into r from private.city_rivalries where id = p_id for update;
  if not found or r.status <> 'running' then return; end if;
  upto := least(7, floor(extract(epoch from now() - (r.ends_at - private.game_days(7))) / extract(epoch from private.game_days(1))))::int;
  for d in r.counted + 1 .. upto loop
    mine := private.rivalry_guests(r.id, r.a_place, r.a_owner, r.trade, d);
    theirs := private.rivalry_guests(r.id, r.b_place, r.b_owner, r.trade, d);
    update private.city_rivalries set counted = d, a_guests = a_guests + mine, b_guests = b_guests + theirs, a_days = a_days || mine, b_days = b_days || theirs where id = r.id;
  end loop;
end $$;

create function private.rivalry_company(p_place text, p_owner uuid) returns text language sql stable security definer set search_path = '' as $$
  select f.name from public.city_holds h join public.companies_public f on f.owner_id = h.owner_id and f.company_key = h.company_key
   where h.place_id = p_place and h.owner_id = p_owner;
$$;

create function private.rivalry_price(p_place text, p_owner uuid) returns int language sql stable security definer set search_path = '' as $$
  select f.price_level::int from public.city_holds h join public.companies_public f on f.owner_id = h.owner_id and f.company_key = h.company_key
   where h.place_id = p_place and h.owner_id = p_owner;
$$;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.rivalry_json(uuid, private.city_rivalries)'::regprocedure);
  a := '''trade'', r.trade,';
  if position(a in def) = 0 then raise exception 'rivalry_json changed'; end if;
  execute replace(def, a, a || ' ''askedAt'', extract(epoch from r.asked_at),
    ''myDays'', to_jsonb(case when uid = r.a_owner then r.a_days else r.b_days end), ''theirDays'', to_jsonb(case when uid = r.a_owner then r.b_days else r.a_days end),
    ''myCompany'', private.rivalry_company(case when uid = r.a_owner then r.a_place else r.b_place end, uid),
    ''theirCompany'', private.rivalry_company(case when uid = r.a_owner then r.b_place else r.a_place end, case when uid = r.a_owner then r.b_owner else r.a_owner end),
    ''myPrice'', private.rivalry_price(case when uid = r.a_owner then r.a_place else r.b_place end, uid),');

  def := pg_get_functiondef('public.party_list(text, text)'::regprocedure);
  a := '''openedAt'', extract(epoch from h.company_since),';
  if position(a in def) = 0 then raise exception 'party_list changed'; end if;
  execute replace(def, a, a || ' ''endsAt'', extract(epoch from h.company_since + make_interval(days => private.city_num(''partyDays'')::int)),');

  def := pg_get_functiondef('public.use_quote(text)'::regprocedure);
  a := '''days'', private.city_num(''useChangeDays'')::int,';
  if position(a in def) = 0 then raise exception 'use_quote changed'; end if;
  execute replace(def, a, a || ' ''permit'', private.city_num(''usePermit'')::bigint,');

  def := pg_get_functiondef('private.pm_listing_json(public.player_market_listings)'::regprocedure);
  a := '''bargain'', l.bargain,';
  if position(a in def) = 0 then raise exception 'pm_listing_json changed'; end if;
  execute replace(def, a, a || ' ''closedCompany'', l.bargain_company,
    ''usual'', case when l.bargain then round(private.pm_reference_server(l.country_code, private.pm_subject(l.kind, l.good), l.age_years)
      * case when l.kind = ''equipmentOrVehicle'' then jsonb_array_length(l.assets) else 1 end, 2) end,');
end $$;

create function public.bargain_name(p_listing uuid, p_company text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings;
begin
  update public.player_market_listings set bargain_company = coalesce(bargain_company, private.push_safe(p_company, 'A business'))
   where id = p_listing and seller_id = uid and bargain returning * into l;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.pm_listing_json(l);
end $$;

create function public.bargain_list(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); rows jsonb; places jsonb;
begin
  with live as (
    select l.* from public.player_market_listings l
     where l.country_code = p_country and l.bargain and l.status = 'live' and l.expires_at > now() and l.quantity > 0 and not private.is_blocked_between(uid, l.seller_id)
     order by l.expires_at, l.id limit 60)
  select coalesce(jsonb_agg(private.pm_listing_json(x) || jsonb_build_object('mine', x.seller_id = uid, 'sellerName', private.display_name(x.seller_id)) order by x.expires_at, x.id), '[]'::jsonb)
    into rows from (select * from public.player_market_listings where id in (select id from live)) x;
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'sellerID', a.seller_id, 'kind', a.kind, 'price', a.unit_price, 'title', to_jsonb(a) ->> 'title', 'endsAt', extract(epoch from a.ends_at)) order by a.ends_at, a.id), '[]'::jsonb)
    into places from public.player_market_listings a
   where a.country_code = p_country and a.status = 'live' and a.method = 'auction' and a.kind in ('plot', 'buildingForSale') and a.ends_at > now()
     and a.seller_id in (select seller_id from public.player_market_listings where country_code = p_country and bargain and status = 'live' and expires_at > now())
     and not private.is_blocked_between(uid, a.seller_id);
  return jsonb_build_object('items', rows, 'places', places);
end $$;

revoke all on function private.rivalry_company(text, uuid), private.rivalry_price(text, uuid) from public, anon, authenticated;
revoke execute on function public.bargain_name(uuid, text), public.bargain_list(text) from public, anon, authenticated;
grant execute on function public.bargain_name(uuid, text), public.bargain_list(text) to authenticated;
