alter table public.supply_contracts add column price_agreed boolean not null default false;
alter table public.player_holdings add column model text;

create or replace function private.holding_model(e jsonb) returns text language sql immutable set search_path = '' as $$
  select case when e ->> 'kind' in ('equipment', 'vehicle') and jsonb_typeof(e -> 'model') = 'string' and e ->> 'model' ~ '^(eq|veh)\.[A-Za-z0-9_.:-]{1,60}$' then e ->> 'model' end;
$$;
revoke all on function private.holding_model(jsonb) from public, anon, authenticated;

update public.player_holdings h set model = l.good
  from public.player_market_listings l
 where l.kind = 'equipmentOrVehicle' and l.status in ('live', 'agreed') and l.seller_id = h.owner_id and l.good ~ '^(eq|veh)\.'
   and l.asset_keys && array[h.kind || ':' || h.item_id];

CREATE OR REPLACE FUNCTION private.desk_sign_supply(r desk_requests, unit numeric)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.supply_listings; old public.supply_contracts; room int; why text; c public.supply_contracts; agreed numeric;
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
  agreed := coalesce(round(unit, 2), private.supply_unit_price(l));
  if agreed <= 0 then agreed := private.supply_unit_price(l); end if;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price, need, ends_at, generosity, price_agreed)
    values (r.buyer_id, r.buyer_key, r.product, l.id, l.owner_id, private.display_name(l.owner_id), r.quantity, agreed,
            coalesce(r.need, r.quantity), null, coalesce(r.generosity, 'normal'), agreed <> private.supply_unit_price(l))
    returning * into c;
  perform private.settle(l.owner_id, 0, l.currency, 'supply_notice', c.id::text || ':start',
    r.buyer_name || ' started buying about ' || r.quantity || ' units a week from you at ' || case when c.price_agreed then 'the agreed price.' else 'your price.' end,
    jsonb_build_object('companyKey', l.company_key, 'listingID', l.id, 'units', r.quantity));
  return 'ok';
end $function$;

CREATE OR REPLACE FUNCTION private.supply_follow_listing_price()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.supply_contracts set unit_price = round(new.unit_value, 2) where listing_id = new.id and ended_at is null and not price_agreed and unit_price is distinct from round(new.unit_value, 2);
  update public.desk_requests set price = round(new.unit_value, 2), changed_at = clock_timestamp()
   where listing_id = new.id and kind = 'supply' and status = 'pending' and generosity is not null and price <> round(new.unit_value, 2);
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.holdings_register(uid uuid, items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e jsonb; k text; iid bigint; g text; qty numeric; val numeric; cur text; fx numeric; room numeric; vnok numeric; floor_nok numeric; accepted int := 0; rejected int := 0;
        item_cap numeric := private.pm_num('holdings.item_max_nok');
begin
  cur := coalesce((select p.currency from public.player_accounts p where p.owner_id = uid), private.wallet_currency(uid));
  fx := 1;
  room := private.register_room_nok(uid);
  for e in select * from jsonb_array_elements(items) loop
    k := e ->> 'kind';
    iid := (e ->> 'id')::numeric::bigint;
    g := case when k = 'stockLot' then e ->> 'good' end;
    qty := coalesce((e ->> 'quantity')::numeric, 1);
    val := coalesce((e ->> 'value')::numeric, 0);
    vnok := val * fx;
    if k = 'stockLot' then
      floor_nok := (select min(b.price) from public.player_market_base_prices b where b.subject = 'good:' || g);
      if floor_nok is null then rejected := rejected + 1; continue; end if;
      vnok := greatest(vnok, floor_nok * qty);
    end if;
    if vnok > item_cap or vnok > room or qty < 1 or exists (select 1 from public.player_holdings h where h.owner_id = uid and h.kind = k and h.item_id = iid)
       or exists (select 1 from public.holding_retired r where r.owner_id = uid and r.kind = k and r.item_id = iid) then
      rejected := rejected + 1;
      continue;
    end if;
    insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value, model) values (uid, k, iid, g, qty::int, round(val, 2), private.holding_model(e));
    insert into public.holding_registrations (owner_id, kind, value_nok) values (uid, k, vnok);
    room := room - vnok;
    accepted := accepted + 1;
  end loop;
  return jsonb_build_object('accepted', accepted, 'rejected', rejected);
end $function$;

