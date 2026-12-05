create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);
do $run0071$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0071') then
    execute $mig0071$
alter table public.company_listings add column if not exists share numeric(5, 4) not null default 1;
alter table public.company_listings drop constraint if exists company_listings_share_check;
alter table public.company_listings add constraint company_listings_share_check check (share > 0 and share <= 1);

drop function if exists public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb);
create or replace function public.publish_company_listing(p_company_key text, p_name text, p_trade text, p_country text, p_currency text, p_value numeric,
    p_ask numeric, p_days int, p_snapshot jsonb, p_share numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); old public.company_listings;
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_name is null or char_length(btrim(p_name)) not between 1 and 60
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$' or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_value is null or p_value <= 0 or p_value > 1000000000 or p_ask is null or p_ask <= 0 or p_ask > 1250000000 or p_days is null or p_days not between 1 and 30
     or p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or char_length(p_snapshot::text) > 4000 or p_share is null or p_share <= 0 or p_share > 1 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  if p_ask < p_value * private.rule_num('band.startup_low') - 0.005 or p_ask > p_value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select * into old from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if found then
    if old.status = 'sold' and old.share >= 1 then return; end if;
    if old.status = 'open' and now() - old.value_reported_at < interval '1 day' and old.value <> round(p_value, 2)
       and (p_value > old.value * 1.25 or p_value < old.value * 0.75) then
      raise exception 'value_jump' using errcode = 'P0001';
    end if;
  elsif (select count(*) from public.company_listings where owner_id = uid and status = 'open') >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  insert into public.company_listings (owner_id, company_key, company_name, trade, country, currency, value, ask, snapshot, expires_at, share)
    values (uid, p_company_key, btrim(p_name), p_trade, coalesce(p_country, ''), p_currency, round(p_value, 2), round(p_ask, 2), p_snapshot,
            now() + make_interval(days => p_days), round(p_share, 4))
  on conflict (owner_id, company_key) do update set company_name = excluded.company_name, trade = excluded.trade, country = excluded.country, currency = excluded.currency,
    value = excluded.value, value_reported_at = case when public.company_listings.value = excluded.value and public.company_listings.status = 'open'
                                                      then public.company_listings.value_reported_at else now() end,
    ask = excluded.ask, snapshot = excluded.snapshot, status = 'open', expires_at = excluded.expires_at, share = excluded.share, sold_at = null, sold_seen_at = null,
    updated_at = now()
    where public.company_listings.status <> 'sold' or public.company_listings.share < 1;
end $$;

create or replace function public.company_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.company_expire();
  return jsonb_build_object(
    'myLinkKey', coalesce((select link_key from public.profiles where id = uid), ''),
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'linkKey', coalesce(p.link_key, ''),
        'isFriend', private.are_friends(uid, l.owner_id), 'currency', l.currency, 'value', l.value, 'ask', l.ask, 'share', l.share,
        'daysLeft', greatest(0, ceil(extract(epoch from l.expires_at - now()) / 86400.0)), 'snapshot', l.snapshot) order by l.ask, l.id)
      from public.company_listings l join public.profiles p on p.id = l.owner_id
     where l.status = 'open' and l.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, l.owner_id)), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object(
        'id', o.id, 'companyKey', l.company_key, 'name', p.display_name, 'profileCode', p.code, 'price', o.price, 'currency', l.currency) order by o.created_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id join public.profiles p on p.id = o.buyer_id
     where l.owner_id = uid and o.status = 'pending' and o.delivered_at is null), '[]'::jsonb),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', l.company_name, 'price', o.price, 'currency', l.currency) order by o.answered_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id
     where o.buyer_id = uid and o.status in ('declined', 'expired') and o.seen_at is null), '[]'::jsonb),
    'sold', coalesce((select jsonb_agg(l.company_key) from public.company_listings l
                       where l.owner_id = uid and l.status = 'sold' and l.share >= 1 and l.sold_seen_at is null), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(l.company_key) from public.company_listings l where l.owner_id = uid and l.status = 'open'), '[]'::jsonb),
    'offered', coalesce((select jsonb_agg(o.listing_id) from public.company_offers o where o.buyer_id = uid and o.status = 'pending'), '[]'::jsonb));
end $$;

create or replace function private.real_players() returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.profiles where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days';
$$;

