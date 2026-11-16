-- The player exchange on the server's clock. A company trades in the hours of its owner's country (local time zone, closed at weekends
-- and on the days of the holiday table). Prices come only from matched orders: the last trade is the price. Limit and market
-- orders are matched on the server; a limit order placed while the market is closed waits (queued) and is matched when it opens.
-- Every amount that moves is computed here and booked through settlements; the app only reports its cash so a buyer cannot
-- order more than they hold. The calls are opened to players again (0034 closed them until the app used them).
-- Opening and matching run from the 'exchange' job, every minute, from heartbeat() and the existing pg_cron job (0017).

-- ---------------------------------------------------------------------------------------------------------------------
-- Exchange calendar: hours per country and the days it is shut. Data, to be extended each year.

create table if not exists public.exchange_calendar (
  country_code text primary key check (country_code ~ '^[A-Z]{2}$'),
  tz text not null,
  opens time not null,
  closes time not null,
  check (closes > opens)
);
create table if not exists public.exchange_holidays (
  country_code text not null references public.exchange_calendar (country_code) on delete cascade,
  day date not null,
  name text not null,
  primary key (country_code, day)
);
alter table public.exchange_calendar enable row level security;
alter table public.exchange_holidays enable row level security;
revoke all on public.exchange_calendar, public.exchange_holidays from anon, authenticated;
grant select on public.exchange_calendar, public.exchange_holidays to authenticated;
create policy exchange_calendar_read on public.exchange_calendar for select to authenticated using (true);
create policy exchange_holidays_read on public.exchange_holidays for select to authenticated using (true);

insert into public.exchange_calendar (country_code, tz, opens, closes) values
  ('US', 'America/New_York', '09:30', '16:00'), ('CA', 'America/Toronto', '09:30', '16:00'), ('UK', 'Europe/London', '08:00', '16:30'),
  ('IE', 'Europe/Dublin', '08:00', '16:30'), ('FR', 'Europe/Paris', '09:00', '17:30'), ('DE', 'Europe/Berlin', '09:00', '17:30'),
  ('NL', 'Europe/Amsterdam', '09:00', '17:30'), ('ES', 'Europe/Madrid', '09:00', '17:30'), ('IT', 'Europe/Rome', '09:00', '17:30'),
  ('NO', 'Europe/Oslo', '09:00', '16:20'), ('SE', 'Europe/Stockholm', '09:00', '17:30'), ('DK', 'Europe/Copenhagen', '09:00', '17:00'),
  ('FI', 'Europe/Helsinki', '10:00', '18:25'), ('PL', 'Europe/Warsaw', '09:00', '17:00'), ('JP', 'Asia/Tokyo', '09:00', '15:30'),
  ('IN', 'Asia/Kolkata', '09:15', '15:30'), ('AU', 'Australia/Sydney', '10:00', '16:00'), ('ZA', 'Africa/Johannesburg', '09:00', '17:00'),
  ('BR', 'America/Sao_Paulo', '10:00', '17:00')
  on conflict (country_code) do nothing;

