insert into public.city_rules (key, value) values
  ('serviceDealDays', 7),
  ('serviceRepeatOfferDays', 3),
  ('agentFeeMille', 20),
  ('agentOpenPerCompany', 10),
  ('agentMemoryDays', 182)
on conflict (key) do nothing;

create table public.city_service_deals (
  id uuid primary key default gen_random_uuid(),
  offer_id uuid not null unique,
  payer_id uuid not null references public.profiles (id) on delete cascade,
  payer_company text not null,
  provider_id uuid not null references public.profiles (id) on delete cascade,
  provider_company text not null,
  kind text not null,
  price bigint not null check (price > 0),
  runs int not null default 0,
  next_due timestamptz not null,
  created_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_reason text check (ended_reason in ('payer', 'provider', 'funds', 'gone'))
);
create unique index city_service_deal_one on public.city_service_deals (payer_id, payer_company, provider_id, provider_company, kind) where ended_at is null;
create index city_service_deal_provider on public.city_service_deals (provider_id);
create index city_service_deal_due on public.city_service_deals (next_due) where ended_at is null;

create table public.city_service_customers (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references public.profiles (id) on delete cascade,
  provider_company text not null,
  trade text not null,
  place_id text not null references public.city_places (id) on delete cascade,
  at timestamptz not null default now()
);
create index city_service_customer_trade on public.city_service_customers (trade, at);
create index city_service_customer_place on public.city_service_customers (place_id);
create index city_service_customer_provider on public.city_service_customers (provider_id);

create table public.city_agent_mandates (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.home_listings (id) on delete cascade,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  agent_id uuid not null references public.profiles (id) on delete cascade,
  agent_company text not null,
  place_id text references public.city_places (id) on delete set null,
  area smallint,
  country_code text not null,
  fee_mille int not null,
  fee bigint,
  status text not null default 'asked' check (status in ('asked', 'accepted', 'declined', 'ended', 'sold')),
  created_at timestamptz not null default now(),
  sold_at timestamptz
);
create unique index city_agent_mandate_one on public.city_agent_mandates (listing_id) where status in ('asked', 'accepted');
create index city_agent_mandate_agent on public.city_agent_mandates (agent_id, status);
create index city_agent_mandate_seller on public.city_agent_mandates (seller_id, status);
create index city_agent_mandate_place on public.city_agent_mandates (place_id);

alter table public.city_service_deals enable row level security;
alter table public.city_service_customers enable row level security;
alter table public.city_agent_mandates enable row level security;
revoke all on public.city_service_deals, public.city_service_customers, public.city_agent_mandates from public, anon, authenticated;

create function private.city_service_name(uid uuid, p_company text) returns text language sql stable security definer set search_path = '' as $$
  select name from public.companies_public where owner_id = uid and company_key = p_company;
$$;

create function private.city_service_served() returns trigger language plpgsql security definer set search_path = '' as $$
declare provider uuid; company text; t text; place text;
begin
  if new.status <> 'accepted' or old.status = 'accepted' or new.job_id is null then return new; end if;
  if new.sort = 'call' then provider := new.to_id; company := new.to_company;
  else provider := new.from_id; company := new.from_company;
  end if;
  select private.city_trade_id(trade) into t from public.companies_public where owner_id = provider and company_key = company;
  select place_id into place from public.city_service_jobs where id = new.job_id;
  if t is not null and place is not null then
    insert into public.city_service_customers (provider_id, provider_company, trade, place_id) values (provider, company, t, place);
  end if;
  return new;
end $$;

create trigger city_service_served after update of status on public.city_service_offers for each row execute function private.city_service_served();

