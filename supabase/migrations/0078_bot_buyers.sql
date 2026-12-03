create table if not exists public.bot_stock (
  company_id uuid not null references public.bot_companies (id) on delete cascade,
  product text not null check (char_length(product) between 1 and 40),
  units numeric(14, 2) not null default 0 check (units >= 0),
  primary key (company_id, product)
);
alter table public.bot_stock enable row level security;
revoke all on public.bot_stock from anon, authenticated;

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

create or replace function private.bot_stock_held(cid uuid, p_product text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select units from public.bot_stock where company_id = cid and product = p_product), 0);
$$;

create or replace function private.bot_cover(cid uuid, p_product text) returns numeric language sql stable security definer set search_path = '' as $$
  select private.bot_stock_held(cid, p_product) / nullif(private.bot_weekly_need(cid, p_product), 0);
$$;

create or replace function private.bot_use_stock() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.bot_stock s set units = greatest(0, round(s.units - coalesce(private.bot_weekly_need(s.company_id, s.product), 0) / 168, 2))
   from public.bot_companies c where c.id = s.company_id and c.status = 'open';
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
    insert into public.bot_stock (company_id, product, units) values (bc.id, r.product, p_units)
      on conflict (company_id, product) do update set units = public.bot_stock.units + excluded.units;
  else
    perform private.settle(r.buyer_id, -total, r.currency, 'desk_purchase', r.id::text, 'Bought ' || p_units || ' ' || r.product || ' from ' || seller_name,
      jsonb_build_object('requestID', r.id, 'product', r.product, 'units', p_units, 'unitPrice', unit, 'companyKey', r.buyer_key, 'seller', seller_name));
  end if;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', 'delivered', 'units', p_units, 'total', total, 'repeated', false);
end $$;

create or replace function private.bot_answer_request(r public.desk_requests) returns text language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; d public.desk_prices; margin numeric; capacity numeric; committed numeric; shares numeric; ok boolean := false;
begin
  select * into c from public.bot_companies where owner_id = r.seller_id and company_key = r.seller_key and status = 'open';
  if r.kind = 'goods' then
    select * into d from public.desk_prices where owner_id = r.seller_id and company_key = r.seller_key and product = r.product;
    ok := found and r.quantity <= d.stock and coalesce(r.counter_price, r.price) >= d.unit_price * 0.9;
    return case when ok then 'accept' else 'decline' end;
  end if;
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
declare l public.desk_prices; t public.companies_public; r public.desk_requests; bc record; salt text; made int := 0; qty int; price numeric; cash numeric;
        need numeric; held numeric; urgency numeric; weeks int; pay int; reliability numeric; stock_listed numeric; units numeric; costs numeric;