create or replace function private.bot_offer_rate(base numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select base / (1 + private.real_players() / 30.0);
$$;

create or replace function private.bot_company_offers(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; b public.bots; price numeric; made int := 0; salt text; rate numeric := private.bot_offer_rate(0.06);
begin
  perform private.company_expire();
  for l in select cl.* from public.company_listings cl join public.profiles o on o.id = cl.owner_id
            where cl.status = 'open' and o.deleted_at is null and not o.is_bot and cl.updated_at < now() - interval '2 hours' loop
    salt := l.id::text || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 10000 then continue; end if;
    if exists (select 1 from public.company_offers co join public.profiles bp on bp.id = co.buyer_id where co.listing_id = l.id and co.status = 'pending' and bp.is_bot) then continue; end if;
    if (select count(*) from public.company_offers where listing_id = l.id and status = 'pending') >= 6 then continue; end if;
    select bt.* into b from public.bots bt
     where bt.active and not bt.supplier and private.bot_awake(bt.user_id) and bt.user_id <> l.owner_id
       and not private.is_blocked_between(bt.user_id, l.owner_id)
       and (select count(*) from public.company_offers where buyer_id = bt.user_id and status = 'pending') < 10
     order by hashtext(salt || bt.user_id::text) limit 1;
    if not found then continue; end if;
    price := round(l.value * (0.86 + (abs(hashtext(salt || 'price')) % 1000) / 1000.0 * 0.22), 2);
    if price < l.value * private.rule_num('band.startup_low') + 0.01 or price > l.value * private.rule_num('band.startup_high') - 0.01 then continue; end if;
    insert into public.company_offers (listing_id, buyer_id, price, buyer_cash, cash_at)
      values (l.id, b.user_id, price, round(price * 1.2, 2), now())
      on conflict do nothing;
    made := made + 1;
  end loop;
  update public.company_offers o set buyer_cash = round(o.price * 1.2, 2), cash_at = now()
   where o.status = 'pending' and exists (select 1 from public.profiles p where p.id = o.buyer_id and p.is_bot);
  return made;
end $$;

create or replace function private.bot_trade(hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.bot_company_offers(hour_key);
end $$;

revoke execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb, numeric), public.company_market() from public, anon;
grant execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb, numeric), public.company_market() to authenticated;

$mig0071$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0071', 'company_offers_from_bots');
    raise notice 'applied 0071';
  else
    raise notice 'already applied 0071';
  end if;
end $run0071$;

do $run0072$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0072') then
    execute $mig0072$
create table if not exists public.bot_trades (
  trade_id text primary key,
  words text[] not null,
  needs text[] not null
);
alter table public.bot_trades enable row level security;
revoke all on public.bot_trades from anon, authenticated;
insert into public.bot_trades (trade_id, words, needs) values
  ('bakery', array['Bakery','Bakehouse','Bakers'], array['produce','machines']),
  ('brewery', array['Brewing','Brewery','Ales'], array['produce','machines']),
  ('farm', array['Farm','Growers','Produce'], array['machines','clean']),
  ('furniture', array['Furniture','Woodworks','Interiors'], array['produce','machines']),
  ('hardware', array['Hardware','Tools','Trade Centre'], array['wares','upkeep']),
  ('cleaning', array['Cleaning','Clean Team','Facility Care'], array['care','carserv']),
  ('carrepair', array['Garage','Motors','Auto'], array['parts','machines']),
  ('electrician', array['Electrical','Electric','Wiring'], array['build','machines']),
  ('plumber', array['Plumbing','Heating','Pipes'], array['build','machines']),
  ('salmon', array['Salmon','Aqua','Seafood'], array['fuel','machines']),
  ('factory', array['Industries','Works','Manufacturing'], array['parts','machines']),
  ('handy', array['Property Care','Fix-It','Home Services'], array['build','carserv']),
  ('carclean', array['Car Care','Valeting','Shine'], array['care','carserv'])
  on conflict (trade_id) do nothing;

create table if not exists public.bot_companies (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  trade_id text not null references public.bot_trades (trade_id),
  trade text not null,
  name text not null check (char_length(name) between 1 and 40),
  city text not null,
  country text not null check (country ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  staff int not null default 2 check (staff between 1 and 100000),
  price_level smallint not null default 0 check (price_level between -1 and 1),
  status text not null default 'open' check (status in ('open', 'closing', 'closed')),
  opened_at timestamptz not null default now(),
  closing_at timestamptz,
  closed_at timestamptz,
  last_tick timestamptz,
  revenue numeric(18, 2) not null default 0,
  costs numeric(18, 2) not null default 0,
  cash numeric(18, 2) not null default 0,
  unique (owner_id, company_key)
);
create index if not exists bot_companies_market on public.bot_companies (lower(trade), lower(city), country) where status = 'open';
create index if not exists bot_companies_owner on public.bot_companies (owner_id, status);
alter table public.bot_companies enable row level security;
revoke all on public.bot_companies from anon, authenticated;

create table if not exists public.bot_ledger (
  id bigint generated always as identity primary key,
  entry uuid not null,
  company_id uuid not null references public.bot_companies (id) on delete cascade,
  posted_at timestamptz not null default now(),
  account text not null check (account in ('cash', 'revenue', 'costs', 'equity')),
  amount numeric(18, 2) not null check (amount <> 0)
);
create index if not exists bot_ledger_company on public.bot_ledger (company_id, posted_at desc);
alter table public.bot_ledger enable row level security;
revoke all on public.bot_ledger from anon, authenticated;

delete from public.companies_public c using public.bots b where c.owner_id = b.user_id and c.company_key ~ '^bot-[0-9]+-[ab]$';

create or replace function private.bot_act(uid uuid) returns void language sql security definer set search_path = '' as $$
  select set_config('request.jwt.claim.sub', coalesce(uid::text, ''), true),
         set_config('request.jwt.claims', case when uid is null then '' else jsonb_build_object('sub', uid, 'role', 'authenticated')::text end, true);
$$;

create or replace function private.bot_cities(cc text) returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce((select sp.cities from private.supply_places() sp where sp.country = cc),
                  case cc when 'IN' then array['Mumbai','Pune','Delhi','Chennai','Bengaluru'] when 'ZA' then array['Cape Town','Durban','Johannesburg','Pretoria'] end);
$$;

create or replace function private.bot_market_room(tr text, town text, cc text) returns int language sql stable security definer set search_path = '' as $$
  select greatest(0, 4
    - 2 * (select count(distinct c.owner_id)::int from public.companies_public c join public.profiles p on p.id = c.owner_id
            where not p.is_bot and p.deleted_at is null and p.last_seen_at > now() - interval '14 days'
              and lower(c.trade) = lower(tr) and lower(c.city) = lower(town) and c.country = cc)
    - (select count(distinct c.owner_id)::int from public.companies_public c join public.profiles p on p.id = c.owner_id
        where not p.is_bot and p.deleted_at is null and p.last_seen_at > now() - interval '14 days'
          and lower(c.city) = lower(town) and c.country = cc) / 4);
$$;

create or replace function private.bot_market_bots(tr text, town text, cc text) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.bot_companies c where c.status = 'open' and lower(c.trade) = lower(tr) and lower(c.city) = lower(town) and c.country = cc;
$$;

create or replace function private.bot_post(cid uuid, dr text, cr text, amt numeric) returns void language plpgsql security definer set search_path = '' as $$
declare e uuid := gen_random_uuid(); a numeric := round(amt, 2);
begin
  if a is null or a <= 0 then return; end if;
  insert into public.bot_ledger (entry, company_id, account, amount) values (e, cid, dr, a), (e, cid, cr, -a);
  update public.bot_companies set
    cash = cash + case when dr = 'cash' then a when cr = 'cash' then -a else 0 end,
    revenue = revenue + case when cr = 'revenue' then a else 0 end,
    costs = costs + case when dr = 'costs' then a else 0 end
   where id = cid;
end $$;

create or replace function private.bot_company_open(uid uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare p public.profiles; b public.bots; t record; cities text[]; town text; k int := 0; n int; trades_n int; cur text; sc numeric; key text; nm text;
        surname text; n_staff int; cid uuid; tname text; wk int;
begin
  select * into p from public.profiles where id = uid;
  select * into b from public.bots where user_id = uid;
  cities := private.bot_cities(p.country_code);
  if cities is null then return false; end if;
  cur := private.market_currency(p.country_code);
  sc := private.currency_scale(cur);
  select count(*) into trades_n from public.bot_trades;
  select count(*) into n from public.bot_companies where owner_id = uid;
  surname := coalesce(nullif(split_part(p.display_name, ' ', 2), ''), p.display_name);
  wk := floor(extract(epoch from now() - p.created_at) / 604800)::int;
  while k < 16 loop
    select x.trade_id, x.words into t from (select bt.trade_id, bt.words, row_number() over (order by bt.trade_id) rn from public.bot_trades bt) x
     where x.rn = 1 + abs(hashtext(uid::text || ':t:' || n || ':' || k)) % trades_n;
    town := cities[1 + abs(hashtext(uid::text || ':c:' || n || ':' || k)) % cardinality(cities)];
    tname := left(private.supply_trade_name(t.trade_id), 40);
    if private.bot_market_bots(tname, town, p.country_code) < private.bot_market_room(tname, town, p.country_code)
       and not exists (select 1 from public.bot_companies c where c.owner_id = uid and c.status <> 'closed' and c.trade_id = t.trade_id and lower(c.city) = lower(town)) then
      key := 'bot-' || b.slot || '-' || n;
      nm := left(surname || ' ' || t.words[1 + abs(hashtext(key)) % cardinality(t.words)], 40);
      n_staff := 2 + abs(hashtext(key || 's')) % 6;
      insert into public.bot_companies (owner_id, company_key, trade_id, trade, name, city, country, currency, staff, price_level, opened_at)
        values (uid, key, t.trade_id, tname, nm, town, p.country_code, cur, n_staff, (abs(hashtext(key)) % 3 - 1)::smallint,
                now() - make_interval(days => least(wk * 7, abs(hashtext(key || 'd')) % 120)))
        returning id into cid;
      perform private.bot_post(cid, 'cash', 'equity', n_staff * 40000 * sc);
      insert into public.companies_public (owner_id, company_key, name, trade, city, country, health, price_level, staff)
        values (uid, key, nm, tname, town, p.country_code, 'new', (abs(hashtext(key)) % 3 - 1)::smallint, n_staff)
        on conflict (owner_id, company_key) do nothing;
      return true;
    end if;
    k := k + 1;
  end loop;
  return false;
end $$;

create or replace function private.bot_company_tick(c public.bot_companies, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare wk int; closing boolean := c.status = 'closing'; base int; n_staff int; sc numeric := private.currency_scale(c.currency); rev numeric; cost numeric;
        ratio numeric; margin numeric; fresh public.bot_companies; h public.company_health;
begin
  if c.last_tick is not null and c.last_tick > now() - interval '50 minutes' then return; end if;
  wk := floor(extract(epoch from now() - c.opened_at) / 604800)::int;
  base := 2 + abs(hashtext(c.company_key || 's')) % 6;
  n_staff := case when closing then greatest(1, least(60, base + wk / 5) - floor(extract(epoch from now() - c.closing_at) / 172800)::int)
                  else least(60, base + wk / 5) end;
  rev := n_staff * 6000 * sc / 168 * (0.85 + (abs(hashtext(c.id::text || hour_key::text)) % 30) / 100.0) * case when closing then 0.5 else 1 end;
  ratio := 0.8 + (abs(hashtext(c.company_key || 'r')) % 16) / 100.0 + ((abs(hashtext(c.id::text || hour_key::text || 'w')) % 5) - 2) / 100.0;
  cost := rev * ratio * case when closing then 1.1 else 1 end;
  perform private.bot_post(c.id, 'cash', 'revenue', rev);
  perform private.bot_post(c.id, 'costs', 'cash', cost);
  select * into fresh from public.bot_companies where id = c.id;
  margin := (fresh.revenue - fresh.costs) / nullif(fresh.revenue, 0);
  h := case when wk < 8 then 'new' when fresh.cash < 0 then 'struggling' when margin >= 0.15 then 'thriving' when margin >= 0.1 then 'growing' else 'steady' end;
  update public.bot_companies set staff = n_staff, last_tick = now() where id = c.id;
  update public.companies_public set health = h, staff = n_staff, price_level = c.price_level, updated_at = now()
   where owner_id = c.owner_id and company_key = c.company_key;
end $$;

create or replace function private.bot_sync_supply(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare offers jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'companyKey', c.company_key, 'companyName', c.name, 'tradeID', c.trade_id, 'lineID', l.line_id, 'currency', c.currency, 'city', c.city,
      'capacity', least(private.supply_player_capacity(), greatest(5, c.staff * 4)), 'priceTier', 1, 'qualityTier', 1,
      'unitValue', round(private.supply_market_price(c.currency) * (0.9 + (abs(hashtext(c.company_key || l.line_id)) % 20) / 100.0), 2))), '[]'::jsonb)
    into offers
    from public.bot_companies c join public.supply_trade_lines l on l.trade_id = c.trade_id
   where c.owner_id = uid and c.status = 'open' and exists (select 1 from private.supply_places() sp where sp.currency = c.currency);
  perform private.bot_act(uid);
  perform public.sync_supply_offers(offers);
end $$;

create or replace function private.bot_company_close(c public.bot_companies) returns void language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; left_cash numeric;
begin
  for l in select * from public.supply_listings s where s.owner_id = c.owner_id and s.company_key = c.company_key and not s.stopped for update loop
    update public.supply_listings set stopped = true where id = l.id;
    perform private.supply_end_contracts(l.id, null, 'stopped');
  end loop;
  update public.supply_contracts set ended_at = now(), end_reason = 'stopped', acknowledged = true
   where buyer_id = c.owner_id and buyer_company_key = c.company_key and ended_at is null;
  begin
    perform private.bot_act(c.owner_id);
    perform public.withdraw_franchise_listing(c.company_key);
  exception when others then
    raise warning 'bot franchise withdraw failed: %', sqlerrm;
  end;
  select cash into left_cash from public.bot_companies where id = c.id;
  perform private.bot_post(c.id, 'equity', 'cash', left_cash);
  update public.bot_companies set status = 'closed', closed_at = now() where id = c.id;
  delete from public.companies_public where owner_id = c.owner_id and company_key = c.company_key;
end $$;

create or replace function private.bot_retire() returns int language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; seen text[] := '{}'; mkt text; n int := 0; live boolean;
begin
  for c in select * from public.bot_companies where status = 'open' order by opened_at desc loop
    mkt := lower(c.trade) || '|' || lower(c.city) || '|' || c.country;
    live := coalesce((select b.active from public.bots b where b.user_id = c.owner_id), false);
    if mkt = any (seen) and live then continue; end if;
    if not live or private.bot_market_bots(c.trade, c.city, c.country) > private.bot_market_room(c.trade, c.city, c.country) then
      update public.bot_companies set status = 'closing', closing_at = now() where id = c.id;
      begin
        perform private.bot_sync_supply(c.owner_id);
      exception when others then
        raise warning 'bot supply sync failed: %', sqlerrm;
      end;
      seen := seen || mkt;
      n := n + 1;
    end if;
  end loop;
  for c in select * from public.bot_companies where status = 'closing' and closing_at < now() - interval '21 days' loop
    perform private.bot_company_close(c);
  end loop;
  return n;
end $$;

create or replace function private.bot_net(uid uuid) returns numeric[] language sql stable security definer set search_path = '' as $$
  select array[
    coalesce(sum((c.cash + greatest(0, c.revenue - c.costs)) * private.market_fx(c.currency)), 0),
    coalesce(sum((c.revenue - c.costs) * private.market_fx(c.currency)), 0)]
    from public.bot_companies c where c.owner_id = uid and c.status <> 'closed';
$$;

create or replace function private.bot_create(slot int) returns void language plpgsql security definer set search_path = '' as $$
declare
  nordic_f text[] := array['Ingrid','Magnus','Sofie','Henrik','Kari','Mikkel','Freja','Eino','Aino','Astrid','Erik','Silje','Isak','Maja','Jakob','Nora'];
  nordic_l text[] := array['Solheim','Berg','Lund','Dahl','Nordby','Holm','Jensen','Virtanen','Korhonen','Haugen','Eriksen','Strand','Bakke','Moen','Hagen','Lindqvist'];
  brit_f text[] := array['Oliver','Priya','Callum','Eleanor','Harriet','Marcus','Tyler','Chloe','Aoife','Noah','Thandi','Daniel','Grace','Owen','Imogen','Rhys'];
  brit_l text[] := array['Whitfield','Shah','Reid','Hughes','Cole','Carter','Bell','Nguyen','Tremblay','Brennan','Dlamini','Mitchell','Fraser','Hale','Pearce','Doyle'];
  fr_f text[] := array['Camille','Julien','Manon','Hugo','Louise','Theo','Lea','Mathis','Chloe','Lucas','Jade','Nathan','Ines','Remi','Alix','Sacha'];
  fr_l text[] := array['Laurent','Moreau','Girard','Bernard','Petit','Roux','Fournier','Lambert','Mercier','Blanc','Garnier','Chevalier','Faure','Lemaire','Perrin','Colin'];
  de_f text[] := array['Lukas','Anna','Jonas','Sanne','Daan','Emma','Felix','Lena','Paul','Sophie','Max','Hanna','Jens','Lotte','Bas','Femke'];
  de_l text[] := array['Schneider','Fischer','Weber','de Vries','Bakker','Wagner','Becker','Hoffmann','Visser','Smit','Meijer','Koch','Richter','Bos','Klein','Wolf'];
  med_f text[] := array['Lucia','Marco','Matteo','Elena','Pablo','Carmen','Beatriz','Diego','Sofia','Luca','Marta','Andres','Giulia','Rafael','Paula','Enzo'];
  med_l text[] := array['Ferrari','Conti','Navarro','Ortega','Santos','Almeida','Rossi','Moretti','Castro','Vega','Serra','Costa','Ricci','Prieto','Lopes','Bianchi'];
  jp_f text[] := array['Haruto','Yuki','Aiko','Kenji','Hana','Ayaka','Ren','Sakura','Daichi','Mio','Takumi','Nanami','Sota','Riko','Yuto','Emi'];
  jp_l text[] := array['Sato','Tanaka','Suzuki','Watanabe','Kobayashi','Yamada','Ito','Nakamura','Kato','Yoshida','Matsuda','Hayashi','Mori','Saito','Ogawa','Fujita'];
  in_f text[] := array['Arjun','Mehul','Ravi','Sana','Anika','Rohan','Priya','Vikram','Neha','Kabir','Ishaan','Divya','Aditya','Meera','Rahul','Tara'];
  in_l text[] := array['Mehta','Kapoor','Iyer','Nair','Rao','Menon','Sharma','Gupta','Reddy','Joshi','Bose','Patel','Chopra','Desai','Banerjee','Malhotra'];
  pl_f text[] := array['Kasia','Tomasz','Piotr','Agnieszka','Marek','Ola','Jakub','Zofia','Pawel','Magda','Lukasz','Ewa','Michal','Natalia','Bartek','Julia'];
  pl_l text[] := array['Nowak','Wisniewski','Kowalczyk','Zielinski','Kaminski','Lewandowski','Wojcik','Szymanski','Dabrowski','Kozlowski','Jankowski','Mazur','Krawczyk','Piotrowski','Grabowski','Pawlak'];
  region int := slot % 8; fnames text[]; lnames text[]; fname text; lname text; nm text; cc text; uid uuid := gen_random_uuid(); k int := 0;
  nw numeric := round(15000 * power(1.19, slot)); days int := 20 + (slot * 37) % 160;
begin
  fnames := case region when 0 then nordic_f when 1 then brit_f when 2 then fr_f when 3 then de_f when 4 then med_f when 5 then jp_f when 6 then in_f else pl_f end;
  lnames := case region when 0 then nordic_l when 1 then brit_l when 2 then fr_l when 3 then de_l when 4 then med_l when 5 then jp_l when 6 then in_l else pl_l end;
  cc := case region when 0 then (array['NO','SE','DK','FI'])[1 + slot % 4] when 1 then (array['UK','IE','US','CA','AU','ZA'])[1 + slot % 6]
             when 2 then 'FR' when 3 then (array['DE','NL'])[1 + slot % 2] when 4 then (array['ES','IT','BR'])[1 + slot % 3] when 5 then 'JP' when 6 then 'IN' else 'PL' end;
  loop
    fname := fnames[1 + abs(hashtext('f' || slot || ':' || k)) % cardinality(fnames)];
    lname := lnames[1 + abs(hashtext('l' || slot || ':' || k)) % cardinality(lnames)];
    nm := private.bot_handle(fname, lname, 'b' || slot || ':' || k);
    exit when private.bot_name_free(nm);
    k := k + 1;
    exit when k > 40;
  end loop;
  insert into auth.users (id, aud, role, banned_until, created_at, updated_at)
    values (uid, 'authenticated', 'authenticated', 'infinity', now(), now());
  insert into public.profiles (id, display_name, avatar_colour, country_code, level, privacy, game_week, trades_completed, created_at,
                               adult_confirmed, is_bot, last_seen_at)
    values (uid, nm, slot % 8, cc, 1 + days * 3 / 14, 'public', days * 3, days * 2 + slot, now() - make_interval(days => days), true, true, now());
  insert into public.bots (user_id, slot) values (uid, slot);
  perform private.bot_dress(uid, nm);
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week)
    values (uid, nw, round(nw * 0.02), days * 3);
end $$;
create or replace function private.bot_actions(p public.profiles, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; h int := abs(hashtext(p.id::text || ':a:' || hour_key)); ln text; lid uuid; fl uuid; club text; ref record; cash_nok numeric; amt bigint;
        au public.auctions; cap numeric; applicant record; sc numeric; fee numeric;
begin
  if h % 6 = 0 then
    begin
      perform private.bot_sync_supply(p.id);
    exception when others then
      raise warning 'bot supply offers failed: %', sqlerrm;
    end;
  end if;

  if h % 3 = 1 then
    for c in select * from public.bot_companies where owner_id = p.id and status = 'open' loop
      for ln in select unnest(t.needs) from public.bot_trades t where t.trade_id = c.trade_id loop
        if exists (select 1 from public.supply_contracts k where k.buyer_id = p.id and k.buyer_company_key = c.company_key and k.line_id = ln and k.ended_at is null) then continue; end if;
        select l.id into lid from public.supply_listings l join public.profiles o on o.id = l.owner_id
         where l.line_id = ln and l.currency = c.currency and not l.stopped and not l.paused and l.owner_id <> p.id and o.deleted_at is null
         order by o.is_bot, hashtext(l.id::text || p.id::text) limit 1;
        if lid is null then continue; end if;
        begin
          perform private.bot_act(p.id);
          perform public.sign_supply_contract(c.company_key, ln, lid, greatest(1, c.staff * 2), c.currency);
        exception when others then
          raise warning 'bot contract failed: %', sqlerrm;
        end;
        exit;
      end loop;
    end loop;
  end if;

  if h % 24 = 2 then
    for c in select * from public.bot_companies where owner_id = p.id and status = 'open' and staff >= 10 and opened_at < now() - interval '140 days' loop
      sc := private.currency_scale(c.currency);
      begin
        perform private.bot_act(p.id);
        perform public.publish_franchise_listing(c.company_key, c.name, c.trade, c.country, round(30000 * sc * (1 + c.staff / 10.0), 2), 0.06, 0.02, 1, 5, 5,
          least(95, 40 + floor(extract(epoch from now() - c.opened_at) / 1209600))::numeric, 60, true);
      exception when others then
        raise warning 'bot franchise listing failed: %', sqlerrm;
      end;
    end loop;
  end if;

  for applicant in select a.id, l.company_key, l.base_fee, a.capital, a.skill, pr.code
                     from public.franchise_applications a join public.franchise_listings l on l.id = a.listing_id join public.profiles pr on pr.id = a.applicant_id
                    where l.owner_id = p.id and a.status = 'pending' and a.created_at < now() - interval '6 hours' loop
    begin
      perform private.bot_act(p.id);
      perform public.answer_franchise_applicant(applicant.company_key, applicant.code, applicant.capital >= applicant.base_fee * 1.2 and applicant.skill >= 45);
    exception when others then
      raise warning 'bot franchise answer failed: %', sqlerrm;
    end;
  end loop;

  if h % 50 = 3 then
    select * into c from public.bot_companies bc where bc.owner_id = p.id and bc.status = 'open' and bc.cash > 0 order by hashtext(bc.id::text || hour_key::text) limit 1;
    if found then
      select l.id into fl from public.franchise_listings l
       where l.active and l.open and l.owner_id <> p.id and lower(l.trade) = lower(c.trade) and (l.country = '' or l.country = c.country) and l.base_fee * 1.2 <= c.cash
       order by hashtext(l.id::text || p.id::text) limit 1;
      if fl is not null then
        begin
          perform private.bot_act(p.id);
          perform public.apply_to_franchise(fl, c.city, c.cash, 50 + abs(hashtext(p.id::text)) % 30, 2 + p.game_week / 52, 24 + abs(hashtext(p.id::text || 'age')) % 30);
        exception when others then
          raise warning 'bot franchise application failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;

  if h % 50 = 4 then
    select * into c from public.bot_companies bc where bc.owner_id = p.id and bc.status = 'open' order by hashtext(bc.id::text || hour_key::text) limit 1;
    if found then
      select k.id into club from public.association_clubs k
       where (k.owner_id is null or k.owner_id <> p.id) and k.min_level <= p.level and (k.region is null or k.region = c.country)
         and (k.trade_name is null or private.assoc_slug(k.trade_name) = private.assoc_slug(c.trade))
       order by hashtext(k.id || p.id::text) limit 1;
      if club is not null then
        begin
          perform private.bot_act(p.id);
          perform public.apply_to_group(club, c.company_key, c.name, c.trade, c.country, '');
        exception when others then
          raise warning 'bot group application failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;

  if h % 25 = 5 then
    select * into c from public.bot_companies bc where bc.owner_id = p.id and bc.status = 'open' limit 1;
    if found then
      select m.kind, m.ref into ref from public.market_refs m where m.kind in ('equipment', 'car') and not m.lux and char_length(m.ref) > 3
       order by hashtext(m.kind || m.ref || p.id::text || hour_key::text) limit 1;
      if ref.ref is not null then
        cap := private.market_ref_cap(ref.kind, ref.ref, c.currency);
        begin
          perform private.bot_act(p.id);
          perform public.market_list(jsonb_build_object('id', 'bot-' || p.id || '-' || hour_key, 'kind', ref.kind, 'ref', ref.ref,
                                       'title', 'Used ' || initcap(replace(ref.ref, '_', ' ')), 'cond', 0.5 + (h % 40) / 100.0, 'age', 1 + h % 8),
                                     round(cap * (0.3 + (h % 30) / 100.0), 2), c.currency);
        exception when others then
          raise warning 'bot market listing failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;

  if h % 16 = 6 and p.level >= 8 then
    select coalesce(sum(c.cash * private.market_fx(c.currency)), 0) into cash_nok from public.bot_companies c where c.owner_id = p.id and c.status = 'open';
    select x.* into au from public.auctions x join public.profiles s on s.id = x.seller_id
     where x.status = 'live' and x.cabinet and x.ends_at > now() and not s.is_bot
     order by hashtext(x.id::text || p.id::text || hour_key::text) limit 1;
    if found then
      amt := private.auction_minimum(au);
      if amt <= cash_nok * 0.2 and amt <= private.auction_max(au.def_id) then
        begin
          perform private.bot_act(p.id);
          perform public.place_bid(au.id, amt, floor(cash_nok)::bigint, 'bot' || md5(p.id::text || hour_key::text || au.id::text));
        exception when others then
          raise warning 'bot bid failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;
end $$;

create or replace function private.bot_companies_run(p public.profiles, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; open_n int; want int; wk int := floor(extract(epoch from now() - p.created_at) / 604800)::int; net numeric[];
begin
  select count(*) into open_n from public.bot_companies where owner_id = p.id and status = 'open';
  want := least(1 + abs(hashtext(p.id::text)) % 3, 1 + wk / 8);
  if open_n < want and (open_n = 0 or abs(hashtext(p.id::text || hour_key::text)) % 24 = 0) then
    perform private.bot_company_open(p.id);
  end if;
  for c in select * from public.bot_companies where owner_id = p.id and status <> 'closed' loop
    perform private.bot_company_tick(c, hour_key);
  end loop;
  net := private.bot_net(p.id);
  update public.leaderboard_entries set net_worth = round(net[1]), trading_result = round(net[2]), updated_at = now() where user_id = p.id;
  if private.bot_awake(p.id) then
    begin
      perform private.bot_actions(p, hour_key);
    exception when others then
      raise warning 'bot actions failed: %', sqlerrm;
    end;
  end if;
end $$;

create or replace function private.bot_target() returns int language sql stable security definer set search_path = '' as $$
  select case when private.fakes_removed() then 0
              else least(40, greatest(0, 36 - (select count(*) / 2 from public.profiles
                                                where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days')::int)) end;
$$;

create or replace function private.bot_quote(l public.exchange_listings, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare cb numeric[]; ref numeric; bot uuid; held bigint; px numeric; qty bigint; budget numeric; min_ask numeric; max_bid numeric; o record;
begin
  for o in select x.id, x.trader_id from public.exchange_orders x join public.profiles p on p.id = x.trader_id and p.is_bot
            where x.listing_id = l.id and x.status = 'open' loop
    begin
      perform private.bot_act(o.trader_id);
      perform public.cancel_exchange_order(o.id);
    exception when others then
      raise warning 'bot cancel failed: %', sqlerrm;
    end;
  end loop;
  cb := private.exchange_close_bounds(l);
  ref := least(greatest(coalesce(private.exchange_last_price(l.id), private.exchange_nav(l)), cb[1]), cb[2]);
  select min(price) into min_ask from public.exchange_orders where listing_id = l.id and status = 'open' and side = 'sell';
  select max(price) into max_bid from public.exchange_orders where listing_id = l.id and status = 'open' and side = 'buy';
  select b.user_id into bot from public.bots b where b.active and not b.supplier and not b.collector
   order by hashtext(b.user_id::text || l.id::text || hour_key::text) limit 1;
  if bot is null then return; end if;
  px := round(least(greatest(ref * 0.97, cb[1]), cb[2]), 4);
  budget := l.value * 0.01 - coalesce((select sum(t.shares * t.price) from public.exchange_trades t join public.profiles p on p.id = t.buyer_id and p.is_bot
                                        where t.listing_id = l.id and t.traded_at > now() - interval '24 hours'), 0);
  qty := least(floor(l.total_shares * 0.002)::bigint, floor(greatest(0, budget) / px)::bigint,
               floor(l.total_shares * 0.15)::bigint - coalesce((select shares from public.exchange_holdings where listing_id = l.id and owner_id = bot), 0),
               private.exchange_buyable(l, bot));
  if qty >= 1 and (min_ask is null or px < min_ask) then
    begin
      perform private.bot_act(bot);
      perform public.place_exchange_order(l.id, 'buy', qty, px, l.currency);
    exception when others then
      raise warning 'bot buy quote failed: %', sqlerrm;
    end;
  end if;
  select h.owner_id, h.shares into bot, held from public.exchange_holdings h join public.profiles p on p.id = h.owner_id and p.is_bot
   where h.listing_id = l.id and h.shares > 0 order by h.shares desc limit 1;
  if bot is not null then
    px := round(least(greatest(ref * 1.03, cb[1]), cb[2]), 4);
    if held >= 1 and (max_bid is null or px > max_bid) then
      begin
        perform private.bot_act(bot);
        perform public.place_exchange_order(l.id, 'sell', held, px, l.currency);
      exception when others then
        raise warning 'bot sell quote failed: %', sqlerrm;
      end;
    end if;
  end if;
end $$;

create or replace function private.bot_tick() returns int language plpgsql security definer set search_path = '' as $$
declare target int := private.bot_target(); b public.bots; p public.profiles; hour_key bigint := floor(extract(epoch from now()) / 3600)::bigint;
        l public.exchange_listings; n int := 0; wk int;
begin
  begin
    perform private.supply_fill();
  exception when others then
    raise warning 'supply_fill failed: %', sqlerrm;
  end;
  if private.fakes_removed() then return 0; end if;
  perform private.bot_ensure(target);
  update public.bots set active = slot < target where not supplier and not collector;
  for b in select * from public.bots where active and not supplier and not collector order by slot loop
    select * into p from public.profiles where id = b.user_id;
    wk := floor(extract(epoch from now() - p.created_at) / 86400 * 3)::int;
    update public.profiles set game_week = wk, level = 1 + wk / 14, trades_completed = greatest(trades_completed, wk * 2 / 3),
           last_seen_at = case when private.bot_awake(p.id) then now() else last_seen_at end
     where id = p.id returning * into p;
    update public.leaderboard_entries set game_week = wk where user_id = p.id;
    begin
      perform private.bot_companies_run(p, hour_key);
    exception when others then
      raise warning 'bot companies failed: %', sqlerrm;
    end;
    begin
      perform private.bot_events(b, p, hour_key);
    exception when others then
      raise warning 'bot events failed: %', sqlerrm;
    end;
    n := n + 1;
  end loop;
  begin
    perform private.bot_trade(hour_key);
  exception when others then
    raise warning 'bot trade failed: %', sqlerrm;
  end;
  perform private.bot_retire();
  for l in select * from public.exchange_listings where delisted_at is null and not exists (select 1 from public.profiles o where o.id = owner_id and o.is_bot) loop
    perform private.bot_quote(l, hour_key);
  end loop;
  perform private.bot_act(null);
  return n;
end $$;

create or replace function private.market_competitor_json(viewer uuid, c public.companies_public, p public.profiles, near boolean) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare shown boolean;
begin
  shown := p.privacy = 'public' or (p.privacy = 'friends' and private.are_friends(viewer, p.id));
  return jsonb_build_object(
    'id', md5(c.owner_id::text || ':' || c.company_key), 'companyKey', c.company_key,
    'name', c.name, 'trade', c.trade, 'city', c.city, 'countryCode', c.country, 'health', c.health, 'sameCity', near,
    'priceLevel', c.price_level, 'staff', c.staff,
    'owner', case when shown then jsonb_build_object('id', p.id, 'code', p.code, 'displayName', p.display_name, 'avatarColour', p.avatar_colour,
                                                    'avatarLook', p.avatar_look)
                  else 'null'::jsonb end);
end $$;

create or replace function public.market_competitors(p_trade text, p_city text, p_country text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); tr text := trim(coalesce(p_trade, '')); town text := trim(coalesce(p_city, ''));
        cc text := upper(trim(coalesce(p_country, '')));
begin
  if char_length(tr) not between 1 and 40 or char_length(town) > 60 or cc !~ '^[A-Z]{2}$' then raise exception 'invalid_market' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'market_competitors', 400);
  return coalesce((select jsonb_agg(private.market_competitor_json(uid, x.c, x.p, x.near) order by x.near desc, x.rank desc, x.nm)
    from (select c, p, lower(c.city) = lower(town) as near, c.name as nm,
                 case c.health when 'thriving' then 4 when 'growing' then 3 when 'steady' then 2 when 'new' then 1 else 0 end as rank
            from public.companies_public c join public.profiles p on p.id = c.owner_id
           where p.deleted_at is null and c.owner_id <> uid and lower(c.trade) = lower(tr) and c.country = cc
             and not private.is_blocked_between(uid, c.owner_id)
           order by lower(c.city) = lower(town) desc, c.updated_at desc
           limit 30) x), '[]'::jsonb);
end $$;

create or replace function public.heartbeat() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); online int; total int; by_country jsonb;
begin
  update public.profiles set last_seen_at = now() where id = uid and (last_seen_at is null or last_seen_at < now() - interval '45 seconds');
  perform private.run_due_jobs();
  select count(*) filter (where (not is_bot and last_seen_at > now() - interval '10 minutes') or (is_bot and private.bot_awake(id))),
         count(*)
    into online, total
    from public.profiles p where p.deleted_at is null and p.adult_confirmed and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active));
  select coalesce(jsonb_object_agg(x.country_code, x.n), '{}'::jsonb) into by_country
    from (select p.country_code, count(*) as n from public.profiles p
           where not p.is_bot and p.deleted_at is null and p.adult_confirmed and p.country_code is not null and p.last_seen_at > now() - interval '14 days'
           group by p.country_code) x;
  return jsonb_build_object('online', online, 'players', total, 'now', extract(epoch from now()), 'activeByCountry', by_country);
end $$;

drop function if exists public.admin_remove_fake_players(text);

revoke execute on all functions in schema public from public, anon;
revoke execute on function private.market_competitor_json(uuid, public.companies_public, public.profiles, boolean) from public, anon, authenticated;
grant execute on function public.market_competitors(text, text, text), public.heartbeat() to authenticated;

$mig0072$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0072', 'bot_companies');
    raise notice 'applied 0072';
  else
    raise notice 'already applied 0072';
  end if;
end $run0072$;

do $run0073$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0073') then
    execute $mig0073$
create table if not exists public.desk_prices (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  product text not null check (char_length(product) between 1 and 40),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  unit_price numeric(18, 2) not null check (unit_price > 0 and unit_price <= 1000000000),
  stock int not null default 0 check (stock >= 0 and stock <= 100000000),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_key, product)
);

create table if not exists public.desk_requests (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'goods' check (kind in ('goods', 'volume', 'account')),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  seller_key text not null check (char_length(seller_key) between 1 and 64),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  buyer_key text not null check (char_length(buyer_key) between 1 and 64),
  buyer_name text not null check (char_length(buyer_name) between 1 and 60),
  product text not null default '' check (char_length(product) <= 40),
  currency text check (currency is null or currency ~ '^[A-Z]{3}$'),
  quantity int not null default 0 check (quantity between 0 and 1000000),
  price numeric(18, 2) check (price is null or (price > 0 and price <= 1000000000)),
  counter_price numeric(18, 2) check (counter_price is null or (counter_price > 0 and counter_price <= 1000000000)),
  delivery_days int not null default 7 check (delivery_days between 1 and 60),
  units numeric(8, 1) not null default 0 check (units >= 0 and units <= 100000),
  discount numeric(4, 2) not null default 0 check (discount between -0.2 and 0.4),
  weeks int not null default 0 check (weeks between 0 and 156),
  pay_weeks int not null default 0 check (pay_weeks between 0 and 26),
  reliability numeric(3, 2) not null default 0.8 check (reliability between 0 and 1),
  share numeric(3, 2) not null default 0 check (share between 0 and 0.3),
  trade text not null default '' check (char_length(trade) <= 40),
  status text not null default 'pending' check (status in ('pending', 'countered', 'accepted', 'delivered', 'declined', 'expired', 'short')),
  delivered_units int not null default 0 check (delivered_units >= 0),
  buyer_cash numeric(18, 2) not null default 0,
  cash_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  changed_at timestamptz not null default now(),
  answered_at timestamptz,
  due_at timestamptz,
  delivered_at timestamptz,
  seller_seen_at timestamptz,
  buyer_seen_at timestamptz not null default now(),
  check (seller_id <> buyer_id),
  check ((kind = 'goods' and quantity >= 1 and price is not null and currency is not null and product <> '')
      or (kind = 'volume' and units >= 1 and weeks >= 1)
      or (kind = 'account' and share > 0 and trade <> ''))
);
create index if not exists desk_requests_seller on public.desk_requests (seller_id, seller_key, status);
create index if not exists desk_requests_buyer on public.desk_requests (buyer_id, status);
create unique index if not exists desk_request_open on public.desk_requests (buyer_id, buyer_key, seller_id, seller_key, kind, product) where status in ('pending', 'countered');

alter table public.desk_prices enable row level security;
alter table public.desk_requests enable row level security;
revoke all on public.desk_prices, public.desk_requests from anon, authenticated;
grant select on public.desk_prices, public.desk_requests to authenticated;
drop policy if exists desk_prices_open on public.desk_prices;
create policy desk_prices_open on public.desk_prices for select to authenticated using (true);
drop policy if exists desk_requests_party on public.desk_requests;
create policy desk_requests_party on public.desk_requests for select to authenticated using (seller_id = auth.uid() or buyer_id = auth.uid());

drop function if exists public.make_order_request(text, text, uuid, text, text, numeric, numeric, int, int, numeric, numeric);
drop function if exists public.answer_order_request(uuid, boolean);
drop function if exists public.order_requests_inbox();
drop function if exists public.ack_order_requests(uuid[], uuid[]);
drop function if exists private.bot_order_requests(bigint);
drop function if exists private.order_request_expire();
drop table if exists public.order_requests;

create or replace function private.desk_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.desk_requests set status = 'expired', answered_at = now(), changed_at = clock_timestamp()
   where status in ('pending', 'countered') and created_at < now() - interval '7 days';
  update public.desk_requests set status = 'short', answered_at = now(), changed_at = clock_timestamp()
   where status = 'accepted' and kind = 'goods' and due_at < now() - interval '14 days';
end $$;

create or replace function private.desk_bot_cash(p_bot uuid, p_key text, p_currency text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select round(greatest(0, c.cash) * private.market_fx(c.currency) / private.market_fx(p_currency), 2)
                     from public.bot_companies c where c.owner_id = p_bot and c.company_key = p_key and c.status = 'open'), 0);
$$;

create or replace function public.set_desk_price(p_company_key text, p_product text, p_currency text, p_price numeric, p_stock int) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_product is null or char_length(p_product) not between 1 and 40
     or coalesce(p_currency, '') !~ '^[A-Z]{3}$' or p_price is null or p_price <= 0 or p_price > 1000000000 or p_stock is null or p_stock < 0 or p_stock > 100000000 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_price', 200);
  insert into public.desk_prices (owner_id, company_key, product, currency, unit_price, stock)
    values (uid, p_company_key, p_product, p_currency, round(p_price, 2), p_stock)
    on conflict (owner_id, company_key, product) do update set currency = excluded.currency, unit_price = excluded.unit_price, stock = excluded.stock, updated_at = now();
end $$;

create or replace function public.remove_desk_price(p_company_key text, p_product text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  delete from public.desk_prices where owner_id = uid and company_key = p_company_key and product = p_product;
  update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp()
   where seller_id = uid and seller_key = p_company_key and kind = 'goods' and product = p_product and status in ('pending', 'countered');
end $$;

create or replace function public.report_desk_cash(p_company_key text, p_cash numeric, p_currency text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_cash is null or p_cash < 0 or p_cash > 1000000000000 or coalesce(p_currency, '') !~ '^[A-Z]{3}$' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.desk_requests r set buyer_cash = round(p_cash * private.market_fx(p_currency) / private.market_fx(r.currency), 2), cash_at = now()
   where r.buyer_id = uid and r.buyer_key = p_company_key and r.kind = 'goods' and r.status in ('pending', 'countered', 'accepted');
end $$;

create or replace function public.send_desk_request(p_kind text, p_seller uuid, p_seller_key text, p_buyer_key text, p_product text, p_quantity int, p_price numeric,
    p_days int, p_units numeric, p_discount numeric, p_weeks int, p_pay int, p_reliability numeric, p_share numeric, p_trade text, p_cash numeric) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); me public.companies_public; l public.desk_prices; made uuid;
begin
  if p_kind not in ('goods', 'volume', 'account') or p_seller is null or coalesce(p_seller_key, '') = '' or coalesce(p_buyer_key, '') = '' then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_seller = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_request', 60);
  perform private.desk_expire();
  if private.is_blocked_between(uid, p_seller) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  select * into me from public.companies_public where owner_id = uid and company_key = p_buyer_key;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.companies_public c join public.profiles p on p.id = c.owner_id
                  where c.owner_id = p_seller and c.company_key = p_seller_key and p.deleted_at is null) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if (select count(*) from public.desk_requests where buyer_id = uid and status in ('pending', 'countered')) >= 30 then raise exception 'too_many_requests' using errcode = 'P0001'; end if;
  if exists (select 1 from public.desk_requests where buyer_id = uid and buyer_key = p_buyer_key and seller_id = p_seller and seller_key = p_seller_key
                and kind = p_kind and product = coalesce(case when p_kind = 'goods' then p_product end, '') and status in ('pending', 'countered')) then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if p_kind = 'goods' then
    if p_quantity is null or p_quantity not between 1 and 1000000 or p_price is null or p_price <= 0 or p_days is null or p_days not between 1 and 60
       or p_cash is null or p_cash < 0 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    select * into l from public.desk_prices where owner_id = p_seller and company_key = p_seller_key and product = p_product;
    if not found then raise exception 'no_price' using errcode = 'P0001'; end if;
    if p_price < l.unit_price * 0.5 or p_price > l.unit_price * 2 then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if p_cash < round(p_price * p_quantity, 2) then raise exception 'buyer_short' using errcode = 'P0001'; end if;
    insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, delivery_days, buyer_cash)
      values ('goods', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), p_product, l.currency, p_quantity, round(p_price, 2), p_days, round(p_cash, 2))
      returning id into made;
  else
    if (select count(*) from public.desk_requests where seller_id = p_seller and seller_key = p_seller_key and kind <> 'goods' and status = 'pending') >= 3 then
      raise exception 'requests_full' using errcode = 'P0001';
    end if;
    if p_kind = 'volume' then
      if p_units is null or p_units < 1 or p_units > 100000 or p_weeks is null or p_weeks not between 1 and 156 or p_pay is null or p_pay not between 0 and 26
         or p_discount is null or p_discount not between -0.2 and 0.4 or p_reliability is null or p_reliability not between 0 and 1 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, units, discount, weeks, pay_weeks, reliability)
        values ('volume', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), round(p_units, 1), round(p_discount, 2), p_weeks, p_pay, round(p_reliability, 2))
        returning id into made;
    else
      if p_share is null or p_share <= 0 or p_share > 0.3 or coalesce(p_trade, '') = '' or char_length(p_trade) > 40 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, share, trade)
        values ('account', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), round(p_share, 2), p_trade)
        returning id into made;
    end if;
  end if;
  perform private.pulse('u:' || p_seller::text, 'desk', made::text);
  return made;