CREATE OR REPLACE FUNCTION private.holdings_reconcile(uid uuid, items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e jsonb; k text; iid bigint; g text; val numeric; h public.player_holdings; fresh jsonb := '[]'::jsonb; n_removed int := 0;
        phone_total numeric; server_total numeric; listed numeric; pending numeric; allowed numeric; goods text[]; reg jsonb;
begin
  update public.player_holdings x set trade_id = null
   where x.owner_id = uid and x.trade_id is not null
     and exists (select 1 from public.settlements s where s.recipient_id = uid and s.ref = x.trade_id::text || ':buy' and s.claimed_at is not null);
  for e in select * from jsonb_array_elements(items) loop
    k := e ->> 'kind';
    continue when k = 'stockLot';
    iid := (e ->> 'id')::numeric::bigint;
    val := coalesce((e ->> 'value')::numeric, 0);
    select * into h from public.player_holdings where owner_id = uid and kind = k and item_id = iid;
    if found then
      if h.model is null and private.holding_model(e) is not null then update public.player_holdings set model = private.holding_model(e) where owner_id = uid and kind = k and item_id = iid; end if;
      if val < h.value then update public.player_holdings set value = round(val, 2) where owner_id = uid and kind = k and item_id = iid; end if;
    else
      fresh := fresh || jsonb_build_array(e);
    end if;
  end loop;
  for h in select * from public.player_holdings x where x.owner_id = uid and x.kind <> 'stockLot' and x.trade_id is null loop
    continue when exists (select 1 from jsonb_array_elements(items) y where y ->> 'kind' = h.kind and (y ->> 'id')::numeric::bigint = h.item_id);
    continue when exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status in ('live', 'agreed') and l.asset_keys && array[h.kind || ':' || h.item_id]);
    delete from public.player_holdings where owner_id = uid and kind = h.kind and item_id = h.item_id;
    insert into public.holding_retired (owner_id, kind, item_id) values (uid, h.kind, h.item_id) on conflict do nothing;
    n_removed := n_removed + 1;
  end loop;
  select coalesce(array_agg(distinct x.g), '{}') into goods from (
    select e2 ->> 'good' as g from jsonb_array_elements(items) e2 where e2 ->> 'kind' = 'stockLot'
    union select h2.good from public.player_holdings h2 where h2.owner_id = uid and h2.kind = 'stockLot' union select d.good from private.delivered_out d where d.owner_id = uid) x where x.g is not null;
  foreach g in array goods loop
    select coalesce(sum((y ->> 'quantity')::numeric), 0) into phone_total from jsonb_array_elements(items) y where y ->> 'kind' = 'stockLot' and y ->> 'good' = g;
    select coalesce(sum(quantity), 0) into server_total from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g;
    select coalesce(sum(quantity), 0) into pending from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g and trade_id is not null;
    select coalesce(sum(l.quantity), 0) into listed from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.kind = 'goods' and l.good = g;
    allowed := private.delivered_net(uid, g, phone_total + listed + pending, server_total);
    if allowed < server_total then
      perform private.holding_take_stock(uid, g, (server_total - allowed)::bigint);
    elsif allowed > server_total then
      val := coalesce((select sum((y ->> 'value')::numeric) / nullif(sum((y ->> 'quantity')::numeric), 0) from jsonb_array_elements(items) y where y ->> 'kind' = 'stockLot' and y ->> 'good' = g), 0);
      fresh := fresh || jsonb_build_array(jsonb_build_object('kind', 'stockLot', 'id', nextval('private.holding_ids'), 'good', g, 'quantity', allowed - server_total, 'value', round(val * (allowed - server_total), 2)));
    end if;
  end loop;
  reg := case when jsonb_array_length(fresh) > 0 then private.holdings_register(uid, fresh) else jsonb_build_object('accepted', 0, 'rejected', 0) end;
  return reg || jsonb_build_object('removed', n_removed);
end $function$;

CREATE OR REPLACE FUNCTION private.holding_move_asset(from_uid uuid, to_uid uuid, k text, old_id bigint, trade uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h public.player_holdings; id bigint;
begin
  delete from public.player_holdings where owner_id = from_uid and kind = k and item_id = old_id returning * into h;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  insert into public.holding_retired (owner_id, kind, item_id) values (from_uid, k, old_id) on conflict do nothing;
  if to_uid is null then
    perform private.land_move(from_uid, null, k, old_id, null); perform private.city_move(from_uid, null, k, old_id, null);
    return null;
  end if;
  id := nextval('private.holding_ids');
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value, trade_id, model) values (to_uid, k, id, 1, h.value, trade, h.model);
  perform private.land_move(from_uid, to_uid, k, old_id, id); perform private.city_move(from_uid, to_uid, k, old_id, id);
  return id;
