create table public.city_rules (key text primary key, value numeric not null);
create table public.city_lists (key text primary key, numbers int[] not null);
create table public.city_rates (use text primary key, price bigint not null check (price >= 0), rent bigint not null check (rent >= 0));
create table public.city_area_kinds (
  area smallint primary key check (area between 0 and 5),
  name text not null unique,
  district text not null,
  price_percent int not null check (price_percent > 0),
  footfall int not null check (footfall > 0),
  floors_min int not null check (floors_min > 0),
  floors_max int not null check (floors_max >= floors_min),
  step int not null check (step > 0),
  land_mille int not null default 1000 check (land_mille > 0),
  hours int[] not null check (array_length(hours, 1) = 24)
);
create table public.city_mix (
  area smallint not null references public.city_area_kinds (area),
  idx int not null check (idx >= 0),
  kind text not null check (kind in ('emptyPlot', 'shopBuilding', 'office', 'warehouse', 'farm', 'forest', 'house')),
  use text not null,
  m2 int not null check (m2 > 0),
  min_land_m2 int not null default 0 check (min_land_m2 >= 0),
  uses text[] not null,
  land boolean not null,
  role text not null default 'plot' check (role in ('home', 'public', 'firm', 'ready', 'plot')),
  civic text,
  primary key (area, idx)
);
create table public.city_trades (trade text primary key, use text not null, name text not null, m2 int not null check (m2 > 0),
  category text not null default 'office', min_size numeric not null default 1, max_size numeric not null default 1);
create table public.city_styles (country_code text not null, style_id text not null, name text not null, floors_max int check (floors_max > 0), modern boolean not null default false, primary key (country_code, style_id));
create table public.city_zones (area smallint primary key check (area between 0 and 5), name text not null, inland_name text not null,
  max_side int not null default 0, max_floors int not null default 0, flats_from int not null default 1, near int[] not null);
create table public.city_categories (category text primary key, label text not null, noisy boolean not null default false);
create table public.city_zone_rules (area smallint not null check (area between 0 and 5), category text not null references public.city_categories (category),
  max_m2 int not null default 0, primary key (area, category));
