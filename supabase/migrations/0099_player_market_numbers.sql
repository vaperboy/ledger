create table public.player_market_rules (
  key text primary key,
  value numeric not null,
  minimum numeric not null,
  maximum numeric not null,
  check (minimum <= value and value <= maximum)
);
insert into public.player_market_rules (key, value, minimum, maximum) values
  ('band.low', 0.5, 0.1, 1),
  ('band.high', 2, 1, 10),
  ('fee.rate', 0.03, 0, 0.25),
  ('listing.days', 28, 1, 120),
  ('listing.max_live', 60, 1, 500),
  ('reference.window', 20, 1, 200),
  ('reference.min_trades', 3, 1, 50),
  ('transit.domestic', 1, 0, 30),
  ('transit.near', 3, 1, 30),
  ('transit.regional', 4, 1, 30),
  ('transit.far', 5, 1, 30),
  ('transit.logistics_saved', 1, 0, 10),
  ('lease.evict_after_missed', 2, 1, 12),
  ('lease.notice_months', 1, 0, 12),
  ('lease.landlord_miss_idle_days', 14, 1, 120);

create table public.player_market_countries (
  code text primary key check (code ~ '^[A-Z]{2}$'),
  region text not null,
  currency text not null check (currency ~ '^[A-Z]{3}$')
);
insert into public.player_market_countries (code, region, currency) values
  ('NO', 'Europe', 'NOK'), ('SE', 'Europe', 'SEK'), ('PL', 'Europe', 'PLN'), ('LT', 'Europe', 'EUR'), ('DE', 'Europe', 'EUR'),
  ('UK', 'Europe', 'GBP'), ('FR', 'Europe', 'EUR'), ('ES', 'Europe', 'EUR'), ('NL', 'Europe', 'EUR'), ('US', 'Americas', 'USD'),
  ('CA', 'Americas', 'CAD'), ('AU', 'Asia and Pacific', 'AUD'), ('JP', 'Asia and Pacific', 'JPY'), ('KR', 'Asia and Pacific', 'KRW'),
  ('BR', 'Americas', 'BRL'), ('CH', 'Europe', 'CHF'), ('MX', 'Americas', 'MXN'), ('AE', 'Middle East', 'AED'), ('IT', 'Europe', 'EUR'),
  ('DK', 'Europe', 'DKK'), ('FI', 'Europe', 'EUR'), ('IE', 'Europe', 'EUR'), ('SG', 'Asia and Pacific', 'SGD');

create table public.player_market_base_prices (
  country_code text not null references public.player_market_countries (code),
  subject text not null check (char_length(subject) between 3 and 80),
  price numeric(18, 2) not null check (price > 0),
  primary key (country_code, subject)
);

alter table public.player_market_rules enable row level security;
alter table public.player_market_countries enable row level security;
alter table public.player_market_base_prices enable row level security;
revoke all on public.player_market_rules, public.player_market_countries, public.player_market_base_prices from anon, authenticated;
grant select on public.player_market_rules, public.player_market_countries, public.player_market_base_prices to authenticated;
create policy player_market_rules_read on public.player_market_rules for select to authenticated using (true);
create policy player_market_countries_read on public.player_market_countries for select to authenticated using (true);
create policy player_market_base_prices_read on public.player_market_base_prices for select to authenticated using (true);
