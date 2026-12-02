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
