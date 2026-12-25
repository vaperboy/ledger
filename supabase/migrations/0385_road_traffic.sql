insert into public.city_rules (key, value) values
  ('roadSlowPercent', 100), ('roadJamPercent', 130), ('roadFootfallPerCar', 40), ('roadCarsMax', 20), ('roadTollPerTrip', 35),
  ('roadTollDays', 28), ('roadTaxSharePercent', 30), ('roadVehicleTaxMax', 50000)
on conflict (key) do nothing;

create table public.road_trips (category text primary key, vans int not null check (vans >= 0), drive_in boolean not null default false);
insert into public.road_trips (category, vans, drive_in) values
  ('office', 1, false), ('shop', 4, true), ('food', 6, true), ('warehouse', 12, false), ('workshop', 6, true), ('factory', 14, false), ('farm', 6, false),
  ('fishfarm', 8, false), ('forestry', 6, false), ('market', 10, true), ('petrol', 8, true), ('power', 2, false), ('carlot', 4, true), ('casino', 4, true),
  ('clinic', 3, true), ('craft', 3, true), ('gym', 2, true), ('hotel', 6, true), ('leisure', 3, true), ('nightclub', 5, false), ('nature', 2, false);

create table public.road_rooms (area smallint primary key check (area between 0 and 5), room int not null check (room > 0));
insert into public.road_rooms (area, room) values (0, 160), (1, 130), (2, 140), (3, 180), (4, 140), (5, 100);

create table private.road_night (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  primary key (owner_id, company_key)
);
create table private.road_ledger (
  id bigint generated always as identity primary key,
  country_code text not null,
  city_id text not null,
  amount bigint not null,
  kind text not null check (kind in ('land_tax', 'vehicle_tax', 'toll', 'court_fee', 'works', 'purchase', 'returned')),
  ref text not null default '',
  at timestamptz not null default now()
);
create index road_ledger_city on private.road_ledger (country_code, city_id, at desc);
create table private.road_paid (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  country_code text not null,
  city_id text not null,
  what text not null check (what in ('toll', 'vehicle')),
  paid_until timestamptz not null,
  primary key (owner_id, country_code, city_id, what)
);
create table private.road_bonus (
  country_code text not null,
  city_id text not null,
  street text not null,
  room int not null check (room > 0),
  project_id uuid not null unique
);
create table private.road_jams (
  country_code text not null,
  city_id text not null,
  street text not null,
  level smallint not null check (level in (1, 2)),
  since timestamptz not null default now(),
  primary key (country_code, city_id, street)
);

alter table public.road_trips enable row level security;
alter table public.road_rooms enable row level security;
alter table private.road_night enable row level security;
alter table private.road_ledger enable row level security;
alter table private.road_paid enable row level security;
alter table private.road_bonus enable row level security;
alter table private.road_jams enable row level security;
revoke all on public.road_trips, public.road_rooms from public, anon, authenticated;
grant select on public.road_trips, public.road_rooms to authenticated;
create policy road_trips_read on public.road_trips for select to authenticated using (true);
create policy road_rooms_read on public.road_rooms for select to authenticated using (true);

create function private.road_street(p_area int, p_address text) returns text language sql immutable set search_path = '' as $$
  select p_area::text || ':' || coalesce(nullif((select string_agg(w, ' ' order by i) from unnest(string_to_array(p_address, ' ')) with ordinality as t(w, i)
    where w <> '' and w !~ '[0-9]'), ''), p_address);
$$;

create function private.road_companies(cc text, p_city text)
returns table (street text, area int, owner_id uuid, company_key text, name text, trade text, place_id text, vans int, cars int, night boolean)
language sql stable security definer set search_path = '' as $$
  select private.road_street(p.area, p.address), p.area::int, h.owner_id, h.company_key, c.name, c.trade, p.id,
      coalesce(r.vans, 2),
      case when coalesce(r.drive_in, false) then least(p.footfall / greatest(1, private.city_num('roadFootfallPerCar')::int), private.city_num('roadCarsMax')::int) else 0 end,
      exists (select 1 from private.road_night n where n.owner_id = h.owner_id and n.company_key = h.company_key)
    from public.city_holds h
    join public.city_places p on p.id = h.place_id
    join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
    left join public.city_trades t on t.trade = private.city_trade_id(c.trade)
    left join public.road_trips r on r.category = t.category
   where p.country_code = cc and p.city_id = p_city and h.company_key is not null;
