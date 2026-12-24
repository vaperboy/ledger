insert into public.player_market_rules (key, value, minimum, maximum) values
  ('home.band_low', 0.85, 0.5, 1),
  ('home.band_high', 1.2, 1, 3),
  ('home.cost_floor', 0.75, 0.5, 1),
  ('home.fee', 0.04, 0, 0.2),
  ('home.days', 28, 1, 90),
  ('home.pair_days', 30, 0, 365),
  ('home.sales_week', 5, 1, 100),
  ('home.likes_day', 50, 1, 1000),
  ('home.notes_day', 20, 1, 1000)
on conflict (key) do nothing;

create table public.home_designs (
  design text primary key,
  class text not null,
  title text not null,
  base_cost numeric(18, 2) not null check (base_cost > 0),
  area numeric not null check (area > 0),
  floors int not null check (floors between 1 and 3),
  plot numeric not null check (plot > 0),
  garage int not null check (garage >= 0),
  parking int not null check (parking >= 0),
  pool boolean not null,
  rooms text[] not null
);
insert into public.home_designs (design, class, title, base_cost, area, floors, plot, garage, parking, pool, rooms) values
  ('nordic.1', 'studio', 'Fishing cottage', 480000, 60, 2, 300, 0, 1, false, '{living,kitchen,bedroom}'),
  ('nordic.2', 'flat', 'Red wooden house', 900000, 95, 2, 450, 0, 1, false, '{living,kitchen,bedroom,terrace,garden}'),
  ('nordic.3', 'terraced', 'Hillside house', 1700000, 150, 1, 700, 1, 3, false, '{living,kitchen,bedroom,office,terrace,garden}'),
  ('nordic.4', 'house', 'Dark timber villa', 2900000, 200, 2, 800, 0, 2, false, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden}'),
  ('nordic.5', 'villa', 'Fjord villa', 7600000, 360, 2, 1500, 2, 4, true, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden,pool}'),
  ('nordic.6', 'manor', 'Tower villa', 4300000, 260, 2, 900, 0, 1, false, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden}'),
  ('europe.1', 'studio', 'Brick townhouse', 520000, 80, 2, 250, 0, 1, false, '{living,kitchen,bedroom,garden}'),
  ('europe.2', 'flat', 'Bay window house', 950000, 130, 2, 300, 0, 2, false, '{living,kitchen,bedroom,office,cellar,garden}'),
  ('europe.3', 'terraced', 'Round tower house', 1800000, 170, 2, 450, 1, 3, false, '{living,kitchen,bedroom,office,cellar,garden}'),
  ('europe.4', 'house', 'Georgian house', 3100000, 280, 2, 1000, 0, 3, false, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden}'),
  ('europe.5', 'villa', 'French manor', 8200000, 650, 3, 3000, 0, 4, true, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden,pool}'),
  ('europe.6', 'manor', 'Stone farmhouse', 4100000, 300, 2, 1100, 1, 4, false, '{living,kitchen,bedroom,office,terrace,cellar,garden}'),
  ('usa.1', 'studio', 'Old porch house', 460000, 75, 2, 400, 0, 1, false, '{living,kitchen,bedroom,terrace,garden}'),
  ('usa.2', 'flat', 'Brick ranch house', 880000, 130, 1, 700, 0, 2, false, '{living,kitchen,bedroom,office,garden}'),
  ('usa.3', 'terraced', 'Victorian house', 1650000, 210, 2, 650, 1, 2, false, '{living,kitchen,bedroom,office,terrace,cellar,garden}'),
  ('usa.4', 'house', 'Craftsman house', 2800000, 220, 2, 750, 2, 4, false, '{living,kitchen,bedroom,office,terrace,cellar,garden}'),
  ('usa.5', 'villa', 'Stone mansion', 7000000, 520, 2, 2500, 3, 7, true, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden,pool}'),
  ('usa.6', 'manor', 'Desert villa', 4200000, 310, 2, 1500, 2, 5, true, '{living,kitchen,bedroom,office,terrace,gallery,garden,pool}'),
  ('warm.1', 'studio', 'Whitewashed cottage', 420000, 45, 1, 250, 0, 1, false, '{living,kitchen,bedroom,garden}'),
  ('warm.2', 'flat', 'Arcade bungalow', 820000, 140, 1, 600, 0, 2, false, '{living,kitchen,bedroom,office,terrace,garden}'),
  ('warm.3', 'terraced', 'Roof terrace house', 1550000, 160, 2, 400, 0, 2, false, '{living,kitchen,bedroom,office,terrace,garden}'),
  ('warm.4', 'house', 'Garden pavilions', 2700000, 220, 2, 800, 0, 3, false, '{living,kitchen,bedroom,office,terrace,gallery,garden}'),
  ('warm.5', 'villa', 'Cove villa', 6600000, 450, 2, 2000, 0, 4, true, '{living,kitchen,bedroom,office,terrace,gallery,cellar,garden,pool}'),
  ('warm.6', 'manor', 'Courtyard riad', 3900000, 330, 2, 1100, 0, 3, true, '{living,kitchen,bedroom,office,terrace,gallery,garden,pool}')
