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