create table public.city_building_categories (kind text primary key, category text not null references public.city_categories (category));
create index city_zone_rules_category on public.city_zone_rules (category);
create index city_building_categories_category on public.city_building_categories (category);
create table public.city_extra_rules (idx int primary key, id text not null unique, rule text not null, area smallint not null, categories text[] not null, max_floors int not null default 0);
create table public.city_inland (country_code text not null, city_id text not null, primary key (country_code, city_id));
create table public.city_floor_caps (country_code text not null, area smallint not null check (area between 0 and 5), floors int not null check (floors > 0), primary key (country_code, area));
create table public.city_streets (country_code text not null, idx int not null check (idx >= 0), template text not null, primary key (country_code, idx));
create table public.city_cities (
  country_code text not null references public.player_market_countries (code),
  city_id text not null check (city_id ~ '^[a-z0-9_-]{1,24}$'),
  population int not null check (population >= 0),
  capital boolean not null default false,
  rent_mille int not null check (rent_mille > 0),
  name text not null,
  primary key (country_code, city_id)
);
create table public.city_opened (
  country_code text not null,
  city_id text not null,
  opened_at timestamptz not null default now(),
  primary key (country_code, city_id),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create table public.city_area_settings (
  country_code text not null,
  city_id text not null,
  area smallint not null references public.city_area_kinds (area),
  tax_percent int not null default 100 check (tax_percent between 0 and 500),
  primary key (country_code, city_id, area),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create index city_area_settings_area on public.city_area_settings (area);
create table public.city_cells (area smallint not null, block int not null, x int not null, y int not null, primary key (area, block), unique (x, y));
create table public.city_areas (
  country_code text not null,
  city_id text not null,
  area smallint not null references public.city_area_kinds (area),
  blocks int not null check (blocks > 0),
  primary key (country_code, city_id, area),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create index city_areas_area on public.city_areas (area);
create table public.city_places (
  id text primary key,
  country_code text not null,
  city_id text not null,
  area smallint not null,
  block int not null check (block >= 0),
  lot int not null check (lot >= 0),
  x int not null,
  y int not null,
  address text not null,
  land_m2 bigint not null check (land_m2 > 0),
  floor_m2 bigint not null check (floor_m2 >= 0),
  floors int not null check (floors >= 0),
  kind text not null,
  uses text[] not null,
  footfall int not null,
  base_price bigint not null check (base_price > 0),
  base_rent bigint not null check (base_rent > 0),
  starter boolean not null,
  style text not null,
  role text not null default 'plot' check (role in ('home', 'public', 'firm', 'ready', 'plot')),
  civic text,
  first_taken_at timestamptz,
  unique (country_code, city_id, area, block, lot)
);
create table public.city_holds (
  place_id text primary key references public.city_places (id),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  tenure text not null check (tenure in ('lease', 'own')),
  source text not null check (source in ('city', 'player', 'saved')),
  company_key text check (char_length(company_key) between 1 and 64),
  asset_kind text check (asset_kind in ('plot', 'building')),
  item_id bigint check (item_id between 0 and 999999999999),
  paid bigint not null default 0 check (paid >= 0),
  monthly_rent bigint not null default 0 check (monthly_rent >= 0),
  deposit bigint not null default 0 check (deposit >= 0),
  ask_price bigint check (ask_price > 0),
  arrears bigint not null default 0 check (arrears >= 0),
  missed int not null default 0 check (missed >= 0),
  billed_until timestamptz,
  empty_since timestamptz,
  style_id text,
  company_since timestamptz,
  since timestamptz not null default now(),
  check ((asset_kind is null) = (item_id is null)),
  check (tenure = 'own' or ask_price is null),
  check (source <> 'saved' or ask_price is null)
);
create index city_holds_owner on public.city_holds (owner_id);
create unique index city_holds_asset on public.city_holds (owner_id, asset_kind, item_id) where item_id is not null;
create index city_holds_due on public.city_holds (billed_until) where source <> 'saved';
create table private.city_fake (place_id text primary key references public.city_holds (place_id) on delete cascade, company_key text not null);
create table private.city_known_companies (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null,
  trade text not null,
  city text not null,
  country text not null,
  primary key (owner_id, company_key)
);
create function private.city_snapshot_companies() returns void language sql security definer set search_path = '' as $$
  insert into private.city_known_companies (owner_id, company_key, trade, city, country)
    select c.owner_id, c.company_key, c.trade, c.city, c.country from public.companies_public c
     where not exists (select 1 from private.computer_players x where x.user_id = c.owner_id)
    on conflict (owner_id, company_key) do nothing;
$$;
revoke all on function private.city_snapshot_companies() from public, anon, authenticated;
select private.city_snapshot_companies();
create table public.city_growth (
  country_code text not null,
  city_id text not null,
  month date not null,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null,
  added int not null default 0,
  primary key (country_code, city_id, month, owner_id, company_key)
);
create index city_growth_owner on public.city_growth (owner_id);
create table public.city_requests (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  key uuid not null,
  action text not null,
  args jsonb not null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (owner_id, key)
);
create table public.city_registrations (
  owner_id uuid primary key references public.profiles (id) on delete cascade,
  result jsonb not null,
  created_at timestamptz not null default now()
);

alter table public.city_rules enable row level security;
alter table public.city_lists enable row level security;
alter table public.city_rates enable row level security;
alter table public.city_area_kinds enable row level security;
alter table public.city_mix enable row level security;
alter table public.city_trades enable row level security;
alter table public.city_streets enable row level security;
alter table public.city_cities enable row level security;
alter table public.city_cells enable row level security;
alter table public.city_opened enable row level security;
alter table public.city_area_settings enable row level security;
alter table public.city_areas enable row level security;
alter table public.city_places enable row level security;
alter table public.city_holds enable row level security;
alter table public.city_requests enable row level security;
alter table public.city_styles enable row level security;
alter table public.city_floor_caps enable row level security;
alter table public.city_growth enable row level security;
alter table public.city_zones enable row level security;
alter table public.city_categories enable row level security;
alter table public.city_zone_rules enable row level security;
alter table public.city_building_categories enable row level security;
alter table public.city_extra_rules enable row level security;
alter table public.city_inland enable row level security;
alter table private.city_fake enable row level security;
alter table private.city_known_companies enable row level security;
alter table public.city_registrations enable row level security;

revoke all on public.city_rules, public.city_lists, public.city_rates, public.city_area_kinds, public.city_mix, public.city_trades, public.city_streets,
  public.city_cities, public.city_cells, public.city_opened, public.city_area_settings, public.city_areas, public.city_places, public.city_holds, public.city_requests, public.city_registrations, public.city_styles, public.city_growth, public.city_floor_caps from anon, authenticated;
revoke all on public.city_zones, public.city_categories, public.city_zone_rules, public.city_building_categories, public.city_extra_rules, public.city_inland from anon, authenticated;
grant select on public.city_zones, public.city_categories, public.city_zone_rules, public.city_building_categories, public.city_extra_rules, public.city_inland to authenticated;
create policy city_zones_read on public.city_zones for select to authenticated using (true);
create policy city_categories_read on public.city_categories for select to authenticated using (true);
create policy city_zone_rules_read on public.city_zone_rules for select to authenticated using (true);
create policy city_building_categories_read on public.city_building_categories for select to authenticated using (true);
create policy city_extra_rules_read on public.city_extra_rules for select to authenticated using (true);
create policy city_inland_read on public.city_inland for select to authenticated using (true);
revoke all on private.city_fake, private.city_known_companies from public, anon, authenticated;
grant select on public.city_rules, public.city_lists, public.city_rates, public.city_area_kinds, public.city_mix, public.city_trades, public.city_streets,
  public.city_cities, public.city_cells, public.city_opened, public.city_area_settings, public.city_areas, public.city_places, public.city_holds, public.city_registrations, public.city_styles, public.city_floor_caps to authenticated;

create policy city_rules_read on public.city_rules for select to authenticated using (true);
create policy city_lists_read on public.city_lists for select to authenticated using (true);
create policy city_rates_read on public.city_rates for select to authenticated using (true);
create policy city_area_kinds_read on public.city_area_kinds for select to authenticated using (true);
create policy city_mix_read on public.city_mix for select to authenticated using (true);
create policy city_trades_read on public.city_trades for select to authenticated using (true);
create policy city_streets_read on public.city_streets for select to authenticated using (true);
create policy city_cities_read on public.city_cities for select to authenticated using (true);
create policy city_cells_read on public.city_cells for select to authenticated using (true);
create policy city_opened_read on public.city_opened for select to authenticated using (true);
create policy city_area_settings_read on public.city_area_settings for select to authenticated using (true);
create policy city_areas_read on public.city_areas for select to authenticated using (true);
create policy city_places_read on public.city_places for select to authenticated using (true);
create policy city_styles_read on public.city_styles for select to authenticated using (true);
create policy city_floor_caps_read on public.city_floor_caps for select to authenticated using (true);
create policy city_holds_own on public.city_holds for select to authenticated using (owner_id = (select auth.uid()));
create policy city_registrations_own on public.city_registrations for select to authenticated using (owner_id = (select auth.uid()));

insert into public.city_rules (key, value) values ('registerBefore', extract(epoch from now())::bigint), ('registerUntil', extract(epoch from now() + interval '90 days')::bigint),
  ('registerCap', 60)
on conflict (key) do nothing;