end $function$;

CREATE OR REPLACE FUNCTION private.listing_holdings_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare held bigint; listed bigint; k text;
begin
  if private.pm_num('holdings.enforce') < 1 then return new; end if;
  if new.kind = 'goods' then
    select coalesce(sum(h.quantity), 0) into held from public.player_holdings h where h.owner_id = new.seller_id and h.kind = 'stockLot' and h.good = new.good;
    select coalesce(sum(l.quantity), 0) into listed from public.player_market_listings l where l.seller_id = new.seller_id and l.status = 'live' and l.kind = 'goods' and l.good = new.good and l.id <> new.id;
    if new.quantity > held - listed then raise exception 'not_held' using errcode = 'P0001'; end if;
  else
    foreach k in array new.asset_keys loop
      if not exists (select 1 from public.player_holdings h where h.owner_id = new.seller_id and h.kind = split_part(k, ':', 1) and h.item_id = split_part(k, ':', 2)::bigint) then
        raise exception 'not_held' using errcode = 'P0001';
      end if;
      if new.kind = 'equipmentOrVehicle' then
        if private.is_computer(new.seller_id) then
          update public.player_holdings set model = new.good where owner_id = new.seller_id and kind = split_part(k, ':', 1) and item_id = split_part(k, ':', 2)::bigint;
        else
          update public.player_holdings set model = new.good where owner_id = new.seller_id and kind = split_part(k, ':', 1) and item_id = split_part(k, ':', 2)::bigint
             and (model is null or model = new.good);
          if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
        end if;
      end if;
    end loop;
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.goods_market_update()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  since timestamptz := now() - make_interval(days => private.pm_num('goods.window_days')::int);
  today date := (now() at time zone 'utc')::date;
  scale numeric := private.pm_num('goods.baseline_scale');
  share numeric := private.pm_num('goods.player_share');
  floor_share numeric := private.pm_num('goods.import_floor');
  half numeric := private.pm_num('goods.half_life_days');
  inflation numeric := private.pm_num('goods.inflation');
  n int;
