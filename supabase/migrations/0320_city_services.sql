insert into public.city_rules (key, value) values
  ('serviceWaitDays', 3),
  ('serviceAdvertPercent', 5),
  ('serviceOfferFee', 50),
  ('serviceOffersPerDay', 5),
  ('serviceOfferBonusMax', 5),
  ('serviceJobsPerBonus', 3),
  ('serviceOpenPerCompany', 10),
  ('servicePriceFloorPercent', 85),
  ('servicePriceCeilingPercent', 115),
  ('servicePairPerWeek', 3),
  ('serviceChanceMille', 8),
  ('serviceAgeChanceMille', 30),
  ('serviceGovPerCity', 6),
  ('serviceCooldownDays', 3)
on conflict (key) do nothing;

create table public.city_service_kinds (
  kind text not null, trade text not null, name text not null, market bigint not null check (market > 0), min_floors int not null default 1,
  primary key (kind, trade)
);
insert into public.city_service_kinds (kind, trade, name, market, min_floors) values
  ('burstPipe', 'plumber', 'Burst pipe', 2100, 1),
  ('deadLights', 'electrician', 'Dead lights', 2200, 1),
  ('deadLights', 'handy', 'Dead lights', 950, 1),
  ('brokenLift', 'electrician', 'Broken lift', 1400, 4),
  ('dirtyOffice', 'cleaning', 'Dirty office', 1800, 1),
  ('brokenDoor', 'handy', 'Broken door', 1150, 1),
  ('alarm', 'security', 'Alarm going off', 500, 1);