-- Main public holidays on which the exchange is shut, November 2026 to the end of 2027.
insert into public.exchange_holidays (country_code, day, name)
select v.cc, v.d::date, v.n from (values
  ('US', '2026-11-26', 'Thanksgiving'), ('US', '2026-12-25', 'Christmas Day'), ('US', '2027-01-01', 'New Year''s Day'), ('US', '2027-01-18', 'Martin Luther King Day'),
  ('US', '2027-02-15', 'Presidents Day'), ('US', '2027-03-26', 'Good Friday'), ('US', '2027-05-31', 'Memorial Day'), ('US', '2027-06-18', 'Juneteenth'),
  ('US', '2027-07-05', 'Independence Day'), ('US', '2027-09-06', 'Labor Day'), ('US', '2027-11-25', 'Thanksgiving'), ('US', '2027-12-24', 'Christmas Day'),
  ('CA', '2026-12-25', 'Christmas Day'), ('CA', '2026-12-28', 'Boxing Day'), ('CA', '2027-01-01', 'New Year''s Day'), ('CA', '2027-02-15', 'Family Day'),
  ('CA', '2027-03-26', 'Good Friday'), ('CA', '2027-05-24', 'Victoria Day'), ('CA', '2027-07-01', 'Canada Day'), ('CA', '2027-08-02', 'Civic Holiday'),
  ('CA', '2027-09-06', 'Labour Day'), ('CA', '2027-10-11', 'Thanksgiving'), ('CA', '2027-12-27', 'Christmas Day'), ('CA', '2027-12-28', 'Boxing Day'),
  ('UK', '2026-12-25', 'Christmas Day'), ('UK', '2026-12-28', 'Boxing Day'), ('UK', '2027-01-01', 'New Year''s Day'), ('UK', '2027-03-26', 'Good Friday'),
  ('UK', '2027-03-29', 'Easter Monday'), ('UK', '2027-05-03', 'Early May bank holiday'), ('UK', '2027-05-31', 'Spring bank holiday'),
  ('UK', '2027-08-30', 'Summer bank holiday'), ('UK', '2027-12-27', 'Christmas Day'), ('UK', '2027-12-28', 'Boxing Day'),
  ('IE', '2026-12-25', 'Christmas Day'), ('IE', '2026-12-28', 'St Stephen''s Day'), ('IE', '2027-01-01', 'New Year''s Day'), ('IE', '2027-03-17', 'St Patrick''s Day'),
  ('IE', '2027-03-26', 'Good Friday'), ('IE', '2027-03-29', 'Easter Monday'), ('IE', '2027-05-03', 'May bank holiday'), ('IE', '2027-06-07', 'June bank holiday'),
  ('IE', '2027-08-02', 'August bank holiday'), ('IE', '2027-10-25', 'October bank holiday'), ('IE', '2027-12-27', 'Christmas Day'), ('IE', '2027-12-28', 'St Stephen''s Day'),
  ('FR', '2026-12-24', 'Christmas Eve'), ('FR', '2026-12-25', 'Christmas Day'), ('FR', '2026-12-31', 'New Year''s Eve'), ('FR', '2027-01-01', 'New Year''s Day'),
  ('FR', '2027-03-26', 'Good Friday'), ('FR', '2027-03-29', 'Easter Monday'), ('FR', '2027-12-24', 'Christmas Eve'), ('FR', '2027-12-31', 'New Year''s Eve'),
  ('DE', '2026-12-24', 'Christmas Eve'), ('DE', '2026-12-25', 'Christmas Day'), ('DE', '2026-12-31', 'New Year''s Eve'), ('DE', '2027-01-01', 'New Year''s Day'),
  ('DE', '2027-03-26', 'Good Friday'), ('DE', '2027-03-29', 'Easter Monday'), ('DE', '2027-12-24', 'Christmas Eve'), ('DE', '2027-12-31', 'New Year''s Eve'),
  ('NL', '2026-12-24', 'Christmas Eve'), ('NL', '2026-12-25', 'Christmas Day'), ('NL', '2026-12-31', 'New Year''s Eve'), ('NL', '2027-01-01', 'New Year''s Day'),
  ('NL', '2027-03-26', 'Good Friday'), ('NL', '2027-03-29', 'Easter Monday'), ('NL', '2027-12-24', 'Christmas Eve'), ('NL', '2027-12-31', 'New Year''s Eve'),
  ('ES', '2026-12-24', 'Christmas Eve'), ('ES', '2026-12-25', 'Christmas Day'), ('ES', '2026-12-31', 'New Year''s Eve'), ('ES', '2027-01-01', 'New Year''s Day'),
  ('ES', '2027-03-26', 'Good Friday'), ('ES', '2027-03-29', 'Easter Monday'), ('ES', '2027-12-24', 'Christmas Eve'), ('ES', '2027-12-31', 'New Year''s Eve'),
  ('IT', '2026-12-24', 'Christmas Eve'), ('IT', '2026-12-25', 'Christmas Day'), ('IT', '2026-12-31', 'New Year''s Eve'), ('IT', '2027-01-01', 'New Year''s Day'),
  ('IT', '2027-03-26', 'Good Friday'), ('IT', '2027-03-29', 'Easter Monday'), ('IT', '2027-12-24', 'Christmas Eve'), ('IT', '2027-12-31', 'New Year''s Eve'),
  ('NO', '2026-12-24', 'Christmas Eve'), ('NO', '2026-12-25', 'Christmas Day'), ('NO', '2026-12-31', 'New Year''s Eve'), ('NO', '2027-01-01', 'New Year''s Day'),
  ('NO', '2027-03-25', 'Maundy Thursday'), ('NO', '2027-03-26', 'Good Friday'), ('NO', '2027-03-29', 'Easter Monday'), ('NO', '2027-05-06', 'Ascension Day'),
  ('NO', '2027-05-17', 'Constitution Day'), ('NO', '2027-12-24', 'Christmas Eve'), ('NO', '2027-12-31', 'New Year''s Eve'),
  ('SE', '2026-12-24', 'Christmas Eve'), ('SE', '2026-12-25', 'Christmas Day'), ('SE', '2026-12-31', 'New Year''s Eve'), ('SE', '2027-01-01', 'New Year''s Day'),
  ('SE', '2027-01-06', 'Epiphany'), ('SE', '2027-03-26', 'Good Friday'), ('SE', '2027-03-29', 'Easter Monday'), ('SE', '2027-05-06', 'Ascension Day'),
  ('SE', '2027-06-25', 'Midsummer Eve'), ('SE', '2027-12-24', 'Christmas Eve'), ('SE', '2027-12-31', 'New Year''s Eve'),
  ('DK', '2026-12-24', 'Christmas Eve'), ('DK', '2026-12-25', 'Christmas Day'), ('DK', '2026-12-31', 'New Year''s Eve'), ('DK', '2027-01-01', 'New Year''s Day'),
  ('DK', '2027-03-25', 'Maundy Thursday'), ('DK', '2027-03-26', 'Good Friday'), ('DK', '2027-03-29', 'Easter Monday'), ('DK', '2027-05-06', 'Ascension Day'),
  ('DK', '2027-05-07', 'Day after Ascension'), ('DK', '2027-05-17', 'Whit Monday'), ('DK', '2027-12-24', 'Christmas Eve'), ('DK', '2027-12-31', 'New Year''s Eve'),
  ('FI', '2026-12-24', 'Christmas Eve'), ('FI', '2026-12-25', 'Christmas Day'), ('FI', '2026-12-31', 'New Year''s Eve'), ('FI', '2027-01-01', 'New Year''s Day'),
  ('FI', '2027-01-06', 'Epiphany'), ('FI', '2027-03-26', 'Good Friday'), ('FI', '2027-03-29', 'Easter Monday'), ('FI', '2027-05-06', 'Ascension Day'),
  ('FI', '2027-06-25', 'Midsummer Eve'), ('FI', '2027-12-06', 'Independence Day'), ('FI', '2027-12-24', 'Christmas Eve'), ('FI', '2027-12-31', 'New Year''s Eve'),
  ('PL', '2026-12-24', 'Christmas Eve'), ('PL', '2026-12-25', 'Christmas Day'), ('PL', '2026-12-31', 'New Year''s Eve'), ('PL', '2027-01-01', 'New Year''s Day'),
  ('PL', '2027-01-06', 'Epiphany'), ('PL', '2027-03-29', 'Easter Monday'), ('PL', '2027-05-03', 'Constitution Day'), ('PL', '2027-05-27', 'Corpus Christi'),
  ('PL', '2027-11-01', 'All Saints'), ('PL', '2027-11-11', 'Independence Day'), ('PL', '2027-12-24', 'Christmas Eve'), ('PL', '2027-12-31', 'New Year''s Eve'),
  ('JP', '2026-12-31', 'Year-end'), ('JP', '2027-01-01', 'New Year''s Day'), ('JP', '2027-01-11', 'Coming of Age Day'), ('JP', '2027-02-11', 'Foundation Day'),
  ('JP', '2027-02-23', 'Emperor''s Birthday'), ('JP', '2027-03-22', 'Vernal Equinox'), ('JP', '2027-04-29', 'Showa Day'), ('JP', '2027-05-03', 'Constitution Day'),
  ('JP', '2027-05-04', 'Greenery Day'), ('JP', '2027-05-05', 'Children''s Day'), ('JP', '2027-07-19', 'Marine Day'), ('JP', '2027-08-11', 'Mountain Day'),
  ('JP', '2027-09-20', 'Respect for the Aged Day'), ('JP', '2027-09-23', 'Autumnal Equinox'), ('JP', '2027-10-11', 'Sports Day'), ('JP', '2027-11-03', 'Culture Day'),
  ('JP', '2027-11-23', 'Labour Thanksgiving'), ('JP', '2027-12-31', 'Year-end'),
  ('IN', '2026-11-24', 'Guru Nanak Jayanti'), ('IN', '2026-12-25', 'Christmas Day'), ('IN', '2027-01-26', 'Republic Day'), ('IN', '2027-03-26', 'Good Friday'),
  ('AU', '2026-12-25', 'Christmas Day'), ('AU', '2026-12-28', 'Boxing Day'), ('AU', '2027-01-01', 'New Year''s Day'), ('AU', '2027-01-26', 'Australia Day'),
  ('AU', '2027-03-26', 'Good Friday'), ('AU', '2027-03-29', 'Easter Monday'), ('AU', '2027-04-26', 'Anzac Day'), ('AU', '2027-06-14', 'King''s Birthday'),
  ('AU', '2027-12-27', 'Christmas Day'), ('AU', '2027-12-28', 'Boxing Day'),
  ('ZA', '2026-12-16', 'Day of Reconciliation'), ('ZA', '2026-12-25', 'Christmas Day'), ('ZA', '2027-01-01', 'New Year''s Day'), ('ZA', '2027-03-22', 'Human Rights Day'),
  ('ZA', '2027-03-26', 'Good Friday'), ('ZA', '2027-03-29', 'Family Day'), ('ZA', '2027-04-27', 'Freedom Day'), ('ZA', '2027-06-16', 'Youth Day'),
  ('ZA', '2027-08-09', 'Women''s Day'), ('ZA', '2027-09-24', 'Heritage Day'), ('ZA', '2027-12-16', 'Day of Reconciliation'), ('ZA', '2027-12-27', 'Christmas Day'),
  ('BR', '2026-11-20', 'Black Awareness Day'), ('BR', '2026-12-24', 'Christmas Eve'), ('BR', '2026-12-25', 'Christmas Day'), ('BR', '2026-12-31', 'New Year''s Eve'),
  ('BR', '2027-01-01', 'New Year''s Day'), ('BR', '2027-02-08', 'Carnival'), ('BR', '2027-02-09', 'Carnival'), ('BR', '2027-03-26', 'Good Friday'),
  ('BR', '2027-04-21', 'Tiradentes Day'), ('BR', '2027-05-27', 'Corpus Christi'), ('BR', '2027-09-07', 'Independence Day'), ('BR', '2027-10-12', 'Our Lady of Aparecida'),
  ('BR', '2027-11-02', 'All Souls'), ('BR', '2027-12-24', 'Christmas Eve'), ('BR', '2027-12-31', 'New Year''s Eve')
) as v(cc, d, n)
on conflict (country_code, day) do nothing;

