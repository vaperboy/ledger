create table if not exists public.desk_prices (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  product text not null check (char_length(product) between 1 and 40),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  unit_price numeric(18, 2) not null check (unit_price > 0 and unit_price <= 1000000000),
  stock int not null default 0 check (stock >= 0 and stock <= 100000000),
  stock_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_key, product)
);

create table if not exists public.desk_requests (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  seller_key text not null check (char_length(seller_key) between 1 and 64),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  buyer_key text not null check (char_length(buyer_key) between 1 and 64),
  buyer_name text not null check (char_length(buyer_name) between 1 and 60),
  product text not null check (char_length(product) between 1 and 40),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  quantity int not null check (quantity between 1 and 1000000),
  price numeric(18, 2) not null check (price > 0 and price <= 1000000000),
  counter_price numeric(18, 2) check (counter_price is null or (counter_price > 0 and counter_price <= 1000000000)),
  delivery_days int not null check (delivery_days between 1 and 60),
  status text not null default 'pending' check (status in ('pending', 'countered', 'accepted', 'delivered', 'declined', 'expired', 'short')),
  allocated int not null default 0 check (allocated >= 0),
  buyer_cash numeric(18, 2) not null default 0,
  cash_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  due_at timestamptz,
  delivered_at timestamptz,
  check (seller_id <> buyer_id)
);
create index if not exists desk_requests_seller on public.desk_requests (seller_id, seller_key, status);
create index if not exists desk_requests_buyer on public.desk_requests (buyer_id, status);

alter table public.desk_prices enable row level security;
alter table public.desk_requests enable row level security;
revoke all on public.desk_prices, public.desk_requests from anon, authenticated;
grant select on public.desk_prices, public.desk_requests to authenticated;
drop policy if exists desk_prices_open on public.desk_prices;
create policy desk_prices_open on public.desk_prices for select to authenticated using (true);
drop policy if exists desk_requests_party on public.desk_requests;
create policy desk_requests_party on public.desk_requests for select to authenticated using (seller_id = auth.uid() or buyer_id = auth.uid());

create or replace function private.desk_unit_price(r public.desk_requests) returns numeric language sql immutable as $$
  select coalesce(r.counter_price, r.price);
$$;

create or replace function private.desk_allocate(p_seller uuid, p_key text, p_product text) returns void language plpgsql security definer set search_path = '' as $$
declare left_stock int; r record; give int;
begin
  select stock into left_stock from public.desk_prices where owner_id = p_seller and company_key = p_key and product = p_product;
  left_stock := coalesce(left_stock, 0);
  for r in select id, quantity from public.desk_requests
            where seller_id = p_seller and seller_key = p_key and product = p_product and status = 'accepted'
            order by private.desk_unit_price(desk_requests) desc, created_at, id loop
    give := least(r.quantity, left_stock);
    update public.desk_requests set allocated = give where id = r.id;
    left_stock := left_stock - give;
  end loop;
end $$;

create or replace function private.desk_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.desk_requests set status = 'expired', answered_at = now()
   where status in ('pending', 'countered') and created_at < now() - interval '7 days';
  update public.desk_requests set status = 'short', answered_at = now()
   where status = 'accepted' and due_at < now() - interval '14 days';
end $$;