end $$;

create or replace function public.answer_desk_request(p_request uuid, p_action text, p_counter numeric default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests;
begin
  perform private.desk_expire();
  select * into r from public.desk_requests where id = p_request and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status not in ('pending', 'countered') then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if p_action = 'decline' then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  elsif p_action = 'counter' then
    if r.kind <> 'goods' or r.status <> 'pending' or p_counter is null or p_counter <= 0 or p_counter > 1000000000 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.desk_prices where owner_id = uid and company_key = r.seller_key and product = r.product
                    and p_counter between unit_price * 0.5 and unit_price * 2) then
      raise exception 'outside_band' using errcode = 'P0001';
    end if;
    update public.desk_requests set status = 'countered', counter_price = round(p_counter, 2), answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  elsif p_action = 'accept' then
    if r.status <> 'pending' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    perform private.require_free(uid, 'trade');
    if private.is_blocked_between(uid, r.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
    if r.kind = 'goods' and (r.buyer_cash < round(r.price * r.quantity, 2) or r.cash_at < now() - interval '3 days') then
      update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
      perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
    update public.desk_requests set status = 'accepted', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp(),
           due_at = case when kind = 'goods' then now() + make_interval(days => delivery_days) end
     where id = r.id;
  else
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', (select status from public.desk_requests where id = r.id), 'repeated', false);
end $$;

create or replace function public.accept_desk_counter(p_request uuid, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests;
begin
  perform private.desk_expire();
  select * into r from public.desk_requests where id = p_request and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'countered' then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if not p_accept then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp() where id = r.id;
  elsif r.buyer_cash < round(r.counter_price * r.quantity, 2) or r.cash_at < now() - interval '3 days' then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp() where id = r.id;
  else
    update public.desk_requests set status = 'accepted', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp(),
           due_at = now() + make_interval(days => delivery_days)
     where id = r.id;
  end if;
  perform private.pulse('u:' || r.seller_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', (select status from public.desk_requests where id = r.id), 'repeated', false);
end $$;

create or replace function public.deliver_desk_request(p_request uuid, p_units int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; unit numeric; total numeric; seller_name text; buyer_bot boolean; bc record;
begin
  select * into r from public.desk_requests where id = p_request and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'accepted' or r.kind <> 'goods' then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if p_units is null or p_units < 1 or p_units > r.quantity then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  unit := coalesce(r.counter_price, r.price);
  total := round(unit * p_units, 2);
  select is_bot into buyer_bot from public.profiles where id = r.buyer_id;
  if buyer_bot then
    select c.id, c.currency into bc from public.bot_companies c where c.owner_id = r.buyer_id and c.company_key = r.buyer_key and c.status = 'open'
       and c.cash * private.market_fx(c.currency) >= total * private.market_fx(r.currency) for update;
    if not found then
      update public.desk_requests set status = 'short', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
  elsif r.buyer_cash < total then
    update public.desk_requests set status = 'short', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
    perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
    return jsonb_build_object('status', 'buyer_short', 'repeated', false);
  end if;
  seller_name := coalesce((select name from public.companies_public where owner_id = uid and company_key = r.seller_key), private.display_name(uid));
  update public.desk_prices set stock = greatest(0, stock - p_units), updated_at = now() where owner_id = uid and company_key = r.seller_key and product = r.product;
  update public.desk_requests set status = 'delivered', delivered_at = now(), delivered_units = p_units, changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  update public.desk_requests set buyer_cash = greatest(0, buyer_cash - total) where buyer_id = r.buyer_id and buyer_key = r.buyer_key and status in ('pending', 'countered', 'accepted');
  perform private.settle(uid, total, r.currency, 'desk_sale', r.id::text, 'Sold ' || p_units || ' ' || r.product || ' to ' || r.buyer_name,
    jsonb_build_object('requestID', r.id, 'product', r.product, 'units', p_units, 'unitPrice', unit, 'companyKey', r.seller_key, 'buyer', r.buyer_name));
  if buyer_bot then
    perform private.bot_post(bc.id, 'costs', 'cash', round(total * private.market_fx(r.currency) / private.market_fx(bc.currency), 2));
  else
    perform private.settle(r.buyer_id, -total, r.currency, 'desk_purchase', r.id::text, 'Bought ' || p_units || ' ' || r.product || ' from ' || seller_name,
      jsonb_build_object('requestID', r.id, 'product', r.product, 'units', p_units, 'unitPrice', unit, 'companyKey', r.buyer_key, 'seller', seller_name));
  end if;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', 'delivered', 'units', p_units, 'total', total, 'repeated', false);
end $$;

create or replace function public.desk_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', q.id, 'role', q.role, 'kind', q.kind, 'status', q.status, 'companyKey', q.mine, 'partyKey', q.party, 'otherName', q.other, 'fromBot', q.bot,
      'product', q.product, 'currency', q.currency, 'quantity', q.quantity, 'price', q.price, 'counter', q.counter_price, 'days', q.delivery_days,
      'units', q.units, 'discount', q.discount, 'weeks', q.weeks, 'payWeeks', q.pay_weeks, 'reliability', q.reliability, 'share', q.share, 'trade', q.trade,
      'delivered', q.delivered_units) order by q.changed_at)
    from (select r.*, 'seller' as role, r.seller_key as mine, r.buyer_id::text || ':' || r.buyer_key as party, r.buyer_name as other, bp.is_bot as bot
            from public.desk_requests r join public.profiles bp on bp.id = r.buyer_id
           where r.seller_id = uid and (r.seller_seen_at is null or r.seller_seen_at < r.changed_at) and bp.deleted_at is null
          union all
          select r.*, 'buyer', r.buyer_key, r.seller_id::text || ':' || r.seller_key,
                 coalesce((select c.name from public.companies_public c where c.owner_id = r.seller_id and c.company_key = r.seller_key), private.display_name(r.seller_id)), sp.is_bot
            from public.desk_requests r join public.profiles sp on sp.id = r.seller_id
           where r.buyer_id = uid and r.buyer_seen_at < r.changed_at
          order by changed_at limit 100) q), '[]'::jsonb);