$$;

create function private.road_streets(cc text, p_city text) returns table (street text, area int, trips int, room int, level int)
language sql stable security definer set search_path = '' as $$
  with load as (
    select c.street, c.area, sum(case when c.night then 0 else c.vans end + c.cars)::int as trips from private.road_companies(cc, p_city) c group by c.street, c.area
  ), sized as (
    select l.street, l.area, l.trips, (r.room + coalesce((select sum(b.room) from private.road_bonus b where b.country_code = cc and b.city_id = p_city and b.street = l.street), 0))::int as room
      from load l join public.road_rooms r on r.area = l.area
  )
  select s.street, s.area, s.trips, s.room,
      case when s.trips * 100 > s.room * private.city_num('roadJamPercent') then 2 when s.trips * 100 > s.room * private.city_num('roadSlowPercent') then 1 else 0 end
    from sized s;
$$;

create function private.road_balance(cc text, p_city text) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount), 0)::bigint from private.road_ledger where country_code = cc and city_id = p_city;
$$;

create function private.road_book(cc text, p_city text, p_amount bigint, p_kind text, p_ref text default '') returns void language sql security definer set search_path = '' as $$
  insert into private.road_ledger (country_code, city_id, amount, kind, ref) select cc, p_city, p_amount, p_kind, coalesce(p_ref, '') where p_amount <> 0;
$$;

create function private.road_tax_share() returns trigger language plpgsql security definer set search_path = '' as $$
declare p public.city_places;
begin
  select * into p from public.city_places where id = new.ref;
  if found then perform private.road_book(p.country_code, p.city_id, floor(-new.amount * private.city_num('roadTaxSharePercent') / 100)::bigint, 'land_tax', p.id); end if;
  return new;
end $$;
create trigger road_tax_share after insert on public.settlements for each row when (new.kind = 'city_tax' and new.amount < 0) execute function private.road_tax_share();