create function public.city_service_standing(p_offer uuid) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.city_service_offers; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into o from public.city_service_offers where id = p_offer and to_id = uid and sort = 'service' and status = 'accepted'
    and answered_at > now() - make_interval(days => private.city_num('serviceRepeatOfferDays')::int);
  if not found then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_service_deals where offer_id = o.id) then raise exception 'already_offered' using errcode = 'P0001'; end if;
  perform private.city_service_company(o.from_id, o.from_company);
  if private.linked(uid, o.from_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  insert into public.city_service_deals (offer_id, payer_id, payer_company, provider_id, provider_company, kind, price, next_due)
    values (o.id, uid, o.to_company, o.from_id, o.from_company, o.kind, o.price, o.answered_at + make_interval(days => private.city_num('serviceDealDays')::int))
    on conflict do nothing returning id into made;
  if made is null then raise exception 'already_offered' using errcode = 'P0001'; end if;
  perform private.city_service_tell(o.from_id, 'city_service_answer', 'Standing deal', 'A customer wants your service every week.', made::text, 'bid');
  return made;
end $$;

create function private.city_service_end_deal(p_deal uuid, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare d public.city_service_deals;
begin
  update public.city_service_deals set ended_at = now(), ended_reason = p_reason where id = p_deal and ended_at is null returning * into d;
  if not found then return; end if;
  if p_reason <> 'payer' then
    perform private.city_service_tell(d.payer_id, 'city_service_answer', 'Standing deal ended', 'A weekly service has stopped.', d.id::text || ':end', 'bid');
  end if;
  if p_reason <> 'provider' then
    perform private.city_service_tell(d.provider_id, 'city_service_answer', 'Standing deal ended', 'A weekly customer has stopped.', d.id::text || ':end', 'bid');
  end if;
end $$;

create function public.city_service_standing_end(p_deal uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); d public.city_service_deals;
begin
  select * into d from public.city_service_deals where id = p_deal and (payer_id = uid or provider_id = uid) and ended_at is null for update;
  if not found then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  perform private.city_service_end_deal(d.id, case when d.payer_id = uid then 'payer' else 'provider' end);
end $$;

create function private.city_service_deal_tick() returns void language plpgsql security definer set search_path = '' as $$
declare d public.city_service_deals; paid bigint; charged bigint; ref text;
begin
  for d in select * from public.city_service_deals where ended_at is null and next_due <= now() order by next_due for update skip locked loop
    if private.city_service_name(d.provider_id, d.provider_company) is null or private.city_service_name(d.payer_id, d.payer_company) is null
       or private.linked(d.payer_id, d.provider_id) or private.is_blocked_between(d.payer_id, d.provider_id) then
      perform private.city_service_end_deal(d.id, 'gone');
      continue;
    end if;
    charged := round(d.price / private.market_fx(private.wallet_currency(d.payer_id)));
    paid := round(d.price / private.market_fx(private.wallet_currency(d.provider_id)));
    if not private.city_can_pay(d.payer_id, charged) then
      perform private.city_service_end_deal(d.id, 'funds');
      continue;
    end if;
    ref := d.id::text || ':' || (d.runs + 1);
    perform private.city_note(d.payer_id, -charged, 'city_service_paid', 'Service paid', 'Weekly service.', ref,
      jsonb_build_object('tone', 'n', 'companyKey', d.payer_company));
    perform private.city_note(d.provider_id, paid, 'city_job', 'Job done', 'Weekly service for a customer.', ref,
      jsonb_build_object('tone', 'good', 'companyKey', d.provider_company));
    insert into public.city_service_done (payer_id, provider_id, provider_company, price) values (d.payer_id, d.provider_id, d.provider_company, d.price);
    update public.city_service_deals set runs = d.runs + 1, next_due = now() + make_interval(days => private.city_num('serviceDealDays')::int) where id = d.id;
  end loop;
end $$;

create function public.city_service_more() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object(
    'muted', coalesce((select jsonb_agg(jsonb_build_object('fromID', m.muted_id, 'company', m.muted_company,
        'name', private.city_service_name(m.muted_id, m.muted_company)) order by m.muted_company, m.muted_id)
      from public.city_service_mutes m where m.owner_id = uid), '[]'::jsonb),
    'deals', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'mine', d.provider_id = uid, 'kind', d.kind, 'price', d.price, 'runs', d.runs,
        'company', case when d.provider_id = uid then d.provider_company else d.payer_company end,
        'other', private.city_service_name(case when d.provider_id = uid then d.payer_id else d.provider_id end,
          case when d.provider_id = uid then d.payer_company else d.provider_company end),
        'nextDue', extract(epoch from d.next_due)) order by d.created_at, d.id)
      from public.city_service_deals d where (d.payer_id = uid or d.provider_id = uid) and d.ended_at is null), '[]'::jsonb),
    'repeatable', coalesce((select jsonb_agg(private.city_service_offer_json(o) order by o.answered_at desc, o.id)
      from public.city_service_offers o where o.to_id = uid and o.sort = 'service' and o.status = 'accepted'
        and o.answered_at > now() - make_interval(days => private.city_num('serviceRepeatOfferDays')::int)
        and not exists (select 1 from public.city_service_deals d where d.offer_id = o.id)), '[]'::jsonb));