end $$;

create or replace function public.ack_desk_inbox(p_ids uuid[]) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if coalesce(cardinality(p_ids), 0) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.desk_requests set seller_seen_at = clock_timestamp() where seller_id = uid and id = any (coalesce(p_ids, '{}'));
  update public.desk_requests set buyer_seen_at = clock_timestamp() where buyer_id = uid and id = any (coalesce(p_ids, '{}'));
end $$;

create or replace function public.desk_price_lists(p_seller uuid default null, p_company_key text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('seller', d.owner_id, 'sellerName', private.display_name(d.owner_id), 'companyKey', d.company_key,
                    'companyName', coalesce(c.name, ''), 'product', d.product, 'currency', d.currency, 'price', d.unit_price, 'stock', d.stock) order by d.product, d.unit_price)
                     from (select x.* from public.desk_prices x join public.profiles p on p.id = x.owner_id
                            where x.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, x.owner_id)
                              and (p_seller is null or x.owner_id = p_seller) and (p_company_key is null or x.company_key = p_company_key)
                              and x.updated_at > now() - interval '14 days'
                            order by x.updated_at desc limit 300) d
                     left join public.companies_public c on c.owner_id = d.owner_id and c.company_key = d.company_key), '[]'::jsonb);
end $$;

create or replace function private.bot_desk(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare l public.desk_prices; t public.companies_public; r public.desk_requests; b public.bots; bc public.bot_companies; salt text; made int := 0;
        rate numeric := private.bot_offer_rate(0.04); qty int; price numeric; account boolean; cash numeric;
        catalog text[] := array['cleaning', 'hardware', 'trucking', 'courier', 'bakery', 'brewery', 'farm', 'furniture', 'webdev', 'mktg', 'staffing', 'law', 'acctfirm', 'engcons', 'factory'];
        terms int[] := array[4, 8, 13]; pays int[] := array[0, 2, 4];
begin
  perform private.desk_expire();
  update public.desk_requests q set buyer_cash = private.desk_bot_cash(q.buyer_id, q.buyer_key, q.currency), cash_at = now()
   where q.kind = 'goods' and q.status in ('pending', 'countered', 'accepted') and exists (select 1 from public.profiles p where p.id = q.buyer_id and p.is_bot);

  for l in select d.* from public.desk_prices d join public.profiles o on o.id = d.owner_id
            where not o.is_bot and o.deleted_at is null and d.stock > 0 and d.updated_at > now() - interval '7 days' loop
    salt := l.owner_id::text || ':' || l.company_key || ':' || l.product || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 10000 then continue; end if;
    if (select count(*) from public.desk_requests q join public.profiles p on p.id = q.buyer_id
         where q.seller_id = l.owner_id and q.seller_key = l.company_key and q.status = 'pending' and p.is_bot) >= 2 then continue; end if;
    select c.* into bc from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
     where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, l.owner_id)
       and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
     order by hashtext(salt || c.id::text) limit 1;
    if not found then continue; end if;
    qty := 1 + abs(hashtext(salt || 'qty')) % greatest(1, least(l.stock, 40));
    price := round(l.unit_price * (0.85 + (abs(hashtext(salt || 'price')) % 21) / 100.0), 2);
    cash := private.desk_bot_cash(bc.owner_id, bc.company_key, l.currency);
    if cash < price * qty then continue; end if;
    begin
      perform private.bot_act(bc.owner_id);
      perform public.send_desk_request('goods', l.owner_id, l.company_key, bc.company_key, l.product, qty, price, 7 * (1 + abs(hashtext(salt || 'days')) % 3),
                                       0, 0, 0, 0, 0.8, 0, '', cash);
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for t in select c.* from public.companies_public c join public.profiles o on o.id = c.owner_id
            where not o.is_bot and o.deleted_at is null and o.adult_confirmed and o.last_seen_at > now() - interval '14 days'
              and not exists (select 1 from public.desk_prices d where d.owner_id = c.owner_id and d.company_key = c.company_key) loop
    salt := t.owner_id::text || ':' || t.company_key || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 7500 then continue; end if;
    if (select count(*) from public.desk_requests where seller_id = t.owner_id and seller_key = t.company_key and kind <> 'goods' and status = 'pending') >= 2 then continue; end if;
    select c.* into bc from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
     where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, t.owner_id)
       and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
     order by hashtext(salt || c.id::text) limit 1;
    if not found then continue; end if;
    account := abs(hashtext(salt || 'kind')) % 10 < 3;
    begin
      perform private.bot_act(bc.owner_id);
      if account then
        perform public.send_desk_request('account', t.owner_id, t.company_key, bc.company_key, '', 0, null, 7, 0, 0, 0, 0, 0.8,
                                         0.08 + (abs(hashtext(salt || 'share')) % 21) / 100.0, catalog[1 + abs(hashtext(salt || 'trade')) % cardinality(catalog)], 0);
      else
        perform public.send_desk_request('volume', t.owner_id, t.company_key, bc.company_key, '', 0, null, 7, 2 + abs(hashtext(salt || 'units')) % 11,
                                         0.02 + (abs(hashtext(salt || 'disc')) % 11) / 100.0, terms[1 + abs(hashtext(salt || 'weeks')) % 3],
                                         pays[1 + abs(hashtext(salt || 'pay')) % 3], 0.5 + (abs(hashtext(salt || 'rel')) % 51) / 100.0, 0, '', 0);
      end if;
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.buyer_id
            where q.status = 'countered' and p.is_bot and q.answered_at < now() - interval '1 hour' loop
    begin
      perform private.bot_act(r.buyer_id);
      perform public.accept_desk_counter(r.id, r.counter_price <= r.price * (1.04 + (abs(hashtext(r.id::text || 'take')) % 9) / 100.0));
    exception when others then
      raise warning 'bot counter answer failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.seller_id
            where q.status = 'pending' and p.is_bot and q.created_at < now() - interval '2 hours' loop
    begin
      perform private.bot_act(r.seller_id);
      perform public.answer_desk_request(r.id, case when abs(hashtext(r.id::text || 'yes')) % 10 < 6 then 'accept' else 'decline' end, null);
    exception when others then
      raise warning 'bot desk answer failed: %', sqlerrm;
    end;
  end loop;
  return made;
