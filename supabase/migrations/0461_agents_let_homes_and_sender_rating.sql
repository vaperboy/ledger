insert into public.city_rules (key, value) values ('agentLetMonths', 1) on conflict (key) do nothing;

alter table public.city_agent_mandates alter column listing_id drop not null;
alter table public.city_agent_mandates add column rent_id uuid references public.player_market_listings (id) on delete cascade;
alter table public.city_agent_mandates add constraint city_agent_mandate_target check (num_nonnulls(listing_id, rent_id) = 1);
create unique index city_agent_mandate_rent_one on public.city_agent_mandates (rent_id) where status in ('asked', 'accepted');

create function private.city_agent_target(uid uuid, p_listing uuid) returns table (is_let boolean, building_id bigint, country_code text)
language sql stable security definer set search_path = '' as $$
  select false, h.building_id, h.country_code from public.home_listings h where h.id = p_listing and h.seller_id = uid and h.status in ('open', 'agreed')
  union all
  select true, split_part(m.asset_keys[1], ':', 2)::bigint, m.country_code from public.player_market_listings m
   where m.id = p_listing and m.seller_id = uid and m.kind = 'buildingForRent' and m.design is not null and m.status = 'live' and m.expires_at > now();
$$;

create function private.city_agent_open(p_listing uuid, p_rent uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.home_listings h where h.id = p_listing and h.status in ('open', 'agreed'))
      or exists (select 1 from public.player_market_listings m where m.id = p_rent and m.status = 'live' and m.expires_at > now());
$$;

create or replace function private.city_agent_deals(uid uuid, p_company text, p_country text, p_area smallint) returns int language sql stable security definer set search_path = '' as $$
  select count(distinct coalesce(m.place_id, m.listing_id::text, m.rent_id::text))::int from public.city_agent_mandates m
   where m.agent_id = uid and m.agent_company = p_company and m.status = 'sold' and m.country_code = p_country
     and m.area is not distinct from p_area and m.sold_at > now() - make_interval(days => private.city_num('agentMemoryDays')::int);
$$;

create or replace function public.city_agent_list(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t record; spot public.city_places;
begin
  select * into t from private.city_agent_target(uid, p_listing);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  spot := private.city_agent_spot(uid, t.building_id);
  return jsonb_build_object('feeMille', private.city_num('agentFeeMille'), 'letMonths', private.city_num('agentLetMonths'), 'letting', t.is_let, 'area', spot.area,
    'mandate', (select jsonb_build_object('id', m.id, 'status', m.status, 'name', private.city_service_name(m.agent_id, m.agent_company))
      from public.city_agent_mandates m where (m.listing_id = p_listing or m.rent_id = p_listing) and m.status in ('asked', 'accepted')),
    'agents', coalesce((select jsonb_agg(row) from (
      select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name,
        'deals', private.city_agent_deals(c.owner_id, c.company_key, t.country_code, spot.area)) as row
      from public.companies_public c join public.profiles f on f.id = c.owner_id
      where private.city_trade_id(c.trade) = 'estate' and c.country = t.country_code and c.owner_id <> uid and not f.is_bot and f.deleted_at is null
        and not private.is_computer(c.owner_id) and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
      order by private.city_agent_deals(c.owner_id, c.company_key, t.country_code, spot.area) desc, f.last_seen_at desc nulls last, c.name
      limit 30) q), '[]'::jsonb));
end $$;

