insert into public.player_market_rules (key, value, minimum, maximum) values
  ('agency.max_budget', 500000, 1000, 10000000),
  ('agency.min_share', 0.4, 0.1, 1),
  ('agency.fee_share', 0.85, 0, 1),
  ('agency.week_cap', 1000000, 1000, 100000000),
  ('agency.pair_cap', 750000, 1000, 100000000),
  ('agency.offer_hours', 24, 1, 720),
  ('agency.pay_hours', 24, 0, 720),
  ('agency.listed_days', 30, 1, 365),
  ('agency.briefs_hour', 20, 1, 1000),
  ('agency.min_age_days', 4, 0, 365)
on conflict (key) do nothing;

create table public.agencies (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (company_key ~ '^own\.[0-9]{1,12}$'),
  name text not null check (char_length(name) between 1 and 60),
  quality numeric(5, 1) not null check (quality between 0 and 100),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_key)
);

create table public.agency_briefs (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  request_id uuid not null,
  company_key text not null check (company_key ~ '^own\.[0-9]{1,12}$'),
  company_name text not null,
  goal text not null check (goal in ('newCustomers', 'regulars', 'quietDays', 'launch')),
  crowd text not null check (crowd in ('offices', 'students', 'families', 'everyone')),
  budget numeric(14, 2) not null check (budget > 0),
  created_at timestamptz not null default now(),
  unique (buyer_id, request_id)
);

create table public.agency_orders (
  id uuid primary key default gen_random_uuid(),
  brief_id uuid not null references public.agency_briefs (id) on delete cascade,
  buyer_id uuid not null,
  agency_id uuid not null references public.profiles (id) on delete cascade,
  buyer_key text not null,
  buyer_name text not null,
  agency_key text not null,
  agency_name text not null,
  nerve text not null check (nerve in ('safe', 'mixed', 'risky')),
  price numeric(14, 2) not null check (price > 0),
  quality numeric(5, 1) not null,
  status text not null default 'offered' check (status in ('offered', 'accepted', 'paid')),
  stars int check (stars between 1 and 5),
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  paid_at timestamptz
);
create index agency_orders_brief on public.agency_orders (brief_id);
create index agency_orders_agency on public.agency_orders (agency_id, agency_key);
create index agency_orders_buyer on public.agency_orders (buyer_id, accepted_at);
create index agency_orders_open on public.agency_orders (accepted_at) where status = 'accepted';

alter table public.agencies enable row level security;
alter table public.agency_briefs enable row level security;
alter table public.agency_orders enable row level security;
revoke all on public.agencies, public.agency_briefs, public.agency_orders from anon, authenticated;