end $$;

create function public.city_service_desk(p_company text, p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t text; sent int;
begin
  t := private.city_service_company(uid, p_company);
  select count(*) into sent from public.city_service_offers where from_id = uid and from_company = p_company and sort in ('service', 'order')
    and created_at > now() - interval '1 day';
  return jsonb_build_object(
    'fee', private.city_num('serviceOfferFee'),
    'left', greatest(0, private.city_service_daily(uid, p_company) - sent),
    'daily', private.city_service_daily(uid, p_company),
    'services', coalesce((select jsonb_agg(jsonb_build_object('kind', k.kind, 'name', k.name, 'market', k.market) order by k.name)
      from public.city_service_kinds k where k.trade = t), '[]'::jsonb),
    'goods', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'good', l.good, 'quantity', l.quantity,
        'price', greatest(1, round(l.unit_price * private.market_fx(l.currency)))) order by l.good, l.id)
      from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.kind = 'goods' and l.quantity > 0), '[]'::jsonb),
    'businesses', coalesce((select jsonb_agg(row) from (
      select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name, 'trade', private.city_trade_id(c.trade),
        'address', h.address, 'area', h.area,
        'uses', coalesce((select jsonb_agg(u.good order by u.good) from public.city_trade_uses u where u.trade = private.city_trade_id(c.trade)), '[]'::jsonb)) as row
      from public.companies_public c
      join public.profiles f on f.id = c.owner_id
      left join lateral (select p.address, p.area from public.city_holds x join public.city_places p on p.id = x.place_id
        where x.owner_id = c.owner_id and x.company_key = c.company_key and p.country_code = p_country and p.city_id = p_city
        order by p.id limit 1) h on true
      where c.owner_id <> uid and c.country = p_country and not f.is_bot and f.deleted_at is null and not private.is_computer(c.owner_id)
        and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
        and not exists (select 1 from public.city_service_mutes m where m.owner_id = c.owner_id and m.muted_id = uid and m.muted_company = p_company)
      order by (h.address is null), f.last_seen_at desc nulls last, c.name, c.company_key
      limit 60) q), '[]'::jsonb));
end $$;

