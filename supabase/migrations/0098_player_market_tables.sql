create table public.player_market_listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  request_id uuid,
  kind text not null check (kind in ('goods', 'equipmentOrVehicle', 'buildingForSale', 'buildingForRent', 'plot', 'wholeBusiness')),
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  good text check (good is null or good ~ '^[A-Za-z0-9_.:-]{1,64}$'),
  assets jsonb not null default '[]'::jsonb check (jsonb_typeof(assets) = 'array' and jsonb_array_length(assets) <= 200 and pg_column_size(assets) <= 8000),
  bundle jsonb check (bundle is null or (jsonb_typeof(bundle) = 'object' and pg_column_size(bundle) <= 40000)),
  asset_keys text[] not null default '{}',
  base_price numeric(18, 2) check (base_price is null or base_price > 0),
  quantity_listed int not null check (quantity_listed > 0 and quantity_listed <= 1000000000),
  quantity int not null check (quantity >= 0 and quantity <= quantity_listed),
  unit_price numeric(18, 2) not null check (unit_price > 0 and unit_price <= 1000000000000),
  lease_term_months int check (lease_term_months is null or lease_term_months between 1 and 600),
  status text not null default 'live' check (status in ('live', 'sold', 'withdrawn', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  renewed_at timestamptz,
  closed_at timestamptz,
  check (kind <> 'goods' or (good is not null and assets = '[]'::jsonb and bundle is null)),
  check (kind = 'goods' or (good is null and quantity_listed = 1)),
  check (kind not in ('equipmentOrVehicle', 'buildingForSale', 'buildingForRent', 'plot') or (jsonb_array_length(assets) >= 1 and bundle is null)),
  check (kind not in ('buildingForSale', 'buildingForRent', 'plot') or jsonb_array_length(assets) = 1),
  check (kind = 'buildingForRent' or lease_term_months is null),
  check (kind <> 'buildingForRent' or lease_term_months is not null),
  check (kind <> 'wholeBusiness' or (bundle is not null and assets = '[]'::jsonb)),
  check (status <> 'live' or quantity > 0)
);
create index player_market_listings_live on public.player_market_listings (kind, country_code, created_at desc) where status = 'live';
create index player_market_listings_good on public.player_market_listings (good, country_code, unit_price) where status = 'live' and kind = 'goods';
create index player_market_listings_seller on public.player_market_listings (seller_id, status);
create index player_market_listings_expiry on public.player_market_listings (expires_at) where status = 'live';
create index player_market_listings_keys on public.player_market_listings using gin (asset_keys) where status = 'live';
create unique index player_market_listings_request on public.player_market_listings (seller_id, request_id) where request_id is not null;

create table public.player_market_trades (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid references public.player_market_listings (id) on delete set null,
  seller_id uuid references public.profiles (id) on delete set null,
  buyer_id uuid references public.profiles (id) on delete set null,
  request_id uuid,
  kind text not null check (kind in ('goods', 'equipmentOrVehicle', 'buildingForSale', 'buildingForRent', 'plot', 'wholeBusiness')),
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  subject text not null check (char_length(subject) between 3 and 80),
  quantity int not null check (quantity > 0),
  unit_price numeric(18, 2) not null check (unit_price > 0),
  total numeric(18, 2) not null check (total > 0),
  fee numeric(18, 2) not null check (fee >= 0),
  transit_days int not null default 0 check (transit_days >= 0),
  created_at timestamptz not null default now()
);
create index player_market_trades_reference on public.player_market_trades (country_code, subject, created_at desc);
create index player_market_trades_listing on public.player_market_trades (listing_id);
create index player_market_trades_seller on public.player_market_trades (seller_id, created_at desc);
create index player_market_trades_buyer on public.player_market_trades (buyer_id, created_at desc);
create unique index player_market_trades_request on public.player_market_trades (buyer_id, request_id) where request_id is not null;

create table public.player_market_leases (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid references public.player_market_listings (id) on delete set null,
  building jsonb not null check (jsonb_typeof(building) = 'object'),
  building_key text not null check (char_length(building_key) between 3 and 80),
  landlord_id uuid not null references public.profiles (id) on delete cascade,
  tenant_id uuid not null references public.profiles (id) on delete cascade,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  monthly_rent numeric(18, 2) not null check (monthly_rent > 0),
  term_months int not null check (term_months between 1 and 600),
  periods_settled int not null default 1 check (periods_settled >= 0),
  missed_payments int not null default 0 check (missed_payments >= 0),
  arrears numeric(18, 2) not null default 0 check (arrears >= 0),
  notice_given_by text check (notice_given_by in ('landlord', 'tenant')),
  ends_after_periods int check (ends_after_periods is null or ends_after_periods >= 0),
  status text not null default 'active' check (status in ('active', 'ended')),
  end_reason text check (end_reason in ('noticeElapsed', 'evicted')),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  check (landlord_id <> tenant_id),
  check ((status = 'ended') = (end_reason is not null))
);
create unique index player_market_leases_one_active on public.player_market_leases (landlord_id, building_key) where status = 'active';
create unique index player_market_leases_listing on public.player_market_leases (listing_id) where listing_id is not null;
create index player_market_leases_tenant on public.player_market_leases (tenant_id, status);
create index player_market_leases_landlord on public.player_market_leases (landlord_id, status);

alter table public.player_market_listings enable row level security;
alter table public.player_market_trades enable row level security;
alter table public.player_market_leases enable row level security;
revoke all on public.player_market_listings, public.player_market_trades, public.player_market_leases from anon, authenticated;
grant select on public.player_market_listings, public.player_market_trades, public.player_market_leases to authenticated;
create policy player_market_listings_read on public.player_market_listings for select to authenticated
  using (seller_id = auth.uid() or (status = 'live' and expires_at > now()));
create policy player_market_trades_parties on public.player_market_trades for select to authenticated
  using (seller_id = auth.uid() or buyer_id = auth.uid());
create policy player_market_leases_parties on public.player_market_leases for select to authenticated
  using (landlord_id = auth.uid() or tenant_id = auth.uid());