create or replace function public.city_agent_page(p_listing uuid, p_agent uuid, p_company text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t record; c public.companies_public;
begin
  select * into t from private.city_agent_target(uid, p_listing);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into c from public.companies_public where owner_id = p_agent and company_key = p_company;
  if not found or private.city_trade_id(c.trade) <> 'estate' or private.is_blocked_between(uid, p_agent) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('name', c.name, 'city', c.city, 'feeMille', private.city_num('agentFeeMille'), 'letMonths', private.city_num('agentLetMonths'), 'letting', t.is_let,
    'address', (select p.address from public.city_holds h join public.city_places p on p.id = h.place_id
      where h.owner_id = p_agent and h.company_key = p_company order by p.id limit 1),
    'done', (select count(distinct coalesce(m.place_id, m.listing_id::text, m.rent_id::text))::int from public.city_agent_mandates m
      where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'sold' and m.sold_at > now() - make_interval(days => private.city_num('agentMemoryDays')::int)),
    'areas', coalesce((select jsonb_agg(jsonb_build_object('area', q.area, 'sold', q.sold) order by q.sold desc, q.area) from (
      select m.area, count(distinct coalesce(m.place_id, m.listing_id::text, m.rent_id::text))::int as sold from public.city_agent_mandates m
       where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'sold' and m.area is not null
         and m.sold_at > now() - make_interval(days => private.city_num('agentMemoryDays')::int) group by m.area) q), '[]'::jsonb),
    'listed', (select count(*)::int from public.city_agent_mandates m
      where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'accepted' and private.city_agent_open(m.listing_id, m.rent_id)),
    'homes', coalesce((select jsonb_agg(row) from (
      select x.row from (
        select jsonb_build_object('id', h.id, 'title', h.title, 'design', h.design, 'price', h.price, 'currency', h.currency, 'let', false) as row, h.created_at, h.id
          from public.city_agent_mandates m join public.home_listings h on h.id = m.listing_id
         where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'accepted' and h.status = 'open' and h.method <> 'private'
        union all
        select jsonb_build_object('id', r.id, 'title', r.home ->> 'title', 'design', r.design, 'price', r.unit_price, 'currency', r.currency, 'let', true), r.created_at, r.id
          from public.city_agent_mandates m join public.player_market_listings r on r.id = m.rent_id
         where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'accepted' and r.status = 'live' and r.expires_at > now()
      ) x order by x.created_at desc, x.id limit 6) q), '[]'::jsonb));
end $$;

create or replace function public.city_agent_ask(p_listing uuid, p_agent uuid, p_company text) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t record; spot public.city_places; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into t from private.city_agent_target(uid, p_listing);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_agent = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  if private.city_service_company(p_agent, p_company) <> 'estate' then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  if private.linked(uid, p_agent) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  perform private.company_seen(p_agent);
  if private.same_device(uid, p_agent) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, p_agent) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_agent_mandates where (listing_id = p_listing or rent_id = p_listing) and status in ('asked', 'accepted')) then raise exception 'already_called' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_agent_mandates m
        where m.agent_id = p_agent and m.agent_company = p_company and m.status in ('asked', 'accepted') and private.city_agent_open(m.listing_id, m.rent_id))
       >= private.city_num('agentOpenPerCompany') then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
  spot := private.city_agent_spot(uid, t.building_id);
  insert into public.city_agent_mandates (listing_id, rent_id, seller_id, agent_id, agent_company, place_id, area, country_code, fee_mille)
    values (case when not t.is_let then p_listing end, case when t.is_let then p_listing end, uid, p_agent, p_company, spot.id, spot.area, t.country_code,
      private.city_num('agentFeeMille')::int) returning id into made;
  perform private.city_service_tell(p_agent, 'city_service_offer', case when t.is_let then 'Home to let' else 'Home to sell' end,
    case when t.is_let then 'An owner asks your agency to let a home.' else 'An owner asks your agency to sell a home.' end, made::text, 'bid');
  return made;
end $$;

create or replace function public.city_agent_answer(p_mandate uuid, p_accept boolean) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); m public.city_agent_mandates; verb text;
begin
  select * into m from public.city_agent_mandates where id = p_mandate and agent_id = uid and status = 'asked' for update;
  if not found or not private.city_agent_open(m.listing_id, m.rent_id) then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  verb := case when m.rent_id is null then 'sell' else 'let' end;
  update public.city_agent_mandates set status = case when p_accept then 'accepted' else 'declined' end where id = m.id;
  perform private.city_service_tell(m.seller_id, 'city_service_answer', case when p_accept then 'Agency accepted' else 'Agency declined' end,
    case when p_accept then 'An estate agent will ' || verb || ' your home.' else 'The estate agent turned your home down.' end, m.id::text || ':agent', 'property');