-- ---------------------------------------------------------------------------------------------------------------------
-- Clock helpers. A country with no calendar trades by the US calendar.

create or replace function private.exchange_cal(cc text) returns public.exchange_calendar language sql stable security definer set search_path = '' as $$
  select c.* from public.exchange_calendar c
   where c.country_code = case when exists (select 1 from public.exchange_calendar x where x.country_code = cc) then cc else 'US' end;
$$;

create or replace function private.exchange_is_open(cc text) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare c public.exchange_calendar := private.exchange_cal(cc); loc timestamp;
begin
  loc := now() at time zone c.tz;
  return extract(isodow from loc) < 6
     and not exists (select 1 from public.exchange_holidays h where h.country_code = c.country_code and h.day = loc::date)
     and loc::time >= c.opens and loc::time < c.closes;
end $$;

-- The next opening, or null while the market is open.
create or replace function private.exchange_next_open(cc text) returns timestamptz language plpgsql stable security definer set search_path = '' as $$
declare c public.exchange_calendar := private.exchange_cal(cc); d date; n int; t timestamptz;
begin
  if private.exchange_is_open(cc) then return null; end if;
  for n in 0..14 loop
    d := (now() at time zone c.tz)::date + n;
    continue when extract(isodow from d) >= 6 or exists (select 1 from public.exchange_holidays h where h.country_code = c.country_code and h.day = d);
    t := (d + c.opens) at time zone c.tz;
    if t > now() then return t; end if;
  end loop;
  return null;
