alter table public.city_holds add column if not exists paid_at timestamptz not null default now();
alter table public.city_holds add column if not exists empty_warned timestamptz;
alter table private.building_floors add column if not exists paid_at timestamptz not null default now();
alter table private.city_centre_units add column if not exists paid_at timestamptz not null default now();
alter table public.player_market_leases add column if not exists paid_at timestamptz not null default now();
alter table public.warehouse_tenants add column if not exists paid_at timestamptz not null default now();

insert into public.city_rules (key, value) values ('rentIdleDays', 30), ('emptyWarnDays', 7) on conflict (key) do nothing;
insert into public.player_market_rules (key, value, minimum, maximum) values ('rent.months_from', floor(extract(epoch from now())), 0, 100000000000) on conflict (key) do nothing;

create table if not exists private.rent_months (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  month int not null,
  week int not null,
  lines jsonb not null default '[]'::jsonb,
  at timestamptz not null default now(),
  primary key (owner_id, month)
);
alter table private.rent_months enable row level security;
revoke all on table private.rent_months from public, anon, authenticated;

create or replace function private.rent_by_clock(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_computer(uid) or coalesce((select p.is_bot from public.profiles p where p.id = uid), false);
$$;

create or replace function private.rent_idle(tenant uuid, since timestamptz, paid timestamptz) returns boolean language sql stable security definer set search_path = '' as $$
  select not private.rent_by_clock(tenant) and greatest(since, paid) < now() - make_interval(days => private.city_num('rentIdleDays')::int);
$$;

create or replace function private.rent_covered(uid uuid, since timestamptz) returns boolean language sql stable security definer set search_path = '' as $$
  select since > coalesce((select max(m.at) from private.rent_months m where m.owner_id = uid), to_timestamp(private.pm_num('rent.months_from')));
$$;

create or replace function private.city_empty_taxed(h public.city_holds, p public.city_places) returns boolean language sql stable security definer set search_path = '' as $$
  select h.tenure = 'own' and h.source <> 'saved' and p.kind = 'emptyPlot' and h.company_key is null and h.asset_kind is distinct from 'building' and h.empty_since is not null;
$$;

create or replace function private.city_tax_due(h public.city_holds, p public.city_places) returns bigint language sql stable security definer set search_path = '' as $$
  select private.city_land_tax(p.base_price, private.city_held(h.owner_id, p.country_code, p.city_id, p.area), private.city_open_places(p.country_code, p.city_id, p.area),
      case when private.city_empty_taxed(h, p) then greatest(0, floor(extract(epoch from (now() - h.empty_since)) / extract(epoch from private.city_period())))::int else 0 end)
    * private.city_tax_percent(p.country_code, p.city_id, p.area) / 100;
$$;

create or replace function private.city_next_tax_rise(h public.city_holds, p public.city_places) returns timestamptz language sql stable security definer set search_path = '' as $$
  select case when private.city_empty_taxed(h, p)
      and floor(extract(epoch from (now() - h.empty_since)) / extract(epoch from private.city_period())) * private.city_num('emptyPlotStepPercent') < private.city_num('emptyPlotCapPercent') - 100
    then h.empty_since + (floor(extract(epoch from (now() - h.empty_since)) / extract(epoch from private.city_period())) + 1) * private.city_period() end;
$$;

create or replace function private.city_returns_at(h public.city_holds) returns timestamptz language sql stable security definer set search_path = '' as $$
  select case when h.tenure = 'lease' and h.source <> 'saved' and h.company_key is null then h.empty_since + make_interval(days => private.city_num('emptyLeaseDays')::int) end;
$$;

create or replace function private.city_hold_json(h public.city_holds) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('placeID', p.id, 'country', p.country_code, 'city', p.city_id, 'area', p.area, 'tenure', h.tenure, 'source', h.source,
    'companyKey', h.company_key, 'askPrice', h.ask_price, 'monthlyRent', h.monthly_rent, 'deposit', h.deposit, 'arrears', h.arrears, 'missed', h.missed,
    'kind', h.asset_kind, 'itemID', h.item_id, 'emptySince', extract(epoch from h.empty_since), 'billedUntil', extract(epoch from h.billed_until),
    'returnsAt', extract(epoch from private.city_returns_at(h)), 'taxRisesAt', extract(epoch from private.city_next_tax_rise(h, p)))
    from public.city_places p where p.id = h.place_id;
$$;

create or replace function private.city_live_hold() returns trigger language plpgsql security definer set search_path = '' as $$
declare place text := case when tg_op = 'DELETE' then old.place_id else new.place_id end;
  quiet text[] := array['arrears', 'missed', 'billed_until', 'empty_since', 'paid', 'deposit', 'monthly_rent', 'company_since', 'paid_at', 'empty_warned'];
begin
  if tg_op = 'UPDATE' and (to_jsonb(new) - quiet) = (to_jsonb(old) - quiet) then
    return null;
  end if;
  perform private.push_city(p.country_code, p.city_id, 'place', place) from public.city_places p where p.id = place;
  return null;
end $$;

create or replace function private.city_empty_warn(uid uuid default null) returns int language plpgsql security definer set search_path = '' as $$
declare h public.city_holds; p public.city_places; due timestamptz; n int := 0; head text; line text;
begin
  for h in select x.* from public.city_holds x
            where x.source <> 'saved' and x.company_key is null and x.empty_since is not null and x.empty_warned is distinct from x.empty_since and (uid is null or x.owner_id = uid)
            order by x.empty_since limit 200 for update skip locked loop
    select * into p from public.city_places where id = h.place_id;
    due := private.city_returns_at(h);
    if due is not null then
      continue when due > now() + make_interval(days => private.city_num('emptyWarnDays')::int);
      head := 'An empty place goes back soon';
      line := p.address || ' is empty. It returns to the city on ' || to_char(due at time zone 'utc', 'Dy FMDD Mon') || '.';
    else
      due := private.city_next_tax_rise(h, p);
      continue when due is null or due > now() + interval '1 day';
      head := 'Tax is rising on an empty plot';
      line := p.address || ' is empty. The tax rises on ' || to_char(due at time zone 'utc', 'Dy FMDD Mon') || '.';
    end if;
    update public.city_holds set empty_warned = h.empty_since where place_id = h.place_id;
    perform private.city_note(h.owner_id, 0, 'city_empty', head, line, h.place_id, jsonb_build_object('tone', 'bad'));
    if not private.is_computer(h.owner_id) then
      perform private.push_event(h.owner_id, 'contracts', head, line, 'empty:' || h.place_id || ':' || extract(epoch from h.empty_since)::bigint, 'map');
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function private.city_bill(uid uuid default null) returns int language sql security definer set search_path = '' as $$
  select 0;
$$;

create or replace function private.city_jobs() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_expire();
  perform private.city_empty_warn();
  perform private.city_grow_due();
  perform private.town_jobs();
  perform private.city_fill();
end $$;

create or replace function public.city_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.city_user_lock(uid);
  perform private.city_expire(null, null, uid);
  perform private.city_empty_warn(uid);
  return jsonb_build_object(
    'registered', exists (select 1 from public.city_registrations where owner_id = uid),
    'holds', (select coalesce(jsonb_agg(private.city_hold_json(h) order by h.since, h.place_id), '[]'::jsonb) from public.city_holds h where h.owner_id = uid));
end $$;

create or replace function private.building_bill_one(p_place text, p_level integer, p_part integer) returns void language plpgsql security definer set search_path = '' as $$
declare f private.building_floors; p public.city_places; owed bigint; n int := 0; lim int := private.city_num('missedPeriodsLimit')::int; by_clock boolean;
begin
  select * into f from private.building_floors where place_id = p_place and level = p_level and part = p_part for update;
  if not found or f.tenant_id is null then return; end if;
  select * into p from public.city_places where id = f.place_id;
  by_clock := private.rent_by_clock(f.tenant_id);
  while by_clock and f.billed_until <= now() and n < 12 loop
    exit when f.notice_at is not null and f.notice_at <= f.billed_until;
    owed := f.arrears + f.rent;
    if private.city_can_pay(f.tenant_id, owed) then
      perform private.city_note(f.tenant_id, -owed, 'city_floor_rent_paid', 'Floor rent paid', 'Rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', f.company_key));
      perform private.city_note(f.landlord_id, owed, 'city_floor_rent', 'Floor rent received', 'Rent from ' || private.display_name(f.tenant_id) || ', ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
      f.arrears := 0; f.missed := 0;
    else
      f.arrears := owed; f.missed := f.missed + 1;
    end if;
    f.billed_until := f.billed_until + private.city_period();
    n := n + 1;
    update private.building_floors set arrears = f.arrears, missed = f.missed, billed_until = f.billed_until where place_id = f.place_id and level = f.level and part = f.part;
    exit when f.missed >= lim;
  end loop;
  if by_clock and f.missed >= lim then perform private.building_vacate(f, 'Rent was not paid');
  elsif f.notice_at is not null and f.notice_at <= now() then perform private.building_vacate(f, 'The notice period ended');
  end if;
end $$;

create or replace function private.building_tick(uid uuid default null) returns integer language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select place_id, level, part from private.building_floors
            where tenant_id is not null and ((billed_until <= now() and private.rent_by_clock(tenant_id)) or notice_at <= now()) and (uid is null or tenant_id = uid or landlord_id = uid)
            order by billed_until, place_id, level, part limit case when uid is null then 2000 else 60 end loop
    perform private.building_bill_one(r.place_id, r.level, r.part);
    n := n + 1;
  end loop;
  for r in select place_id from private.building_works where ready_at <= now() and (uid is null or owner_id = uid) order by ready_at, place_id limit 500 loop
    perform private.building_finish(r.place_id);
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function private.centre_bill() returns integer language plpgsql security definer set search_path = '' as $$
declare u private.city_centre_units; owner uuid; owed bigint; fee bigint; n int := 0; i int; lim int := private.city_num('missedPeriodsLimit')::int; c private.city_centres; by_clock boolean;
begin
  for u in select * from private.city_centre_units x where (x.billed_until <= now() and private.rent_by_clock(x.tenant_id))
              or not exists (select 1 from public.companies_public f where f.owner_id = x.tenant_id and f.company_key = x.company_key)
            order by x.billed_until limit 500 for update skip locked loop
    select owner_id into owner from public.city_holds where place_id = u.place_id;
    select * into c from private.city_centres where place_id = u.place_id;
    n := n + 1;
    if not exists (select 1 from public.companies_public f where f.owner_id = u.tenant_id and f.company_key = u.company_key) then
      perform private.centre_end(u, owner, 'The company is closed');
      continue;
    end if;
    by_clock := private.rent_by_clock(u.tenant_id);
    i := 0;
    while by_clock and u.billed_until <= now() and u.missed < lim and i < 12 loop
      owed := u.arrears + u.monthly_rent;
      if private.city_can_pay(u.tenant_id, owed) then
        fee := ceil(private.pm_fee(owed))::bigint;
        perform private.city_note(u.tenant_id, -owed, 'centre_rent', 'Rent paid', 'Rent at ' || c.name || '.', u.place_id, jsonb_build_object('tone', 'n', 'companyKey', u.company_key));
        perform private.city_note(owner, owed - fee, 'centre_rent', 'Rent received', 'Rent from ' || c.name || '.', u.place_id, jsonb_build_object('tone', 'good', 'fee', fee));
        u.arrears := 0; u.missed := 0;
      else
        u.arrears := owed; u.missed := u.missed + 1;
      end if;
      u.billed_until := u.billed_until + private.city_period();
      i := i + 1;
    end loop;
    update private.city_centre_units set arrears = u.arrears, missed = u.missed, billed_until = u.billed_until where place_id = u.place_id and unit = u.unit;
    if u.missed >= lim then perform private.centre_end(u, owner, 'Rent was not paid'); end if;
  end loop;
  return n;
end $$;

create or replace function private.goods_deal_tick() returns void language plpgsql security definer set search_path = '' as $$
declare d public.goods_deals; w public.warehouse_spaces; t record;
begin
  update public.goods_deals set status = 'ended', end_reason = 'expired'
    where status = 'offered' and created_at <= now() - make_interval(days => private.city_num('serviceWaitDays')::int);
  for d in select * from public.goods_deals where status = 'live' and next_due <= now() order by next_due, id for update skip locked loop
    update public.goods_deals set next_due = now() + make_interval(days => private.city_num('dealDeliveryDays')::int) where id = d.id;
    if d.ending then
      perform private.goods_deal_deliver(d.id);
      perform private.goods_deal_end(d.id, d.end_reason);
      continue;
    end if;
    continue when private.goods_deal_deliver(d.id);
    update public.goods_deals set missed = missed + 1, missed_total = missed_total + 1 where id = d.id;
    if d.missed + 1 >= private.city_num('dealMissedLimit') then
      perform private.goods_deal_end(d.id, 'stopped');
      perform private.city_service_tell(d.buyer_id, 'city_service_answer', 'Weekly supply ended', 'Deliveries failed several weeks in a row.', d.id::text || ':stop', 'bid');
      perform private.city_service_tell(d.seller_id, 'city_service_answer', 'Weekly supply ended', 'Deliveries failed several weeks in a row.', d.id::text || ':stop', 'bid');
    end if;
  end loop;
  for w in select * from public.warehouse_spaces where status = 'open' loop
    if not private.warehouse_holds(w.owner_id, w.place_id) then perform private.warehouse_space_shut(w.id); end if;
  end loop;
  for t in select x.space_id, x.tenant_id from public.warehouse_tenants x where x.next_due <= now() and private.rent_by_clock(x.tenant_id) loop
    select * into w from public.warehouse_spaces where id = t.space_id;
    if private.warehouse_space_charge(w, t.tenant_id) then
      update public.warehouse_tenants set next_due = now() + make_interval(days => private.city_num('spaceDays')::int) where space_id = t.space_id and tenant_id = t.tenant_id;
    else
      delete from public.warehouse_tenants where space_id = t.space_id and tenant_id = t.tenant_id;
      perform private.city_service_tell(t.tenant_id, 'city_service_answer', 'Warehouse space ended', 'There was not enough money for the rent.', t.space_id::text || ':broke', 'bid');
    end if;
  end loop;
end $$;

create or replace function private.warehouse_space_charge(p_space public.warehouse_spaces, p_tenant uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare charged bigint; ref text := md5(p_space.id::text || ':' || p_tenant::text) || ':' || extract(epoch from clock_timestamp())::bigint::text;
begin
  charged := least(p_space.price, coalesce((select t.rent from public.warehouse_tenants t where t.space_id = p_space.id and t.tenant_id = p_tenant), p_space.price));
  if not private.city_can_pay(p_tenant, charged) then return false; end if;
  perform private.city_note(p_tenant, -charged, 'city_space_paid', 'Warehouse space', 'A month of rented warehouse space.', ref, jsonb_build_object('tone', 'n'));
  perform private.city_note(p_space.owner_id, charged, 'city_space_rent', 'Warehouse space', 'A month of rent for space in your warehouse.', ref, jsonb_build_object('tone', 'good'));
  return true;
end $$;

create or replace function private.pm_settle_lease(p_lease uuid) returns public.player_market_leases language plpgsql security definer set search_path = '' as $$
declare l public.player_market_leases; avail numeric; owed numeric; pay numeric; step interval; n int := 0; home boolean;
begin
  select * into l from public.player_market_leases where id = p_lease for update;
  if not found or l.status <> 'active' then return l; end if;
  if not private.rent_by_clock(l.tenant_id) then return l; end if;
  home := exists (select 1 from public.player_market_listings m where m.id = l.listing_id and m.design is not null);
  step := make_interval(days => private.pm_num('lease.period_days')::int);
  avail := private.pm_rent_cash(l.tenant_id, l.currency);
  while l.status = 'active' and n < 60 and now() >= l.started_at + l.periods_settled * step loop
    if home and l.periods_settled >= l.term_months then
      l := private.pm_end_lease(l, 'noticeElapsed', 'term');
      exit;
    end if;
    owed := round(l.arrears + l.monthly_rent, 2);
    pay := case when avail is null then owed else least(owed, avail) end;
    l := private.pm_settle_period(l, l.periods_settled + 1, pay);
    if avail is not null then avail := avail - pay; end if;
    n := n + 1;
  end loop;
  return l;
end $$;

create or replace function private.pm_settle_user(uid uuid) returns integer language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0; step interval := make_interval(days => private.pm_num('lease.period_days')::int);
begin
  for r in select id from public.player_market_leases
            where status = 'active' and (tenant_id = uid or landlord_id = uid) and private.rent_by_clock(tenant_id) and now() >= started_at + periods_settled * step order by id limit 50 loop
    perform private.pm_settle_lease(r.id);
    n := n + 1;
  end loop;
  for r in select id from public.player_market_leases where status = 'ended' and arrears > 0 and tenant_id = uid order by id limit 20 loop
    perform private.pm_collect_arrears(r.id);
  end loop;
  return n;
end $$;

create or replace function private.pm_settle_all_due() returns integer language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0; step interval := make_interval(days => private.pm_num('lease.period_days')::int);
begin
  for r in select id from public.player_market_leases
            where status = 'active' and private.rent_by_clock(tenant_id) and now() >= started_at + periods_settled * step order by started_at, id limit 500 loop
    perform private.pm_settle_lease(r.id);
    n := n + 1;
  end loop;
  for r in select id from public.player_market_leases where status = 'ended' and arrears > 0 order by id limit 200 loop
    perform private.pm_collect_arrears(r.id);
  end loop;
  return n;
end $$;

create or replace function private.rent_lines(uid uuid) returns table (key text, kind text, label text, amount numeric, company_key text, covered boolean)
language sql stable security definer set search_path = '' as $$
  select 'city:' || h.place_id, case when h.tenure = 'lease' then 'city' else 'tax' end, p.address,
      (h.arrears + case when h.tenure = 'lease' then h.monthly_rent else private.city_tax_due(h, p) end)::numeric, h.company_key,
      h.tenure = 'lease' and private.rent_covered(uid, h.since)
    from public.city_holds h join public.city_places p on p.id = h.place_id
   where h.owner_id = uid and h.source <> 'saved'
  union all
  select 'floor:' || f.place_id || ':' || f.level || ':' || f.part, 'floor', p.address, (f.arrears + f.rent)::numeric, f.company_key, private.rent_covered(uid, f.since)
    from private.building_floors f join public.city_places p on p.id = f.place_id
   where f.tenant_id = uid and (f.notice_at is null or f.notice_at > now())
  union all
  select 'centre:' || u.place_id || ':' || u.unit, 'centre', c.name, (u.arrears + u.monthly_rent)::numeric, u.company_key, private.rent_covered(uid, u.since)
    from private.city_centre_units u join private.city_centres c on c.place_id = u.place_id
   where u.tenant_id = uid
  union all
  select 'lease:' || l.id, 'lease', coalesce(m.home ->> 'title', 'A rented building'), round(l.arrears + l.monthly_rent, 2), null, private.rent_covered(uid, l.started_at)
    from public.player_market_leases l join public.player_market_listings m on m.id = l.listing_id
   where l.tenant_id = uid and l.status = 'active' and not (m.design is not null and l.periods_settled >= l.term_months)
  union all
  select 'space:' || t.space_id, 'space', 'Warehouse space', least(w.price, coalesce(t.rent, w.price))::numeric, null, private.rent_covered(uid, t.since)
    from public.warehouse_tenants t join public.warehouse_spaces w on w.id = t.space_id
   where t.tenant_id = uid and w.status = 'open';
$$;

create or replace function private.rent_line(p_key text, p_owed numeric, p_paid numeric, p_missed int, p_ended boolean) returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('key', p_key, 'owed', p_owed, 'paid', p_paid, 'missed', p_missed, 'ended', p_ended);
$$;

create or replace function private.rent_city_one(uid uuid, p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare h public.city_holds; p public.city_places; lim int := private.city_num('missedPeriodsLimit')::int; value bigint; owed bigint; paid bigint := 0;
begin
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found or h.source = 'saved' then return null; end if;
  select * into p from public.city_places where id = h.place_id;
  if h.tenure = 'lease' and private.rent_covered(uid, h.since) then
    update public.city_holds set paid_at = now() where place_id = h.place_id;
    return private.rent_line('city:' || p.id, 0, 0, h.missed, false);
  end if;
  owed := h.arrears + case when h.tenure = 'lease' then h.monthly_rent else private.city_tax_due(h, p) end;
  if owed <= 0 then return null; end if;
  if private.city_can_pay(h.owner_id, owed) then
    perform private.city_note(h.owner_id, -owed, case when h.tenure = 'lease' then 'city_rent' else 'city_tax' end,
      case when h.tenure = 'lease' then 'Rent paid to the city' else 'Land tax paid' end,
      case when h.tenure = 'lease' then 'Rent for ' else 'Land tax for ' end || p.address || '.', h.place_id, jsonb_build_object('tone', 'n', 'companyKey', h.company_key));
    paid := owed; h.arrears := 0; h.missed := 0;
    update public.city_holds set arrears = 0, missed = 0, paid_at = now() where place_id = h.place_id;
  else
    h.arrears := owed; h.missed := h.missed + 1;
    update public.city_holds set arrears = h.arrears, missed = h.missed where place_id = h.place_id;
  end if;
  if h.missed < lim then return private.rent_line('city:' || p.id, owed, paid, h.missed, false); end if;
  if h.tenure = 'lease' then
    perform private.city_end_lease(h, 'Rent was not paid');
  elsif not private.venture_on(h.place_id) and not private.city_listed(h.owner_id, h.asset_kind, h.item_id) then
    if h.asset_kind in ('plot', 'building') and h.item_id is not null
       and exists (select 1 from public.player_holdings x where x.owner_id = h.owner_id and x.kind = h.asset_kind and x.item_id = h.item_id)
       and exists (select 1 from public.player_market_countries c where c.code = p.country_code) then
      begin
        perform private.sale_force_place(h.owner_id, h.asset_kind, h.item_id, p.country_code, h.arrears, null);
        perform private.city_note(h.owner_id, 0, 'city_auction', 'A place goes to auction', 'Land tax was not paid: ' || p.address || '.', h.place_id, jsonb_build_object('tone', 'bad'));
        return private.rent_line('city:' || p.id, owed, paid, h.missed, true);
      exception when raise_exception or unique_violation or check_violation then null;
      end;
    end if;
    value := greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears);
    delete from public.city_holds where place_id = h.place_id;
    perform private.city_asset_gone(h.owner_id, h.asset_kind, h.item_id);
    perform private.city_note(h.owner_id, value, 'city_return', 'The city took a place back', 'Land tax was not paid: ' || p.address || '.', h.place_id,
      jsonb_build_object('release', h.place_id, 'tone', 'bad'));
  else
    return private.rent_line('city:' || p.id, owed, paid, h.missed, false);
  end if;
  return private.rent_line('city:' || p.id, owed, paid, h.missed, true);
end $$;

create or replace function private.rent_floor_one(uid uuid, p_place text, p_level int, p_part int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f private.building_floors; p public.city_places; owed bigint; paid bigint := 0; lim int := private.city_num('missedPeriodsLimit')::int;
  k text := 'floor:' || p_place || ':' || p_level || ':' || p_part;
begin
  select * into f from private.building_floors where place_id = p_place and level = p_level and part = p_part and tenant_id = uid for update;
  if not found then return null; end if;
  select * into p from public.city_places where id = f.place_id;
  if f.notice_at is not null and f.notice_at <= now() then
    perform private.building_vacate(f, 'The notice period ended');
    return private.rent_line(k, 0, 0, f.missed, true);
  end if;
  if private.rent_covered(uid, f.since) then
    update private.building_floors set paid_at = now() where place_id = f.place_id and level = f.level and part = f.part;
    return private.rent_line(k, 0, 0, f.missed, false);
  end if;
  owed := f.arrears + f.rent;
  if private.city_can_pay(f.tenant_id, owed) then
    perform private.city_note(f.tenant_id, -owed, 'city_floor_rent_paid', 'Floor rent paid', 'Rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', f.company_key));
    perform private.city_note(f.landlord_id, owed, 'city_floor_rent', 'Floor rent received', 'Rent from ' || private.display_name(f.tenant_id) || ', ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
    paid := owed; f.missed := 0;
    update private.building_floors set arrears = 0, missed = 0, paid_at = now() where place_id = f.place_id and level = f.level and part = f.part;
  else
    f.arrears := owed; f.missed := f.missed + 1;
    update private.building_floors set arrears = f.arrears, missed = f.missed where place_id = f.place_id and level = f.level and part = f.part;
    if f.missed >= lim then
      perform private.building_vacate(f, 'Rent was not paid');
      return private.rent_line(k, owed, 0, f.missed, true);
    end if;
    perform private.building_say(f.tenant_id, case when f.missed = 1 then 'Rent was not paid' else 'Last warning about rent' end,
      'You owe rent for ' || p.address || '. After ' || lim || ' missed months you lose the floor and the deposit covers the debt.', p.id, 'bad');
    perform private.building_say(f.landlord_id, 'A tenant did not pay', 'Rent for ' || p.address || ' is owed. Missed months: ' || f.missed || ' of ' || lim || '.', p.id, 'bad');
  end if;
  return private.rent_line(k, owed, paid, f.missed, false);
end $$;

create or replace function private.rent_centre_one(uid uuid, p_place text, p_unit int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u private.city_centre_units; c private.city_centres; owner uuid; owed bigint; paid bigint := 0; fee bigint; lim int := private.city_num('missedPeriodsLimit')::int;
  k text := 'centre:' || p_place || ':' || p_unit;
begin
  select * into u from private.city_centre_units where place_id = p_place and unit = p_unit and tenant_id = uid for update;
  if not found then return null; end if;
  select owner_id into owner from public.city_holds where place_id = u.place_id;
  select * into c from private.city_centres where place_id = u.place_id;
  if not exists (select 1 from public.companies_public f where f.owner_id = u.tenant_id and f.company_key = u.company_key) then
    perform private.centre_end(u, owner, 'The company is closed');
    return private.rent_line(k, 0, 0, u.missed, true);
  end if;
  if private.rent_covered(uid, u.since) then
    update private.city_centre_units set paid_at = now() where place_id = u.place_id and unit = u.unit;
    return private.rent_line(k, 0, 0, u.missed, false);
  end if;
  owed := u.arrears + u.monthly_rent;
  if private.city_can_pay(u.tenant_id, owed) then
    fee := ceil(private.pm_fee(owed))::bigint;
    perform private.city_note(u.tenant_id, -owed, 'centre_rent', 'Rent paid', 'Rent at ' || c.name || '.', u.place_id, jsonb_build_object('tone', 'n', 'companyKey', u.company_key));
    perform private.city_note(owner, owed - fee, 'centre_rent', 'Rent received', 'Rent from ' || c.name || '.', u.place_id, jsonb_build_object('tone', 'good', 'fee', fee));
    paid := owed; u.missed := 0;
    update private.city_centre_units set arrears = 0, missed = 0, paid_at = now() where place_id = u.place_id and unit = u.unit;
  else
    u.arrears := owed; u.missed := u.missed + 1;
    update private.city_centre_units set arrears = u.arrears, missed = u.missed where place_id = u.place_id and unit = u.unit;
    if u.missed >= lim then
      perform private.centre_end(u, owner, 'Rent was not paid');
      return private.rent_line(k, owed, 0, u.missed, true);
    end if;
  end if;
  return private.rent_line(k, owed, paid, u.missed, false);
end $$;

create or replace function private.rent_lease_one(uid uuid, p_lease uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare l public.player_market_leases; home boolean; avail numeric; owed numeric; pay numeric; k text := 'lease:' || p_lease;
begin
  select * into l from public.player_market_leases where id = p_lease and tenant_id = uid and status = 'active' for update;
  if not found then return null; end if;
  home := exists (select 1 from public.player_market_listings m where m.id = l.listing_id and m.design is not null);
  if home and l.periods_settled >= l.term_months then
    l := private.pm_end_lease(l, 'noticeElapsed', 'term');
    return private.rent_line(k, 0, 0, l.missed_payments, true);
  end if;
  if private.rent_covered(uid, l.started_at) then
    update public.player_market_leases set paid_at = now() where id = l.id;
    return private.rent_line(k, 0, 0, l.missed_payments, false);
  end if;
  owed := round(l.arrears + l.monthly_rent, 2);
  avail := private.pm_rent_cash(uid, l.currency);
  pay := case when avail is null then owed else least(owed, avail) end;
  if pay > 0 then update public.player_market_leases set paid_at = now() where id = l.id; end if;
  l := private.pm_settle_period(l, l.periods_settled + 1, pay);
  return private.rent_line(k, owed, pay, l.missed_payments, l.status <> 'active');
end $$;

create or replace function private.rent_space_one(uid uuid, p_space uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare w public.warehouse_spaces; t public.warehouse_tenants; charged bigint; k text := 'space:' || p_space;
begin
  select * into t from public.warehouse_tenants where space_id = p_space and tenant_id = uid for update;
  if not found then return null; end if;
  select * into w from public.warehouse_spaces where id = p_space and status = 'open';
  if not found then return null; end if;
  if private.rent_covered(uid, t.since) then
    update public.warehouse_tenants set paid_at = now() where space_id = p_space and tenant_id = uid;
    return private.rent_line(k, 0, 0, 0, false);
  end if;
  charged := least(w.price, coalesce(t.rent, w.price));
  if private.warehouse_space_charge(w, uid) then
    update public.warehouse_tenants set paid_at = now() where space_id = p_space and tenant_id = uid;
    return private.rent_line(k, charged, charged, 0, false);
  end if;
  delete from public.warehouse_tenants where space_id = p_space and tenant_id = uid;
  perform private.city_service_tell(uid, 'city_service_answer', 'Warehouse space ended', 'There was not enough money for the rent.', p_space::text || ':broke', 'bid');
  return private.rent_line(k, charged, 0, 1, true);
end $$;

create or replace function private.rent_charge(uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r record; out jsonb := '[]'::jsonb; line jsonb; bits text[];
begin
  for r in select x.key, x.kind from private.rent_lines(uid) x order by x.key loop
    bits := string_to_array(r.key, ':');
    line := case r.kind
      when 'city' then private.rent_city_one(uid, substr(r.key, 6))
      when 'tax' then private.rent_city_one(uid, substr(r.key, 6))
      when 'floor' then private.rent_floor_one(uid, bits[2], bits[3]::int, bits[4]::int)
      when 'centre' then private.rent_centre_one(uid, bits[2], bits[3]::int)
      when 'lease' then private.rent_lease_one(uid, bits[2]::uuid)
      when 'space' then private.rent_space_one(uid, bits[2]::uuid)
    end;
    if line is not null then out := out || line; end if;
  end loop;
  return out;
end $$;

create or replace function public.rent_due() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); last_month int; last_week int;
begin
  perform private.city_user_lock(uid);
  select m.month, m.week into last_month, last_week from private.rent_months m where m.owner_id = uid order by m.month desc limit 1;
  return jsonb_build_object('lastMonth', last_month, 'lastWeek', last_week,
    'lines', coalesce((select jsonb_agg(jsonb_build_object('key', x.key, 'kind', x.kind, 'label', x.label, 'amount', x.amount, 'companyKey', x.company_key, 'covered', x.covered) order by x.key)
      from private.rent_lines(uid) x where x.amount > 0), '[]'::jsonb));
end $$;

create or replace function public.rent_month(p_month int, p_week int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); seen private.rent_months; last private.rent_months; found_lines jsonb; known_week int;
begin
  if p_month is null or p_week is null or p_week < 0 or p_week > 100000 or p_month < 24000 or p_month > 50000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.city_user_lock(uid);
  select * into seen from private.rent_months where owner_id = uid and month = p_month;
  if found then return jsonb_build_object('accepted', false, 'reason', 'month_done', 'month', p_month, 'lines', seen.lines); end if;
  select * into last from private.rent_months where owner_id = uid order by month desc limit 1;
  if last.owner_id is not null then
    if p_month < last.month then return jsonb_build_object('accepted', false, 'reason', 'month_done', 'month', p_month, 'lines', '[]'::jsonb); end if;
    if p_week <= last.week or p_month - last.month > (p_week - last.week) / 3 + 1 then raise exception 'implausible_rent_month' using errcode = 'P0001'; end if;
  end if;
  select game_week into known_week from public.player_accounts where owner_id = uid;
  if known_week is not null and p_week > known_week + private.pm_num('week.max_jump') then raise exception 'implausible_rent_month' using errcode = 'P0001'; end if;
  if (select count(*) from private.rent_months where owner_id = uid and at > now() - interval '1 day') >= greatest(3, private.pm_num('week.per_day')::int / 4) then
    raise exception 'too_fast' using errcode = 'P0001';
  end if;
  found_lines := private.rent_charge(uid);
  insert into private.rent_months (owner_id, month, week, lines) values (uid, p_month, p_week, found_lines);
  return jsonb_build_object('accepted', true, 'month', p_month, 'lines', found_lines);
end $$;

create or replace function public.player_market_lease_notice(p_lease uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases; side text; other uuid; home boolean; months int := private.pm_num('lease.notice_months')::int;
begin
  select * into l from public.player_market_leases where id = p_lease and (landlord_id = uid or tenant_id = uid) for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'active' then raise exception 'lease_ended' using errcode = 'P0001'; end if;
  side := case when l.landlord_id = uid then 'landlord' else 'tenant' end;
  if side = 'landlord' and private.rent_idle(l.tenant_id, l.started_at, l.paid_at) then
    update public.player_market_leases set notice_given_by = side where id = l.id returning * into l;
    return private.pm_lease_json(private.pm_end_lease(l, 'evicted', 'unpaid'));
  end if;
  if l.notice_given_by is not null then raise exception 'notice_already_given' using errcode = 'P0001'; end if;
  other := case when side = 'landlord' then l.tenant_id else l.landlord_id end;
  home := exists (select 1 from public.player_market_listings m where m.id = l.listing_id and m.design is not null);
  if home and side = 'tenant' then
    update public.player_market_leases set notice_given_by = side, term_months = greatest(1, least(term_months, periods_settled + months)) where id = l.id returning * into l;
  else
    update public.player_market_leases set notice_given_by = side, ends_after_periods = greatest(periods_settled + months, term_months) where id = l.id returning * into l;
  end if;
  perform private.pm_note(other, 0, l.currency, 'pm_lease_notice', l.id::text || ':notice', 'Notice was given on a lease.',
    jsonb_build_object('leaseID', l.id, 'by', side, 'endsAfterPeriods', coalesce(l.ends_after_periods, l.term_months), 'title', 'Lease notice', 'tone', 'n'));
  return private.pm_lease_json(l);
end $$;

create or replace function private.pm_lease_json(l public.player_market_leases) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'listingID', l.listing_id, 'building', l.building, 'landlordID', l.landlord_id, 'tenantID', l.tenant_id,
    'currency', l.currency, 'monthlyRent', l.monthly_rent, 'termMonths', l.term_months, 'periodsSettled', l.periods_settled,
    'missedPayments', l.missed_payments, 'arrears', l.arrears, 'noticeGivenBy', l.notice_given_by, 'endsAfterPeriods', l.ends_after_periods,
    'status', l.status, 'endReason', l.end_reason, 'paidAt', extract(epoch from greatest(l.started_at, l.paid_at)));
$$;

create or replace function public.home_leases() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); out jsonb;
begin
  perform private.pm_settle_user(uid);
  select coalesce(jsonb_agg(x.j order by x.started_at, x.id), '[]'::jsonb) into out from (
    select r.id, r.started_at, jsonb_build_object('id', r.id, 'tenant', r.tenant_id = uid, 'buildingID', split_part(r.building_key, ':', 2)::bigint, 'design', m.design,
        'countryCode', r.country_code, 'city', m.home ->> 'city', 'district', m.home ->> 'district', 'title', m.home ->> 'title', 'monthlyRent', r.monthly_rent,
        'termMonths', r.term_months, 'periodsPaid', r.periods_settled, 'missed', r.missed_payments, 'arrears', r.arrears, 'active', r.status = 'active',
        'otherName', private.display_name(case when r.tenant_id = uid then r.landlord_id else r.tenant_id end),
        'noticeGiven', r.notice_given_by is not null, 'evictable', r.landlord_id = uid and r.status = 'active' and r.missed_payments >= private.pm_num('lease.evict_after_missed'),
        'arrived', coalesce((select sum((s.amount)) from public.settlements s where s.recipient_id = r.landlord_id and s.kind = 'pm_rent' and s.meta ->> 'leaseID' = r.id::text), 0),
        'arrivedAt', (select extract(epoch from max(s.created_at)) from public.settlements s where s.recipient_id = r.landlord_id and s.kind = 'pm_rent' and s.meta ->> 'leaseID' = r.id::text),
        'unpaid', r.landlord_id = uid and r.status = 'active' and private.rent_idle(r.tenant_id, r.started_at, r.paid_at)) as j
      from public.player_market_leases r join public.player_market_listings m on m.id = r.listing_id and m.design is not null
     where r.landlord_id = uid or r.tenant_id = uid
     order by r.started_at desc limit 100) x;
  return out;
end $$;

create or replace function public.building_end(p_place text, p_level integer, p_part integer) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; f private.building_floors;
begin
  perform private.city_user_lock(uid);
  p := private.city_lock_place(p_place);
  perform private.building_tick(uid);
  select * into f from private.building_floors where place_id = p.id and level = p_level and part = p_part for update;
  if not found or f.tenant_id is null or (f.tenant_id <> uid and f.landlord_id <> uid) then raise exception 'not_held' using errcode = 'P0001'; end if;
  if f.tenant_id = uid then
    perform private.building_vacate(f, 'The tenant moved out');
  elsif private.rent_idle(f.tenant_id, f.since, f.paid_at) then
    perform private.building_vacate(f, 'No rent for ' || private.city_num('rentIdleDays')::int || ' days');
  elsif f.notice_at is null then
    update private.building_floors set notice_at = now() + private.city_period() * private.city_num('noticePeriods')::int where place_id = p.id and level = p_level and part = p_part;
    perform private.building_say(f.tenant_id, 'Notice on your floor', 'You must leave ' || p.address || ' in ' || private.pm_num('lease.period_days')::int * private.city_num('noticePeriods')::int || ' days.', p.id, 'bad');
  end if;
  return private.building_json(uid, p);
end $$;

create or replace function public.centre_remove(p_place text, p_unit int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); u private.city_centre_units;
begin
  perform private.together_lock(p_place);
  if not exists (select 1 from public.city_holds where place_id = p_place and owner_id = uid) then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into u from private.city_centre_units where place_id = p_place and unit = p_unit for update;
  if not found then return private.centre_json(uid, p_place); end if;
  if not private.rent_idle(u.tenant_id, u.since, u.paid_at) then raise exception 'eviction_not_allowed' using errcode = 'P0001'; end if;
  perform private.centre_end(u, uid, 'No rent for ' || private.city_num('rentIdleDays')::int || ' days');
  return private.centre_json(uid, p_place);
end $$;

create or replace function public.warehouse_space_remove_idle(p_space uuid) returns int language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t record; n int := 0;
begin
  if not exists (select 1 from public.warehouse_spaces where id = p_space and owner_id = uid and status = 'open') then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  for t in delete from public.warehouse_tenants x where x.space_id = p_space and private.rent_idle(x.tenant_id, x.since, x.paid_at) returning tenant_id loop
    perform private.city_service_tell(t.tenant_id, 'city_service_answer', 'Warehouse space ended', 'No rent arrived for a long time.', p_space::text || ':' || t.tenant_id::text || ':idle', 'bid');
    n := n + 1;
  end loop;
  if n = 0 then raise exception 'eviction_not_allowed' using errcode = 'P0001'; end if;
  return n;
end $$;

create or replace function private.warehouse_space_json(w public.warehouse_spaces, viewer uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', w.id, 'placeID', p.id, 'address', p.address, 'countryCode', p.country_code, 'cityID', p.city_id, 'price', w.price,
    'ownerName', private.display_name(w.owner_id), 'mine', w.owner_id = viewer,
    'taken', (select count(*) from public.warehouse_tenants t where t.space_id = w.id), 'slots', private.city_num('spaceSlots'),
    'rented', exists (select 1 from public.warehouse_tenants t where t.space_id = w.id and t.tenant_id = viewer),
    'tenants', case when w.owner_id = viewer then coalesce((select jsonb_agg(private.display_name(t.tenant_id) order by t.since)
      from public.warehouse_tenants t where t.space_id = w.id), '[]'::jsonb) else '[]'::jsonb end,
    'unpaid', case when w.owner_id = viewer then (select count(*) from public.warehouse_tenants t where t.space_id = w.id and private.rent_idle(t.tenant_id, t.since, t.paid_at)) else 0 end,
    'arrivedAt', case when w.owner_id = viewer then (select extract(epoch from max(s.created_at)) from public.settlements s where s.recipient_id = w.owner_id and s.kind = 'city_space_rent') end)
  from public.city_places p where p.id = w.place_id;
$$;

create or replace function private.centre_json(uid uuid, p_place text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('placeID', c.place_id, 'name', c.name, 'owner', private.display_name(h.owner_id), 'mine', h.owner_id = uid,
    'anchored', exists (select 1 from private.city_centre_units u where u.place_id = c.place_id and u.unit = 0),
    'units', (select jsonb_agg(jsonb_build_object('unit', n, 'anchor', n = 0, 'm2', case when n = 0 then c.anchor_m2 else c.unit_m2 end,
          'rent', coalesce(u.monthly_rent, (select r.rent from private.city_centre_rents r where r.place_id = c.place_id and r.unit = n), case when n = 0 then c.anchor_rent else c.unit_rent end),
          'suggested', (select private.together_rent(p, case when n = 0 then c.anchor_m2 else c.unit_m2 end, 'shop') from public.city_places p where p.id = c.place_id), 'company', f.name, 'trade', private.city_trade_id(f.trade),
          'mine', coalesce(u.tenant_id = uid, false),
          'paidAt', case when h.owner_id = uid and u.tenant_id is not null then extract(epoch from greatest(u.since, u.paid_at)) end,
          'unpaid', h.owner_id = uid and u.tenant_id is not null and private.rent_idle(u.tenant_id, u.since, u.paid_at)) order by n)
        from generate_series(0, c.units - 1) n
        left join private.city_centre_units u on u.place_id = c.place_id and u.unit = n
        left join public.companies_public f on f.owner_id = u.tenant_id and f.company_key = u.company_key))
    from private.city_centres c join public.city_holds h on h.place_id = c.place_id where c.place_id = p_place;
$$;

create or replace function private.building_json(uid uuid, p public.city_places) returns jsonb language plpgsql security definer set search_path = '' as $$
declare l private.building_layouts; q public.city_places; mine boolean; top int; lv int; pt int; parts int; units jsonb := '[]'::jsonb; f private.building_floors; w private.building_works; cap int;
begin
  select * into l from private.building_layouts where place_id = p.id;
  mine := exists (select 1 from public.city_holds h where h.place_id = p.id and h.owner_id = uid and h.tenure = 'own');
  top := p.floors;
  if l.joined is not null then select * into q from public.city_places where id = l.joined; top := greatest(top, q.floors); end if;
  for lv in 0 .. top - 1 loop
    parts := case when l.place_id is not null and lv = any (l.divided) then 2 else 1 end;
    for pt in 0 .. parts - 1 loop
      select * into f from private.building_floors x where x.place_id = p.id and x.level = lv and x.part = pt;
      units := units || jsonb_build_object('level', lv, 'part', pt, 'm2', private.building_area(p, lv, pt), 'fair', private.building_fair(p, lv, pt),
        'askRent', f.ask_rent, 'rent', case when f.tenant_id is not null and (mine or f.tenant_id = uid) then f.rent end,
        'tenant', case when f.tenant_id is not null then private.display_name(f.tenant_id) end, 'mine', coalesce(f.tenant_id = uid, false),
        'arrears', case when f.tenant_id is not null and (mine or f.tenant_id = uid) then f.arrears end,
        'missed', case when f.tenant_id is not null and (mine or f.tenant_id = uid) then f.missed end,
        'noticeAt', extract(epoch from f.notice_at),
        'paidAt', case when mine and f.tenant_id is not null then extract(epoch from greatest(f.since, f.paid_at)) end,
        'unpaid', coalesce(mine and f.tenant_id is not null and private.rent_idle(f.tenant_id, f.since, f.paid_at), false));
    end loop;
  end loop;
  select * into w from private.building_works where place_id = p.id;
  cap := private.building_cap(p, null);
  return jsonb_build_object('placeID', p.id, 'address', p.address, 'owned', mine, 'floors', p.floors, 'floorM2', p.floor_m2, 'style', p.style,
    'joined', l.joined, 'joinedAddress', q.address, 'divided', coalesce(to_jsonb(l.divided), '[]'::jsonb), 'units', units,
    'cap', greatest(cap, p.floors),
    'rebuild', case when mine and l.joined is null then (select coalesce(jsonb_agg(jsonb_build_object('floors', n, 'cost', private.building_cost(p, n)) order by n), '[]'::jsonb) from generate_series(p.floors + 1, cap) n) else '[]'::jsonb end,
    'works', case when w.place_id is not null and mine then jsonb_build_object('floors', w.floors, 'cost', w.cost, 'readyAt', extract(epoch from w.ready_at)) end,
    'divideFee', p.base_price * private.city_num('divideFeePercent')::bigint / 100,
    'missedLimit', private.city_num('missedPeriodsLimit'), 'depositMonths', private.city_num('depositMonths'), 'periodDays', private.pm_num('lease.period_days'),
    'rentLowPercent', private.city_num('floorRentLowPercent'), 'rentHighPercent', private.city_num('floorRentHighPercent'),
    'neighbours', case when mine and l.joined is null then (select coalesce(jsonb_agg(jsonb_build_object('placeID', o.id, 'address', o.address,
          'fee', (p.base_price + o.base_price) * private.city_num('joinFeePercent')::bigint / 100) order by o.lot), '[]'::jsonb)
        from public.city_places o join public.city_holds h on h.place_id = o.id and h.owner_id = uid and h.tenure = 'own'
       where o.country_code = p.country_code and o.city_id = p.city_id and o.area = p.area and o.block = p.block and abs(o.lot - p.lot) = 1 and o.floor_m2 > 0
         and not exists (select 1 from private.building_layouts j where j.joined = o.id or (j.place_id = o.id and j.joined is not null))) else '[]'::jsonb end);
end $$;

revoke all on function private.rent_by_clock(uuid), private.rent_idle(uuid, timestamptz, timestamptz), private.rent_covered(uuid, timestamptz),
  private.city_empty_taxed(public.city_holds, public.city_places), private.city_tax_due(public.city_holds, public.city_places), private.city_next_tax_rise(public.city_holds, public.city_places),
  private.city_returns_at(public.city_holds), private.city_empty_warn(uuid), private.rent_lines(uuid), private.rent_line(text, numeric, numeric, int, boolean),
  private.rent_city_one(uuid, text), private.rent_floor_one(uuid, text, int, int), private.rent_centre_one(uuid, text, int), private.rent_lease_one(uuid, uuid),
  private.rent_space_one(uuid, uuid), private.rent_charge(uuid) from public, anon, authenticated;
revoke all on function public.rent_due(), public.rent_month(int, int), public.centre_remove(text, int), public.warehouse_space_remove_idle(uuid) from public, anon;
grant execute on function public.rent_due(), public.rent_month(int, int), public.centre_remove(text, int), public.warehouse_space_remove_idle(uuid) to authenticated;

do $$
declare
  def text := pg_get_functiondef((select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'private' and p.proname = 'cp_run'));
  marker text := $a$  perform private.cp_maintain_listings(c);$a$;
begin
  if position(marker in def) = 0 then raise exception 'cp_run has changed: the listing upkeep call was not found'; end if;
  execute replace(def, marker, E'  for lease in select * from public.player_market_leases where landlord_id = c.user_id and status = ''active'' and private.rent_idle(tenant_id, started_at, paid_at) order by id loop\n    perform public.player_market_lease_notice(lease.id);\n  end loop;\n' || marker);
end $$;
