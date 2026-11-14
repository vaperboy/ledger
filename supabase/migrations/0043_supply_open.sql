-- Supply between players opens to the app: reading the suppliers of a currency, offering what a company's trade produces,
-- signing and ending a deal. Prices stay near the market price of a unit, a player's offer has a size limit, calls are
-- counted per day, and money still moves only through the weekly settlement and the end fee.

create table private.supply_calls (
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  day date not null default current_date,
  n int not null default 0,
  primary key (user_id, kind, day)
);

-- The currencies players' companies buy in, so the world keeps suppliers there too, not only where players live.
create table private.supply_wanted (
  currency text primary key check (currency ~ '^[A-Z]{3}$'),
  seen_at timestamptz not null default now()
);

do $$
declare def text := pg_get_functiondef('private.supply_fill()'::regprocedure);
        old text := $a$p.last_seen_at > now() - interval '14 days' order by 1 loop$a$;
begin
  if position(old in def) = 0 then raise exception 'supply_fill has changed: its currency loop was not found'; end if;
  execute replace(def, old, $a$p.last_seen_at > now() - interval '14 days'
             union select w.currency from private.supply_wanted w where w.seen_at > now() - interval '14 days' order by 1 loop$a$);
end $$;

-- Counts one call of a kind today and refuses past the daily cap.
create function private.supply_limit(uid uuid, k text, cap int) returns void language plpgsql security definer set search_path = '' as $$
declare seen int;
begin
  insert into private.supply_calls as c (user_id, kind, n) values (uid, k, 1)
    on conflict (user_id, kind, day) do update set n = c.n + 1 returning c.n into seen;
  if seen > cap then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  delete from private.supply_calls where user_id = uid and day < current_date - 7;
end $$;

-- What one unit of supply is worth in a currency: the reference spend the game counts a unit in.
create function private.supply_market_price(cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select round(1000 * private.currency_scale(cur), 2);
$$;
create function private.supply_price_ok(v numeric, cur text) returns boolean language sql stable security definer set search_path = '' as $$
  select v is not null and v between private.supply_market_price(cur) * 0.5 and private.supply_market_price(cur) * 2;
$$;
-- The most a player's company may offer a week on one line.
create function private.supply_player_capacity() returns int language sql immutable as $$ select 500; $$;

create function private.supply_is_world(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p where p.id = uid and p.is_bot);
$$;

-- The suppliers a buyer can choose from in the currencies of its companies: on each line the buyer's own companies and
-- friends first, then the largest, twenty a line; the suppliers of the buyer's running deals are always there.
create function public.supply_market(p_currencies text[]) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); curs text[];
begin
  perform private.supply_limit(uid, 'market', 3000);
  select coalesce(array_agg(distinct c), '{}') into curs from unnest(coalesce(p_currencies, '{}')) c where c ~ '^[A-Z]{3}$';
  if cardinality(curs) > 8 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  -- A currency asked for the first time gets its suppliers at once instead of at the next hourly run.
  insert into private.supply_wanted (currency)
    select c from unnest(curs) c where exists (select 1 from private.supply_places() sp where sp.currency = c)
    on conflict (currency) do update set seen_at = now() where private.supply_wanted.seen_at < now() - interval '1 day';
  if exists (select 1 from private.supply_wanted w where w.currency = any (curs)
              and not exists (select 1 from public.supply_listings s where s.currency = w.currency and not s.stopped)) then
    begin
      perform private.supply_fill();
    exception when others then
      raise warning 'supply_fill failed: %', sqlerrm;
    end;
  end if;
  return jsonb_build_object(
    'listings', coalesce((
      select jsonb_agg(private.supply_listing_json(l, uid) || jsonb_build_object('country',
               coalesce((select c.country from public.companies_public c where c.owner_id = l.owner_id and c.company_key = l.company_key),
                        (select p.country_code from public.profiles p where p.id = l.owner_id), ''))
             order by l.line_id, r.n)
        from (select s.id, row_number() over (partition by s.line_id, s.currency
                       order by (s.owner_id = uid) desc, private.are_friends(uid, s.owner_id) desc, s.lifetime_units desc, s.id) as n
                from public.supply_listings s
               where not s.stopped and not private.is_blocked_between(uid, s.owner_id)
                 and (s.currency = any (curs) or s.owner_id = uid
                      or exists (select 1 from public.supply_contracts k where k.listing_id = s.id and k.buyer_id = uid and k.ended_at is null))) r
        join public.supply_listings l on l.id = r.id
       where r.n <= 20 or l.owner_id = uid
          or exists (select 1 from public.supply_contracts k where k.listing_id = l.id and k.buyer_id = uid and k.ended_at is null)), '[]'::jsonb),
    'marketPrices', coalesce((select jsonb_object_agg(c, private.supply_market_price(c)) from unnest(curs) c), '{}'::jsonb));