begin
  perform private.desk_expire();
  perform private.bot_use_stock();
  update public.desk_requests q set buyer_cash = private.desk_bot_cash(q.buyer_id, q.buyer_key, q.currency), cash_at = now()
   where q.kind = 'goods' and q.status in ('pending', 'countered', 'accepted') and exists (select 1 from public.profiles p where p.id = q.buyer_id and p.is_bot);

  for l in select d.* from public.desk_prices d join public.profiles o on o.id = d.owner_id
            where not o.is_bot and o.deleted_at is null and d.stock > 0 and d.updated_at > now() - interval '7 days' order by d.unit_price, d.updated_at desc loop
    exit when made >= 30;
    salt := l.owner_id::text || ':' || l.company_key || ':' || l.product || ':' || hour_key;
    select x.id, x.owner_id, x.company_key, x.need, x.held into bc from (
      select c.id, c.owner_id, c.company_key, private.bot_weekly_need(c.id, l.product) as need, private.bot_stock_held(c.id, l.product) as held
        from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
       where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, l.owner_id)
         and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
         and not exists (select 1 from public.desk_requests q where q.buyer_id = c.owner_id and q.buyer_key = c.company_key and q.kind = 'goods'
                          and q.product = l.product and q.status in ('pending', 'countered', 'accepted'))) x
     where x.need > 0 and x.held < x.need * 2 order by x.held / x.need, hashtext(salt || x.id::text) limit 1;
    if not found then continue; end if;
    urgency := 1 - least(1, bc.held / bc.need);
    price := round(l.unit_price * (0.88 + 0.12 * urgency), 2);
    cash := private.desk_bot_cash(bc.owner_id, bc.company_key, l.currency);
    qty := least(l.stock, greatest(1, ceil(bc.need * 3 - bc.held)::int), floor(cash / price)::int);
    if qty < 1 then continue; end if;
    begin
      perform private.bot_act(bc.owner_id);
      perform public.send_desk_request('goods', l.owner_id, l.company_key, bc.company_key, l.product, qty, price, 7 * (1 + (urgency < 0.5)::int), 0, 0, 0, 0, 0.8, 0, '', cash);
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for t in select c.* from public.companies_public c join public.profiles o on o.id = c.owner_id
            where not o.is_bot and o.deleted_at is null and o.adult_confirmed and o.last_seen_at > now() - interval '14 days'
              and exists (select 1 from public.supply_trade_lines sl where lower(private.supply_trade_name(sl.trade_id)) = lower(c.trade))
            order by c.updated_at desc loop
    exit when made >= 30;
    salt := t.owner_id::text || ':' || t.company_key || ':' || hour_key;
    if (select count(*) from public.desk_requests where seller_id = t.owner_id and seller_key = t.company_key and kind <> 'goods' and status = 'pending') >= 2 then continue; end if;
    select x.id, x.owner_id, x.company_key, x.trade_id, x.product, x.need, x.held, x.staff, x.opened_at into bc from (
      select c.id, c.owner_id, c.company_key, c.trade_id, c.staff, c.opened_at, n.product, private.bot_weekly_need(c.id, n.product) as need, private.bot_stock_held(c.id, n.product) as held
        from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
        join public.bot_trades bt2 on bt2.trade_id = c.trade_id
        cross join lateral unnest(bt2.needs) as n(product)
       where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, t.owner_id)
         and exists (select 1 from public.supply_trade_lines sl where sl.line_id = n.product and lower(private.supply_trade_name(sl.trade_id)) = lower(t.trade))
         and not exists (select 1 from public.desk_prices d where d.owner_id = t.owner_id and d.company_key = t.company_key and d.product = n.product)
         and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
         and not exists (select 1 from public.desk_requests q where q.buyer_id = c.owner_id and q.buyer_key = c.company_key and q.seller_id = t.owner_id
                          and q.seller_key = t.company_key and q.kind <> 'goods' and q.status in ('pending', 'accepted'))) x
     where x.need > 0 and x.held < x.need order by x.held / x.need, hashtext(salt || x.id::text) limit 1;
    if not found then continue; end if;
    select coalesce(sum(d.stock), 0) into stock_listed from public.desk_prices d where d.owner_id = t.owner_id and d.company_key = t.company_key;
    cash := (select greatest(0, b.cash) from public.bot_companies b where b.id = bc.id);
    costs := private.bot_week_costs(bc.id);
    begin
      perform private.bot_act(bc.owner_id);
      if bc.need >= 3 then
        units := least(100000, ceil(bc.need));
        weeks := case when now() - bc.opened_at < interval '26 weeks' then 13 else 26 end;
        pay := case when cash >= costs * 4 then 0 when cash >= costs * 2 then 2 else 4 end;
        reliability := round(least(1, greatest(0.4, cash / nullif(costs * 6, 0))), 2);
        perform public.send_desk_request('volume', t.owner_id, t.company_key, bc.company_key, '', 0, null, 7, units,
                                         round(0.01 + 0.1 * units / (units + 40), 2), weeks, pay, coalesce(reliability, 0.4), 0, '', 0);
      else
        perform public.send_desk_request('account', t.owner_id, t.company_key, bc.company_key, '', 0, null, 7, 0, 0, 0, 0, 0.8,
                                         round(least(0.3, greatest(0.05, bc.need / (bc.need + stock_listed + 5))), 2), bc.trade_id, 0);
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
      need := coalesce(private.bot_weekly_need(bc.id, r.product), 0);
      held := private.bot_stock_held(bc.id, r.product);
      urgency := case when need > 0 then 1 - least(1, held / need) else 0 end;
      perform private.bot_act(r.buyer_id);
      perform public.accept_desk_counter(r.id, need > 0 and r.counter_price <= r.price * (1 + 0.1 * urgency));
    exception when others then
      raise warning 'bot counter answer failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.seller_id
            where q.status = 'pending' and p.is_bot and q.created_at < now() - interval '2 hours' loop
    begin
      perform private.bot_act(r.seller_id);
      perform public.answer_desk_request(r.id, private.bot_answer_request(r), null);
    exception when others then
      raise warning 'bot desk answer failed: %', sqlerrm;
    end;
  end loop;
  return made;
end $$;

revoke all on function public.deliver_desk_request(uuid, int) from public, anon;
grant execute on function public.deliver_desk_request(uuid, int) to authenticated;