create or replace function public.set_desk_price(p_company_key text, p_product text, p_currency text, p_price numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_company_key is null or p_product is null or p_currency !~ '^[A-Z]{3}$' or p_price is null or p_price <= 0 or p_price > 1000000000 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_price', 200);
  insert into public.desk_prices (owner_id, company_key, product, currency, unit_price) values (uid, p_company_key, p_product, p_currency, round(p_price, 2))
    on conflict (owner_id, company_key, product) do update set currency = excluded.currency, unit_price = excluded.unit_price, updated_at = now();
end $$;

create or replace function public.remove_desk_price(p_company_key text, p_product text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  delete from public.desk_prices where owner_id = uid and company_key = p_company_key and product = p_product;
  update public.desk_requests set status = 'declined', answered_at = now()
   where seller_id = uid and seller_key = p_company_key and product = p_product and status in ('pending', 'countered');
end $$;

create or replace function public.report_desk_stock(p_company_key text, p_product text, p_stock int) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_stock is null or p_stock < 0 or p_stock > 100000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.desk_prices set stock = p_stock, stock_at = now() where owner_id = uid and company_key = p_company_key and product = p_product;
  if not found then raise exception 'no_price' using errcode = 'P0001'; end if;
  perform private.desk_allocate(uid, p_company_key, p_product);
end $$;

create or replace function public.report_desk_cash(p_cash numeric) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_cash is null or p_cash < 0 or p_cash > 1000000000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.desk_requests set buyer_cash = round(p_cash, 2), cash_at = now() where buyer_id = uid and status in ('pending', 'countered', 'accepted');
end $$;

create or replace function public.send_desk_request(p_seller uuid, p_seller_key text, p_product text, p_buyer_key text, p_buyer_name text,
    p_quantity int, p_price numeric, p_days int, p_cash numeric) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.desk_prices; made uuid;
begin
  if p_quantity is null or p_quantity not between 1 and 1000000 or p_price is null or p_price <= 0 or p_days is null or p_days not between 1 and 60
     or p_cash is null or p_cash < 0 or btrim(coalesce(p_buyer_name, '')) = '' or p_buyer_key is null then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_seller = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  if private.is_blocked_between(uid, p_seller) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  select * into l from public.desk_prices where owner_id = p_seller and company_key = p_seller_key and product = p_product;
  if not found then raise exception 'no_price' using errcode = 'P0001'; end if;
  if p_price < l.unit_price * 0.5 or p_price > l.unit_price * 2 then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if p_cash < round(p_price * p_quantity, 2) then raise exception 'buyer_short' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'desk_request', 60);
  if (select count(*) from public.desk_requests where buyer_id = uid and status in ('pending', 'countered')) >= 30 then raise exception 'too_many' using errcode = 'P0001'; end if;
  insert into public.desk_requests (seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, delivery_days, buyer_cash)
    values (p_seller, p_seller_key, uid, p_buyer_key, left(btrim(p_buyer_name), 60), p_product, l.currency, p_quantity, round(p_price, 2), p_days, round(p_cash, 2))
    returning id into made;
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
  if r.status not in ('pending', 'countered') then return jsonb_build_object('status', r.status); end if;
  if p_action = 'decline' then
    update public.desk_requests set status = 'declined', answered_at = now() where id = r.id;
    perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
    return jsonb_build_object('status', 'declined');
  elsif p_action = 'counter' then
    if p_counter is null or p_counter <= 0 or p_counter > 1000000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    if not exists (select 1 from public.desk_prices where owner_id = uid and company_key = r.seller_key and product = r.product
                    and p_counter between unit_price * 0.5 and unit_price * 2) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    update public.desk_requests set status = 'countered', counter_price = round(p_counter, 2), answered_at = now() where id = r.id;
    perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
    return jsonb_build_object('status', 'countered', 'price', round(p_counter, 2));
  elsif p_action = 'accept' then
    perform private.require_free(uid, 'trade');
    if r.status <> 'pending' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    if r.buyer_cash < round(r.price * r.quantity, 2) or r.cash_at < now() - interval '3 days' then
      update public.desk_requests set status = 'declined', answered_at = now() where id = r.id;
      return jsonb_build_object('status', 'buyer_short');
    end if;
    update public.desk_requests set status = 'accepted', answered_at = now(), due_at = now() + make_interval(days => r.delivery_days) where id = r.id;
    perform private.desk_allocate(uid, r.seller_key, r.product);
    perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
    return jsonb_build_object('status', 'accepted', 'allocated', (select allocated from public.desk_requests where id = r.id));
  end if;
  raise exception 'invalid_request' using errcode = 'P0001';
end $$;

create or replace function public.accept_desk_counter(p_request uuid, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; total numeric;
begin
  select * into r from public.desk_requests where id = p_request and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'countered' then return jsonb_build_object('status', r.status); end if;
  if not p_accept then
    update public.desk_requests set status = 'declined', answered_at = now() where id = r.id;
    perform private.pulse('u:' || r.seller_id::text, 'desk', r.id::text);
    return jsonb_build_object('status', 'declined');
  end if;
  total := round(r.counter_price * r.quantity, 2);
  if r.buyer_cash < total or r.cash_at < now() - interval '3 days' then
    update public.desk_requests set status = 'declined', answered_at = now() where id = r.id;
    return jsonb_build_object('status', 'buyer_short');
  end if;
  update public.desk_requests set status = 'accepted', answered_at = now(), due_at = now() + make_interval(days => r.delivery_days) where id = r.id;
  perform private.desk_allocate(r.seller_id, r.seller_key, r.product);
  perform private.pulse('u:' || r.seller_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', 'accepted', 'allocated', (select allocated from public.desk_requests where id = r.id));
end $$;

create or replace function public.deliver_desk_request(p_request uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; p public.desk_prices; units int; unit numeric; total numeric; seller_name text;
begin
  select * into r from public.desk_requests where id = p_request and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'accepted' then return jsonb_build_object('status', r.status); end if;
  if r.due_at > now() then raise exception 'not_due' using errcode = 'P0001'; end if;
  select * into p from public.desk_prices where owner_id = uid and company_key = r.seller_key and product = r.product for update;
  if not found then raise exception 'no_price' using errcode = 'P0001'; end if;
  units := least(r.allocated, p.stock);
  if units <= 0 then raise exception 'no_stock' using errcode = 'P0001'; end if;
  unit := private.desk_unit_price(r);
  total := round(unit * units, 2);
  if r.buyer_cash < total then
    update public.desk_requests set status = 'short', answered_at = now() where id = r.id;
    return jsonb_build_object('status', 'buyer_short');
  end if;
  seller_name := private.display_name(uid);
  update public.desk_prices set stock = stock - units where owner_id = uid and company_key = r.seller_key and product = r.product;
  update public.desk_requests set status = 'delivered', delivered_at = now(), allocated = units where id = r.id;
  update public.desk_requests set buyer_cash = greatest(0, buyer_cash - total) where buyer_id = r.buyer_id and status in ('pending', 'countered', 'accepted');
  perform private.settle(uid, total, r.currency, 'desk_sale', r.id::text, 'Sold ' || units || ' ' || r.product || ' to ' || r.buyer_name,
    jsonb_build_object('requestID', r.id, 'product', r.product, 'units', units, 'unitPrice', unit, 'companyKey', r.seller_key, 'buyer', r.buyer_name));
  perform private.settle(r.buyer_id, -total, r.currency, 'desk_purchase', r.id::text, 'Bought ' || units || ' ' || r.product || ' from ' || seller_name,
    jsonb_build_object('requestID', r.id, 'product', r.product, 'units', units, 'unitPrice', unit, 'companyKey', r.buyer_key, 'seller', seller_name));
  perform private.desk_allocate(uid, r.seller_key, r.product);
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', 'delivered', 'units', units, 'total', total);
end $$;

create or replace function public.my_desk(p_company_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return jsonb_build_object(
    'prices', coalesce((select jsonb_agg(jsonb_build_object('product', product, 'currency', currency, 'price', unit_price, 'stock', stock) order by product)
                          from public.desk_prices where owner_id = uid and company_key = p_company_key), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'buyer', buyer_name, 'buyerID', buyer_id, 'product', product, 'quantity', quantity,
                          'price', price, 'counter', counter_price, 'days', delivery_days, 'status', status, 'allocated', allocated, 'due', extract(epoch from due_at))
                          order by created_at desc)
                          from (select * from public.desk_requests where seller_id = uid and seller_key = p_company_key order by created_at desc limit 100) q), '[]'::jsonb),
    'outgoing', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'seller', private.display_name(seller_id), 'product', product, 'quantity', quantity,
                          'price', price, 'counter', counter_price, 'days', delivery_days, 'status', status, 'allocated', allocated, 'due', extract(epoch from due_at))
                          order by created_at desc)
                          from (select * from public.desk_requests where buyer_id = uid and buyer_key = p_company_key order by created_at desc limit 100) q), '[]'::jsonb));
