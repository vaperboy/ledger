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