end $$;

create or replace function private.bot_trade(hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.bot_company_offers(hour_key);
  perform private.bot_desk(hour_key);
end $$;

revoke all on function public.set_desk_price(text, text, text, numeric, int), public.remove_desk_price(text, text), public.report_desk_cash(text, numeric, text),
  public.send_desk_request(text, uuid, text, text, text, int, numeric, int, numeric, numeric, int, int, numeric, numeric, text, numeric),
  public.answer_desk_request(uuid, text, numeric), public.accept_desk_counter(uuid, boolean), public.deliver_desk_request(uuid, int),
  public.desk_inbox(), public.ack_desk_inbox(uuid[]), public.desk_price_lists(uuid, text) from public, anon;
grant execute on function public.set_desk_price(text, text, text, numeric, int), public.remove_desk_price(text, text), public.report_desk_cash(text, numeric, text),
  public.send_desk_request(text, uuid, text, text, text, int, numeric, int, numeric, numeric, int, int, numeric, numeric, text, numeric),
  public.answer_desk_request(uuid, text, numeric), public.accept_desk_counter(uuid, boolean), public.deliver_desk_request(uuid, int),
  public.desk_inbox(), public.ack_desk_inbox(uuid[]), public.desk_price_lists(uuid, text) to authenticated;

$mig0073$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0073', 'sales_desk');
    raise notice 'applied 0073';
  else
    raise notice 'already applied 0073';
  end if;
end $run0073$;

do $run0074$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0074') then
    execute $mig0074$
create or replace function public.answer_company_offer(p_offer uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; tax numeric; bcc text; buyer_name text; seller_name text;
  buyer_bot boolean; ledger boolean := to_regclass('public.bot_ledger') is not null; bc record; need numeric; stake boolean;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  if not p_accept then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'declined', 'repeated', false);
  end if;
  perform private.require_free(uid, 'trade');
  if l.status <> 'open' then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, o.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, o.buyer_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if o.price < l.value * private.rule_num('band.startup_low') - 0.005 or o.price > l.value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select country_code, is_bot into bcc, buyer_bot from public.profiles where id = o.buyer_id;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  if buyer_bot and ledger then
    select c.id, c.currency into bc from public.bot_companies c
     where c.owner_id = o.buyer_id and c.status = 'open' and c.cash * private.market_fx(c.currency) >= (o.price + tax) * private.market_fx(l.currency)
     order by c.cash * private.market_fx(c.currency) desc limit 1 for update of c;
    if not found then
      update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
  elsif o.buyer_cash < o.price + tax or o.cash_at < now() - interval '3 days' then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'buyer_short', 'repeated', false);
  end if;
  buyer_name := private.display_name(o.buyer_id);
  seller_name := private.display_name(uid);
  update public.company_offers set status = 'accepted', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
  update public.company_offers set status = 'declined', answered_at = now() where listing_id = l.id and status = 'pending';
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  stake := l.share < 1;
  perform private.settle(uid, o.price, l.currency, case when stake then 'company_stake_sale' else 'company_sale' end, o.id::text,
    case when stake then 'Sold ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name else 'Sold ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('listingKey', l.company_key, 'price', o.price, 'buyer', buyer_name, 'name', l.company_name, 'share', l.share));
  if buyer_bot and ledger then
    need := round((o.price + tax) * private.market_fx(l.currency) / private.market_fx(bc.currency), 2);
    perform private.bot_post(bc.id, 'equity', 'cash', need);
  elsif stake then
    perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_stake_purchase', o.id::text,
      'Bought ' || round(l.share * 100) || '% of ' || l.company_name || ' from ' || seller_name,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'share', l.share));
  else
    perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_purchase', o.id::text, 'Bought ' || l.company_name || ' from ' || seller_name,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'snapshot', l.snapshot));
  end if;
  perform private.treasury_post(bcc, tax, 'company_transfer_tax', l.id::text);
  update public.company_offers set buyer_cash = greatest(0, buyer_cash - o.price - tax) where buyer_id = o.buyer_id and status = 'pending';
  return jsonb_build_object('status', 'accepted', 'price', o.price, 'repeated', false);
end $$;

revoke execute on function public.answer_company_offer(uuid, boolean) from public, anon;
grant execute on function public.answer_company_offer(uuid, boolean) to authenticated;

$mig0074$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0074', 'bot_buyers_pay');
    raise notice 'applied 0074';
  else
    raise notice 'already applied 0074';
  end if;
end $run0074$;

do $run0075$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0075') then
    execute $mig0075$
create function private.same_person(a uuid, b uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select a is not null and b is not null and (a = b or exists (
    select 1 from auth.identities x join auth.identities y
      on y.provider = x.provider and coalesce(y.provider_id, y.identity_data ->> 'sub') = coalesce(x.provider_id, x.identity_data ->> 'sub')
    where x.user_id = a and y.user_id = b and x.provider in ('apple', 'google')
      and coalesce(x.provider_id, x.identity_data ->> 'sub') is not null));
$$;

create function private.bot_release_name(bot uuid) returns void language plpgsql security definer set search_path = '' as $$
declare nm text; k int := 0;
begin
  loop
    nm := 'Player ' || upper(substr(md5(bot::text || ':' || k::text || clock_timestamp()::text), 1, 4));
    k := k + 1;
    exit when private.bot_name_free(nm) or k > 40;
  end loop;
  delete from public.username_reservations where owner_id = bot;
  update public.profiles set username = null, display_name = nm where id = bot and is_bot;
end $$;

create or replace function private.username_state(uid uuid, n text) returns text language plpgsql stable security definer set search_path = '' as $$
declare k text := lower(coalesce(n, ''));
begin
  if not private.username_ok(n) then return 'invalid'; end if;
  if exists (
    select 1 from public.username_reservations r
      join public.profiles p on p.id = r.owner_id and p.deleted_at is null and not p.is_bot
     where r.name_key = k and not private.same_person(uid, r.owner_id)
  ) then return 'taken'; end if;
  if exists (
    select 1 from public.profiles p
     where p.deleted_at is null and not p.is_bot and p.id <> uid
       and (lower(p.display_name) = k or lower(p.username) = k)
       and not private.same_person(uid, p.id)
  ) then return 'taken'; end if;
  return 'ok';
end $$;

create or replace function public.claim_username(p_username text) returns text language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n text := btrim(p_username); k text; st text; b record; held uuid;
begin
  st := private.username_state(uid, n);
  if st <> 'ok' then return st; end if;
  k := lower(n);
  begin
    for b in select id from public.profiles
              where is_bot and (lower(display_name) = k or lower(username) = k
                                or id in (select owner_id from public.username_reservations where name_key = k))
              order by id for update loop
      perform private.bot_release_name(b.id);
    end loop;
    select owner_id into held from public.username_reservations where name_key = k for update;
    if found and held <> uid then
      if not private.same_person(uid, held) and exists (select 1 from public.profiles where id = held and deleted_at is null and not is_bot) then
        return 'taken';
      end if;
      update public.profiles set username = null where id = held and lower(username) = k;
      delete from public.username_reservations where name_key = k and owner_id = held;
    end if;
    insert into public.username_reservations (name_key, owner_id) values (k, uid) on conflict (name_key) do nothing;
    if not exists (select 1 from public.username_reservations where name_key = k and owner_id = uid) then
      return 'taken';
    end if;
    update public.profiles set username = n, display_name = n where id = uid and deleted_at is null;
  exception when unique_violation then
    return 'taken';
  end;
  return 'ok';
end $$;

do $$
declare b record;
begin
  for b in select distinct bp.id from public.profiles bp
            where bp.is_bot and exists (
              select 1 from public.profiles rp
               where rp.id <> bp.id and rp.deleted_at is null and not rp.is_bot
                 and (lower(rp.display_name) in (lower(bp.display_name), lower(coalesce(bp.username, '')))
                      or lower(rp.username) in (lower(bp.display_name), lower(coalesce(bp.username, '')))))
  loop
    perform private.bot_release_name(b.id);
  end loop;
end $$;

revoke execute on function private.same_person(uuid, uuid), private.bot_release_name(uuid) from public, anon, authenticated;

$mig0075$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0075', 'username_owner');
    raise notice 'applied 0075';
  else
    raise notice 'already applied 0075';
  end if;
end $run0075$;

do $run0076$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0076') then
    execute $mig0076$
create table if not exists public.bot_settings (
  id boolean primary key default true check (id),
  paused boolean not null default false,
  count_override int check (count_override between 0 and 40)
);
alter table public.bot_settings enable row level security;
revoke all on public.bot_settings from anon, authenticated;
insert into public.bot_settings (id) values (true) on conflict do nothing;

create or replace function private.bot_target_auto() returns int language sql stable security definer set search_path = '' as $$
  select least(40, greatest(0, 36 - (select count(*) / 2 from public.profiles
                                      where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days')::int));
$$;

create or replace function private.bot_target() returns int language sql stable security definer set search_path = '' as $$
  select case when private.fakes_removed() then 0
              else coalesce((select s.count_override from public.bot_settings s where s.id), private.bot_target_auto()) end;
$$;

alter function private.bot_tick() rename to bot_tick_run;

create or replace function private.bot_tick() returns int language plpgsql security definer set search_path = '' as $$
begin
  if coalesce((select s.paused from public.bot_settings s where s.id), false) then return 0; end if;
  return private.bot_tick_run();
end $$;

create or replace function private.bot_actions_json(cid uuid, owner uuid, ckey text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', u.at, 'kind', u.kind, 'amount', u.amount) order by u.at desc), '[]'::jsonb)
    from (select x.at, x.kind, x.amount
            from (select extract(epoch from l.posted_at)::double precision as at,
                         case k.account when 'revenue' then 'sales' when 'costs' then 'costs' else 'capital' end as kind,
                         abs(l.amount) as amount
                    from public.bot_ledger l join public.bot_ledger k on k.entry = l.entry and k.account <> 'cash'
                   where l.company_id = cid and l.account = 'cash'
                   union all
                  select extract(epoch from s.signed_at)::double precision, 'contract', null::numeric
                    from public.supply_contracts s where s.buyer_id = owner and s.buyer_company_key = ckey) x
           order by x.at desc limit 5) u;
$$;

create or replace function public.admin_bots() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); st public.bot_settings;
begin
  select * into st from public.bot_settings where id;
  return jsonb_build_object(
    'paused', st.paused,
    'count', st.count_override,
    'automatic', private.bot_target_auto(),
    'active', (select count(*) from public.bots b where b.active and not b.supplier and not b.collector),
    'companies', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', c.id, 'name', c.name, 'trade', c.trade, 'city', c.city, 'country', c.country, 'currency', c.currency,
               'cash', c.cash, 'status', c.status, 'staff', c.staff,
               'health', coalesce(cp.health::text, 'steady'),
               'actions', private.bot_actions_json(c.id, c.owner_id, c.company_key)) order by c.cash desc, c.name)
        from (select * from public.bot_companies where status <> 'closed' order by cash desc, name limit 100) c
        left join public.companies_public cp on cp.owner_id = c.owner_id and cp.company_key = c.company_key), '[]'::jsonb));
end $$;