end $$;

create or replace function private.exchange_closes_at(cc text) returns timestamptz language plpgsql stable security definer set search_path = '' as $$
declare c public.exchange_calendar := private.exchange_cal(cc);
begin
  if not private.exchange_is_open(cc) then return null; end if;
  return ((now() at time zone c.tz)::date + c.closes) at time zone c.tz;
end $$;

create or replace function private.exchange_day_start(cc text) returns timestamptz language sql stable security definer set search_path = '' as $$
  select date_trunc('day', now() at time zone (private.exchange_cal(cc)).tz) at time zone (private.exchange_cal(cc)).tz;
$$;

-- A listing trades in the country of its owner.
create or replace function private.exchange_cc(lid uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select p.country_code from public.exchange_listings l join public.profiles p on p.id = l.owner_id where l.id = lid), 'US');
$$;

-- The previous close is the last trade before today's trading day began; the day limit is measured from it.
create or replace function private.exchange_close_ref(lid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select t.price from public.exchange_trades t
   where t.listing_id = lid and t.traded_at < private.exchange_day_start(private.exchange_cc(lid))
   order by t.id desc limit 1;
$$;

alter table public.exchange_orders add column if not exists queued boolean not null default false;

-- ---------------------------------------------------------------------------------------------------------------------
-- Matching: price-time priority, the resting order's price is the trade price. Only orders that are not queued rest in the book.

create or replace function private.exchange_match(p_order uuid) returns bigint language plpgsql security definer set search_path = '' as $$
declare mine public.exchange_orders; l public.exchange_listings; cb numeric[]; o public.exchange_orders; fill bigint; filled bigint := 0; allow bigint;
        buyer uuid; seller uuid; sh public.exchange_holdings; basis numeric; gross numeric; tax numeric; gtax numeric; bcc text; scc text; buyer_bot boolean; seller_bot boolean;
begin
  select * into mine from public.exchange_orders where id = p_order and status = 'open' and not queued for update;
  if not found then return 0; end if;
  select * into l from public.exchange_listings where id = mine.listing_id and delisted_at is null for update;
  if not found then return 0; end if;
  if mine.side = 'sell' and mine.trader_id = l.owner_id and private.exchange_insider_block(l) is not null then return 0; end if;
  cb := private.exchange_close_bounds(l);
  for o in select * from public.exchange_orders x where x.listing_id = l.id and x.status = 'open' and not x.queued and x.side <> mine.side and x.id <> mine.id
            and x.price between cb[1] and cb[2]
            and ((mine.side = 'buy' and x.price <= mine.price) or (mine.side = 'sell' and x.price >= mine.price))
            and not (x.side = 'sell' and x.trader_id = l.owner_id and private.exchange_insider_block(l) is not null)
            and x.trader_id <> mine.trader_id and not private.linked(x.trader_id, mine.trader_id) and not private.is_blocked_between(x.trader_id, mine.trader_id)
          order by case when mine.side = 'buy' then x.price end asc, case when mine.side = 'sell' then x.price end desc, x.created_at for update loop
    exit when mine.remaining = 0;
    buyer := case when mine.side = 'buy' then mine.trader_id else o.trader_id end;
    seller := case when mine.side = 'sell' then mine.trader_id else o.trader_id end;
    select * into sh from public.exchange_holdings where listing_id = l.id and owner_id = seller for update;
    continue when coalesce(sh.shares, 0) <= 0;
    allow := private.pair_allowance(l.id, buyer, seller, l.total_shares);
    fill := least(mine.remaining, o.remaining, sh.shares, allow);
    continue when fill <= 0;
    select is_bot into buyer_bot from public.profiles where id = buyer;
    select is_bot into seller_bot from public.profiles where id = seller;
    gross := round(fill * o.price, 2);
    basis := case when sh.shares > 0 then sh.cost * fill / sh.shares else 0 end;
    select country_code into bcc from public.profiles where id = buyer;
    select country_code into scc from public.profiles where id = seller;
    tax := case when buyer_bot then 0 else round(gross * private.transfer_tax_rate(bcc), 2) end;
    gtax := case when seller_bot then 0 else round(greatest(0, gross - basis) * private.gains_tax_rate(scc), 2) end;
    update public.exchange_holdings set shares = shares - fill, cost = cost - basis where listing_id = l.id and owner_id = seller;
    insert into public.exchange_holdings (listing_id, owner_id, shares, cost) values (l.id, buyer, fill, gross)
      on conflict (listing_id, owner_id) do update set shares = public.exchange_holdings.shares + fill, cost = public.exchange_holdings.cost + gross;
    update public.exchange_orders set remaining = remaining - fill, status = (case when remaining - fill = 0 then 'filled' else 'open' end)::public.exchange_order_status where id = o.id;
    mine.remaining := mine.remaining - fill; filled := filled + fill;
    insert into public.exchange_trades (listing_id, buyer_id, seller_id, shares, price) values (l.id, buyer, seller, fill, o.price);
    perform private.settle(buyer, -(gross + tax), l.currency, 'exchange_purchase', l.id::text, 'Bought ' || fill || ' shares of ' || l.name,
      jsonb_build_object('listingID', l.id, 'shares', fill, 'price', o.price, 'transferTax', tax));
    perform private.settle(seller, gross - gtax, l.currency, 'exchange_sale', l.id::text, 'Sold ' || fill || ' shares of ' || l.name,
      jsonb_build_object('listingID', l.id, 'shares', fill, 'price', o.price, 'gainsTax', gtax));
    perform private.treasury_post(bcc, tax, 'exchange_transfer_tax', l.id::text);
    perform private.treasury_post(scc, gtax, 'exchange_gains_tax', l.id::text);
  end loop;
  update public.exchange_orders set remaining = mine.remaining, status = (case when mine.remaining = 0 then 'filled' else 'open' end)::public.exchange_order_status where id = mine.id;
  return filled;
end $$;

-- At the opening bell: queued orders join the book in the order they were placed and are matched.
create or replace function private.exchange_tick() returns int language plpgsql security definer set search_path = '' as $$
declare l public.exchange_listings; o public.exchange_orders; n int := 0;
begin
  for l in select * from public.exchange_listings where delisted_at is null
            and exists (select 1 from public.exchange_orders q where q.listing_id = exchange_listings.id and q.queued and q.status = 'open') loop
    continue when not private.exchange_is_open(private.exchange_cc(l.id));
    for o in select * from public.exchange_orders where listing_id = l.id and queued and status = 'open' order by created_at for update skip locked loop
      update public.exchange_orders set queued = false where id = o.id;
      perform private.exchange_match(o.id);
      n := n + 1;
    end loop;
  end loop;
  return n;
end $$;

insert into public.job_runs (name, every) values ('exchange', interval '1 minute') on conflict (name) do update set every = interval '1 minute';

create or replace function private.run_due_jobs() returns int language plpgsql security definer set search_path = '' as $$
declare j public.job_runs; n int := 0;
begin
  for j in select * from public.job_runs where last_run is null or last_run + every <= now() order by name for update skip locked loop
    update public.job_runs set last_run = now() where name = j.name;
    begin
      if j.name = 'auctions' then perform private.settle_due_auctions();
      elsif j.name = 'bots' then perform private.bot_tick();
      elsif j.name = 'orders' then perform private.expire_orders();
      elsif j.name = 'supply' then perform private.run_supply_week(date_trunc('week', now())::date - 7);
      elsif j.name = 'startups' then perform private.run_startup_expiry();
      elsif j.name = 'ventures' then perform private.run_venture_housekeeping();
      elsif j.name = 'news' then perform private.run_news_cleanup();
      elsif j.name = 'elections' then perform private.run_election_cycle();
      elsif j.name = 'market' then perform private.market_tick();
      elsif j.name = 'exchange' then perform private.exchange_tick();
      end if;
      n := n + 1;
    exception when others then
      raise warning 'job % failed: %', j.name, sqlerrm;
    end;
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Orders. p_price null is a market order: it takes the best prices inside the day limit and what is left is cancelled.
-- p_cash is the cash the app shows; a buy must fit in it together with the player's other open buy orders.

create or replace function public.place_live_order(p_listing uuid, p_side public.exchange_side, p_shares bigint, p_price numeric, p_currency text, p_cash numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.exchange_listings; cb numeric[]; ib text; nav numeric; px numeric; cc text; open_now boolean; market boolean := p_price is null;
        oid uuid; filled bigint := 0; left_over bigint; need numeric; reserved numeric; is_queued boolean; ccb text;
begin
  perform private.require_free(uid, 'trade');
  select * into l from public.exchange_listings where id = p_listing and delisted_at is null for update;
  if not found or private.is_blocked_between(uid, l.owner_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_currency <> l.currency then raise exception 'currency_mismatch' using errcode = 'P0001'; end if;
  if p_shares is null or p_shares <= 0 or (not market and p_price <= 0) then raise exception 'invalid_order' using errcode = 'P0001'; end if;
  if now() - (select created_at from public.profiles where id = uid) < private.weeks(4) then raise exception 'new_account' using errcode = 'P0001'; end if;
  cc := private.exchange_cc(l.id);
  open_now := private.exchange_is_open(cc);
  if market and not open_now then raise exception 'market_closed' using errcode = 'P0001'; end if;
  nav := private.exchange_nav(l);
  cb := private.exchange_close_bounds(l);
  px := case when market then (case when p_side = 'buy' then cb[2] else cb[1] end) else round(p_price, 4) end;
  if px < nav * private.rule_num('band.exchange_low') or px > nav * private.rule_num('band.exchange_high') then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if px < cb[1] or px > cb[2] then raise exception 'outside_day_limit' using errcode = 'P0001'; end if;
  if p_side = 'buy' and uid <> l.owner_id and p_shares > private.exchange_buyable(l, uid) then raise exception 'holder_cap' using errcode = 'P0001'; end if;
  if p_side = 'sell' and uid = l.owner_id then
    ib := private.exchange_insider_block(l);
    if ib is not null then raise exception using message = ib, errcode = 'P0001'; end if;
  end if;
  if p_side = 'sell' and p_shares > private.exchange_sellable(l, uid) then raise exception 'too_many' using errcode = 'P0001'; end if;
  if (select count(*) from public.exchange_orders where trader_id = uid and status = 'open') >= private.exchange_const('open_orders')::int then raise exception 'too_many_orders' using errcode = 'P0001'; end if;
  if p_side = 'buy' then
    select country_code into ccb from public.profiles where id = uid;
    need := round(p_shares * px * (1 + private.transfer_tax_rate(ccb)), 2);
    select coalesce(sum(o.remaining * o.price), 0) into reserved from public.exchange_orders o where o.trader_id = uid and o.status = 'open' and o.side = 'buy';
    if p_cash is null or need + reserved > p_cash then raise exception 'exchange_cash' using errcode = 'P0001'; end if;
  end if;
  is_queued := not open_now;
  insert into public.exchange_orders (listing_id, trader_id, side, shares, remaining, price, queued) values (l.id, uid, p_side, p_shares, p_shares, px, is_queued) returning id into oid;
  if not is_queued then
    filled := private.exchange_match(oid);
    if market then update public.exchange_orders set status = 'cancelled' where id = oid and status = 'open'; end if;
  end if;
  select remaining into left_over from public.exchange_orders where id = oid;
  return jsonb_build_object('orderID', oid, 'filled', filled, 'remaining', case when market then 0 else left_over end, 'queued', is_queued,
                            'opensAt', case when is_queued then private.exchange_next_open(cc) else null end);
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Reads

create or replace function public.exchange_board() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(row_to_json(r)::jsonb order by r."listedAt") from (
    select l.id, l.name, l.company_key as "companyKey", l.owner_id as "ownerID", private.display_name(l.owner_id) as "ownerName", l.owner_id = uid as mine, c.cc as country, l.currency,
           l.total_shares as "totalShares", round(px.price * l.total_shares, 2) as "marketCap", px.price, px.prev as "prevClose",
           case when px.prev > 0 then round((px.price / px.prev - 1)::numeric, 4) else 0 end as change,
           coalesce(s.hi, px.price) as "dayHigh", coalesce(s.lo, px.price) as "dayLow", s.vol as volume,
           (select max(o.price) from public.exchange_orders o where o.listing_id = l.id and o.side = 'buy' and o.status = 'open' and not o.queued) as "bestBid",
           (select min(o.price) from public.exchange_orders o where o.listing_id = l.id and o.side = 'sell' and o.status = 'open' and not o.queued) as "bestAsk",
           round(private.exchange_nav(l), 4) as "navPerShare", (private.exchange_close_bounds(l))[1] as "limitLow", (private.exchange_close_bounds(l))[2] as "limitHigh",
           private.exchange_is_open(c.cc) as "isOpen", private.exchange_next_open(c.cc) as "opensAt", private.exchange_closes_at(c.cc) as "closesAt",
           (select tz from public.exchange_calendar where country_code = (private.exchange_cal(c.cc)).country_code) as tz,
           coalesce((select h.shares from public.exchange_holdings h where h.listing_id = l.id and h.owner_id = uid), 0) as "myShares",
           (select max(t.traded_at) from public.exchange_trades t where t.listing_id = l.id) as "lastTradeAt", l.listed_at as "listedAt"
      from public.exchange_listings l
     cross join lateral (select private.exchange_cc(l.id) as cc) c
     cross join lateral (select coalesce(private.exchange_last_price(l.id), private.exchange_nav(l)) as price,
                                coalesce(private.exchange_close_ref(l.id), private.exchange_nav(l)) as prev) px
     cross join lateral (select max(t.price) as hi, min(t.price) as lo, coalesce(sum(t.shares), 0) as vol from public.exchange_trades t
                          where t.listing_id = l.id and t.traded_at >= private.exchange_day_start(c.cc)) s
     where l.delisted_at is null and not private.is_blocked_between(uid, l.owner_id)) r), '[]'::jsonb);
end $$;

-- Depth of one company's book (resting orders only), the latest trades and the player's own orders in it.
create or replace function public.exchange_book(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.exchange_listings;
begin
  select * into l from public.exchange_listings where id = p_listing and delisted_at is null;
  if not found or private.is_blocked_between(uid, l.owner_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'bids', coalesce((select jsonb_agg(jsonb_build_object('price', x.price, 'shares', x.shares) order by x.price desc) from (
        select price, sum(remaining) as shares from public.exchange_orders where listing_id = l.id and side = 'buy' and status = 'open' and not queued group by price order by price desc limit 8) x), '[]'::jsonb),
    'asks', coalesce((select jsonb_agg(jsonb_build_object('price', x.price, 'shares', x.shares) order by x.price) from (
        select price, sum(remaining) as shares from public.exchange_orders where listing_id = l.id and side = 'sell' and status = 'open' and not queued group by price order by price limit 8) x), '[]'::jsonb),
    'trades', coalesce((select jsonb_agg(jsonb_build_object('price', t.price, 'shares', t.shares, 'at', t.traded_at) order by t.id desc) from (
        select * from public.exchange_trades where listing_id = l.id order by id desc limit 20) t), '[]'::jsonb));
end $$;

create or replace function public.exchange_me() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object(
    'holdings', coalesce((select jsonb_agg(jsonb_build_object('listingID', h.listing_id, 'name', l.name, 'currency', l.currency, 'shares', h.shares, 'cost', h.cost,
        'price', coalesce(private.exchange_last_price(l.id), private.exchange_nav(l)),
        'value', round(h.shares * coalesce(private.exchange_last_price(l.id), private.exchange_nav(l)), 2)) order by l.name)
        from public.exchange_holdings h join public.exchange_listings l on l.id = h.listing_id where h.owner_id = uid and h.shares > 0 and l.delisted_at is null), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'listingID', o.listing_id, 'name', l.name, 'side', o.side, 'shares', o.shares, 'remaining', o.remaining,
        'price', o.price, 'queued', o.queued, 'createdAt', o.created_at) order by o.created_at desc)
        from public.exchange_orders o join public.exchange_listings l on l.id = o.listing_id where o.trader_id = uid and o.status = 'open'), '[]'::jsonb));
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.list_on_exchange(text, text, numeric, text), public.report_exchange_value(uuid, numeric), public.cancel_exchange_order(uuid),
  public.delist_from_exchange(uuid), public.place_live_order(uuid, public.exchange_side, bigint, numeric, text, numeric), public.exchange_board(),
  public.exchange_book(uuid), public.exchange_me() to authenticated;
