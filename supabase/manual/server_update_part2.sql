create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);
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

do $run0079$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0079') then
    execute $mig0079$
drop function public.read_leaderboards(int);

create function public.read_leaderboards(p_scope text default 'global', p_limit int default 300) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[];
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week, e.net_worth, e.trading_result
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result))
      from (select * from a union select * from b) x), '[]'::jsonb);
end $$;

revoke execute on function public.read_leaderboards(text, int) from public, anon;
grant execute on function public.read_leaderboards(text, int) to authenticated;

create or replace function private.chat_members(p_thread text) returns uuid[] language plpgsql stable security definer set search_path = '' as $$
declare k text := split_part(p_thread, ':', 1); r uuid[]; d uuid;
begin
  if k = 'friend' and p_thread ~ '^friend:[0-9a-f-]{36}:[0-9a-f-]{36}$' then
    r := array[split_part(p_thread, ':', 2)::uuid, split_part(p_thread, ':', 3)::uuid];
    if r[1] >= r[2] or not private.are_friends(r[1], r[2]) or private.is_blocked_between(r[1], r[2]) then return '{}'; end if;
    return r;
  elsif k = 'deal' and p_thread ~ '^deal:[0-9a-f-]{36}$' then
    d := split_part(p_thread, ':', 2)::uuid;
    select array[o.buyer_id, o.seller_id] into r from public.market_offers o where o.id = d;
    if r is null then
      select array[o.buyer_id, l.owner_id] into r from public.company_offers o join public.company_listings l on l.id = o.listing_id where o.id = d;
    end if;
    if r is null then
      select array[q.buyer_id, q.seller_id] into r from public.desk_requests q where q.id = d;
    end if;
    return coalesce(r, '{}');
  elsif k = 'venture' and p_thread ~ '^venture:[0-9a-f-]{36}$' then
    select coalesce(array_agg(member_id), '{}') into r from public.venture_partners where venture_id = split_part(p_thread, ':', 2)::uuid;
    return r;
  end if;
  return '{}';
end $$;

create function private.deal_post(p_deal uuid, p_sender uuid, p_other uuid, p_kind text, p_body text, p_data jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.chat_messages (thread, sender_id, kind, body, data) values ('deal:' || p_deal::text, p_sender, p_kind, left(p_body, 200), p_data);
  perform private.pulse('u:' || p_other::text, 'chat', 'deal:' || p_deal::text);
end $$;

create function private.deal_money(p_amount numeric) returns text language sql immutable as $$
  select trim(to_char(p_amount, 'FM999G999G999G999G990D00')) $$;

create function private.company_offer_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; stake boolean; line text; decision text;
begin
  select * into l from public.company_listings where id = new.listing_id;
  if not found then return new; end if;
  stake := l.share < 1;
  line := case when stake then 'Stake bid' else 'Company bid' end;
  if tg_op = 'INSERT' then
    perform private.deal_post(new.id, new.buyer_id, l.owner_id, 'offer', l.company_name,
      jsonb_build_object('line', line, 'amount', new.price, 'currency', l.currency, 'unit', '',
        'details', jsonb_build_array(jsonb_build_object('label', 'Company', 'value', l.company_name),
                                     jsonb_build_object('label', 'Stake', 'value', round(l.share * 100)::text || '%'),
                                     jsonb_build_object('label', 'Asking', 'value', private.deal_money(l.ask)))));
  elsif new.status <> old.status and new.status in ('accepted', 'declined', 'expired') then
    decision := case new.status when 'accepted' then 'signed' else 'declined' end;
    perform private.deal_post(new.id, l.owner_id, new.buyer_id, 'system',
      case new.status when 'accepted' then 'Accepted' when 'declined' then 'Declined' else 'Expired' end, jsonb_build_object('decision', decision));
  end if;
  return new;
end $$;

create trigger company_offers_chat after insert or update of status on public.company_offers
  for each row execute function private.company_offer_chat();

create function private.desk_request_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare line text; unit text; amount numeric; details jsonb; decision text;
begin
  if tg_op = 'INSERT' then
    if new.kind = 'supply' then
      line := 'Supply offer'; unit := 'each'; amount := new.price;
      details := jsonb_build_array(jsonb_build_object('label', 'Product', 'value', new.product),
                                   jsonb_build_object('label', 'Per week', 'value', new.quantity::text || ' units'),
                                   jsonb_build_object('label', 'Length', 'value', new.weeks::text || ' weeks'),
                                   jsonb_build_object('label', 'Weekly total', 'value', private.deal_money(new.price * new.quantity)));
    elsif new.kind = 'volume' then
      line := 'Weekly contract'; unit := 'units a week'; amount := new.units;
      details := jsonb_build_array(jsonb_build_object('label', 'Length', 'value', new.weeks::text || ' weeks'),
                                   jsonb_build_object('label', 'Price change', 'value', round(new.discount * 100)::text || '%'),
                                   jsonb_build_object('label', 'Pays after', 'value', new.pay_weeks::text || ' weeks'));
    else
      line := 'Key account'; unit := '% of sales'; amount := round(new.share * 100);
      details := jsonb_build_array(jsonb_build_object('label', 'Trade', 'value', new.trade));
    end if;
    perform private.deal_post(new.id, new.buyer_id, new.seller_id, 'offer', new.buyer_name,
      jsonb_build_object('line', line, 'amount', amount, 'currency', coalesce(new.currency, ''), 'unit', unit, 'details', details));
  elsif new.status <> old.status and new.status = 'countered' and new.counter_price is not null then
    perform private.deal_post(new.id, new.seller_id, new.buyer_id, 'offer', 'Counter offer',
      jsonb_build_object('line', 'Counter offer', 'amount', new.counter_price, 'currency', coalesce(new.currency, ''), 'unit', 'each', 'details', '[]'::jsonb, 'decision', 'countered'));
  elsif new.status <> old.status and new.status in ('accepted', 'declined', 'expired') then
    decision := case new.status when 'accepted' then 'signed' else 'declined' end;
    perform private.deal_post(new.id, new.seller_id, new.buyer_id, 'system',
      case new.status when 'accepted' then 'Accepted' when 'declined' then 'Declined' else 'Expired' end, jsonb_build_object('decision', decision));
  end if;
  return new;
end $$;

create trigger desk_requests_chat after insert or update of status on public.desk_requests
  for each row execute function private.desk_request_chat();

revoke execute on function private.deal_post(uuid, uuid, uuid, text, text, jsonb), private.deal_money(numeric),
  private.company_offer_chat(), private.desk_request_chat() from public, anon, authenticated;

$mig0079$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0079', 'board_scopes');
    raise notice 'applied 0079';
  else
    raise notice 'already applied 0079';
  end if;
end $run0079$;

do $run0080$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0080') then
    execute $mig0080$
create table public.pass_season_xp (
  user_id uuid not null references public.profiles (id) on delete cascade,
  season int not null,
  xp int not null check (xp between 0 and 7000),
  updated_at timestamptz not null default now(),
  primary key (user_id, season)
);
alter table public.pass_season_xp enable row level security;
revoke all on public.pass_season_xp from anon, authenticated;

create or replace function private.level_xp_ceiling(p_level int) returns int language sql immutable set search_path = '' as $$
  select case when p_level >= 100 then 7000 else 25 * (p_level + 1) * p_level - 1 end;
$$;

drop function if exists private.pass_tier_ceiling(uuid, int);

create or replace function private.pass_tier_ceiling(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(7000, greatest(0, coalesce(p_reported, 0))); kept int; xp int;
begin
  if private.is_admin(uid) then return 50; end if;
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) > 1 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  xp := coalesce(kept, 0) + coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0) * 140;
  return least(50, xp / 140);