create table public.city_trade_uses (trade text not null, good text not null, primary key (trade, good));
insert into public.city_trade_uses (trade, good) values
  ('acctfirm','legal'), ('acctfirm','marketing'), ('acctfirm','power'), ('airline','accounting'), ('airline','fuel'), ('airline','legal'), ('airline','marketing'), ('airline','power'),
  ('bakery','accounting'), ('bakery','chocolate'), ('bakery','flour'), ('bakery','grain'), ('bakery','legal'), ('bakery','marketing'), ('bakery','milk'), ('bakery','power'),
  ('bank','accounting'), ('bank','guards'), ('bank','legal'), ('bank','marketing'), ('bank','power'), ('barber','accounting'), ('barber','fabric'), ('barber','legal'),
  ('barber','marketing'), ('barber','power'), ('barber','soap'), ('boutique','accounting'), ('boutique','clothes'), ('boutique','fabric'), ('boutique','furniture'), ('boutique','guards'),
  ('boutique','legal'), ('boutique','marketing'), ('boutique','power'), ('brewery','accounting'), ('brewery','grain'), ('brewery','legal'), ('brewery','malt'), ('brewery','marketing'),
  ('brewery','power'), ('cafe','accounting'), ('cafe','bread'), ('cafe','cheese'), ('cafe','chocolate'), ('cafe','flour'), ('cafe','grain'), ('cafe','legal'),
  ('cafe','marketing'), ('cafe','meat'), ('cafe','milk'), ('cafe','oliveOil'), ('cafe','power'), ('cafe','salmon'), ('cafe','tempstaff'), ('carclean','accounting'),
  ('carclean','fabric'), ('carclean','legal'), ('carclean','marketing'), ('carclean','power'), ('carclean','soap'), ('cardealer','accounting'), ('cardealer','guards'), ('cardealer','legal'),
  ('cardealer','marketing'), ('cardealer','power'), ('carrental','accounting'), ('carrental','legal'), ('carrental','marketing'), ('carrental','power'), ('carrepair','accounting'), ('carrepair','glass'),
  ('carrepair','legal'), ('carrepair','marketing'), ('carrepair','pipes'), ('carrepair','power'), ('carrepair','steel'), ('carrepair','timber'), ('carrepair','wiring'), ('casino','accounting'),
  ('casino','bread'), ('casino','cheese'), ('casino','chocolate'), ('casino','flour'), ('casino','guards'), ('casino','legal'), ('casino','marketing'), ('casino','meat'),
  ('casino','milk'), ('casino','oliveOil'), ('casino','power'), ('casino','salmon'), ('casino','wine'), ('cleaning','accounting'), ('cleaning','fabric'), ('cleaning','legal'),
  ('cleaning','marketing'), ('cleaning','power'), ('cleaning','soap'), ('cleaning','tempstaff'), ('club','accounting'), ('club','legal'), ('club','marketing'), ('club','power'),
  ('comrent','accounting'), ('comrent','guards'), ('comrent','legal'), ('comrent','marketing'), ('comrent','power'), ('cons','accounting'), ('cons','legal'), ('cons','marketing'),
  ('cons','power'), ('construction','accounting'), ('construction','bricks'), ('construction','cement'), ('construction','glass'), ('construction','legal'), ('construction','marketing'), ('construction','pipes'),
  ('construction','power'), ('construction','steel'), ('construction','tempstaff'), ('construction','timber'), ('construction','windows'), ('construction','wiring'), ('courier','accounting'), ('courier','fuel'),
  ('courier','legal'), ('courier','marketing'), ('dental','accounting'), ('dental','fabric'), ('dental','legal'), ('dental','marketing'), ('dental','medsupplies'), ('dental','power'),
  ('dental','soap'), ('drivsk','accounting'), ('drivsk','fuel'), ('drivsk','legal'), ('drivsk','marketing'), ('drivsk','power'), ('electrician','accounting'), ('electrician','legal'),
  ('electrician','marketing'), ('electrician','pipes'), ('electrician','power'), ('electrician','steel'), ('electrician','wiring'), ('engcons','accounting'), ('engcons','legal'), ('engcons','marketing'),
  ('engcons','power'), ('estate','accounting'), ('estate','legal'), ('estate','marketing'), ('estate','power'), ('event','accounting'), ('event','furniture'), ('event','glass'),
  ('event','guards'), ('event','legal'), ('event','marketing'), ('event','paper'), ('event','power'), ('event','tempstaff'), ('event','timber'), ('event','wiring'),
  ('factory','accounting'), ('factory','legal'), ('factory','marketing'), ('factory','power'), ('farm','accounting'), ('farm','legal'), ('farm','marketing'), ('farm','power'),
  ('finbroker','accounting'), ('finbroker','legal'), ('finbroker','marketing'), ('finbroker','power'), ('foodtruck','accounting'), ('foodtruck','bread'), ('foodtruck','cheese'), ('foodtruck','chocolate'),
  ('foodtruck','flour'), ('foodtruck','grain'), ('foodtruck','legal'), ('foodtruck','marketing'), ('foodtruck','meat'), ('foodtruck','milk'), ('foodtruck','oliveOil'), ('foodtruck','power'),
  ('foodtruck','salmon'), ('foodtruck','tempstaff'), ('fuelstation','accounting'), ('fuelstation','bread'), ('fuelstation','cheese'), ('fuelstation','chocolate'), ('fuelstation','flour'), ('fuelstation','fuel'),
  ('fuelstation','guards'), ('fuelstation','legal'), ('fuelstation','marketing'), ('fuelstation','milk'), ('fuelstation','oliveOil'), ('fuelstation','power'), ('fun','accounting'), ('fun','beer'),
  ('fun','bread'), ('fun','cheese'), ('fun','chocolate'), ('fun','flour'), ('fun','legal'), ('fun','marketing'), ('fun','meat'), ('fun','milk'),
  ('fun','oliveOil'), ('fun','power'), ('fun','salmon'), ('fun','tempstaff'), ('fund','accounting'), ('fund','legal'), ('fund','marketing'), ('furniture','accounting'),
  ('furniture','fabric'), ('furniture','legal'), ('furniture','marketing'), ('furniture','power'), ('furniture','steel'), ('furniture','timber'), ('gamestudio','accounting'), ('gamestudio','legal'),
  ('gamestudio','marketing'), ('gamestudio','power'), ('grocery','accounting'), ('grocery','beer'), ('grocery','bread'), ('grocery','cheese'), ('grocery','chocolate'), ('grocery','flour'),
  ('grocery','grain'), ('grocery','guards'), ('grocery','legal'), ('grocery','marketing'), ('grocery','meat'), ('grocery','milk'), ('grocery','oliveOil'), ('grocery','power'),
  ('grocery','salmon'), ('grocery','wine'), ('gym','accounting'), ('gym','chocolate'), ('gym','fabric'), ('gym','legal'), ('gym','marketing'), ('gym','milk'),
  ('gym','paper'), ('gym','power'), ('gym','soap'), ('gym','tempstaff'), ('handy','accounting'), ('handy','bricks'), ('handy','cement'), ('handy','glass'),
  ('handy','legal'), ('handy','marketing'), ('handy','pipes'), ('handy','power'), ('handy','steel'), ('handy','timber'), ('handy','windows'), ('handy','wiring'),
  ('hardware','accounting'), ('hardware','bricks'), ('hardware','cement'), ('hardware','furniture'), ('hardware','glass'), ('hardware','guards'), ('hardware','legal'), ('hardware','marketing'),
  ('hardware','pipes'), ('hardware','power'), ('hardware','steel'), ('hardware','timber'), ('hardware','windows'), ('hardware','wiring'), ('hotel','accounting'), ('hotel','beer'),
  ('hotel','bread'), ('hotel','cheese'), ('hotel','chocolate'), ('hotel','fabric'), ('hotel','flour'), ('hotel','grain'), ('hotel','guards'), ('hotel','legal'),
  ('hotel','marketing'), ('hotel','meat'), ('hotel','milk'), ('hotel','oliveOil'), ('hotel','power'), ('hotel','salmon'), ('hotel','soap'), ('hotel','tempstaff'),
  ('hotel','wine'), ('indoorski','accounting'), ('indoorski','bread'), ('indoorski','cheese'), ('indoorski','chocolate'), ('indoorski','flour'), ('indoorski','legal'), ('indoorski','marketing'),
  ('indoorski','milk'), ('indoorski','oliveOil'), ('indoorski','power'), ('insbroker','accounting'), ('insbroker','legal'), ('insbroker','marketing'), ('insbroker','power'), ('insco','accounting'),
  ('insco','legal'), ('insco','marketing'), ('insco','power'), ('kiosk','accounting'), ('kiosk','beer'), ('kiosk','bread'), ('kiosk','cheese'), ('kiosk','chocolate'),
  ('kiosk','guards'), ('kiosk','legal'), ('kiosk','marketing'), ('kiosk','milk'), ('kiosk','paper'), ('kiosk','power'), ('kiosk','wine'), ('laundry','accounting'),
  ('laundry','fabric'), ('laundry','legal'), ('laundry','marketing'), ('laundry','power'), ('laundry','soap'), ('law','accounting'), ('law','marketing'), ('law','power'),
  ('mktg','accounting'), ('mktg','legal'), ('mktg','power'), ('nightclub','accounting'), ('nightclub','beer'), ('nightclub','bread'), ('nightclub','cheese'), ('nightclub','chocolate'),
  ('nightclub','flour'), ('nightclub','guards'), ('nightclub','legal'), ('nightclub','marketing'), ('nightclub','meat'), ('nightclub','milk'), ('nightclub','oliveOil'), ('nightclub','power'),
  ('nightclub','salmon'), ('nightclub','wine'), ('oilgas','accounting'), ('oilgas','legal'), ('oilgas','marketing'), ('parking','accounting'), ('parking','legal'), ('parking','marketing'),
  ('parking','power'), ('pcbang','accounting'), ('pcbang','beer'), ('pcbang','bread'), ('pcbang','chocolate'), ('pcbang','legal'), ('pcbang','marketing'), ('pcbang','milk'),
  ('pcbang','paper'), ('pcbang','power'), ('pets','accounting'), ('pets','fabric'), ('pets','grain'), ('pets','legal'), ('pets','marketing'), ('pets','meat'),
  ('pets','milk'), ('pets','power'), ('pets','soap'), ('photo','accounting'), ('photo','furniture'), ('photo','glass'), ('photo','legal'), ('photo','marketing'),
  ('photo','paper'), ('photo','power'), ('physio','accounting'), ('physio','fabric'), ('physio','legal'), ('physio','marketing'), ('physio','medsupplies'), ('physio','power'),
  ('physio','soap'), ('plumber','accounting'), ('plumber','cement'), ('plumber','legal'), ('plumber','marketing'), ('plumber','pipes'), ('plumber','power'), ('plumber','steel'),
  ('plumber','wiring'), ('power','accounting'), ('power','legal'), ('power','marketing'), ('realdev','accounting'), ('realdev','bricks'), ('realdev','cement'), ('realdev','glass'),
  ('realdev','legal'), ('realdev','marketing'), ('realdev','pipes'), ('realdev','power'), ('realdev','steel'), ('realdev','timber'), ('realdev','windows'), ('realdev','wiring'),
  ('resrent','accounting'), ('resrent','guards'), ('resrent','legal'), ('resrent','marketing'), ('resrent','power'), ('restaurant','accounting'), ('restaurant','beer'), ('restaurant','bread'),
  ('restaurant','cheese'), ('restaurant','chocolate'), ('restaurant','flour'), ('restaurant','grain'), ('restaurant','legal'), ('restaurant','marketing'), ('restaurant','meat'), ('restaurant','milk'),
  ('restaurant','oliveOil'), ('restaurant','power'), ('restaurant','salmon'), ('restaurant','tempstaff'), ('restaurant','wine'), ('salmon','accounting'), ('salmon','legal'), ('salmon','marketing'),
  ('salmon','power'), ('security','accounting'), ('security','legal'), ('security','marketing'), ('security','power'), ('shipping','accounting'), ('shipping','fuel'), ('shipping','legal'),
  ('shipping','marketing'), ('shipping','power'), ('skires','accounting'), ('skires','bread'), ('skires','cheese'), ('skires','chocolate'), ('skires','flour'), ('skires','legal'),
  ('skires','marketing'), ('skires','milk'), ('skires','oliveOil'), ('skires','power'), ('skires','tempstaff'), ('staffing','accounting'), ('staffing','legal'), ('staffing','marketing'),
  ('staffing','power'), ('taxi','accounting'), ('taxi','fuel'), ('taxi','legal'), ('taxi','marketing'), ('travel','accounting'), ('travel','legal'), ('travel','marketing'),
  ('travel','power'), ('trucking','accounting'), ('trucking','fuel'), ('trucking','legal'), ('trucking','marketing'), ('tutor','accounting'), ('tutor','furniture'), ('tutor','legal'),
  ('tutor','marketing'), ('tutor','paper'), ('tutor','power'), ('usedcar','accounting'), ('usedcar','legal'), ('usedcar','marketing'), ('usedcar','power'), ('vineyard','accounting'),
  ('vineyard','glass'), ('vineyard','legal'), ('vineyard','marketing'), ('vineyard','power'), ('vineyard','timber'), ('webdev','accounting'), ('webdev','legal'), ('webdev','marketing'),
  ('webdev','power'), ('webshop','accounting'), ('webshop','clothes'), ('webshop','furniture'), ('webshop','legal'), ('webshop','marketing'), ('webshop','paper'), ('webshop','power'),
  ('wh3pl','accounting'), ('wh3pl','guards'), ('wh3pl','legal'), ('wh3pl','marketing'), ('wh3pl','paper'), ('wh3pl','power'), ('wh3pl','timber'), ('wholesale','accounting'),
  ('wholesale','bread'), ('wholesale','bricks'), ('wholesale','cement'), ('wholesale','clothes'), ('wholesale','flour'), ('wholesale','furniture'), ('wholesale','guards'), ('wholesale','legal'),
  ('wholesale','marketing'), ('wholesale','milk'), ('wholesale','power'), ('wholesale','steel');