create function private.road_tell(uid uuid, p_title text, p_body text, p_key text, p_meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if uid is null or private.is_computer(uid) then return; end if;
  perform private.city_note(uid, 0, 'city_road', p_title, p_body, p_key, p_meta || jsonb_build_object('tone', coalesce(p_meta ->> 'tone', 'n')));
  perform private.push_to(uid, 'property', p_title, p_body, 'road:' || p_key, 'map');
end $$;

create function private.road_jam_tick(cc text, p_city text) returns void language plpgsql security definer set search_path = '' as $$
declare s record; c record; was int;
begin
  perform pg_advisory_xact_lock(hashtextextended('road:' || cc || ':' || p_city, 0));
  for s in select * from private.road_streets(cc, p_city) where level > 0 loop
    select level into was from private.road_jams j where j.country_code = cc and j.city_id = p_city and j.street = s.street;
    insert into private.road_jams (country_code, city_id, street, level) values (cc, p_city, s.street, s.level)
      on conflict (country_code, city_id, street) do update set level = excluded.level;
    if s.level = 2 and was is distinct from 2 then
      for c in select x.owner_id, string_agg(x.name, ', ' order by x.name) as names from private.road_companies(cc, p_city) x where x.street = s.street group by x.owner_id loop
        perform private.road_tell(c.owner_id, 'Jam on ' || substr(s.street, position(':' in s.street) + 1),
          s.trips || ' trips a day, room for ' || s.room || '. Deliveries are slower for ' || c.names || '. Open the Map to see why and what you can do.',
          'jam:' || cc || '.' || p_city || ':' || s.street, jsonb_build_object('street', s.street, 'tone', 'bad'));
      end loop;
    end if;
  end loop;
  delete from private.road_jams j where j.country_code = cc and j.city_id = p_city
     and not exists (select 1 from private.road_streets(cc, p_city) z where z.street = j.street and z.level > 0);
end $$;

create function private.road_tolls(cc text, p_city text) returns void language plpgsql security definer set search_path = '' as $$
declare r record; due timestamptz; amount bigint; every interval := make_interval(days => greatest(1, private.pm_num('lease.period_days')::int));
begin
  for r in select x.owner_id, sum(x.vans)::bigint as vans from private.road_companies(cc, p_city) x
            where x.area = 0 and not private.is_computer(x.owner_id) group by x.owner_id order by x.owner_id loop
    insert into private.road_paid (owner_id, country_code, city_id, what, paid_until) values (r.owner_id, cc, p_city, 'toll', now() + every) on conflict do nothing;
    select paid_until into due from private.road_paid where owner_id = r.owner_id and country_code = cc and city_id = p_city and what = 'toll' for update;
    continue when due > now();
    update private.road_paid set paid_until = now() + every where owner_id = r.owner_id and country_code = cc and city_id = p_city and what = 'toll';
    amount := r.vans * private.city_num('roadTollDays')::bigint * private.city_num('roadTollPerTrip')::bigint;
    continue when amount <= 0 or not private.city_can_pay(r.owner_id, amount);
    perform private.city_note(r.owner_id, -amount, 'city_toll', 'Road tolls paid', 'Tolls for your vans in the Centre.', p_city, jsonb_build_object('tone', 'n'));
    perform private.road_book(cc, p_city, amount, 'toll', r.owner_id::text);
  end loop;
end $$;

create function public.road_vehicle_tax(p_country text, p_city text, p_amount bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int; every interval := make_interval(days => greatest(1, private.pm_num('lease.period_days')::int));
  taken bigint := least(greatest(coalesce(p_amount, 0), 0), private.city_num('roadVehicleTaxMax')::bigint);
begin
  perform private.city_require_open(p_country, p_city);
  if taken = 0 or not exists (select 1 from private.road_companies(p_country, p_city) x where x.owner_id = uid) then return jsonb_build_object('counted', 0); end if;
  insert into private.road_paid (owner_id, country_code, city_id, what, paid_until) values (uid, p_country, p_city, 'vehicle', now() + every)
    on conflict (owner_id, country_code, city_id, what) do update set paid_until = excluded.paid_until where private.road_paid.paid_until <= now();
  get diagnostics n = row_count;
  if n = 0 then return jsonb_build_object('counted', 0); end if;
  perform private.road_book(p_country, p_city, taken, 'vehicle_tax', uid::text);
  return jsonb_build_object('counted', taken);
end $$;

create function public.road_night_set(p_company_key text, p_on boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.companies_public c where c.owner_id = uid and c.company_key = p_company_key) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if coalesce(p_on, false) then
    insert into private.road_night (owner_id, company_key) values (uid, p_company_key) on conflict do nothing;
  else
    delete from private.road_night where owner_id = uid and company_key = p_company_key;
  end if;
  return jsonb_build_object('companyKey', p_company_key, 'night', coalesce(p_on, false));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('road_vehicle_tax', 10, 200, false, false), ('road_night_set', 20, 300, false, false)
on conflict (rpc) do nothing;

revoke all on function private.road_street(int, text), private.road_companies(text, text), private.road_streets(text, text), private.road_balance(text, text),
  private.road_book(text, text, bigint, text, text), private.road_tax_share(), private.road_tell(uuid, text, text, text, jsonb), private.road_jam_tick(text, text),
  private.road_tolls(text, text) from public, anon, authenticated;
revoke execute on function public.road_vehicle_tax(text, text, bigint), public.road_night_set(text, boolean) from public, anon;
grant execute on function public.road_vehicle_tax(text, text, bigint), public.road_night_set(text, boolean) to authenticated;
