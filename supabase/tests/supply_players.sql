-- Supplier rules: every line has player suppliers in each currency in use, the world fills the gap with computer-run players
-- that look like players, steps back when real players cover a line, and keeps them when the other computer-run players are removed.

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

-- Open suppliers of a line in a currency with room for the units asked.
create function pg_temp.suppliers(ln text, cur text, units bigint default 1) returns int language sql as $$
  select count(distinct l.owner_id)::int from public.supply_listings l
   where l.line_id = ln and l.currency = cur and not l.stopped and not l.paused
     and private.supply_effective_capacity(l)::bigint - private.supply_committed(l.id) >= units;
$$;

create temp table sp_cast (k text primary key, id uuid);
insert into sp_cast values ('buyer', pg_temp.mk_player('Nora Buyer', 'NO')), ('r1', pg_temp.mk_player('Real One', 'NO')),
                           ('r2', pg_temp.mk_player('Real Two', 'NO')), ('admin', pg_temp.mk_player('Olav Keeper', 'NO'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from sp_cast where k = $1 $$;

-- Every line gets two suppliers in the currency players use, and only there. A second run adds nothing.
do $$
declare made int; ln text; n int;
begin
  delete from public.world_flags where key = 'fakes_removed';
  made := private.supply_fill();
  if made < 2 * (select count(distinct line_id) from public.supply_trade_lines) then raise exception 'only % supplier listings made', made; end if;
  for ln in select distinct line_id from public.supply_trade_lines loop
    if pg_temp.suppliers(ln, 'NOK', 26) < 2 then raise exception 'line % has % suppliers', ln, pg_temp.suppliers(ln, 'NOK', 26); end if;
  end loop;
  if exists (select 1 from public.supply_listings where currency <> 'NOK') then raise exception 'suppliers opened in a currency nobody uses'; end if;
  if private.supply_fill() <> 0 then raise exception 'a second run opened more suppliers'; end if;
  select count(*) into n from public.supply_listings l
   where not exists (select 1 from public.supply_trade_lines t where t.trade_id = l.trade_id and t.line_id = l.line_id);
  if n > 0 then raise exception '% listings are on a line their trade does not supply', n; end if;
end $$;

-- The owners read as players: a player name, a country with the listing's currency, a company card, a record, no leaderboard row.
do $$
declare n int;
begin
  select count(*) into n from public.supply_listings l join public.profiles p on p.id = l.owner_id join public.bots b on b.user_id = p.id
   where b.supplier and not b.active and p.is_bot and p.deleted_at is null and p.country_code = 'NO' and p.adult_confirmed
     and (p.display_name ~ '^Player [0-9A-F]{4}$' or p.display_name ~ '^[A-Za-z][A-Za-z0-9_]{2,15}$')
     and exists (select 1 from public.companies_public c where c.owner_id = l.owner_id and c.company_key = l.company_key and c.name = l.company_name)
     and l.orders_total > 0 and l.clean_weeks >= 10;
  if n <> (select count(*) from public.supply_listings) then raise exception 'only % of the suppliers read as players', n; end if;
  if exists (select 1 from public.supply_listings group by owner_id having count(*) > 3) then raise exception 'one owner runs more than three supplier companies'; end if;
  if exists (select 1 from public.leaderboard_entries e join public.bots b on b.user_id = e.user_id where b.supplier) then
    raise exception 'a supplier owner is on the leaderboard';
  end if;
  if exists (select 1 from public.profiles group by lower(display_name) having count(*) > 1) then raise exception 'two players share a name'; end if;
end $$;

-- A deal carries the need the game worked out, takes what the supplier has room for, and the suppliers grow to cover it.
do $$
declare buyer uuid := pg_temp.id('buyer'); l public.supply_listings; r jsonb; cap int;
begin
  select * into l from public.supply_listings where line_id = 'bread' and currency = 'NOK' order by id limit 1;
  cap := private.supply_effective_capacity(l);
  perform pg_temp.as_user(buyer);
  r := public.sign_supply_contract('own.1', 'bread', l.id, cap + 500, 'NOK');
  if (r ->> 'need')::int <> cap + 500 or (r ->> 'unitsPerWeek')::int <> cap then raise exception 'deal is %', r; end if;
  if r ->> 'supplierName' <> (select display_name from public.profiles where id = l.owner_id) then raise exception 'supplier name is %', r ->> 'supplierName'; end if;
  perform private.supply_fill();
  if pg_temp.suppliers('bread', 'NOK', ceil((cap + 500) * 1.3)::bigint) < 2 then raise exception 'suppliers did not grow to the need'; end if;
  if not exists (select 1 from public.supply_reports where listing_id = l.id and delivered_pct between 95 and 99) then raise exception 'no delivery record'; end if;
end $$;

-- Two real players with room on a line: the world's suppliers without buyers stop, the one with a buyer stays.
do $$
declare busy uuid; n int; k text;
begin
  select listing_id into busy from public.supply_contracts where ended_at is null and line_id = 'bread';
  foreach k in array array['r1', 'r2'] loop
    insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, price_tier, quality_tier, capacity_per_week,
                                        lead_days, min_order, terms_days, unit_value, currency, clean_weeks)
      values (pg_temp.id(k), 'own.5', k || ' Bakes', 'bakery', 'Oslo', '', 'bread', 1, 1, 1000000, 1, 1, 14, 10, 'NOK', 12);
  end loop;
  perform private.supply_fill();
  select count(*) into n from public.supply_listings l join public.bots b on b.user_id = l.owner_id
   where b.supplier and l.line_id = 'bread' and not l.stopped;
  if n <> 1 or not exists (select 1 from public.supply_listings where id = busy and not stopped) then raise exception '% computer-run bread suppliers still open', n; end if;
  if pg_temp.suppliers('beer', 'NOK') < 2 then raise exception 'another line lost its suppliers'; end if;
end $$;

-- Removing the computer-run players keeps the suppliers and their deals, and the hourly job keeps the lines filled.
do $$
declare a uuid := pg_temp.id('admin'); before int; ln text;
begin
  perform private.bot_tick();
  if not exists (select 1 from public.bots where not supplier) then raise exception 'no ordinary computer-run players to remove'; end if;
  select count(*) into before from public.supply_listings where not stopped;
  insert into public.admins (user_id) values (a);
  perform pg_temp.as_user(a);
  perform public.admin_remove_fake_players('Supplier test');
  if exists (select 1 from public.profiles p join public.bots b on b.user_id = p.id where not b.supplier and p.deleted_at is null) then
    raise exception 'an ordinary computer-run player is still there';
  end if;
  if exists (select 1 from public.profiles p join public.bots b on b.user_id = p.id where b.supplier and p.deleted_at is not null) then
    raise exception 'a supplier owner was removed';
  end if;
  if (select count(*) from public.supply_listings where not stopped) <> before then raise exception 'supplier listings changed'; end if;
  if not exists (select 1 from public.supply_contracts where ended_at is null and line_id = 'bread') then raise exception 'the deal ended'; end if;
  update public.supply_listings set stopped = true where line_id = 'beer';
  if private.bot_tick() <> 0 then raise exception 'ordinary computer-run players came back'; end if;
  if pg_temp.suppliers('beer', 'NOK') < 2 then raise exception 'the hourly job did not refill a line'; end if;
end $$;