create table public.city_service_jobs (
  id uuid primary key default gen_random_uuid(),
  place_id text not null references public.city_places (id) on delete cascade,
  owner_id uuid references public.profiles (id) on delete cascade,
  kind text not null,
  stage text not null default 'waiting' check (stage in ('waiting', 'called', 'advertised', 'taken', 'left', 'expired')),
  opened_at timestamptz not null default now(),
  expires_at timestamptz not null
);
create unique index city_service_job_open on public.city_service_jobs (place_id) where stage in ('waiting', 'called', 'advertised', 'left');
create index city_service_job_owner on public.city_service_jobs (owner_id, stage);
create index city_service_job_place on public.city_service_jobs (place_id, opened_at);

create table public.city_service_offers (
  id uuid primary key default gen_random_uuid(),
  sort text not null check (sort in ('call', 'bid', 'service', 'order')),
  job_id uuid references public.city_service_jobs (id) on delete cascade,
  from_id uuid not null references public.profiles (id) on delete cascade,
  from_company text check (from_company is null or char_length(from_company) between 1 and 64),
  to_id uuid not null references public.profiles (id) on delete cascade,
  to_company text check (to_company is null or char_length(to_company) between 1 and 64),
  kind text,
  listing_id uuid references public.player_market_listings (id) on delete cascade,
  quantity int check (quantity is null or quantity > 0),
  price bigint not null check (price > 0),
  status text not null default 'open' check (status in ('open', 'approved', 'accepted', 'declined', 'expired')),
  accepted_by text check (accepted_by in ('owner', 'manager', 'government')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  answered_at timestamptz
);
create index city_service_offer_to on public.city_service_offers (to_id, status);
create index city_service_offer_from on public.city_service_offers (from_id, created_at);
create index city_service_offer_job on public.city_service_offers (job_id);
create index city_service_offer_listing on public.city_service_offers (listing_id);

create table public.city_service_done (
  id uuid primary key default gen_random_uuid(),
  payer_id uuid references public.profiles (id) on delete set null,
  provider_id uuid not null references public.profiles (id) on delete cascade,
  provider_company text not null,
  price bigint not null,
  done_at timestamptz not null default now()
);
create index city_service_done_pair on public.city_service_done (provider_id, payer_id, done_at);
create index city_service_done_payer on public.city_service_done (payer_id);

create table public.city_service_mutes (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  muted_id uuid not null references public.profiles (id) on delete cascade,
  muted_company text not null,
  primary key (owner_id, muted_id, muted_company)
);

create index city_service_mute_muted on public.city_service_mutes (muted_id);

create table public.city_service_authority (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  price_limit bigint not null check (price_limit >= 0),
  primary key (owner_id, company_key)
);

alter table public.city_service_kinds enable row level security;
alter table public.city_trade_uses enable row level security;
alter table public.city_service_jobs enable row level security;
alter table public.city_service_offers enable row level security;
alter table public.city_service_done enable row level security;
alter table public.city_service_mutes enable row level security;
alter table public.city_service_authority enable row level security;
revoke all on public.city_service_kinds, public.city_trade_uses, public.city_service_jobs, public.city_service_offers, public.city_service_done,
  public.city_service_mutes, public.city_service_authority from public, anon, authenticated;
grant select on public.city_service_kinds, public.city_trade_uses to authenticated;
create policy city_service_kinds_read on public.city_service_kinds for select to authenticated using (true);
create policy city_trade_uses_read on public.city_trade_uses for select to authenticated using (true);

create function private.city_service_market(p_kind text, p_trade text default null) returns bigint language sql stable security definer set search_path = '' as $$
  select max(market) from public.city_service_kinds where kind = p_kind and (p_trade is null or trade = p_trade);
$$;

create function private.city_service_company(uid uuid, p_company text) returns text language plpgsql stable security definer set search_path = '' as $$
declare t text;
begin
  select private.city_trade_id(trade) into t from public.companies_public where owner_id = uid and company_key = p_company;
  if t is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  return t;
end $$;

create function private.city_service_tell(uid uuid, p_kind text, p_title text, p_body text, p_key text, p_push text, p_meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if uid is null or private.is_computer(uid) then return; end if;
  perform private.city_note(uid, 0, p_kind, p_title, p_body, p_key, p_meta || jsonb_build_object('tone', 'n'));
  perform private.push_to(uid, p_push, p_title, p_body, 'svc:' || p_key, 'city');
end $$;

create function private.city_service_check_price(p_price bigint, p_market bigint, p_top int) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_price is null or p_price < floor(p_market * private.city_num('servicePriceFloorPercent') / 100)
     or p_price > ceil(p_market * p_top / 100.0) then
    raise exception 'price_outside_market' using errcode = 'P0001';
  end if;
end $$;

create function private.city_service_pair(p_payer uuid, p_provider uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_payer is not null and private.linked(p_payer, p_provider) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if p_payer is not null and private.is_blocked_between(p_payer, p_provider) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_service_done d where d.provider_id = p_provider and d.payer_id is not distinct from p_payer
        and d.done_at > now() - interval '7 days') >= private.city_num('servicePairPerWeek') then
    raise exception 'pair_limit' using errcode = 'P0001';
  end if;
end $$;

create function private.city_service_close(p_offer uuid, p_by text) returns void language plpgsql security definer set search_path = '' as $$
declare o public.city_service_offers; j public.city_service_jobs; payer uuid; provider uuid; company text; paid bigint; charged bigint;
begin
  select * into o from public.city_service_offers where id = p_offer for update;
  if o.job_id is not null then
    select * into j from public.city_service_jobs where id = o.job_id for update;
    if j.stage not in ('waiting', 'called', 'advertised', 'left') then raise exception 'job_gone' using errcode = 'P0001'; end if;
  end if;
  if o.sort = 'call' then payer := o.from_id; provider := o.to_id; company := o.to_company;
  elsif o.job_id is not null and j.owner_id is null then payer := null; provider := o.from_id; company := o.from_company;
  else payer := o.to_id; provider := o.from_id; company := o.from_company;
  end if;
  perform private.city_service_pair(payer, provider);
  paid := round(o.price / private.market_fx(private.wallet_currency(provider)));
  if payer is not null then
    charged := round(o.price / private.market_fx(private.wallet_currency(payer)));
    if not private.city_can_pay(payer, charged) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
    perform private.city_note(payer, -charged, 'city_service_paid', 'Service paid', 'Paid for work done on your request.', o.id::text,
      jsonb_build_object('tone', 'n', 'companyKey', case when o.sort = 'call' then o.from_company else o.to_company end));
  end if;
  perform private.city_note(provider, paid, 'city_job', 'Job done', 'Payment for a job your company carried out.', o.id::text,
    jsonb_build_object('tone', 'good', 'companyKey', company));
  insert into public.city_service_done (payer_id, provider_id, provider_company, price) values (payer, provider, company, o.price);
  update public.city_service_offers set status = 'accepted', accepted_by = p_by, answered_at = now() where id = o.id;
  if o.job_id is not null then
    update public.city_service_jobs set stage = 'taken' where id = o.job_id;
    update public.city_service_offers set status = 'declined', answered_at = now() where job_id = o.job_id and status in ('open', 'approved') and id <> o.id;
  end if;
end $$;

create function private.city_service_weekly(o public.city_service_offers) returns bigint language sql stable security definer set search_path = '' as $$
  select o.price * coalesce(o.quantity, 1);
$$;

create function private.city_service_manager(p_offer uuid) returns void language plpgsql security definer set search_path = '' as $$
declare o public.city_service_offers; company text; cap bigint;
begin
  select * into o from public.city_service_offers where id = p_offer;
  company := o.to_company;
  select price_limit into cap from public.city_service_authority where owner_id = o.to_id and company_key = company;
  if cap is null or private.city_service_weekly(o) > cap then return; end if;
  if o.sort = 'order' then
    update public.city_service_offers set status = 'approved', accepted_by = 'manager' where id = o.id;
    return;
  end if;
  begin
    perform private.city_service_close(o.id, 'manager');
    perform private.city_service_tell(o.from_id, 'city_service_answer', 'Offer accepted', 'A manager accepted your offer.', o.id::text || ':yes', 'bid');
  exception when sqlstate 'P0001' then null;
  end;
end $$;

create function private.city_service_capacity(uid uuid, p_company text) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if (select count(*) from public.city_service_offers where from_id = uid and from_company = p_company and status in ('open', 'approved')) >= private.city_num('serviceOpenPerCompany') then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
end $$;

create function private.city_service_daily(uid uuid, p_company text) returns int language sql stable security definer set search_path = '' as $$
  select private.city_num('serviceOffersPerDay')::int + least(private.city_num('serviceOfferBonusMax')::int,
    (select count(*)::int from public.city_service_done d where d.provider_id = uid and d.provider_company = p_company and d.done_at > now() - interval '30 days')
      / private.city_num('serviceJobsPerBonus')::int);
$$;

create function private.city_service_my_job(uid uuid, p_job uuid) returns public.city_service_jobs language plpgsql security definer set search_path = '' as $$
declare j public.city_service_jobs;
begin
  select * into j from public.city_service_jobs where id = p_job and owner_id = uid for update;
  if not found or j.stage not in ('waiting', 'called', 'advertised', 'left') or j.expires_at <= now() then raise exception 'job_gone' using errcode = 'P0001'; end if;
  return j;
end $$;

create function public.city_service_call(p_job uuid, p_provider uuid, p_company text, p_price bigint, p_own_company text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs; t text; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  j := private.city_service_my_job(uid, p_job);
  if p_provider = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  t := private.city_service_company(p_provider, p_company);
  if private.city_service_market(j.kind, t) is null then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  perform private.city_service_check_price(p_price, private.city_service_market(j.kind, t), private.city_num('servicePriceCeilingPercent')::int);
  perform private.city_service_pair(uid, p_provider);
  if exists (select 1 from public.city_service_offers where job_id = j.id and sort = 'call' and status = 'open') then raise exception 'already_called' using errcode = 'P0001'; end if;
  insert into public.city_service_offers (sort, job_id, from_id, from_company, to_id, to_company, kind, price, expires_at)
    values ('call', j.id, uid, p_own_company, p_provider, p_company, j.kind, p_price, j.expires_at) returning id into made;
  update public.city_service_jobs set stage = 'called' where id = j.id and stage <> 'advertised';
  perform private.city_service_tell(p_provider, 'city_service_offer', 'Job request', 'A building owner is asking your company to do a job.', made::text, 'bid');
  perform private.city_service_manager(made);
  return made;
end $$;

create function public.city_service_advertise(p_job uuid) returns bigint language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs; fee bigint;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  j := private.city_service_my_job(uid, p_job);
  if j.stage = 'advertised' then return 0; end if;
  fee := greatest(1, round(private.city_service_market(j.kind) * private.city_num('serviceAdvertPercent') / 100 / private.market_fx(private.wallet_currency(uid))));
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_note(uid, -fee, 'city_service_advert', 'Job advertised', 'Fee for putting the job on the map.', j.id::text, jsonb_build_object('tone', 'n'));
  update public.city_service_jobs set stage = 'advertised' where id = j.id;
  return fee;
end $$;

create function public.city_service_leave(p_job uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs;
begin
  perform private.city_user_lock(uid);
  j := private.city_service_my_job(uid, p_job);
  update public.city_service_jobs set stage = 'left' where id = j.id;
  update public.city_service_offers set status = 'declined', answered_at = now() where job_id = j.id and status = 'open';
end $$;

create function public.city_service_bid(p_job uuid, p_company text, p_price bigint) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs; t text; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  t := private.city_service_company(uid, p_company);
  select * into j from public.city_service_jobs where id = p_job for update;
  if not found or j.expires_at <= now() or not (j.stage = 'advertised' or (j.owner_id is null and j.stage = 'waiting')) then raise exception 'job_gone' using errcode = 'P0001'; end if;
  if j.owner_id = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  if private.city_service_market(j.kind, t) is null then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  perform private.city_service_check_price(p_price, private.city_service_market(j.kind, t),
    case when j.owner_id is null then 100 else private.city_num('servicePriceCeilingPercent')::int end);
  perform private.city_service_capacity(uid, p_company);
  if exists (select 1 from public.city_service_offers where job_id = j.id and from_id = uid and status = 'open') then raise exception 'already_offered' using errcode = 'P0001'; end if;
  if j.owner_id is not null then perform private.city_service_pair(j.owner_id, uid); end if;
  insert into public.city_service_offers (sort, job_id, from_id, from_company, to_id, kind, price, expires_at)
    values ('bid', j.id, uid, p_company, coalesce(j.owner_id, uid), j.kind, p_price, j.expires_at) returning id into made;
  if j.owner_id is null then
    perform private.city_service_close(made, 'government');
  else
    perform private.city_service_tell(j.owner_id, 'city_service_offer', 'Offer received', 'A company offers to do the job on your building.', made::text, 'bid');
  end if;
  return made;
end $$;

create function public.city_service_approach(p_company text, p_to uuid, p_to_company text, p_kind text, p_price bigint,
  p_listing uuid default null, p_quantity int default null) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t text; theirs text; made uuid; fee bigint; l public.player_market_listings; unit bigint;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  t := private.city_service_company(uid, p_company);
  if p_to = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  theirs := private.city_service_company(p_to, p_to_company);
  if private.is_blocked_between(uid, p_to) or exists (select 1 from public.city_service_mutes m where m.owner_id = p_to and m.muted_id = uid and m.muted_company = p_company) then
    raise exception 'muted' using errcode = 'P0001';
  end if;
  if private.linked(uid, p_to) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_service_offers where from_id = uid and from_company = p_company and sort in ('service', 'order')
        and created_at > now() - interval '1 day') >= private.city_service_daily(uid, p_company) then
    raise exception 'offer_limit' using errcode = 'P0001';
  end if;
  perform private.city_service_capacity(uid, p_company);
  if exists (select 1 from public.city_service_offers where from_id = uid and to_id = p_to and to_company = p_to_company and status in ('open', 'approved') and sort in ('service', 'order')) then
    raise exception 'already_offered' using errcode = 'P0001';
  end if;
  if p_listing is null then
    if private.city_service_market(p_kind, t) is null or t = theirs then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
    perform private.city_service_check_price(p_price, private.city_service_market(p_kind, t), private.city_num('servicePriceCeilingPercent')::int);
    perform private.city_service_pair(p_to, uid);
  else
    select * into l from public.player_market_listings where id = p_listing and seller_id = uid and status = 'live' and kind = 'goods';
    if not found or p_quantity is null or p_quantity < 1 or p_quantity > l.quantity then raise exception 'not_found' using errcode = 'P0001'; end if;
    if not exists (select 1 from public.city_trade_uses u where u.trade = theirs and u.good = l.good) then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
    unit := greatest(1, round(l.unit_price * private.market_fx(l.currency)));
  end if;
  fee := greatest(1, round(private.city_num('serviceOfferFee') / private.market_fx(private.wallet_currency(uid))));
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.city_service_offers (sort, from_id, from_company, to_id, to_company, kind, listing_id, quantity, price, expires_at)
    values (case when p_listing is null then 'service' else 'order' end, uid, p_company, p_to, p_to_company,
      case when p_listing is null then p_kind end, p_listing, case when p_listing is not null then p_quantity end, coalesce(unit, p_price),
      now() + make_interval(days => private.city_num('serviceWaitDays')::int)) returning id into made;
  perform private.city_note(uid, -fee, 'city_service_fee', 'Offer sent', 'Cost of sending an offer to another business.', made::text, jsonb_build_object('tone', 'n', 'companyKey', p_company));
  perform private.city_service_tell(p_to, 'city_service_offer', 'Offer received', 'A business has sent your company an offer.', made::text, 'bid');
  perform private.city_service_manager(made);
  return made;
end $$;

create function public.city_service_answer(p_offer uuid, p_accept boolean) returns text language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.city_service_offers;
begin
  perform private.city_user_lock(uid);
  select * into o from public.city_service_offers where id = p_offer and to_id = uid for update;
  if not found or o.status not in ('open', 'approved') or o.expires_at <= now() then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  if not p_accept then
    update public.city_service_offers set status = 'declined', answered_at = now() where id = o.id;
    if o.sort = 'call' then update public.city_service_jobs set stage = 'waiting' where id = o.job_id and stage = 'called'; end if;
    perform private.city_service_tell(o.from_id, 'city_service_answer', 'Offer declined', 'Your offer or request was declined.', o.id::text || ':no', 'bid');
    return 'declined';
  end if;
  perform private.require_free(uid, 'trade');
  if o.sort = 'order' then
    perform public.player_market_buy(o.listing_id, o.id, o.quantity, false);
    update public.city_service_offers set status = 'accepted', accepted_by = coalesce(accepted_by, 'owner'), answered_at = now() where id = o.id;
  else
    perform private.city_service_close(o.id, 'owner');
  end if;
  perform private.city_service_tell(o.from_id, 'city_service_answer', 'Offer accepted', 'Your offer or request was accepted.', o.id::text || ':yes', 'bid');
  return 'accepted';
end $$;

create function public.city_service_mute(p_from uuid, p_company text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_on then
    insert into public.city_service_mutes (owner_id, muted_id, muted_company) values (uid, p_from, p_company) on conflict do nothing;
    update public.city_service_offers set status = 'declined', answered_at = now()
      where to_id = uid and from_id = p_from and from_company = p_company and sort in ('service', 'order') and status in ('open', 'approved');
  else
    delete from public.city_service_mutes where owner_id = uid and muted_id = p_from and muted_company = p_company;
  end if;
end $$;

create function public.city_service_authority_set(p_company text, p_limit bigint) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.city_service_company(uid, p_company);
  insert into public.city_service_authority (owner_id, company_key, price_limit) values (uid, p_company, greatest(0, coalesce(p_limit, 0)))
    on conflict (owner_id, company_key) do update set price_limit = excluded.price_limit;
end $$;

create function private.city_service_job_json(j public.city_service_jobs) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', j.id, 'placeID', p.id, 'address', p.address, 'area', p.area, 'x', p.x, 'y', p.y, 'kind', j.kind, 'stage', j.stage,
    'government', j.owner_id is null, 'market', private.city_service_market(j.kind),
    'trades', (select jsonb_agg(k.trade order by k.trade) from public.city_service_kinds k where k.kind = j.kind),
    'openedAt', extract(epoch from j.opened_at), 'expiresAt', extract(epoch from j.expires_at))
  from public.city_places p where p.id = j.place_id;
$$;

create function private.city_service_offer_json(o public.city_service_offers) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', o.id, 'sort', o.sort, 'jobID', o.job_id, 'fromID', o.from_id, 'fromCompany', o.from_company,
    'fromName', (select name from public.companies_public c where c.owner_id = o.from_id and c.company_key = o.from_company),
    'toID', o.to_id, 'toCompany', o.to_company, 'kind', o.kind, 'listingID', o.listing_id, 'quantity', o.quantity, 'price', o.price,
    'status', o.status, 'acceptedBy', o.accepted_by, 'expiresAt', extract(epoch from o.expires_at));
$$;

create function public.city_service_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object(
    'jobs', coalesce((select jsonb_agg(private.city_service_job_json(j) order by j.opened_at, j.id) from public.city_service_jobs j
                        where j.owner_id = uid and j.stage in ('waiting', 'called', 'advertised', 'left') and j.expires_at > now()), '[]'::jsonb),
    'toAnswer', coalesce((select jsonb_agg(private.city_service_offer_json(o) order by o.created_at, o.id) from public.city_service_offers o
                        where o.to_id = uid and o.status in ('open', 'approved') and o.expires_at > now()), '[]'::jsonb),
    'sent', coalesce((select jsonb_agg(private.city_service_offer_json(o) order by o.created_at desc, o.id) from public.city_service_offers o
                        where o.from_id = uid and o.created_at > now() - interval '7 days'), '[]'::jsonb),
    'muted', coalesce((select jsonb_agg(jsonb_build_object('fromID', muted_id, 'company', muted_company)) from public.city_service_mutes where owner_id = uid), '[]'::jsonb),
    'authority', coalesce((select jsonb_object_agg(company_key, price_limit) from public.city_service_authority where owner_id = uid), '{}'::jsonb));
end $$;

create function public.city_service_map(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.city_service_job_json(j) order by j.opened_at, j.id)
    from public.city_service_jobs j join public.city_places p on p.id = j.place_id
   where p.country_code = p_country and p.city_id = p_city and j.expires_at > now()
     and (j.stage = 'advertised' or (j.owner_id is null and j.stage = 'waiting') or (j.owner_id = uid and j.stage in ('waiting', 'called', 'left')))), '[]'::jsonb);