on conflict (design) do nothing;

create table public.home_listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  buyer_id uuid references public.profiles (id) on delete set null,
  request_id uuid not null,
  buy_request_id uuid,
  building_id bigint not null check (building_id between 0 and 999999999999),
  bought_building_id bigint check (bought_building_id between 0 and 999999999999),
  design text not null references public.home_designs (design),
  class text not null,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  city text not null check (char_length(city) between 1 and 64),
  title text not null check (char_length(title) between 1 and 60),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  value numeric(18, 2) not null check (value > 0),
  price numeric(18, 2) not null check (price > 0),
  package jsonb not null check (jsonb_typeof(package) = 'object' and char_length(package::text) <= 40000),
  status text not null default 'open' check (status in ('open', 'sold', 'withdrawn', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  sold_at timestamptz,
  check (buyer_id is null or buyer_id <> seller_id)
);
create unique index home_listings_request on public.home_listings (seller_id, request_id);
create unique index home_listings_open on public.home_listings (seller_id, building_id) where status = 'open';
create index home_listings_browse on public.home_listings (country_code, created_at desc) where status = 'open';
create index home_listings_buyer on public.home_listings (buyer_id) where buyer_id is not null;
create index home_listings_design on public.home_listings (design);

create table public.home_shows (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  home_key text not null check (home_key ~ '^[blr][0-9]{1,12}$'),
  visit jsonb not null check (jsonb_typeof(visit) = 'object' and char_length(visit::text) <= 20000),
  updated_at timestamptz not null default now(),
  primary key (owner_id, home_key)
);

create table public.home_likes (
  owner_id uuid not null,
  home_key text not null,
  room text not null check (char_length(room) between 1 and 16),
  visitor_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (owner_id, home_key, room, visitor_id),
  foreign key (owner_id, home_key) references public.home_shows (owner_id, home_key) on delete cascade,
  check (owner_id <> visitor_id)
);

create table public.home_notes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null,
  home_key text not null,
  author_id uuid not null references public.profiles (id) on delete cascade,
  request_id uuid not null,
  body text not null check (char_length(body) between 1 and 120),
  created_at timestamptz not null default now(),
  foreign key (owner_id, home_key) references public.home_shows (owner_id, home_key) on delete cascade
);
create unique index home_notes_request on public.home_notes (author_id, request_id);
create index home_notes_home on public.home_notes (owner_id, home_key, created_at desc);

create index home_likes_visitor on public.home_likes (visitor_id);

alter table public.home_designs enable row level security;
alter table public.home_listings enable row level security;
alter table public.home_shows enable row level security;
alter table public.home_likes enable row level security;
alter table public.home_notes enable row level security;
revoke all on public.home_designs, public.home_listings, public.home_shows, public.home_likes, public.home_notes from anon, authenticated;

create function private.home_json(l public.home_listings) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'buildingID', l.building_id, 'class', l.class, 'design', l.design, 'countryCode', l.country_code, 'city', l.city, 'title', l.title,
    'price', l.price, 'value', l.value, 'status', l.status, 'seller', private.display_name(l.seller_id), 'mine', l.seller_id = auth.uid(), 'package', l.package);
$$;

create function private.home_region(p_country text) returns text language sql immutable set search_path = '' as $$
  select case when p_country in ('NO', 'SE', 'DK', 'FI', 'IS') then 'nordic' when p_country in ('US', 'CA') then 'usa'
    when p_country in ('ES', 'PT', 'IT', 'GR', 'AE', 'BR', 'MX', 'IN', 'TH', 'ID', 'AU', 'ZA', 'EG', 'SG') then 'warm' else 'europe' end;
