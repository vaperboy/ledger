create function private.can_cover(uid uuid, amount numeric, cur text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_computer(uid) or coalesce((select p.is_bot from public.profiles p where p.id = uid), false)
      or coalesce(private.money_balance(uid), 0) >= round(private.fx_convert(amount, cur, 'NOK'), 2);
$$;

revoke all on function private.can_cover(uuid, numeric, text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION private.exchange_match(p_order uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare mine public.exchange_orders; l public.exchange_listings; cb numeric[]; o public.exchange_orders; fill bigint; filled bigint := 0; allow bigint;
        buyer uuid; seller uuid; sh public.exchange_holdings; basis numeric; gross numeric; tax numeric; gtax numeric; bcc text; scc text; buyer_bot boolean; seller_bot boolean; unpaid boolean := false;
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
    if not private.can_cover(buyer, gross + tax, l.currency) then
      if buyer = mine.trader_id then unpaid := true; exit; end if;
      update public.exchange_orders set status = 'cancelled' where id = o.id;
      continue;
    end if;
    update public.exchange_holdings set shares = shares - fill, cost = cost - basis where listing_id = l.id and owner_id = seller;
    insert into public.exchange_holdings (listing_id, owner_id, shares, cost) values (l.id, buyer, fill, gross)
      on conflict (listing_id, owner_id) do update set shares = public.exchange_holdings.shares + fill, cost = public.exchange_holdings.cost + gross;
    update public.exchange_orders set remaining = remaining - fill, status = (case when remaining - fill = 0 then 'filled' else 'open' end)::public.exchange_order_status where id = o.id;
    mine.remaining := mine.remaining - fill; filled := filled + fill;
    insert into public.exchange_trades (listing_id, buyer_id, seller_id, shares, price) values (l.id, buyer, seller, fill, o.price);
    perform private.settle_local(buyer, -(gross + tax), l.currency, 'exchange_purchase', l.id::text, 'Bought ' || fill || ' shares of ' || l.name,
      jsonb_build_object('listingID', l.id, 'shares', fill, 'price', o.price, 'transferTax', tax));
    perform private.settle_local(seller, gross - gtax, l.currency, 'exchange_sale', l.id::text, 'Sold ' || fill || ' shares of ' || l.name,
      jsonb_build_object('listingID', l.id, 'shares', fill, 'price', o.price, 'gainsTax', gtax));
    perform private.treasury_post(bcc, tax, 'exchange_transfer_tax', l.id::text);
    perform private.treasury_post(scc, gtax, 'exchange_gains_tax', l.id::text);
  end loop;
  update public.exchange_orders set remaining = mine.remaining, status = (case when mine.remaining = 0 then 'filled' when unpaid then 'cancelled' else 'open' end)::public.exchange_order_status where id = mine.id;
  return filled;
end $function$
;

CREATE OR REPLACE FUNCTION private.run_supply_week(p_week date DEFAULT (date_trunc('week'::text, now()))::date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.supply_listings; r public.supply_reports; c public.supply_contracts; delivered int; asked int; late int; n_orders int; n_late int; n_prom int; n_del int;
        v_compl int; v_disp int; price numeric; revenue numeric; processed int := 0; pct int; late_left int; d_now numeric; o_now numeric;
        w_start timestamptz := p_week::timestamp at time zone 'UTC'; w_end timestamptz := (p_week + 7)::timestamp at time zone 'UTC';
        days numeric; short int; spare numeric; supplier_seen timestamptz; cap numeric; unseen interval := interval '14 days';
begin
  for l in select * from public.supply_listings where not stopped and expires_at is not null and expires_at < now() loop
    perform private.supply_end_contracts(l.id, null, 'expired');
    update public.supply_listings set stopped = true where id = l.id;
  end loop;
  update public.supply_contracts k set ended_at = now(), end_reason = 'expired'
   where k.ended_at is null and exists (
     select 1 from public.profiles p where not p.is_bot and p.id in (k.buyer_id, k.supplier_id) and coalesce(p.last_seen_at, p.created_at) < now() - unseen);
  for l in select * from public.supply_listings sl where exists (
             select 1 from public.supply_contracts k where k.listing_id = sl.id and k.signed_at < w_end and (k.ended_at is null or k.ended_at > w_start)) loop
    select * into r from public.supply_reports where listing_id = l.id and week = p_week;
    select coalesce(last_seen_at, created_at) into supplier_seen from public.profiles where id = l.owner_id;
    pct := coalesce(r.delivered_pct, case when supplier_seen >= w_start then 100 else 70 end);
    late_left := coalesce(r.late_orders, 0);
    cap := 2000000 * private.currency_scale(l.currency);
    n_orders := 0; n_late := 0; n_prom := 0; n_del := 0; v_compl := 0; v_disp := 0;
    for c in select * from public.supply_contracts k where k.listing_id = l.id and k.signed_at < w_end and (k.ended_at is null or k.ended_at > w_start) order by k.signed_at loop
      continue when exists (select 1 from public.supply_orders o where o.contract_id = c.id and o.week = p_week);
      days := least(7, ceil(extract(epoch from least(coalesce(c.ended_at, w_end), w_end) - greatest(c.signed_at, w_start)) / 86400));
      continue when days <= 0;
      asked := ceil(c.units_per_week * days / 7)::int;
      price := coalesce(c.unit_price, private.supply_unit_price(l));
      delivered := least((asked * pct) / 100, floor(cap / price)::int);
      short := 0;
      if not (private.is_computer(c.buyer_id) or coalesce((select p.is_bot from public.profiles p where p.id = c.buyer_id), false)) then
        spare := private.money_balance(c.buyer_id);
        while delivered > 0 and not private.can_cover(c.buyer_id, delivered * price, l.currency) loop
          short := short + delivered;
          delivered := least(delivered - 1, floor(spare / private.fx_convert(price, l.currency, 'NOK'))::int);
          short := short - delivered;
        end loop;
      end if;
      late := case when late_left > 0 then 1 else 0 end;
      late_left := greatest(0, late_left - 1);
      revenue := delivered * price;
      insert into public.supply_orders (contract_id, listing_id, week, units_asked, units_delivered, late, unit_price, revenue)
        values (c.id, l.id, p_week, asked, delivered, late = 1, price, revenue);
      if revenue > 0 then
        perform private.settle_local(l.owner_id, revenue, l.currency, 'supply_sale', c.id::text || ':' || p_week, 'Sold to other players',
          jsonb_build_object('companyKey', l.company_key, 'listingID', l.id, 'units', delivered, 'unitPrice', price, 'week', p_week));
        perform private.settle_local(c.buyer_id, -revenue, l.currency, 'supply_purchase', c.id::text || ':' || p_week, 'Bought from ' || c.supplier_name,
          jsonb_build_object('companyKey', c.buyer_company_key, 'lineID', c.line_id, 'units', delivered, 'unitPrice', price, 'week', p_week));
      end if;
      n_orders := n_orders + 1; n_late := n_late + late; n_prom := n_prom + asked - short; n_del := n_del + delivered;
      v_compl := v_compl + coalesce((select count(*) from public.supply_complaints q where q.contract_id = c.id and q.week = p_week and not q.is_dispute), 0);
      v_disp := v_disp + coalesce((select count(*) from public.supply_complaints q where q.contract_id = c.id and q.week = p_week and q.is_dispute), 0);
    end loop;
    continue when n_orders = 0;
    d_now := case when n_prom > 0 then n_del::numeric / n_prom else 1 end;
    o_now := (n_orders - n_late)::numeric / n_orders;
    update public.supply_listings set
        weeks_trading = weeks_trading + 1, orders_total = orders_total + n_orders, orders_on_time = orders_on_time + (n_orders - n_late),
        units_promised = units_promised + n_prom, units_delivered = units_delivered + n_del, lifetime_units = lifetime_units + n_del,
        complaints = complaints + v_compl, disputes = disputes + v_disp,
        clean_weeks = case when n_late = 0 and v_compl = 0 and v_disp = 0 and n_del >= n_prom then clean_weeks + 1 else 0 end,
        delivered_trend = (d_now - case when units_promised > 0 then units_delivered::numeric / units_promised else 1 end) * 100,
        on_time_trend = (o_now - case when orders_total > 0 then orders_on_time::numeric / orders_total else 1 end) * 100
      where id = l.id;
    processed := processed + 1;
  end loop;
  return processed;
end $function$
;