begin
  perform pg_advisory_xact_lock(hashtextextended('goods_market_update', 0));

  with reported as (
    select r.user_id, r.country_code, l.good, l.bought, l.wanted, l.produced, l.imported
      from private.market_reports r join private.market_report_lines l on l.user_id = r.user_id
     where r.reported_at > since and not private.is_computer(r.user_id)
  ), purchases as (
    select t.buyer_id as user_id, t.country_code, substr(t.subject, 6) as good, sum(t.quantity)::numeric as quantity
      from public.player_market_trades t
     where t.kind = 'goods' and t.created_at > since and t.buyer_id is not null and t.seller_id is not null
       and not private.is_computer(t.buyer_id)
       and (private.is_computer(t.seller_id) or not private.linked(t.seller_id, t.buyer_id))
     group by 1, 2, 3
    union all
    select t.buyer_id, t.country_code, t.subject, count(distinct t.seller_id)::numeric
      from public.player_market_trades t
     where t.kind = 'equipmentOrVehicle' and t.created_at > since and t.buyer_id is not null and t.seller_id is not null
       and not private.is_computer(t.buyer_id)
       and (private.is_computer(t.seller_id) or not private.linked(t.seller_id, t.buyer_id))
     group by 1, 2, 3
  ), stock as (
    select h.owner_id, h.good, sum(h.quantity)::numeric as quantity from public.player_holdings h where h.kind = 'stockLot' group by 1, 2
  ), open_offers as (
    select l.seller_id, l.good, sum(l.quantity)::numeric as quantity from public.player_market_listings l where l.kind = 'goods' and l.status = 'live' group by 1, 2
  ), offers as (
    select l.seller_id as user_id, l.country_code, l.good,
           sum(l.quantity_listed - l.quantity + case when l.status = 'live' then l.quantity * coalesce(least(1, coalesce(k.quantity, 0) / nullif(o.quantity, 0)), 0) else 0 end)::numeric as quantity
      from public.player_market_listings l
      left join open_offers o on o.seller_id = l.seller_id and o.good = l.good
      left join stock k on k.owner_id = l.seller_id and k.good = l.good
     where l.kind = 'goods' and l.created_at > since and not private.is_computer(l.seller_id)
     group by 1, 2, 3
    having sum(l.quantity_listed - l.quantity + case when l.status = 'live' then l.quantity * coalesce(least(1, coalesce(k.quantity, 0) / nullif(o.quantity, 0)), 0) else 0 end) > 0
    union all
    select l.seller_id, l.country_code, 'model:' || l.good, count(*)::numeric
      from public.player_market_listings l
     where l.kind = 'equipmentOrVehicle' and l.created_at > since and not private.is_computer(l.seller_id)
       and (l.status = 'sold' or (l.status = 'live' and not exists (
             select 1 from unnest(l.asset_keys) a(key) where not exists (
               select 1 from public.player_holdings h where h.owner_id = l.seller_id and h.kind = split_part(a.key, ':', 1)
                  and h.item_id = split_part(a.key, ':', 2)::bigint and (h.model is null or h.model = l.good)))))
     group by 1, 2, 3
  ), players as (
    select user_id, country_code, good, sum(bought) as bought, sum(wanted) as wanted, sum(produced) as produced, sum(imported) as imported,
           sum(traded) as traded, sum(listed) as listed
      from (
        select user_id, country_code, good, bought, wanted, produced, imported, 0::numeric as traded, 0::numeric as listed from reported
        union all select user_id, country_code, good, 0, 0, 0, 0, quantity, 0 from purchases
        union all select user_id, country_code, good, 0, 0, 0, 0, 0, quantity from offers) u
     group by 1, 2, 3
  ), totals as (
    select p.country_code, p.good,
           sum(least(s.baseline * scale * share, p.bought + p.traded + p.wanted)) as demand,
           sum(least(s.baseline * scale * share, greatest(p.produced, p.listed))) as supply,
           sum(least(s.baseline * scale * share, p.bought + p.traded)) as bought,
           sum(least(s.baseline * scale * share, p.imported)) as imported
      from players p join private.goods_prices s on s.country_code = p.country_code and s.good = p.good
      join public.profiles who on who.id = p.user_id
     group by 1, 2
    having count(distinct coalesce(who.link_key, who.id::text)) >= private.pm_num('goods.min_players')
  ), elapsed as (
    select s.country_code, s.good, c.daily_limit, c.class, b.price * inflation as base, s.price,
           s.baseline * scale * private.economy_households(s.country_code) as computers,
           coalesce(s.demand, s.baseline * scale) as demand, coalesce(s.supply, s.baseline * scale) as supply, s.import_share,
           least(30, greatest(0, extract(epoch from now() - s.updated_at) / 86400))::numeric as days
      from private.goods_prices s
      join private.market_goods g on g.good = s.good
      join private.market_classes c on c.class = g.class
      join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = private.market_subject(s.good)
  ), smoothed as (
    select e.country_code, e.good, e.daily_limit, e.class, e.base, e.price, e.days,
           e.demand + (1 - power(0.5, e.days / half)) * (e.computers + coalesce(t.demand, 0) - e.demand) as demand,
           e.supply + (1 - power(0.5, e.days / half)) * (e.computers * private.economy_supply(e.country_code, e.good) + coalesce(t.supply, 0) + private.trade_supply(e.country_code, e.good) - e.supply) as supply,
           e.import_share + (1 - power(0.5, e.days / half)) * (
             coalesce(least(1, t.imported / nullif(greatest(t.bought, floor_share * e.computers), 0)), 0) - e.import_share) as import_share
      from elapsed e left join totals t on t.country_code = e.country_code and t.good = e.good
  )
  update private.goods_prices s set
      base = x.base,
      price = case when x.price is null then x.base
                   else greatest(0.00000001, private.goods_step(x.price, private.market_target(x.base * private.economy_chain(x.country_code, x.good), x.demand, x.supply, x.class, x.median), x.daily_limit, x.days)) end,
      demand = round(greatest(0, x.demand), 4),
      supply = round(greatest(0, x.supply), 4),
      import_share = round(least(1, greatest(0, x.import_share)), 6),
      updated_at = now()
    from (select m.country_code, m.good, m.daily_limit, m.class, m.base, m.price, m.days, m.demand, m.supply, m.import_share,
                 case when v.pairs >= private.pm_num('reference.min_pairs') then v.paid end as median
            from smoothed m
            left join lateral (select * from private.market_sales(m.country_code, m.good, since, now()) where position(':' in m.good) > 0) v on true) x
   where s.country_code = x.country_code and s.good = x.good;
  get diagnostics n = row_count;

  insert into private.goods_price_days (country_code, good, day, price)
    select country_code, good, today, price from private.goods_prices where price is not null
    on conflict (country_code, good, day) do update set price = excluded.price;
  delete from private.goods_price_days where day < today - 40;
  delete from private.market_reports where reported_at < since - interval '7 days';
  return n;
end $function$;