$$;

create function private.home_value(uid uuid, p_building bigint, p_design text, p_country text) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare v numeric; d public.home_designs; ci numeric;
begin
  select value into v from public.player_holdings where owner_id = uid and kind = 'building' and item_id = p_building;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into d from public.home_designs where design = p_design;
  if not found or split_part(d.design, '.', 1) <> private.home_region(p_country) then raise exception 'invalid_home' using errcode = 'P0001'; end if;
  select cost_index into ci from private.computer_player_countries where country_code = p_country;
  if not found then raise exception 'invalid_home' using errcode = 'P0001'; end if;
  if v < d.base_cost * ci * private.pm_num('home.cost_floor') then raise exception 'wrong_design' using errcode = 'P0001'; end if;
  return v;
end $$;

create function private.home_listed_elsewhere(uid uuid, p_building bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.player_market_listings m where m.seller_id = uid and m.status = 'live' and m.asset_keys && array['building:' || p_building])
      or exists (select 1 from public.player_market_leases r where r.landlord_id = uid and r.status = 'active' and r.building_key = 'building:' || p_building);
$$;

create function public.home_list(p_request_id uuid, p_building bigint, p_design text, p_country text, p_city text, p_title text, p_price numeric, p_package jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings; v numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_request_id is null or p_building is null or p_price is null or p_price <= 0 or p_package is null or jsonb_typeof(p_package) <> 'object'
     or coalesce(p_country, '') !~ '^[A-Z]{2}$' or p_city is null or char_length(p_city) not between 1 and 64
     or p_title is null or char_length(btrim(p_title)) not between 1 and 60 or char_length(p_package::text) > 40000 then
    raise exception 'invalid_home' using errcode = 'P0001';
  end if;
  if private.name_problem(p_title) is not null then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('home.' || uid::text, 0));
  select * into l from public.home_listings where seller_id = uid and request_id = p_request_id;
  if found then return private.home_json(l) || jsonb_build_object('duplicate', true); end if;
  update public.home_listings set status = 'expired' where seller_id = uid and status = 'open' and expires_at < now();
  if exists (select 1 from public.home_listings where seller_id = uid and building_id = p_building and status = 'sold') then raise exception 'not_held' using errcode = 'P0001'; end if;
  v := private.home_value(uid, p_building, p_design, p_country);
  if private.home_listed_elsewhere(uid, p_building) then raise exception 'listed_elsewhere' using errcode = 'P0001'; end if;
  if p_price < v * private.pm_num('home.band_low') - 0.005 or p_price > v * private.pm_num('home.band_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001', detail = round(v, 2)::text;
  end if;
  if exists (select 1 from public.home_listings where seller_id = uid and building_id = p_building and status = 'open') then
    raise exception 'already_listed' using errcode = 'P0001';
  end if;
  insert into public.home_listings (seller_id, request_id, building_id, design, class, country_code, city, title, currency, value, price, package, expires_at)
    values (uid, p_request_id, p_building, p_design, (select class from public.home_designs where design = p_design), p_country, p_city, btrim(p_title), private.wallet_currency(uid), round(v, 2), round(p_price, 2), p_package,
            now() + make_interval(days => private.pm_num('home.days')::int))
    returning * into l;
  return private.home_json(l) || jsonb_build_object('duplicate', false);
end $$;

create function public.home_terms(p_building bigint, p_design text, p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v numeric;
begin
  v := private.home_value(uid, p_building, p_design, p_country);
  return jsonb_build_object('value', round(v, 2), 'low', round(v * private.pm_num('home.band_low'), 2), 'high', round(v * private.pm_num('home.band_high'), 2));
end $$;

create function public.home_withdraw(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings;
begin
  update public.home_listings set status = 'withdrawn' where id = p_listing and seller_id = uid and status = 'open';
  select * into l from public.home_listings where id = p_listing and seller_id = uid;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.home_json(l);
end $$;

create function public.home_browse(p_country text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.home_json(x) order by x.created_at desc) from
    (select * from public.home_listings l where l.status = 'open' and l.expires_at > now() and l.seller_id <> uid
       and (p_country is null or l.country_code = p_country) and not private.is_blocked_between(uid, l.seller_id)
     order by l.created_at desc limit 50) x), '[]'::jsonb);
end $$;

create function public.home_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.home_json(x) order by x.created_at desc) from
    (select * from public.home_listings where (seller_id = uid and status in ('open', 'sold')) or (buyer_id = uid and status = 'sold' and bought_building_id is null)
     order by created_at desc limit 50) x), '[]'::jsonb);