end $$;

create or replace function public.city_agent_jobs() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(x.row order by x.created_at desc, x.id) from (
    select m.id, m.created_at, jsonb_build_object('id', m.id, 'status', m.status, 'company', m.agent_company,
        'title', coalesce(h.title, r.home ->> 'title'), 'price', coalesce(h.price, r.unit_price), 'currency', coalesce(h.currency, r.currency),
        'feeMille', m.fee_mille, 'fee', m.fee, 'area', m.area, 'let', m.rent_id is not null) as row
      from public.city_agent_mandates m
      left join public.home_listings h on h.id = m.listing_id
      left join public.player_market_listings r on r.id = m.rent_id
     where m.agent_id = uid and ((m.status in ('asked', 'accepted') and private.city_agent_open(m.listing_id, m.rent_id))
        or (m.status = 'sold' and m.sold_at > now() - interval '30 days'))) x), '[]'::jsonb);
end $$;

create function private.city_agent_let() returns trigger language plpgsql security definer set search_path = '' as $$
declare m public.city_agent_mandates; base numeric; charged bigint; paid bigint;
begin
  select * into m from public.city_agent_mandates where rent_id = new.listing_id and status in ('asked', 'accepted') for update;
  if not found then return null; end if;
  if m.status = 'asked' or new.tenant_id = m.agent_id or private.linked(new.tenant_id, m.agent_id) or private.linked(new.landlord_id, m.agent_id) then
    update public.city_agent_mandates set status = 'ended' where id = m.id;
    return null;
  end if;
  base := new.monthly_rent * private.market_fx(new.currency) * private.city_num('agentLetMonths');
  charged := floor(base / private.market_fx(private.wallet_currency(new.landlord_id)));
  paid := floor(base / private.market_fx(private.wallet_currency(m.agent_id)));
  if charged < 1 or not private.city_can_pay(new.landlord_id, charged) then
    update public.city_agent_mandates set status = 'ended' where id = m.id;
    return null;
  end if;
  perform private.city_note(new.landlord_id, -charged, 'city_service_paid', 'Estate agent paid', 'The fee for letting your home.', m.id::text, jsonb_build_object('tone', 'n'));
  perform private.city_note(m.agent_id, paid, 'city_job', 'Home let', 'Your agency let a home.', m.id::text,
    jsonb_build_object('tone', 'good', 'companyKey', m.agent_company));
  update public.city_agent_mandates set status = 'sold', sold_at = now(), fee = paid where id = m.id;
  return null;
end $$;

create constraint trigger city_agent_let after insert on public.player_market_leases
  deferrable initially deferred for each row execute function private.city_agent_let();

create or replace function private.city_service_offer_json(o public.city_service_offers) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', o.id, 'sort', o.sort, 'jobID', o.job_id, 'fromID', o.from_id, 'fromCompany', o.from_company,
    'fromName', (select name from public.companies_public c where c.owner_id = o.from_id and c.company_key = o.from_company),
    'fromTrade', (select private.city_trade_id(c.trade) from public.companies_public c where c.owner_id = o.from_id and c.company_key = o.from_company),
    'toID', o.to_id, 'toCompany', o.to_company, 'kind', o.kind, 'listingID', o.listing_id, 'quantity', o.quantity, 'price', o.price,
    'status', o.status, 'acceptedBy', o.accepted_by, 'expiresAt', extract(epoch from o.expires_at))
    || coalesce((select s from private.agency_stars(o.from_id, o.from_company) s where (s ->> 'ratings')::int > 0), '{}'::jsonb);
$$;

revoke all on function private.city_agent_target(uuid, uuid), private.city_agent_open(uuid, uuid), private.city_agent_let() from public, anon, authenticated;