create or replace function public.admin_bots_pause(p_paused boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old boolean;
begin
  if p_paused is null then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select paused into old from public.bot_settings where id;
  update public.bot_settings set paused = p_paused where id;
  if old is distinct from p_paused then
    perform private.audit(uid, 'bots_pause', 'bots', to_jsonb(old), to_jsonb(p_paused), case when p_paused then 'bots paused' else 'bots resumed' end);
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_bots_count(p_count int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old int;
begin
  if p_count is not null and p_count not between 0 and 40 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select count_override into old from public.bot_settings where id;
  update public.bot_settings set count_override = p_count where id;
  if old is distinct from p_count then
    perform private.audit(uid, 'bots_count', 'bots', to_jsonb(old), to_jsonb(p_count), case when p_count is null then 'bot count automatic' else 'bot count set' end);
  end if;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.admin_bots(), public.admin_bots_pause(boolean), public.admin_bots_count(int) from public, anon;
grant execute on function public.admin_bots(), public.admin_bots_pause(boolean), public.admin_bots_count(int) to authenticated;
revoke execute on function private.bot_actions_json(uuid, uuid, text), private.bot_target_auto(), private.bot_tick_run() from public, anon, authenticated;

$mig0076$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0076', 'admin_bots');
    raise notice 'applied 0076';
  else
    raise notice 'already applied 0076';
  end if;
end $run0076$;

do $run0077$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0077') then
    execute $mig0077$
delete from public.desk_requests where kind = 'goods';
drop function if exists public.set_desk_price(text, text, text, numeric, int);
drop function if exists public.remove_desk_price(text, text);
drop function if exists public.report_desk_cash(text, numeric, text);
drop function if exists public.deliver_desk_request(uuid, int);
drop function if exists public.desk_price_lists(uuid, text);
drop function if exists public.send_desk_request(text, uuid, text, text, text, int, numeric, int, numeric, numeric, int, int, numeric, numeric, text, numeric);
drop function if exists private.desk_bot_cash(uuid, text, text);
drop table if exists public.desk_prices;

alter table public.desk_requests drop constraint if exists desk_requests_check1;
alter table public.desk_requests drop constraint if exists desk_requests_kind_check;
alter table public.desk_requests add column if not exists listing_id uuid references public.supply_listings (id) on delete cascade;
alter table public.desk_requests alter column kind set default 'supply';
alter table public.desk_requests add constraint desk_requests_kind_check check (kind in ('supply', 'volume', 'account'));
alter table public.desk_requests add constraint desk_requests_terms_check check (
     (kind = 'supply' and quantity >= 1 and price is not null and currency is not null and product <> '' and weeks >= 1 and listing_id is not null)
  or (kind = 'volume' and units >= 1 and weeks >= 1)
  or (kind = 'account' and share > 0 and trade <> ''));
alter table public.desk_requests drop column if exists delivered_units;
alter table public.desk_requests drop column if exists delivered_at;
alter table public.desk_requests drop column if exists buyer_cash;
alter table public.desk_requests drop column if exists cash_at;
alter table public.desk_requests drop column if exists delivery_days;

alter table public.supply_contracts add column if not exists ends_at timestamptz;

create table if not exists public.supply_wants (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  buyer_key text not null check (char_length(buyer_key) between 1 and 64),
  buyer_name text not null check (char_length(buyer_name) between 1 and 60),
  line_id text not null check (char_length(line_id) between 1 and 40),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  units int not null check (units between 1 and 1000000),
  price numeric(14, 2) not null check (price > 0 and price <= 1000000000),
  weeks int not null check (weeks between 1 and 156),
  status text not null default 'open' check (status in ('open', 'filled', 'withdrawn', 'expired')),
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create unique index if not exists supply_want_open on public.supply_wants (buyer_id, buyer_key, line_id) where status = 'open';
create index if not exists supply_want_line on public.supply_wants (line_id, currency) where status = 'open';
alter table public.supply_wants enable row level security;
revoke all on public.supply_wants from anon, authenticated;
grant select on public.supply_wants to authenticated;
drop policy if exists supply_wants_owner on public.supply_wants;
create policy supply_wants_owner on public.supply_wants for select to authenticated using (buyer_id = auth.uid());

drop function if exists public.sign_supply_contract(text, text, uuid, int, text);
drop function if exists public.save_supply_listing(uuid, text, text, text, text, text, text, int, int, int, int, int, int, int, numeric, text);

alter table public.supply_listings drop column if exists price_tier;
alter table public.supply_listings drop column if exists quality_tier;
drop function if exists private.supply_tier_factor(int);

create or replace function private.supply_unit_price(l public.supply_listings) returns numeric language sql immutable as $$
  select round(l.unit_value, 2);
$$;

create or replace function private.supply_listing_json(l public.supply_listings, viewer uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.profiles;
begin
  select * into p from public.profiles where id = l.owner_id;
  return jsonb_build_object(
    'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'companyName', l.company_name,
    'companyKey', l.company_key, 'tradeID', l.trade_id, 'city', l.city, 'region', l.region, 'lineID', l.line_id,
    'capacityPerWeek', l.capacity_per_week, 'leadDays', l.lead_days,
    'minOrder', l.min_order, 'termsDays', l.terms_days, 'unitValue', l.unit_value, 'unitPrice', private.supply_unit_price(l),
    'currency', l.currency, 'logoID', l.logo_id, 'backdropID', l.backdrop_id,
    'linkKey', md5(p.link_key),
    'isFriend', private.are_friends(viewer, l.owner_id), 'paused', l.paused, 'stopped', l.stopped, 'expiresAt', l.expires_at,
    'committedUnits', private.supply_committed(l.id), 'effectiveCapacity', private.supply_effective_capacity(l),
    'availability', private.supply_availability(l, viewer, null), 'word', private.supply_word(l),
    'record', jsonb_build_object(
      'weeksTrading', l.weeks_trading, 'ordersTotal', l.orders_total, 'ordersOnTime', l.orders_on_time, 'unitsPromised', l.units_promised,
      'unitsDelivered', l.units_delivered, 'complaints', l.complaints, 'disputes', l.disputes, 'priceChanges', l.price_changes,
      'cleanWeeks', l.clean_weeks, 'deliveredTrend', l.delivered_trend, 'onTimeTrend', l.on_time_trend, 'lifetimeUnits', l.lifetime_units));
end $$;

create or replace function private.supply_contract_json(c public.supply_contracts) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'buyerCompanyKey', c.buyer_company_key, 'lineID', c.line_id, 'listingID', c.listing_id,
    'supplierOwnerID', c.supplier_id, 'supplierName', c.supplier_name, 'unitsPerWeek', c.units_per_week, 'need', c.need, 'unitPrice', c.unit_price,
    'signedAt', c.signed_at, 'endsAt', c.ends_at, 'endedAt', c.ended_at, 'endReason', c.end_reason);
$$;

create or replace function public.sync_supply_offers(p_offers jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o jsonb; l public.supply_listings; kept uuid[] := '{}'; key text; nm text; tr text; ln text; cur text;
        cap int; uv numeric; logo text; back text; town text; committed int; live int;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'offers', 300);
  if p_offers is null or jsonb_typeof(p_offers) <> 'array' or jsonb_array_length(p_offers) > 24 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  for o in select * from jsonb_array_elements(p_offers) loop
    if jsonb_typeof(o) <> 'object' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    key := o ->> 'companyKey'; nm := trim(coalesce(o ->> 'companyName', '')); tr := o ->> 'tradeID'; ln := o ->> 'lineID'; cur := o ->> 'currency';
    town := left(coalesce(o ->> 'city', ''), 60); logo := coalesce(o ->> 'logoID', ''); back := coalesce(o ->> 'backdropID', '');
    if key is null or key !~ '^[A-Za-z0-9._-]{1,64}$' or char_length(nm) not between 1 and 40 or private.name_problem(nm) is not null
       or cur is null or not exists (select 1 from private.supply_places() sp where sp.currency = cur) or char_length(logo) > 40 or char_length(back) > 40
       or coalesce(o ->> 'capacity', '') !~ '^[0-9]{1,7}$'
       or (o ? 'unitValue' and jsonb_typeof(o -> 'unitValue') not in ('number', 'null')) then
      raise exception 'invalid_listing' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.supply_trade_lines t where t.trade_id = tr and t.line_id = ln) then raise exception 'not_supplied' using errcode = 'P0001'; end if;
    cap := (o ->> 'capacity')::int;
    if cap < 1 or cap > private.supply_player_capacity() then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    uv := round(coalesce((o ->> 'unitValue')::numeric, private.supply_market_price(cur)), 2);
    if not private.supply_price_ok(uv, cur) then raise exception 'price_outside_market' using errcode = 'P0001'; end if;
    select * into l from public.supply_listings s where s.owner_id = uid and s.company_key = key and s.line_id = ln and not s.stopped for update;
    if found and l.id = any (kept) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    if found and (l.trade_id <> tr or l.currency <> cur) then
      update public.supply_listings set stopped = true where id = l.id;
      perform private.supply_end_contracts(l.id, null, 'stopped');
      l := null;
    end if;
    if l.id is null then
      insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week,
          lead_days, min_order, terms_days, unit_value, currency, logo_id, backdrop_id)
        values (uid, key, nm, tr, town, '', ln, cap, private.supply_line_lead(ln), 1, 14, uv, cur, logo, back)
        returning * into l;
    else
      committed := private.supply_committed(l.id);
      select count(*) into live from public.supply_contracts k where k.listing_id = l.id and k.ended_at is null;
      if not (o ? 'unitValue') or o -> 'unitValue' = 'null'::jsonb then uv := l.unit_value; end if;
      if not private.supply_price_ok(uv, cur) then uv := private.supply_market_price(cur); end if;
      update public.supply_listings set company_name = nm, city = town, capacity_per_week = greatest(cap, committed, 1), logo_id = logo, backdrop_id = back,
          unit_value = uv, paused = false,
          price_changes = price_changes + case when live > 0 and uv <> unit_value then live else 0 end
        where id = l.id returning * into l;
    end if;
    kept := kept || l.id;
  end loop;
  for l in select * from public.supply_listings s where s.owner_id = uid and not s.stopped and s.id <> all (kept) for update loop
    update public.supply_listings set stopped = true where id = l.id;
    perform private.supply_end_contracts(l.id, null, 'stopped');
  end loop;
  return coalesce((select jsonb_agg(private.supply_listing_json(s, uid) order by s.created_at, s.id)
                     from public.supply_listings s where s.owner_id = uid and not s.stopped), '[]'::jsonb);
end $$;

create or replace function private.desk_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.desk_requests set status = 'expired', answered_at = now(), changed_at = clock_timestamp()
   where status in ('pending', 'countered') and created_at < now() - interval '7 days';
  update public.desk_requests r set status = 'declined', answered_at = now(), changed_at = clock_timestamp()
   where r.kind = 'supply' and r.status in ('pending', 'countered')
     and exists (select 1 from public.supply_listings l where l.id = r.listing_id and l.stopped);
  update public.supply_wants set status = 'expired', closed_at = now() where status = 'open' and created_at < now() - interval '14 days';
  update public.supply_contracts set ended_at = now(), end_reason = 'expired' where ended_at is null and ends_at is not null and ends_at < now();
end $$;

create or replace function private.desk_sign_supply(r public.desk_requests, unit numeric) returns text language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; old public.supply_contracts; room int; why text; c public.supply_contracts;
begin
  select * into l from public.supply_listings where id = r.listing_id for update;
  if not found then return 'gone'; end if;
  why := private.supply_availability(l, r.buyer_id, r.quantity);
  if why <> 'available' then return why; end if;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id);
  select * into old from public.supply_contracts k
   where k.buyer_id = r.buyer_id and k.buyer_company_key = r.buyer_key and k.line_id = r.product and k.ended_at is null for update;
  if found and old.listing_id = l.id then room := room + old.units_per_week; end if;
  if r.quantity > room or r.quantity < l.min_order then return 'full'; end if;
  if old.id is not null then
    update public.supply_contracts set ended_at = now(), end_reason = 'replaced', acknowledged = true where id = old.id;
  end if;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price, need, ends_at)
    values (r.buyer_id, r.buyer_key, r.product, l.id, l.owner_id, private.display_name(l.owner_id), r.quantity, round(unit, 2), r.quantity, now() + make_interval(weeks => r.weeks))
    returning * into c;
  perform private.settle(l.owner_id, 0, l.currency, 'supply_notice', c.id::text || ':start',
    r.buyer_name || ' started buying ' || ceil(r.quantity * 52.0 / 12)::int || ' units a month from you.',
    jsonb_build_object('companyKey', l.company_key, 'listingID', l.id, 'units', r.quantity));
  return 'ok';
end $$;

create or replace function public.send_desk_request(p_kind text, p_seller uuid, p_seller_key text, p_buyer_key text, p_product text, p_quantity int, p_price numeric,
    p_units numeric, p_discount numeric, p_weeks int, p_pay int, p_reliability numeric, p_share numeric, p_trade text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); me public.companies_public; l public.supply_listings; made uuid; why text;
begin
  if p_kind not in ('supply', 'volume', 'account') or p_seller is null or coalesce(p_seller_key, '') = '' or coalesce(p_buyer_key, '') = '' then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_seller = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_request', 60);
  perform private.desk_expire();
  if private.is_blocked_between(uid, p_seller) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  select * into me from public.companies_public where owner_id = uid and company_key = p_buyer_key;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.companies_public c join public.profiles p on p.id = c.owner_id
                  where c.owner_id = p_seller and c.company_key = p_seller_key and p.deleted_at is null) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if (select count(*) from public.desk_requests where buyer_id = uid and status in ('pending', 'countered')) >= 30 then raise exception 'too_many_requests' using errcode = 'P0001'; end if;
  if exists (select 1 from public.desk_requests where buyer_id = uid and buyer_key = p_buyer_key and seller_id = p_seller and seller_key = p_seller_key
                and kind = p_kind and product = coalesce(case when p_kind = 'supply' then p_product end, '') and status in ('pending', 'countered')) then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if p_kind = 'supply' then
    if p_quantity is null or p_quantity not between 1 and 1000000 or p_price is null or p_price <= 0 or p_weeks is null or p_weeks not between 1 and 156 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    select * into l from public.supply_listings s where s.owner_id = p_seller and s.company_key = p_seller_key and s.line_id = p_product and not s.stopped;
    if not found then raise exception 'no_listing' using errcode = 'P0001'; end if;
    if p_price < private.supply_unit_price(l) * 0.5 or p_price > private.supply_unit_price(l) * 2 then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if exists (select 1 from public.supply_contracts k where k.buyer_id = uid and k.supplier_id = p_seller and k.end_reason = 'buyerEnded'
                                                         and k.ended_at > now() - interval '14 days') then
      raise exception 'too_soon' using errcode = 'P0001';
    end if;
    why := private.supply_availability(l, uid, p_quantity);
    if why <> 'available' then raise exception 'listing_%', why using errcode = 'P0001'; end if;
    insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, weeks, listing_id)
      values ('supply', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), p_product, l.currency, p_quantity, round(p_price, 2), p_weeks, l.id)
      returning id into made;
  else
    if (select count(*) from public.desk_requests where seller_id = p_seller and seller_key = p_seller_key and kind <> 'supply' and status = 'pending') >= 3 then
      raise exception 'requests_full' using errcode = 'P0001';
    end if;
    if p_kind = 'volume' then
      if p_units is null or p_units < 1 or p_units > 100000 or p_weeks is null or p_weeks not between 1 and 156 or p_pay is null or p_pay not between 0 and 26
         or p_discount is null or p_discount not between -0.2 and 0.4 or p_reliability is null or p_reliability not between 0 and 1 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, units, discount, weeks, pay_weeks, reliability)
        values ('volume', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), round(p_units, 1), round(p_discount, 2), p_weeks, p_pay, round(p_reliability, 2))
        returning id into made;
    else
      if p_share is null or p_share <= 0 or p_share > 0.3 or coalesce(p_trade, '') = '' or char_length(p_trade) > 40 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, share, trade)
        values ('account', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), round(p_share, 2), p_trade)
        returning id into made;
    end if;
  end if;
  perform private.pulse('u:' || p_seller::text, 'desk', made::text);
  return made;
end $$;

create or replace function public.answer_desk_request(p_request uuid, p_action text, p_counter numeric default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; l public.supply_listings; signed text;
begin
  perform private.desk_expire();
  select * into r from public.desk_requests where id = p_request and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status not in ('pending', 'countered') then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if p_action = 'decline' then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  elsif p_action = 'counter' then
    if r.kind <> 'supply' or r.status <> 'pending' or p_counter is null or p_counter <= 0 or p_counter > 1000000000 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    select * into l from public.supply_listings where id = r.listing_id;
    if not found or l.stopped or p_counter < private.supply_unit_price(l) * 0.5 or p_counter > private.supply_unit_price(l) * 2 then
      raise exception 'outside_band' using errcode = 'P0001';
    end if;
    update public.desk_requests set status = 'countered', counter_price = round(p_counter, 2), answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  elsif p_action = 'accept' then
    if r.status <> 'pending' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    perform private.require_free(uid, 'trade');
    if private.is_blocked_between(uid, r.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
    if r.kind = 'supply' then
      signed := private.desk_sign_supply(r, r.price);
      if signed <> 'ok' then
        update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
        perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
        return jsonb_build_object('status', 'declined', 'why', signed, 'repeated', false);
      end if;
    end if;
    update public.desk_requests set status = 'accepted', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  else
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', (select status from public.desk_requests where id = r.id), 'repeated', false);
end $$;

create or replace function public.accept_desk_counter(p_request uuid, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; signed text;
begin
  perform private.desk_expire();
  select * into r from public.desk_requests where id = p_request and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'countered' then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if not p_accept then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp() where id = r.id;
  else
    signed := private.desk_sign_supply(r, r.counter_price);
    if signed <> 'ok' then
      update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp() where id = r.id;
    else
      update public.desk_requests set status = 'accepted', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp() where id = r.id;
    end if;
  end if;
  perform private.pulse('u:' || r.seller_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', (select status from public.desk_requests where id = r.id), 'repeated', false);
end $$;

create or replace function public.desk_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', q.id, 'role', q.role, 'kind', q.kind, 'status', q.status, 'companyKey', q.mine, 'partyKey', q.party, 'otherName', q.other, 'fromBot', q.bot,
      'product', q.product, 'currency', q.currency, 'quantity', q.quantity, 'price', q.price, 'counter', q.counter_price,
      'units', q.units, 'discount', q.discount, 'weeks', q.weeks, 'payWeeks', q.pay_weeks, 'reliability', q.reliability, 'share', q.share, 'trade', q.trade)
      order by q.changed_at)
    from (select r.*, 'seller' as role, r.seller_key as mine, r.buyer_id::text || ':' || r.buyer_key as party, r.buyer_name as other, bp.is_bot as bot
            from public.desk_requests r join public.profiles bp on bp.id = r.buyer_id
           where r.seller_id = uid and (r.seller_seen_at is null or r.seller_seen_at < r.changed_at) and bp.deleted_at is null
          union all
          select r.*, 'buyer', r.buyer_key, r.seller_id::text || ':' || r.seller_key,
                 coalesce((select c.name from public.companies_public c where c.owner_id = r.seller_id and c.company_key = r.seller_key), private.display_name(r.seller_id)), sp.is_bot
            from public.desk_requests r join public.profiles sp on sp.id = r.seller_id
           where r.buyer_id = uid and r.buyer_seen_at < r.changed_at
          order by changed_at limit 100) q), '[]'::jsonb);