end $$;

drop function if exists public.claim_pass_tier(int, text, int);

create function public.claim_pass_tier(p_season int, p_track text, p_tier int, p_season_xp int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v_season int := private.current_season(); rw private.store_pass_rewards; got int;
        done text[] := '{}'; item jsonb; s int; rar text;
begin
  perform private.require_free(uid, 'gold');
  if p_season is distinct from v_season then raise exception 'season_over' using errcode = 'P0001'; end if;
  if p_track is null or p_track not in ('f', 'p') or p_tier is null or p_tier < 1 or p_tier > 50
     or p_season_xp is null or p_season_xp < 0 or p_season_xp > 7000 then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select * into rw from private.store_pass_rewards where season = private.pass_season_def(v_season) and track = p_track and tier = p_tier;
  if not found then raise exception 'no_reward' using errcode = 'P0001'; end if;
  if p_track = 'p' and not private.has_premium(uid, v_season) then raise exception 'needs_premium' using errcode = 'P0001'; end if;
  if p_tier > private.pass_tier_ceiling(uid, v_season, p_season_xp) then raise exception 'tier_not_reached' using errcode = 'P0001'; end if;
  insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, v_season, p_track, p_tier, rw.reward_id) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  if rw.kind = 'gold' then
    perform private.store_credit(uid, rw.amount, 'pass', v_season || p_track || p_tier);
  elsif rw.kind = 'box' then
    perform private.add_boxes(uid, 'free', rw.amount);
  elsif rw.kind in ('profileCard', 'companyCard', 'artifact') then
    select rarity into rar from private.store_items where id = rw.reward_id;
    s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
    done := private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
    item := jsonb_build_object('defID', rw.reward_id, 'serial', s);
  elsif rw.kind <> 'xp' then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
  end if;
  return jsonb_build_object('reward', jsonb_build_object('id', rw.reward_id, 'kind', rw.kind, 'amount', rw.amount, 'item', item),
                            'completed', to_jsonb(done), 'state', private.store_state_for(uid));
end $$;

revoke execute on function public.claim_pass_tier(int, text, int, int) from public, anon;
grant execute on function public.claim_pass_tier(int, text, int, int) to authenticated;

$mig0080$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0080', 'season_claims');
    raise notice 'applied 0080';
  else
    raise notice 'already applied 0080';
  end if;
end $run0080$;