end $$;

create function public.home_buy(p_listing uuid, p_request_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings; v numeric; fee numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_listing is null or p_request_id is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into l from public.home_listings where id = p_listing for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status = 'sold' and l.buyer_id = uid and l.buy_request_id = p_request_id then return private.home_json(l) || jsonb_build_object('duplicate', true); end if;
  if l.seller_id = uid or private.linked(l.seller_id, uid) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.same_device(l.seller_id, uid) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(l.seller_id, uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'open' or l.expires_at < now() then raise exception 'gone' using errcode = 'P0001'; end if;
  if exists (select 1 from public.home_listings o where o.status = 'sold' and o.sold_at > now() - make_interval(days => private.pm_num('home.pair_days')::int)
              and ((o.seller_id = l.seller_id and o.buyer_id = uid) or (o.seller_id = uid and o.buyer_id = l.seller_id))) then
    raise exception 'pair_limit' using errcode = 'P0001';
  end if;
  if (select count(*) from public.home_listings o where o.seller_id = l.seller_id and o.status = 'sold' and o.sold_at > now() - interval '7 days') >= private.pm_num('home.sales_week') then
    raise exception 'sales_limit' using errcode = 'P0001';
  end if;
  v := private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
  if l.price < v * private.pm_num('home.band_low') - 0.005 or l.price > v * private.pm_num('home.band_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001', detail = round(v, 2)::text;
  end if;
  if private.home_listed_elsewhere(l.seller_id, l.building_id) then raise exception 'gone' using errcode = 'P0001'; end if;
  if not private.is_computer(uid) and private.money_balance(uid) < l.price then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  fee := round(l.price * private.pm_num('home.fee'), 2);
  update public.home_listings set status = 'sold', buyer_id = uid, buy_request_id = p_request_id, sold_at = now() where id = l.id returning * into l;
  delete from public.player_holdings where owner_id = l.seller_id and kind = 'building' and item_id = l.building_id;
  delete from public.home_shows where owner_id = l.seller_id and home_key = 'b' || l.building_id;
  perform private.settle(uid, -l.price, private.wallet_currency(uid), 'home_buy', l.id::text || ':buy', 'You bought ' || l.title,
    jsonb_build_object('homeListingID', l.id, 'price', l.price));
  perform private.settle(l.seller_id, l.price - fee, private.wallet_currency(l.seller_id), 'home_sale', l.id::text || ':sale', 'You sold ' || l.title,
    jsonb_build_object('homeListingID', l.id, 'buildingID', l.building_id, 'price', l.price, 'fee', fee));
  return private.home_json(l) || jsonb_build_object('duplicate', false);
end $$;

create function public.home_confirm(p_listing uuid, p_building bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.home_listings;
begin
  select * into l from public.home_listings where id = p_listing and buyer_id = uid and status = 'sold' for update;
  if not found or p_building is null or p_building not between 0 and 999999999999 then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.bought_building_id is not null then
    if l.bought_building_id <> p_building then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    return private.home_json(l) || jsonb_build_object('duplicate', true);
  end if;
  update public.home_listings set bought_building_id = p_building where id = l.id returning * into l;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (uid, 'building', p_building, 1, l.value)
    on conflict (owner_id, kind, item_id) do nothing;
  return private.home_json(l) || jsonb_build_object('duplicate', false);
end $$;

create function private.home_may_visit(viewer uuid, owner uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select viewer = owner or (private.are_friends(viewer, owner) and not private.is_blocked_between(viewer, owner));
$$;

create function public.home_share(p_key text, p_visit jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_key is null or p_key !~ '^[blr][0-9]{1,12}$' then raise exception 'invalid_home' using errcode = 'P0001'; end if;
  if p_visit is null then delete from public.home_shows where owner_id = uid and home_key = p_key; return jsonb_build_object('shared', false); end if;
  if jsonb_typeof(p_visit) <> 'object' or char_length(p_visit::text) > 20000 then raise exception 'invalid_home' using errcode = 'P0001'; end if;
  if private.name_problem(coalesce(p_visit ->> 'title', '')) is not null then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  if (select count(*) from public.home_shows where owner_id = uid and home_key <> p_key) >= 20 then raise exception 'too_many' using errcode = 'P0001'; end if;
  insert into public.home_shows (owner_id, home_key, visit) values (uid, p_key, p_visit)
    on conflict (owner_id, home_key) do update set visit = excluded.visit, updated_at = now();
  return jsonb_build_object('shared', true);
end $$;

create function public.home_visit(p_owner uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not private.home_may_visit(uid, p_owner) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('key', s.home_key, 'visit', s.visit,
      'likes', coalesce((select jsonb_object_agg(k.room, k.n) from (select room, count(*) as n from public.home_likes where owner_id = s.owner_id and home_key = s.home_key group by room) k), '{}'::jsonb),
      'liked', coalesce((select jsonb_agg(room) from public.home_likes where owner_id = s.owner_id and home_key = s.home_key and visitor_id = uid), '[]'::jsonb),
      'notes', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'authorID', n.author_id, 'author', private.display_name(n.author_id), 'body', n.body, 'mine', n.author_id = uid) order by n.created_at desc)
          from (select * from public.home_notes x where x.owner_id = s.owner_id and x.home_key = s.home_key and not private.is_blocked_between(uid, x.author_id)
                order by x.created_at desc limit 30) n), '[]'::jsonb)) order by s.home_key)
    from public.home_shows s where s.owner_id = p_owner), '[]'::jsonb);