end $$;

create or replace function public.post_supply_want(p_buyer_key text, p_line text, p_currency text, p_units int, p_price numeric, p_weeks int) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); me public.companies_public; made uuid;
begin
  if coalesce(p_buyer_key, '') = '' or coalesce(p_currency, '') !~ '^[A-Z]{3}$' or p_units is null or p_units not between 1 and 1000000
     or p_weeks is null or p_weeks not between 1 and 156 or not private.supply_price_ok(p_price, p_currency)
     or not exists (select 1 from public.supply_trade_lines t where t.line_id = p_line) then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'want', 40);
  perform private.desk_expire();
  select * into me from public.companies_public where owner_id = uid and company_key = p_buyer_key;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if (select count(*) from public.supply_wants where buyer_id = uid and status = 'open') >= 10
     and not exists (select 1 from public.supply_wants where buyer_id = uid and buyer_key = p_buyer_key and line_id = p_line and status = 'open') then
    raise exception 'too_many_requests' using errcode = 'P0001';
  end if;
  update public.supply_wants set status = 'withdrawn', closed_at = now() where buyer_id = uid and buyer_key = p_buyer_key and line_id = p_line and status = 'open';
  insert into public.supply_wants (buyer_id, buyer_key, buyer_name, line_id, currency, units, price, weeks)
    values (uid, p_buyer_key, left(me.name, 60), p_line, p_currency, p_units, round(p_price, 2), p_weeks) returning id into made;
  return made;
end $$;

create or replace function public.withdraw_supply_want(p_buyer_key text, p_line text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.supply_wants set status = 'withdrawn', closed_at = now() where buyer_id = uid and buyer_key = p_buyer_key and line_id = p_line and status = 'open';
end $$;

create or replace function public.my_supply_wants() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'companyKey', w.buyer_key, 'lineID', w.line_id, 'currency', w.currency, 'units', w.units,
                     'price', w.price, 'weeks', w.weeks, 'status', w.status) order by w.created_at)
                     from public.supply_wants w where w.buyer_id = uid and (w.status = 'open' or w.closed_at > now() - interval '3 days')), '[]'::jsonb);
end $$;

create or replace function public.supply_wants_for_me() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'buyerName', w.buyer_name, 'lineID', w.line_id, 'currency', w.currency, 'units', w.units,
                     'price', w.price, 'weeks', w.weeks, 'companyKey', m.company_key) order by w.created_at)
                     from (select * from public.supply_wants x where x.status = 'open' and x.buyer_id <> uid
                              and not private.is_blocked_between(uid, x.buyer_id) and not private.linked(uid, x.buyer_id)
                            order by x.created_at desc limit 200) w
                     join lateral (select l.company_key from public.supply_listings l
                                    where l.owner_id = uid and not l.stopped and l.line_id = w.line_id and l.currency = w.currency
                                    order by l.created_at limit 1) m on true), '[]'::jsonb);
end $$;

create or replace function public.answer_supply_want(p_want uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w public.supply_wants; l public.supply_listings; rid uuid; res jsonb;
begin
  perform private.desk_expire();
  select * into w from public.supply_wants where id = p_want for update;
  if not found or w.buyer_id = uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if w.status <> 'open' then return jsonb_build_object('status', w.status, 'repeated', true); end if;
  perform private.require_free(uid, 'trade');
  if private.is_blocked_between(uid, w.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  select * into l from public.supply_listings s where s.owner_id = uid and s.line_id = w.line_id and s.currency = w.currency and not s.stopped order by s.created_at limit 1;
  if not found then raise exception 'no_listing' using errcode = 'P0001'; end if;
  delete from public.desk_requests where buyer_id = w.buyer_id and buyer_key = w.buyer_key and seller_id = uid and kind = 'supply' and product = w.line_id and status in ('pending', 'countered');
  insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, weeks, listing_id)
    values ('supply', uid, l.company_key, w.buyer_id, w.buyer_key, w.buyer_name, w.line_id, w.currency, w.units, w.price, w.weeks, l.id) returning id into rid;
  res := public.answer_desk_request(rid, 'accept', null);
  if res ->> 'status' = 'accepted' then
    update public.supply_wants set status = 'filled', closed_at = now() where id = w.id;
  end if;
  return res;
end $$;

create or replace function private.bot_supply_offer(c public.bot_companies, ln text, lid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; salt text; price numeric; units int; weeks int;
begin
  select * into l from public.supply_listings where id = lid and not stopped and not paused;
  if not found then return; end if;
  if exists (select 1 from public.desk_requests where buyer_id = c.owner_id and buyer_key = c.company_key and seller_id = l.owner_id and seller_key = l.company_key
                and kind = 'supply' and product = ln and status in ('pending', 'countered')) then
    return;
  end if;
  salt := c.id::text || ':' || ln || ':' || floor(extract(epoch from now()) / 86400)::text;
  price := round(private.supply_unit_price(l) * (0.94 + (abs(hashtext(salt || 'price')) % 13) / 100.0), 2);
  units := greatest(1, c.staff * 2);
  weeks := (array[4, 8, 13])[1 + abs(hashtext(salt || 'weeks')) % 3];
  perform public.send_desk_request('supply', l.owner_id, l.company_key, c.company_key, ln, units, price, 0, 0, weeks, 0, 0.8, 0, '');
end $$;

create or replace function private.bot_sync_supply(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare offers jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'companyKey', c.company_key, 'companyName', c.name, 'tradeID', c.trade_id, 'lineID', l.line_id, 'currency', c.currency, 'city', c.city,
      'capacity', least(private.supply_player_capacity(), greatest(5, c.staff * 4)),
      'unitValue', round(private.supply_market_price(c.currency) * (0.9 + (abs(hashtext(c.company_key || l.line_id)) % 20) / 100.0), 2))), '[]'::jsonb)
    into offers
    from public.bot_companies c join public.supply_trade_lines l on l.trade_id = c.trade_id
   where c.owner_id = uid and c.status = 'open' and exists (select 1 from private.supply_places() sp where sp.currency = c.currency);
  perform private.bot_act(uid);
  perform public.sync_supply_offers(offers);
end $$;

do $$
declare def text := pg_get_functiondef('private.bot_actions(public.profiles, bigint)'::regprocedure);
        old text := $a$perform public.sign_supply_contract(c.company_key, ln, lid, greatest(1, c.staff * 2), c.currency);$a$;
begin
  if position(old in def) = 0 then raise exception 'bot_actions has changed: its supply contract call was not found'; end if;
  execute replace(def, old, $a$perform private.bot_supply_offer(c, ln, lid);$a$);
end $$;

do $$
declare def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        old text := $a$    when 'sign_supply_contract' then r := public.sign_supply_contract(a ->> 'company', a ->> 'line', (a ->> 'listing')::uuid, (a ->> 'units')::int, a ->> 'currency');
$a$;
        ops text := pg_get_functiondef('private.money_ops()'::regprocedure);
begin
  if position(old in def) = 0 then raise exception 'dispatch has changed: its supply contract line was not found'; end if;
  if position($a$'place_live_order', 'sign_supply_contract',$a$ in ops) = 0 then raise exception 'money_ops has changed: its supply contract entry was not found'; end if;
  execute replace(def, old, '');
  execute replace(ops, $a$'place_live_order', 'sign_supply_contract',$a$, $a$'place_live_order',$a$);
end $$;

create or replace function private.supply_fill() returns int language plpgsql security definer set search_path = '' as $$
declare cur text; ln text; need bigint; want bigint; covered int; real_cov int; made int := 0; tr text; owner uuid; pc text; pcities text[]; nm text; co text;
        city text; uv numeric; wk date := date_trunc('week', now())::date; key text; salt int; w int;
        logos text[] := array['mark','ring','square','triangle','leaf','wave','spark','anchor','bridge','gear','arrow','key','shield','tower',
                              'compass','crown','fox','owl','bull','stag','falcon'];
begin
  update public.profiles p set last_seen_at = now()
   where p.deleted_at is null and private.bot_awake(p.id) and exists (select 1 from public.bots b where b.user_id = p.id and b.supplier);
  update public.supply_listings l set clean_weeks = greatest(l.clean_weeks, 10), disputes = 0
   where not l.stopped and l.owner_id in (select b.user_id from public.bots b where b.supplier) and (l.clean_weeks < 10 or l.disputes > 0);
  insert into public.supply_reports (listing_id, week, delivered_pct, late_orders)
    select l.id, wk, 95 + abs(hashtext(l.id::text || wk::text)) % 5, 0
      from public.supply_listings l where not l.stopped and l.owner_id in (select b.user_id from public.bots b where b.supplier)
    on conflict (listing_id, week) do nothing;

  for cur in select distinct sp.currency from public.profiles p join private.supply_places() sp on sp.country = p.country_code
              where not p.is_bot and p.deleted_at is null and p.adult_confirmed and p.last_seen_at > now() - interval '14 days'
             union select w2.currency from private.supply_wanted w2 where w2.seen_at > now() - interval '14 days' order by 1 loop
    for ln in select distinct t.line_id from public.supply_trade_lines t order by 1 loop
      select greatest(20, coalesce(max(least(coalesce(c.need, c.units_per_week), 1000000)), 0)) into need
        from public.supply_contracts c join public.supply_listings l on l.id = c.listing_id
       where c.ended_at is null and c.line_id = ln and l.currency = cur;
      select greatest(need, coalesce(max(wn.units), 0)) into need from public.supply_wants wn where wn.status = 'open' and wn.line_id = ln and wn.currency = cur;
      want := least(ceil(need * 1.3), 1000000)::bigint;
      update public.supply_listings l set capacity_per_week = least(1000000, private.supply_committed(l.id)::bigint + want * 2)::int
       where l.line_id = ln and l.currency = cur and not l.stopped and not l.paused
         and l.owner_id in (select b.user_id from public.bots b where b.supplier)
         and private.supply_effective_capacity(l)::bigint - private.supply_committed(l.id) < want;
      select count(distinct l.owner_id),
             count(distinct l.owner_id) filter (where not exists (select 1 from public.profiles o where o.id = l.owner_id and o.is_bot))
        into covered, real_cov
        from public.supply_listings l
       where l.line_id = ln and l.currency = cur and not l.stopped and not l.paused and (l.expires_at is null or l.expires_at > now())
         and private.supply_effective_capacity(l)::bigint - private.supply_committed(l.id) >= want;
      if real_cov >= 1 then
        update public.supply_listings l set stopped = true
         where l.line_id = ln and l.currency = cur and not l.stopped and private.supply_committed(l.id) = 0
           and l.owner_id in (select b.user_id from public.bots b where b.supplier);
        continue;
      end if;
      while covered < 1 loop
        salt := abs(hashtext(cur || ':' || ln || ':' || covered || ':' || made));
        select t.trade_id into tr from public.supply_trade_lines t where t.line_id = ln order by hashtext(t.trade_id || cur || covered::text) limit 1;
        select sp.country, sp.cities into pc, pcities from private.supply_places() sp where sp.currency = cur order by hashtext(sp.country || ln || covered::text) limit 1;
        exit when tr is null or pc is null or coalesce(cardinality(pcities), 0) = 0;
        select b.user_id into owner from public.bots b join public.profiles p on p.id = b.user_id
         where b.supplier and p.deleted_at is null and p.country_code = pc
           and (select count(*) from public.supply_listings x where x.owner_id = b.user_id and not x.stopped) < 3
           and not exists (select 1 from public.supply_listings x where x.owner_id = b.user_id and x.line_id = ln and not x.stopped)
         order by hashtext(b.user_id::text || ln) limit 1;
        if owner is null then owner := private.supply_bot_new(pc); end if;
        exit when owner is null;
        select display_name into nm from public.profiles where id = owner;
        co := left(coalesce((select sp.last_names[1 + abs(hashtext(owner::text)) % cardinality(sp.last_names)] from private.supply_places() sp where sp.country = pc), nm)
                   || ' ' || private.supply_trade_word(tr, salt), 40);
        city := pcities[1 + salt % cardinality(pcities)];
        key := left('sup-' || ln || '-' || tr, 64);
        insert into public.companies_public (owner_id, company_key, name, trade, city, country, health)
          values (owner, key, co, left(private.supply_trade_name(tr), 40), city, pc, (array['steady','growing','thriving'])[1 + salt % 3]::public.company_health)
          on conflict (owner_id, company_key) do nothing;
        select percentile_cont(0.5) within group (order by s.unit_value) into uv
          from public.supply_listings s where s.line_id = ln and s.currency = cur and not s.stopped;
        uv := round(coalesce(uv, 1000 * private.currency_scale(cur)), 2);
        w := 20 + salt % 300;
        insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week,
            lead_days, min_order, terms_days, unit_value, currency, weeks_trading, orders_total, orders_on_time, units_promised, units_delivered,
            clean_weeks, lifetime_units, logo_id)
          values (owner, key, co, tr, city, '', ln, least(want * 3, 1000000)::int, private.supply_line_lead(ln), 1, 14, uv, cur, w, w * 3, w * 3 - w / 20, w * 40,
            (w * 40 * (95 + salt % 5)) / 100, 12, (w * 40 * (95 + salt % 5)) / 100, logos[1 + salt % cardinality(logos)]);
        covered := covered + 1;
        made := made + 1;
      end loop;
    end loop;
  end loop;
  return made;
end $$;

create or replace function private.bot_supplier_answer(r public.desk_requests) returns text language plpgsql stable security definer set search_path = '' as $$
declare l public.supply_listings; held int; room int; floor numeric;
begin
  select * into l from public.supply_listings where id = r.listing_id;
  if not found or l.stopped or l.paused then return 'decline'; end if;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id);
  select coalesce(sum(k.units_per_week), 0) into held from public.supply_contracts k
   where k.listing_id = l.id and k.buyer_id = r.buyer_id and k.buyer_company_key = r.buyer_key and k.ended_at is null;
  if r.quantity > room + held then return 'decline'; end if;
  floor := private.supply_unit_price(l) * 0.92;
  if r.price >= floor then return 'accept'; end if;
  if r.price >= floor * 0.88 then return 'counter'; end if;
  return 'decline';
end $$;