end $$;

-- A player's companies offer what their trades produce. The app sends the whole set: new offers open, known ones follow the
-- company, and offers no longer sent stop. The price is the market price of a unit unless one inside the allowed range is sent.
create function public.sync_supply_offers(p_offers jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o jsonb; l public.supply_listings; kept uuid[] := '{}'; key text; nm text; tr text; ln text; cur text;
        cap int; uv numeric; pt int; qt int; logo text; town text; committed int; live int;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'offers', 300);
  if p_offers is null or jsonb_typeof(p_offers) <> 'array' or jsonb_array_length(p_offers) > 24 then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  for o in select * from jsonb_array_elements(p_offers) loop
    if jsonb_typeof(o) <> 'object' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    key := o ->> 'companyKey'; nm := trim(coalesce(o ->> 'companyName', '')); tr := o ->> 'tradeID'; ln := o ->> 'lineID'; cur := o ->> 'currency';
    town := left(coalesce(o ->> 'city', ''), 60); logo := coalesce(o ->> 'logoID', '');
    if key is null or key !~ '^[A-Za-z0-9._-]{1,64}$' or char_length(nm) not between 1 and 40 or private.name_problem(nm) is not null
       or cur is null or not exists (select 1 from private.supply_places() sp where sp.currency = cur) or char_length(logo) > 40
       or coalesce(o ->> 'capacity', '') !~ '^[0-9]{1,7}$' or coalesce(o ->> 'priceTier', '1') !~ '^[0-2]$' or coalesce(o ->> 'qualityTier', '1') !~ '^[0-2]$'
       or (o ? 'unitValue' and jsonb_typeof(o -> 'unitValue') not in ('number', 'null')) then
      raise exception 'invalid_listing' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.supply_trade_lines t where t.trade_id = tr and t.line_id = ln) then raise exception 'not_supplied' using errcode = 'P0001'; end if;
    cap := (o ->> 'capacity')::int;
    if cap < 1 or cap > private.supply_player_capacity() then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
    pt := coalesce(o ->> 'priceTier', '1')::int; qt := coalesce(o ->> 'qualityTier', '1')::int;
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
      insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, price_tier, quality_tier, capacity_per_week,
          lead_days, min_order, terms_days, unit_value, currency, logo_id)
        values (uid, key, nm, tr, town, '', ln, pt, qt, cap, private.supply_line_lead(ln), 1, 14, uv, cur, logo)
        returning * into l;
    else
      committed := private.supply_committed(l.id);
      select count(*) into live from public.supply_contracts k where k.listing_id = l.id and k.ended_at is null;
      -- A price is only touched when one is sent; running deals keep the price they were signed at.
      if not (o ? 'unitValue') or o -> 'unitValue' = 'null'::jsonb then uv := l.unit_value; end if;
      if not private.supply_price_ok(uv, cur) then uv := private.supply_market_price(cur); end if;
      update public.supply_listings set company_name = nm, city = town, quality_tier = qt, capacity_per_week = greatest(cap, committed, 1), logo_id = logo,
          price_tier = pt, unit_value = uv, paused = false,
          price_changes = price_changes + case when live > 0 and (pt <> price_tier or uv <> unit_value) then live else 0 end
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