end $$;

create function public.home_like(p_owner uuid, p_key text, p_room text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_owner = uid then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if not private.home_may_visit(uid, p_owner) or not exists (select 1 from public.home_shows where owner_id = p_owner and home_key = p_key) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if p_room is null or char_length(p_room) not between 1 and 16 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select count(*) from public.home_likes where visitor_id = uid and created_at > now() - interval '1 day') >= private.pm_num('home.likes_day') then
    raise exception 'rate_limit' using errcode = 'P0001';
  end if;
  insert into public.home_likes (owner_id, home_key, room, visitor_id) values (p_owner, p_key, p_room, uid) on conflict do nothing;
  return jsonb_build_object('likes', (select count(*) from public.home_likes where owner_id = p_owner and home_key = p_key and room = p_room));
end $$;

create function public.home_note(p_request_id uuid, p_owner uuid, p_key text, p_body text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made uuid; body text := btrim(coalesce(p_body, ''));
begin
  perform private.require_free(uid, 'chat');
  if p_request_id is null or char_length(body) not between 1 and 120 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if private.name_problem(body) is not null then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  if not private.home_may_visit(uid, p_owner) or not exists (select 1 from public.home_shows where owner_id = p_owner and home_key = p_key) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  select id into made from public.home_notes where author_id = uid and request_id = p_request_id;
  if found then return jsonb_build_object('id', made, 'duplicate', true); end if;
  if (select count(*) from public.home_notes where author_id = uid and created_at > now() - interval '1 day') >= private.pm_num('home.notes_day') then
    raise exception 'rate_limit' using errcode = 'P0001';
  end if;
  insert into public.home_notes (owner_id, home_key, author_id, request_id, body) values (p_owner, p_key, uid, p_request_id, body) returning id into made;
  return jsonb_build_object('id', made, 'duplicate', false);
end $$;

create function public.home_note_remove(p_note uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  delete from public.home_notes where id = p_note and (owner_id = uid or author_id = uid);
  return jsonb_build_object('removed', true);
end $$;

create function public.home_note_report(p_note uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n public.home_notes;
begin
  select * into n from public.home_notes where id = p_note;
  if not found or not private.home_may_visit(uid, n.owner_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.reports where reporter_id = uid and target_id = n.author_id and note = left('Home guest book: ' || n.body, 500)) then
    insert into public.reports (reporter_id, target_id, reason, note) values (uid, n.author_id, 'harassment', left('Home guest book: ' || n.body, 500));
  end if;
  return jsonb_build_object('reported', true);
end $$;

alter table public.player_market_listings add column design text references public.home_designs (design);
create index player_market_listings_design on public.player_market_listings (design) where design is not null;
alter table public.player_market_listings add column home jsonb check (home is null or jsonb_typeof(home) = 'object');

create or replace function private.pm_listing_json(l public.player_market_listings) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'sellerID', l.seller_id, 'kind', l.kind, 'countryCode', l.country_code, 'currency', l.currency,
    'good', l.good, 'assets', l.assets, 'bundle', l.bundle, 'quantity', l.quantity, 'quantityListed', l.quantity_listed, 'unitPrice', l.unit_price,
    'leaseTermMonths', l.lease_term_months, 'status', l.status, 'createdAt', extract(epoch from l.created_at), 'expiresAt', extract(epoch from l.expires_at),
    'design', l.design, 'home', l.home);
$$;

create function public.home_rent_publish(p_request_id uuid, p_building bigint, p_design text, p_country text, p_city text, p_district text, p_title text, p_rent numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings; v numeric; r jsonb;
begin
  if coalesce(char_length(p_city), 0) not between 1 and 64 or coalesce(char_length(p_district), 0) > 64 or coalesce(char_length(btrim(p_title)), 0) not between 1 and 60 then
    raise exception 'invalid_home' using errcode = 'P0001';
  end if;
  if private.name_problem(p_title) is not null then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  v := private.home_value(uid, p_building, p_design, p_country);
  if exists (select 1 from public.home_listings where seller_id = uid and building_id = p_building and status = 'open') then
    raise exception 'listed_elsewhere' using errcode = 'P0001';
  end if;
  r := public.player_market_create('buildingForRent', p_country, null, jsonb_build_array(jsonb_build_object('kind', 'building', 'id', p_building)), 1,
    p_rent, 12, null, round(v * 0.0055, 2), p_request_id);
  update public.player_market_listings set design = p_design, home = jsonb_build_object('city', p_city, 'district', p_district, 'title', btrim(p_title))
   where id = (r ->> 'id')::uuid and seller_id = uid and kind = 'buildingForRent' and asset_keys = array['building:' || p_building]
   returning * into l;
  if not found then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  return private.pm_listing_json(l);
end $$;

create or replace function private.pm_settle_lease(p_lease uuid) returns public.player_market_leases
language plpgsql security definer set search_path = '' as $$
declare l public.player_market_leases; avail numeric; owed numeric; pay numeric; step interval; n int := 0; home boolean;
begin
  select * into l from public.player_market_leases where id = p_lease for update;
  if not found or l.status <> 'active' then return l; end if;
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

create function public.home_leases() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); out jsonb;
begin
  perform private.pm_settle_user(uid);
  select coalesce(jsonb_agg(x.j order by x.started_at, x.id), '[]'::jsonb) into out from (
    select r.id, r.started_at, jsonb_build_object('id', r.id, 'tenant', r.tenant_id = uid, 'buildingID', split_part(r.building_key, ':', 2)::bigint, 'design', m.design,
        'countryCode', r.country_code, 'city', m.home ->> 'city', 'district', m.home ->> 'district', 'title', m.home ->> 'title', 'monthlyRent', r.monthly_rent,
        'termMonths', r.term_months, 'periodsPaid', r.periods_settled, 'missed', r.missed_payments, 'arrears', r.arrears, 'active', r.status = 'active',
        'otherName', private.display_name(case when r.tenant_id = uid then r.landlord_id else r.tenant_id end),
        'evictable', r.landlord_id = uid and r.status = 'active' and r.missed_payments >= private.pm_num('lease.evict_after_missed')) as j
      from public.player_market_leases r join public.player_market_listings m on m.id = r.listing_id and m.design is not null
     where r.landlord_id = uid or r.tenant_id = uid
     order by r.started_at desc limit 100) x;
  return out;
end $$;

do $$
declare f text;
begin
  foreach f in array array['home_rent_publish(uuid, bigint, text, text, text, text, text, numeric)', 'home_leases()', 'home_list(uuid, bigint, text, text, text, text, numeric, jsonb)', 'home_terms(bigint, text, text)', 'home_withdraw(uuid)', 'home_browse(text)', 'home_mine()', 'home_buy(uuid, uuid)',
      'home_confirm(uuid, bigint)', 'home_share(text, jsonb)', 'home_visit(uuid)', 'home_like(uuid, text, text)', 'home_note(uuid, uuid, text, text)',
      'home_note_remove(uuid)', 'home_note_report(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

revoke all on function private.home_json(public.home_listings), private.home_value(uuid, bigint, text, text), private.home_region(text), private.home_listed_elsewhere(uuid, bigint),
  private.home_may_visit(uuid, uuid) from public, anon, authenticated;