end $$;

create or replace function public.desk_price_lists(p_currency text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('seller', d.owner_id, 'sellerName', private.display_name(d.owner_id), 'companyKey', d.company_key,
                    'product', d.product, 'price', d.unit_price, 'stock', d.stock) order by d.product, d.unit_price)
                     from (select * from public.desk_prices where currency = p_currency and owner_id <> uid and stock > 0 order by updated_at desc limit 200) d), '[]'::jsonb);
end $$;

revoke all on function public.set_desk_price(text, text, text, numeric), public.remove_desk_price(text, text), public.report_desk_stock(text, text, int),
  public.report_desk_cash(numeric), public.send_desk_request(uuid, text, text, text, text, int, numeric, int, numeric),
  public.answer_desk_request(uuid, text, numeric), public.accept_desk_counter(uuid, boolean), public.deliver_desk_request(uuid),
  public.my_desk(text), public.desk_price_lists(text) from public, anon;
grant execute on function public.set_desk_price(text, text, text, numeric), public.remove_desk_price(text, text), public.report_desk_stock(text, text, int),
  public.report_desk_cash(numeric), public.send_desk_request(uuid, text, text, text, text, int, numeric, int, numeric),
  public.answer_desk_request(uuid, text, numeric), public.accept_desk_counter(uuid, boolean), public.deliver_desk_request(uuid),
  public.my_desk(text), public.desk_price_lists(text) to authenticated;