-- Signing again with the same supplier renews the deal in place, so a repeated call never makes a second deal. A player's
-- offer priced above the range or larger than the size limit cannot be bought whatever wrote it, and a deal the buyer
-- ended early cannot be reopened with that supplier for two weeks.
create or replace function public.sign_supply_contract(p_company_key text, p_line_id text, p_listing uuid, p_units int, p_currency text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.supply_listings; why text; c public.supply_contracts; room int; units int;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'sign', 120);
  if p_units is null or p_units < 1 or p_units > 1000000 or p_company_key is null or p_company_key !~ '^[A-Za-z0-9._-]{1,64}$' then
    raise exception 'invalid_units' using errcode = 'P0001';
  end if;
  select * into l from public.supply_listings where id = p_listing for update;
  if not found or l.line_id <> p_line_id or private.is_blocked_between(uid, l.owner_id)
     or not exists (select 1 from public.supply_trade_lines t where t.trade_id = l.trade_id and t.line_id = l.line_id) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if l.owner_id = uid then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if l.currency <> p_currency then raise exception 'currency_mismatch' using errcode = 'P0001'; end if;
  if not private.supply_is_world(l.owner_id)
     and (l.unit_value > private.supply_market_price(l.currency) * 2 or l.capacity_per_week > private.supply_player_capacity()) then
    raise exception 'price_outside_market' using errcode = 'P0001';
  end if;
  select * into c from public.supply_contracts k
   where k.buyer_id = uid and k.buyer_company_key = p_company_key and k.line_id = p_line_id and k.ended_at is null for update;
  if found and c.listing_id = l.id then
    why := private.supply_availability(l, uid, null);
    if why in ('linkedAccount', 'stopped', 'paused', 'offerEnded') then raise exception 'listing_%', why using errcode = 'P0001'; end if;
    room := private.supply_effective_capacity(l) - private.supply_committed(l.id) + c.units_per_week;
    update public.supply_contracts set need = p_units, units_per_week = greatest(1, least(p_units, room)) where id = c.id returning * into c;
    return private.supply_contract_json(c);
  end if;
  if exists (select 1 from public.supply_contracts k where k.buyer_id = uid and k.supplier_id = l.owner_id and k.end_reason = 'buyerEnded'
                                                       and k.ended_at > now() - interval '14 days') then
    raise exception 'too_soon' using errcode = 'P0001';
  end if;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id);
  units := least(p_units, room);
  why := private.supply_availability(l, uid, greatest(1, units));
  if why <> 'available' then raise exception 'listing_%', why using errcode = 'P0001'; end if;
  if units < greatest(1, l.min_order) then raise exception 'listing_full' using errcode = 'P0001'; end if;
  update public.supply_contracts set ended_at = now(), end_reason = 'replaced', acknowledged = true where id = c.id;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price, need)
    values (uid, p_company_key, p_line_id, l.id, l.owner_id, private.display_name(l.owner_id), units, private.supply_unit_price(l), p_units) returning * into c;
  perform private.settle(l.owner_id, 0, l.currency, 'supply_notice', c.id::text || ':start',
    private.display_name(uid) || ' started buying ' || ceil(units * 52.0 / 12)::int || ' units a month from you.',
    jsonb_build_object('companyKey', l.company_key, 'listingID', l.id, 'units', units));
  return private.supply_contract_json(c);
end $$;

-- Ending a deal early: the fee of two weeks moves from the buyer to the supplier once, and only a few deals can be ended a day.
create or replace function public.end_supply_contract(p_company_key text, p_line_id text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.supply_contracts; l public.supply_listings; fee numeric;
begin
  select * into c from public.supply_contracts where buyer_id = uid and buyer_company_key = p_company_key and line_id = p_line_id and ended_at is null for update;
  if not found then return; end if;
  perform private.supply_limit(uid, 'end', 12);
  update public.supply_contracts set ended_at = now(), end_reason = 'buyerEnded', acknowledged = true where id = c.id;
  select * into l from public.supply_listings where id = c.listing_id;
  fee := round(c.units_per_week * coalesce(c.unit_price, private.supply_unit_price(l)) * 2, 2);
  perform private.settle(uid, -fee, l.currency, 'supply_end_fee', c.id::text || ':end', 'Fee for ending a supply deal early.',
    jsonb_build_object('companyKey', c.buyer_company_key, 'lineID', c.line_id));
  perform private.settle(c.supplier_id, fee, l.currency, 'supply_end_fee', c.id::text || ':end', private.display_name(uid) || ' ended the supply and paid the fee of two weeks of the order.',
    jsonb_build_object('companyKey', l.company_key, 'listingID', l.id));
end $$;

revoke all on private.supply_calls, private.supply_wanted from public, anon, authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on function public.supply_market(text[]), public.sync_supply_offers(jsonb), public.sign_supply_contract(text, text, uuid, int, text),
  public.end_supply_contract(text, text), public.my_supply_contracts() to authenticated;