create function public.city_service_streets(p_company text, p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t text;
begin
  t := private.city_service_company(uid, p_company);
  return coalesce((select jsonb_agg(jsonb_build_object('ownerID', s.provider_id, 'company', s.provider_company,
      'name', private.city_service_name(s.provider_id, s.provider_company), 'mine', s.provider_id = uid and s.provider_company = p_company,
      'placeID', p.id, 'address', p.address, 'area', p.area))
    from (select distinct provider_id, provider_company, place_id from public.city_service_customers
            where trade = t and at > now() - interval '30 days'
          union
          select d.provider_id, d.provider_company, x.place_id from public.city_service_deals d
            join public.city_holds x on x.owner_id = d.payer_id and x.company_key = d.payer_company
            join public.companies_public c on c.owner_id = d.provider_id and c.company_key = d.provider_company
           where d.ended_at is null and private.city_trade_id(c.trade) = t) s
    join public.city_places p on p.id = s.place_id
   where p.country_code = p_country and p.city_id = p_city), '[]'::jsonb);
end $$;

create function public.city_service_providers(p_job uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs;
begin
  select * into j from public.city_service_jobs where id = p_job and owner_id = uid and expires_at > now();
  if not found then raise exception 'job_gone' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(row) from (
    select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name, 'trade', k.trade, 'market', k.market,
      'done', (select count(*)::int from public.city_service_done d where d.payer_id = uid and d.provider_id = c.owner_id and d.provider_company = c.company_key),
      'total', (select count(*)::int from public.city_service_done d where d.provider_id = c.owner_id and d.provider_company = c.company_key
                  and d.done_at > now() - interval '30 days')) as row
    from public.companies_public c
    join public.profiles f on f.id = c.owner_id
    join public.city_service_kinds k on k.kind = j.kind and k.trade = private.city_trade_id(c.trade)
    where c.owner_id <> uid and c.country = (select country_code from public.city_places where id = j.place_id)
      and not f.is_bot and f.deleted_at is null and not private.is_computer(c.owner_id)
      and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
    order by (select count(*) from public.city_service_done d where d.payer_id = uid and d.provider_id = c.owner_id and d.provider_company = c.company_key) desc,
      f.last_seen_at desc nulls last, c.name, c.company_key
    limit 30) q), '[]'::jsonb);
end $$;

create function private.city_agent_deals(uid uuid, p_company text, p_country text, p_area smallint) returns int language sql stable security definer set search_path = '' as $$
  select count(distinct coalesce(m.place_id, m.listing_id::text))::int from public.city_agent_mandates m
   where m.agent_id = uid and m.agent_company = p_company and m.status = 'sold' and m.country_code = p_country
     and m.area is not distinct from p_area and m.sold_at > now() - make_interval(days => private.city_num('agentMemoryDays')::int);
$$;

create function private.city_agent_spot(uid uuid, p_building bigint) returns public.city_places language sql stable security definer set search_path = '' as $$
  select p.* from public.city_holds h join public.city_places p on p.id = h.place_id
   where h.owner_id = uid and h.asset_kind = 'building' and h.item_id = p_building limit 1;
$$;

create function public.city_agent_list(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings; spot public.city_places;
begin
  select * into l from public.home_listings where id = p_listing and seller_id = uid and status in ('open', 'agreed');
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  spot := private.city_agent_spot(uid, l.building_id);
  return jsonb_build_object('feeMille', private.city_num('agentFeeMille'), 'area', spot.area,
    'mandate', (select jsonb_build_object('id', m.id, 'status', m.status, 'name', private.city_service_name(m.agent_id, m.agent_company))
      from public.city_agent_mandates m where m.listing_id = l.id and m.status in ('asked', 'accepted')),
    'agents', coalesce((select jsonb_agg(row) from (
      select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name,
        'deals', private.city_agent_deals(c.owner_id, c.company_key, l.country_code, spot.area)) as row
      from public.companies_public c join public.profiles f on f.id = c.owner_id
      where private.city_trade_id(c.trade) = 'estate' and c.country = l.country_code and c.owner_id <> uid and not f.is_bot and f.deleted_at is null
        and not private.is_computer(c.owner_id) and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
      order by private.city_agent_deals(c.owner_id, c.company_key, l.country_code, spot.area) desc, f.last_seen_at desc nulls last, c.name
      limit 30) q), '[]'::jsonb));
end $$;