end $$;

create function private.city_service_post(p_place public.city_places, p_owner uuid, p_kind text) returns void language plpgsql security definer set search_path = '' as $$
declare made uuid; what text;
begin
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at)
    values (p_place.id, p_owner, p_kind, now() + make_interval(days => private.city_num('serviceWaitDays')::int))
    on conflict do nothing returning id into made;
  if made is null or p_owner is null then return; end if;
  select min(name) into what from public.city_service_kinds where kind = p_kind;
  perform private.city_service_tell(p_owner, 'city_service_job', 'Your building needs service',
    what || ' at ' || p_place.address || '. Call a company, put it on the map, or leave it.', made::text, 'property');
end $$;

create function private.city_service_tick() returns void language plpgsql security definer set search_path = '' as $$
declare o public.city_service_offers; p public.city_places; h record; c record; day text := (now() at time zone 'utc')::date::text;
        kinds text[]; roll bigint; n int;
begin
  for o in update public.city_service_offers set status = 'expired', answered_at = now() where status in ('open', 'approved') and expires_at <= now() returning * loop
    perform private.city_service_tell(o.from_id, 'city_service_answer', 'Offer expired', 'Nobody answered your offer or request in time.', o.id::text || ':old', 'bid');
  end loop;
  update public.city_service_jobs set stage = 'expired' where stage in ('waiting', 'called', 'advertised', 'left') and expires_at <= now();
  for h in select ho.place_id, ho.owner_id, ho.since from public.city_holds ho join public.profiles f on f.id = ho.owner_id
            where not f.is_bot and f.deleted_at is null and not private.is_computer(ho.owner_id) loop
    select * into p from public.city_places where id = h.place_id;
    continue when p.floors < 1 or exists (select 1 from public.city_service_jobs where place_id = p.id and opened_at > now() - make_interval(days => private.city_num('serviceCooldownDays')::int));
    roll := private.city_hash(p.id || ':svc:' || day);
    continue when roll % 1000 >= private.city_num('serviceChanceMille') + p.floors
      + least(private.city_num('serviceAgeChanceMille'), floor(extract(epoch from now() - h.since) / 604800));
    select array_agg(distinct kind order by kind) into kinds from public.city_service_kinds where min_floors <= p.floors;
    perform private.city_service_post(p, h.owner_id, kinds[1 + (private.city_stir(roll, 1) % array_length(kinds, 1))::int]);
  end loop;
  for c in select distinct country_code, city_id from public.city_places loop
    select private.city_num('serviceGovPerCity')::int - count(*)::int into n from public.city_service_jobs j join public.city_places q on q.id = j.place_id
      where q.country_code = c.country_code and q.city_id = c.city_id and j.owner_id is null and j.opened_at > now() - interval '20 hours';
    continue when n <= 0;
    for p in select q.* from public.city_places q where q.country_code = c.country_code and q.city_id = c.city_id and q.floors > 0
               and not exists (select 1 from public.city_holds x where x.place_id = q.id)
               and not exists (select 1 from public.city_service_jobs x where x.place_id = q.id and x.opened_at > now() - make_interval(days => private.city_num('serviceCooldownDays')::int))
             order by private.city_hash(q.id || ':gov:' || day), q.id limit n loop
      select array_agg(distinct kind order by kind) into kinds from public.city_service_kinds where min_floors <= p.floors;
      perform private.city_service_post(p, null, kinds[1 + (private.city_hash(p.id || ':kind:' || day) % array_length(kinds, 1))::int]);
    end loop;
  end loop;