create or replace function private.bot_desk(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare t public.companies_public; r public.desk_requests; w public.supply_wants; b public.bots; bc public.bot_companies; l public.supply_listings; salt text; made int := 0;
        rate numeric := private.bot_offer_rate(0.04); account boolean; answer text;
        catalog text[] := array['cleaning', 'hardware', 'trucking', 'courier', 'bakery', 'brewery', 'farm', 'furniture', 'webdev', 'mktg', 'staffing', 'law', 'acctfirm', 'engcons', 'factory'];
        terms int[] := array[4, 8, 13]; pays int[] := array[0, 2, 4];
begin
  perform private.desk_expire();

  for t in select c.* from public.companies_public c join public.profiles o on o.id = c.owner_id
            where not o.is_bot and o.deleted_at is null and o.adult_confirmed and o.last_seen_at > now() - interval '14 days' loop
    salt := t.owner_id::text || ':' || t.company_key || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 7500 then continue; end if;
    if (select count(*) from public.desk_requests where seller_id = t.owner_id and seller_key = t.company_key and kind <> 'supply' and status = 'pending') >= 2 then continue; end if;
    select c.* into bc from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
     where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, t.owner_id)
       and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
     order by hashtext(salt || c.id::text) limit 1;
    if not found then continue; end if;
    account := abs(hashtext(salt || 'kind')) % 10 < 3;
    begin
      perform private.bot_act(bc.owner_id);
      if account then
        perform public.send_desk_request('account', t.owner_id, t.company_key, bc.company_key, '', 0, null, 0, 0, 0, 0, 0.8,
                                         0.08 + (abs(hashtext(salt || 'share')) % 21) / 100.0, catalog[1 + abs(hashtext(salt || 'trade')) % cardinality(catalog)]);
      else
        perform public.send_desk_request('volume', t.owner_id, t.company_key, bc.company_key, '', 0, null, 2 + abs(hashtext(salt || 'units')) % 11,
                                         0.02 + (abs(hashtext(salt || 'disc')) % 11) / 100.0, terms[1 + abs(hashtext(salt || 'weeks')) % 3],
                                         pays[1 + abs(hashtext(salt || 'pay')) % 3], 0.5 + (abs(hashtext(salt || 'rel')) % 51) / 100.0, 0, '');
      end if;
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.buyer_id
            where q.status = 'countered' and p.is_bot and q.answered_at < now() - interval '1 hour' loop
    begin
      perform private.bot_act(r.buyer_id);
      perform public.accept_desk_counter(r.id, r.counter_price <= r.price * (1.04 + (abs(hashtext(r.id::text || 'take')) % 9) / 100.0));
    exception when others then
      raise warning 'bot counter answer failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.seller_id
            where q.status = 'pending' and p.is_bot and q.created_at < now() - interval '1 hour' loop
    begin
      perform private.bot_act(r.seller_id);
      if r.kind = 'supply' then
        answer := private.bot_supplier_answer(r);
        if answer = 'counter' then
          select * into l from public.supply_listings where id = r.listing_id;
          perform public.answer_desk_request(r.id, 'counter', round(private.supply_unit_price(l) * 0.92, 2));
        else
          perform public.answer_desk_request(r.id, answer, null);
        end if;
      else
        perform public.answer_desk_request(r.id, case when abs(hashtext(r.id::text || 'yes')) % 10 < 6 then 'accept' else 'decline' end, null);
      end if;
    exception when others then
      raise warning 'bot desk answer failed: %', sqlerrm;
    end;
  end loop;

  for w in select x.* from public.supply_wants x where x.status = 'open' and x.created_at < now() - interval '1 hour' order by x.created_at limit 50 loop
    select l2.* into l from public.supply_listings l2 join public.profiles o on o.id = l2.owner_id
     where o.is_bot and l2.line_id = w.line_id and l2.currency = w.currency and not l2.stopped and not l2.paused
       and l2.owner_id <> w.buyer_id and not private.linked(w.buyer_id, l2.owner_id) and not private.is_blocked_between(w.buyer_id, l2.owner_id)
       and private.supply_effective_capacity(l2) - private.supply_committed(l2.id) >= w.units
       and w.price >= private.supply_unit_price(l2) * 0.92
     order by hashtext(l2.id::text || w.id::text) limit 1;
    if not found then continue; end if;
    begin
      perform private.bot_act(l.owner_id);
      perform public.answer_supply_want(w.id);
    exception when others then
      raise warning 'bot want answer failed: %', sqlerrm;
    end;
  end loop;
  return made;
end $$;

revoke all on function public.send_desk_request(text, uuid, text, text, text, int, numeric, numeric, numeric, int, int, numeric, numeric, text),
  public.post_supply_want(text, text, text, int, numeric, int), public.withdraw_supply_want(text, text), public.my_supply_wants(),
  public.supply_wants_for_me(), public.answer_supply_want(uuid) from public, anon;
grant execute on function public.send_desk_request(text, uuid, text, text, text, int, numeric, numeric, numeric, int, int, numeric, numeric, text),
  public.post_supply_want(text, text, text, int, numeric, int), public.withdraw_supply_want(text, text), public.my_supply_wants(),
  public.supply_wants_for_me(), public.answer_supply_want(uuid) to authenticated;
revoke all on function private.desk_sign_supply(public.desk_requests, numeric), private.bot_supply_offer(public.bot_companies, text, uuid),
  private.bot_supplier_answer(public.desk_requests) from public, anon, authenticated;

$mig0077$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0077', 'supply_offers');
    raise notice 'applied 0077';
  else
    raise notice 'already applied 0077';
  end if;
end $run0077$;

do $run0078$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0078') then
    execute $mig0078$
create or replace function private.bot_week_sales(cid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(-sum(amount), 0) from public.bot_ledger where company_id = cid and account = 'revenue' and posted_at > now() - interval '7 days';
$$;

create or replace function private.bot_week_costs(cid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount), 0) from public.bot_ledger where company_id = cid and account = 'costs' and posted_at > now() - interval '7 days';
$$;

create or replace function private.bot_weekly_need(cid uuid, p_product text) returns numeric language sql stable security definer set search_path = '' as $$
  select round(private.bot_week_sales(c.id) * 0.4 / greatest(1, cardinality(t.needs)) / private.supply_market_price(c.currency), 2)
    from public.bot_companies c join public.bot_trades t on t.trade_id = c.trade_id
   where c.id = cid and p_product = any(t.needs);
$$;

create or replace function private.bot_contracted(cid uuid, p_product text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(k.units_per_week), 0) from public.supply_contracts k join public.bot_companies c on c.owner_id = k.buyer_id and c.company_key = k.buyer_company_key
   where c.id = cid and k.line_id = p_product and k.ended_at is null;
$$;

create or replace function private.bot_urgency(cid uuid, p_product text) returns numeric language sql stable security definer set search_path = '' as $$
  select case when coalesce(private.bot_weekly_need(cid, p_product), 0) > 0
              then 1 - least(1, private.bot_contracted(cid, p_product) / private.bot_weekly_need(cid, p_product)) else 0 end;
$$;

create or replace function private.bot_supply_offer(c public.bot_companies, ln text, lid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; salt text; need numeric; urgency numeric; price numeric; units int; weeks int;
begin
  select * into l from public.supply_listings where id = lid and not stopped and not paused;
  if not found then return; end if;
  if exists (select 1 from public.desk_requests where buyer_id = c.owner_id and buyer_key = c.company_key and kind = 'supply' and product = ln and status in ('pending', 'countered')) then
    return;
  end if;
  need := coalesce(private.bot_weekly_need(c.id, ln), 0);
  if need < 1 then return; end if;
  urgency := private.bot_urgency(c.id, ln);
  if urgency <= 0 then return; end if;
  price := round(private.supply_unit_price(l) * (0.88 + 0.12 * urgency), 2);
  units := least(ceil(need - private.bot_contracted(c.id, ln))::int, floor(greatest(0, c.cash) / nullif(price, 0) / 4)::int);
  if units < 1 then return; end if;
  salt := c.id::text || ':' || ln || ':' || floor(extract(epoch from now()) / 86400)::text;
  weeks := case when now() - c.opened_at < interval '26 weeks' then (array[4, 8])[1 + abs(hashtext(salt || 'weeks')) % 2] else 13 end;
  perform public.send_desk_request('supply', l.owner_id, l.company_key, c.company_key, ln, units, price, 0, 0, weeks, 0, 0.8, 0, '');
end $$;

create or replace function private.bot_answer_request(r public.desk_requests) returns text language plpgsql stable security definer set search_path = '' as $$
declare c public.bot_companies; margin numeric; capacity numeric; committed numeric; shares numeric; ok boolean := false;
begin
  if r.kind = 'supply' then return private.bot_supplier_answer(r); end if;
  select * into c from public.bot_companies where owner_id = r.seller_id and company_key = r.seller_key and status = 'open';
  if c.id is null then return 'decline'; end if;
  margin := coalesce((c.revenue - c.costs) / nullif(c.revenue, 0), 0);
  if r.kind = 'volume' then
    capacity := greatest(5, c.staff * 4);
    select coalesce(sum(q.units), 0) into committed from public.desk_requests q
     where q.seller_id = r.seller_id and q.seller_key = r.seller_key and q.kind = 'volume' and q.status = 'accepted' and q.answered_at + make_interval(weeks => q.weeks) > now();
    ok := r.units <= capacity - committed and r.discount <= least(0.15, greatest(0, margin) * 0.6) and c.cash > 0;
  else
    select coalesce(sum(q.share), 0) into shares from public.desk_requests q
     where q.seller_id = r.seller_id and q.seller_key = r.seller_key and q.kind = 'account' and q.status = 'accepted';
    ok := r.share <= 0.3 and shares + r.share <= 0.6 and margin >= 0.05 and c.cash > 0;
  end if;
  return case when ok then 'accept' else 'decline' end;
end $$;

create or replace function private.bot_desk(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare t public.companies_public; r public.desk_requests; w public.supply_wants; l public.supply_listings; bc record; salt text; made int := 0;
        urgency numeric; weeks int; pay int; reliability numeric; capacity_listed numeric; units numeric; cash numeric; costs numeric; answer text;
begin
  perform private.desk_expire();

  for t in select c.* from public.companies_public c join public.profiles o on o.id = c.owner_id
            where not o.is_bot and o.deleted_at is null and o.adult_confirmed and o.last_seen_at > now() - interval '14 days'
              and exists (select 1 from public.supply_trade_lines sl where lower(private.supply_trade_name(sl.trade_id)) = lower(c.trade))
            order by c.updated_at desc loop
    exit when made >= 30;
    salt := t.owner_id::text || ':' || t.company_key || ':' || hour_key;
    if (select count(*) from public.desk_requests where seller_id = t.owner_id and seller_key = t.company_key and kind <> 'supply' and status = 'pending') >= 2 then continue; end if;
    select x.id, x.owner_id, x.company_key, x.trade_id, x.product, x.need, x.held, x.staff, x.opened_at into bc from (
      select c.id, c.owner_id, c.company_key, c.trade_id, c.staff, c.opened_at, n.product, private.bot_weekly_need(c.id, n.product) as need, private.bot_contracted(c.id, n.product) as held
        from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
        join public.bot_trades bt2 on bt2.trade_id = c.trade_id
        cross join lateral unnest(bt2.needs) as n(product)
       where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, t.owner_id)
         and exists (select 1 from public.supply_trade_lines sl where sl.line_id = n.product and lower(private.supply_trade_name(sl.trade_id)) = lower(t.trade))
         and not exists (select 1 from public.supply_listings sl where sl.owner_id = t.owner_id and sl.company_key = t.company_key and sl.line_id = n.product and not sl.stopped)
         and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
         and not exists (select 1 from public.desk_requests q where q.buyer_id = c.owner_id and q.buyer_key = c.company_key and q.seller_id = t.owner_id
                          and q.seller_key = t.company_key and q.kind <> 'supply' and q.status in ('pending', 'accepted'))) x
     where x.need >= 1 and x.held < x.need order by x.held / x.need, hashtext(salt || x.id::text) limit 1;
    if not found then continue; end if;
    select coalesce(sum(sl.capacity_per_week), 0) into capacity_listed from public.supply_listings sl where sl.owner_id = t.owner_id and sl.company_key = t.company_key and not sl.stopped;
    cash := (select greatest(0, b.cash) from public.bot_companies b where b.id = bc.id);
    costs := private.bot_week_costs(bc.id);
    begin
      perform private.bot_act(bc.owner_id);
      if bc.need >= 3 then
        units := least(100000, ceil(bc.need - bc.held));
        weeks := case when now() - bc.opened_at < interval '26 weeks' then 13 else 26 end;
        pay := case when cash >= costs * 4 then 0 when cash >= costs * 2 then 2 else 4 end;
        reliability := round(least(1, greatest(0.4, cash / nullif(costs * 6, 0))), 2);
        perform public.send_desk_request('volume', t.owner_id, t.company_key, bc.company_key, '', 0, null, units,
                                         round(0.01 + 0.1 * units / (units + 40), 2), weeks, pay, coalesce(reliability, 0.4), 0, '');
      else
        perform public.send_desk_request('account', t.owner_id, t.company_key, bc.company_key, '', 0, null, 0, 0, 0, 0, 0.8,
                                         round(least(0.3, greatest(0.05, bc.need / (bc.need + capacity_listed + 5))), 2), bc.trade_id);
      end if;
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.buyer_id
            where q.status = 'countered' and p.is_bot and q.answered_at < now() - interval '1 hour' loop
    begin
      select c.id into bc from public.bot_companies c where c.owner_id = r.buyer_id and c.company_key = r.buyer_key;
      urgency := coalesce(private.bot_urgency(bc.id, r.product), 0);
      perform private.bot_act(r.buyer_id);
      perform public.accept_desk_counter(r.id, urgency > 0 and r.counter_price <= r.price * (1 + 0.1 * urgency));
    exception when others then
      raise warning 'bot counter answer failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.seller_id
            where q.status = 'pending' and p.is_bot and q.created_at < now() - interval '1 hour' loop
    begin
      perform private.bot_act(r.seller_id);
      answer := private.bot_answer_request(r);
      if answer = 'counter' then
        select * into l from public.supply_listings where id = r.listing_id;
        perform public.answer_desk_request(r.id, 'counter', round(private.supply_unit_price(l) * 0.92, 2));
      else
        perform public.answer_desk_request(r.id, answer, null);
      end if;
    exception when others then
      raise warning 'bot desk answer failed: %', sqlerrm;
    end;
  end loop;

  for w in select x.* from public.supply_wants x where x.status = 'open' and x.created_at < now() - interval '1 hour' order by x.created_at limit 50 loop
    select l2.* into l from public.supply_listings l2 join public.profiles o on o.id = l2.owner_id
     where o.is_bot and l2.line_id = w.line_id and l2.currency = w.currency and not l2.stopped and not l2.paused
       and l2.owner_id <> w.buyer_id and not private.linked(w.buyer_id, l2.owner_id) and not private.is_blocked_between(w.buyer_id, l2.owner_id)
       and private.supply_effective_capacity(l2) - private.supply_committed(l2.id) >= w.units
       and w.price >= private.supply_unit_price(l2) * 0.92
     order by hashtext(l2.id::text || w.id::text) limit 1;
    if not found then continue; end if;
    begin
      perform private.bot_act(l.owner_id);
      perform public.answer_supply_want(w.id);
    exception when others then
      raise warning 'bot want answer failed: %', sqlerrm;
    end;
  end loop;
  return made;
end $$;

revoke all on function private.bot_week_sales(uuid), private.bot_week_costs(uuid), private.bot_weekly_need(uuid, text), private.bot_contracted(uuid, text),
  private.bot_urgency(uuid, text), private.bot_answer_request(public.desk_requests) from public, anon, authenticated;

$mig0078$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0078', 'bot_buyers');
    raise notice 'applied 0078';
  else
    raise notice 'already applied 0078';
  end if;
end $run0078$;