create function public.city_agent_page(p_listing uuid, p_agent uuid, p_company text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings; spot public.city_places; c public.companies_public;
begin
  select * into l from public.home_listings where id = p_listing and seller_id = uid and status in ('open', 'agreed');
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into c from public.companies_public where owner_id = p_agent and company_key = p_company;
  if not found or private.city_trade_id(c.trade) <> 'estate' or private.is_blocked_between(uid, p_agent) then raise exception 'not_found' using errcode = 'P0001'; end if;
  spot := private.city_agent_spot(uid, l.building_id);
  return jsonb_build_object('name', c.name, 'city', c.city, 'feeMille', private.city_num('agentFeeMille'),
    'address', (select p.address from public.city_holds h join public.city_places p on p.id = h.place_id
      where h.owner_id = p_agent and h.company_key = p_company order by p.id limit 1),
    'done', (select count(distinct coalesce(m.place_id, m.listing_id::text))::int from public.city_agent_mandates m
      where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'sold' and m.sold_at > now() - make_interval(days => private.city_num('agentMemoryDays')::int)),
    'areas', coalesce((select jsonb_agg(jsonb_build_object('area', q.area, 'sold', q.sold) order by q.sold desc, q.area) from (
      select m.area, count(distinct coalesce(m.place_id, m.listing_id::text))::int as sold from public.city_agent_mandates m
       where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'sold' and m.area is not null
         and m.sold_at > now() - make_interval(days => private.city_num('agentMemoryDays')::int) group by m.area) q), '[]'::jsonb),
    'listed', (select count(*)::int from public.city_agent_mandates m join public.home_listings h on h.id = m.listing_id
      where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'accepted' and h.status = 'open' and h.method <> 'private'),
    'homes', coalesce((select jsonb_agg(row) from (
      select jsonb_build_object('id', h.id, 'title', h.title, 'design', h.design, 'price', h.price, 'currency', h.currency) as row
      from public.city_agent_mandates m join public.home_listings h on h.id = m.listing_id
      where m.agent_id = p_agent and m.agent_company = p_company and m.status = 'accepted' and h.status = 'open' and h.method <> 'private'
      order by h.created_at desc, h.id limit 6) q), '[]'::jsonb));
end $$;

create function public.city_agent_ask(p_listing uuid, p_agent uuid, p_company text) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings; spot public.city_places; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into l from public.home_listings where id = p_listing and seller_id = uid and status in ('open', 'agreed') for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_agent = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  if private.city_service_company(p_agent, p_company) <> 'estate' then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  if private.linked(uid, p_agent) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, p_agent) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_agent_mandates where listing_id = l.id and status in ('asked', 'accepted')) then raise exception 'already_called' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_agent_mandates m join public.home_listings h on h.id = m.listing_id
        where m.agent_id = p_agent and m.agent_company = p_company and m.status in ('asked', 'accepted') and h.status in ('open', 'agreed'))
       >= private.city_num('agentOpenPerCompany') then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
  spot := private.city_agent_spot(uid, l.building_id);
  insert into public.city_agent_mandates (listing_id, seller_id, agent_id, agent_company, place_id, area, country_code, fee_mille)
    values (l.id, uid, p_agent, p_company, spot.id, spot.area, l.country_code, private.city_num('agentFeeMille')::int) returning id into made;
  perform private.city_service_tell(p_agent, 'city_service_offer', 'Home to sell', 'An owner asks your agency to sell a home.', made::text, 'bid');
  return made;
end $$;

create function public.city_agent_answer(p_mandate uuid, p_accept boolean) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); m public.city_agent_mandates;
begin
  select * into m from public.city_agent_mandates where id = p_mandate and agent_id = uid and status = 'asked' for update;
  if not found or not exists (select 1 from public.home_listings where id = m.listing_id and status in ('open', 'agreed')) then
    raise exception 'offer_gone' using errcode = 'P0001';
  end if;
  update public.city_agent_mandates set status = case when p_accept then 'accepted' else 'declined' end where id = m.id;
  perform private.city_service_tell(m.seller_id, 'city_service_answer', case when p_accept then 'Agency accepted' else 'Agency declined' end,
    case when p_accept then 'An estate agent will sell your home.' else 'The estate agent turned your home down.' end, m.id::text || ':agent', 'property');
end $$;