end $$;

revoke all on function private.city_service_market(text, text), private.city_service_company(uuid, text), private.city_service_tell(uuid, text, text, text, text, text, jsonb),
  private.city_service_check_price(bigint, bigint, int), private.city_service_pair(uuid, uuid), private.city_service_close(uuid, text),
  private.city_service_weekly(public.city_service_offers), private.city_service_manager(uuid), private.city_service_capacity(uuid, text),
  private.city_service_daily(uuid, text), private.city_service_my_job(uuid, uuid), private.city_service_job_json(public.city_service_jobs),
  private.city_service_offer_json(public.city_service_offers), private.city_service_post(public.city_places, uuid, text), private.city_service_tick()
  from public, anon, authenticated;
revoke execute on function public.city_service_call(uuid, uuid, text, bigint, text), public.city_service_advertise(uuid), public.city_service_leave(uuid),
  public.city_service_bid(uuid, text, bigint), public.city_service_approach(text, uuid, text, text, bigint, uuid, int), public.city_service_answer(uuid, boolean),
  public.city_service_mute(uuid, text, boolean), public.city_service_authority_set(text, bigint), public.city_service_inbox(), public.city_service_map(text, text)
  from public, anon;
grant execute on function public.city_service_call(uuid, uuid, text, bigint, text), public.city_service_advertise(uuid), public.city_service_leave(uuid),
  public.city_service_bid(uuid, text, bigint), public.city_service_approach(text, uuid, text, text, bigint, uuid, int), public.city_service_answer(uuid, boolean),
  public.city_service_mute(uuid, text, boolean), public.city_service_authority_set(text, bigint), public.city_service_inbox(), public.city_service_map(text, text)
  to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-city-services', '41 * * * *', 'select private.city_service_tick()');
  end if;
end $$;