create function public.city_agent_end(p_mandate uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.city_agent_mandates set status = 'ended' where id = p_mandate and seller_id = uid and status = 'asked';
  if not found then raise exception 'offer_gone' using errcode = 'P0001'; end if;
end $$;

create function public.city_agent_jobs() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'status', m.status, 'company', m.agent_company, 'title', h.title,
      'price', h.price, 'currency', h.currency, 'feeMille', m.fee_mille, 'fee', m.fee, 'area', m.area) order by m.created_at desc, m.id)
    from public.city_agent_mandates m join public.home_listings h on h.id = m.listing_id
   where m.agent_id = uid and ((m.status in ('asked', 'accepted') and h.status in ('open', 'agreed'))
      or (m.status = 'sold' and m.sold_at > now() - interval '30 days'))), '[]'::jsonb);
end $$;

create function private.city_agent_sold() returns trigger language plpgsql security definer set search_path = '' as $$
declare m public.city_agent_mandates; l public.home_listings; base numeric; charged bigint; paid bigint;
begin
  select * into l from public.home_listings where id = new.id;
  if l.status <> 'sold' then return null; end if;
  select * into m from public.city_agent_mandates where listing_id = l.id and status in ('asked', 'accepted') for update;
  if not found then return null; end if;
  if m.status = 'asked' or l.buyer_id is not distinct from m.agent_id or private.linked(l.buyer_id, m.agent_id) or private.linked(l.seller_id, m.agent_id) then
    update public.city_agent_mandates set status = 'ended' where id = m.id;
    return null;
  end if;
  base := l.price * private.market_fx(l.currency) * m.fee_mille / 1000;
  charged := floor(base / private.market_fx(private.wallet_currency(l.seller_id)));
  paid := floor(base / private.market_fx(private.wallet_currency(m.agent_id)));
  if charged < 1 or not private.city_can_pay(l.seller_id, charged) then
    update public.city_agent_mandates set status = 'ended' where id = m.id;
    return null;
  end if;
  perform private.city_note(l.seller_id, -charged, 'city_service_paid', 'Estate agent paid', 'The fee for selling your home.', m.id::text, jsonb_build_object('tone', 'n'));
  perform private.city_note(m.agent_id, paid, 'city_job', 'Home sold', 'Your agency sold a home.', m.id::text,
    jsonb_build_object('tone', 'good', 'companyKey', m.agent_company));
  update public.city_agent_mandates set status = 'sold', sold_at = now(), fee = paid where id = m.id;
  return null;
end $$;

create constraint trigger city_agent_sold after update of status on public.home_listings
  deferrable initially deferred for each row when (new.status = 'sold' and old.status <> 'sold') execute function private.city_agent_sold();

revoke all on function private.city_service_name(uuid, text), private.city_service_served(), private.city_service_end_deal(uuid, text),
  private.city_service_deal_tick(), private.city_agent_deals(uuid, text, text, smallint), private.city_agent_spot(uuid, bigint), private.city_agent_sold()
  from public, anon, authenticated;
revoke execute on function public.city_service_standing(uuid), public.city_service_standing_end(uuid), public.city_service_more(),
  public.city_service_desk(text, text, text), public.city_service_streets(text, text, text), public.city_service_providers(uuid), public.city_agent_list(uuid), public.city_agent_page(uuid, uuid, text),
  public.city_agent_ask(uuid, uuid, text), public.city_agent_answer(uuid, boolean), public.city_agent_end(uuid), public.city_agent_jobs()
  from public, anon;
grant execute on function public.city_service_standing(uuid), public.city_service_standing_end(uuid), public.city_service_more(),
  public.city_service_desk(text, text, text), public.city_service_streets(text, text, text), public.city_service_providers(uuid), public.city_agent_list(uuid), public.city_agent_page(uuid, uuid, text),
  public.city_agent_ask(uuid, uuid, text), public.city_agent_answer(uuid, boolean), public.city_agent_end(uuid), public.city_agent_jobs()
  to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-city-service-deals', '53 * * * *', 'select private.city_service_deal_tick()');
  end if;
end $$;
