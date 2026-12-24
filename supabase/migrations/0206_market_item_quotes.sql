insert into public.player_market_rules (key, value, minimum, maximum) values ('goods.min_players', 3, 1, 1000)
on conflict (key) do nothing;

create function private.market_subject(g text) returns text language sql immutable set search_path = '' as $$
  select case when position(':' in g) > 0 then g else 'good:' || g end;
$$;

create or replace function private.goods_price(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select round(s.price * (b.price * private.pm_num('goods.inflation')) / s.base, 4)
    from private.goods_prices s
    join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = private.market_subject(s.good)
   where s.country_code = cc and s.good = g and s.price is not null and s.base is not null;
$$;

create function private.market_sales(cc text, g text, p_since timestamptz, p_until timestamptz)
returns table (pairs int, paid numeric, got numeric) language sql stable security definer set search_path = '' as $$
  with reference as (
    select private.goods_price(cc, g) as price
  ), sales as (
    select t.seller_id, t.buyer_id, n.unit / f.factor as paid, n.unit / f.factor * (1 - t.fee / t.total) as got
      from public.player_market_trades t
      left join public.player_market_listings l on l.id = t.listing_id
      cross join lateral (select t.unit_price / greatest(1, case when t.kind = 'equipmentOrVehicle' then jsonb_array_length(coalesce(l.assets, '[]'::jsonb)) else 1 end) as unit) n
      cross join lateral (select case when t.kind = 'equipmentOrVehicle'
                                      then private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), least(30, coalesce(l.age_years, 0)))
                                      else 1 end as factor) f
     where t.country_code = cc and t.subject = private.market_subject(g) and t.kind in ('goods', 'equipmentOrVehicle')
       and t.created_at > p_since and t.created_at <= p_until and t.seller_id is not null and t.buyer_id is not null
       and (private.is_computer(t.seller_id) or private.is_computer(t.buyer_id) or not private.linked(t.seller_id, t.buyer_id))
  ), pairs as (
    select percentile_cont(0.5) within group (order by s.paid) as paid, percentile_cont(0.5) within group (order by s.got) as got
      from sales s, reference r
     where s.paid between r.price * private.pm_num('reference.drift_low') and r.price * private.pm_num('reference.drift_high')
     group by s.seller_id, s.buyer_id
  )
  select count(*)::int, round((percentile_cont(0.5) within group (order by paid))::numeric, 4), round((percentile_cont(0.5) within group (order by got))::numeric, 4)
    from pairs;
$$;

create function private.market_target(p_base numeric, p_demand numeric, p_supply numeric, p_class text, p_median numeric) returns numeric
language sql stable security definer set search_path = '' as $$
  select case when p_median is null then private.goods_target(p_base, p_demand, p_supply, p_class)
              else (select least(p_base * c.high, greatest(p_base * c.low, (private.goods_target(p_base, p_demand, p_supply, p_class) + p_median) / 2))
                      from private.market_classes c where c.class = p_class) end;
$$;

create or replace function private.goods_market_update() returns int language plpgsql security definer set search_path = '' as $$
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
  ), offers as (
    select l.seller_id as user_id, l.country_code, l.good,
           sum(case when l.status = 'live' then l.quantity_listed else l.quantity_listed - l.quantity end)::numeric as quantity
      from public.player_market_listings l
     where l.kind = 'goods' and l.created_at > since and not private.is_computer(l.seller_id)
     group by 1, 2, 3
    union all
    select l.seller_id, l.country_code, 'model:' || l.good, count(*)::numeric
      from public.player_market_listings l
     where l.kind = 'equipmentOrVehicle' and l.created_at > since and not private.is_computer(l.seller_id)
       and (l.status = 'live' or l.status = 'sold')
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
           s.baseline * scale as computers,
           coalesce(s.demand, s.baseline * scale) as demand, coalesce(s.supply, s.baseline * scale) as supply, s.import_share,
           least(30, greatest(0, extract(epoch from now() - s.updated_at) / 86400))::numeric as days
      from private.goods_prices s
      join private.market_goods g on g.good = s.good
      join private.market_classes c on c.class = g.class
      join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = private.market_subject(s.good)
  ), smoothed as (
    select e.country_code, e.good, e.daily_limit, e.class, e.base, e.price, e.days,
           e.demand + (1 - power(0.5, e.days / half)) * (e.computers + coalesce(t.demand, 0) - e.demand) as demand,
           e.supply + (1 - power(0.5, e.days / half)) * (e.computers + coalesce(t.supply, 0) - e.supply) as supply,
           e.import_share + (1 - power(0.5, e.days / half)) * (
             coalesce(least(1, t.imported / nullif(greatest(t.bought, floor_share * e.computers), 0)), 0) - e.import_share) as import_share
      from elapsed e left join totals t on t.country_code = e.country_code and t.good = e.good
  )
  update private.goods_prices s set
      base = x.base,
      price = case when x.price is null then x.base
                   else greatest(0.00000001, private.goods_step(x.price, private.market_target(x.base, x.demand, x.supply, x.class, x.median), x.daily_limit, x.days)) end,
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
end $$;

create or replace function public.goods_market(p_country text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur text; today date := (now() at time zone 'utc')::date;
begin
  select currency into cur from public.player_market_countries where code = p_country;
  if cur is null then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'country', p_country,
    'currency', cur,
    'updatedAt', (select floor(extract(epoch from max(updated_at))) from private.goods_prices where country_code = p_country),
    'imports', jsonb_build_object('low', private.pm_num('goods.import_low'), 'high', private.pm_num('goods.import_high')),
    'classes', (select jsonb_object_agg(c.class, jsonb_build_object('low', c.low, 'high', c.high, 'sensitivity', c.sensitivity, 'dailyLimit', c.daily_limit)) from private.market_classes c),
    'goods', coalesce((
      select jsonb_agg(jsonb_build_object('good', x.good, 'class', x.class, 'price', x.price, 'base', x.base, 'demand', round(x.demand, 2), 'supply', round(x.supply, 2),
               'importPrice', private.goods_import_price(x.price, x.import_share), 'importShare', round(x.import_share, 4),
               'change7d', coalesce(round(x.raw / nullif(x.before, 0) - 1, 4), 0)) order by x.good)
        from (
          select s.good, g.class, private.goods_price(s.country_code, s.good) as price,
                 round(b.price * private.pm_num('goods.inflation'), 4) as base, s.demand, s.supply, s.import_share, s.price as raw,
                 coalesce(
                   (select d.price from private.goods_price_days d where d.country_code = s.country_code and d.good = s.good and d.day <= today - 7 order by d.day desc limit 1),
                   (select d.price from private.goods_price_days d where d.country_code = s.country_code and d.good = s.good order by d.day limit 1)) as before
            from private.goods_prices s
            join private.market_goods g on g.good = s.good
            join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = 'good:' || s.good
           where s.country_code = p_country and s.price is not null and position(':' in s.good) = 0) x), '[]'::jsonb));
end $$;

create function private.market_quote(cc text, k text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
      'key', s.good,
      'price', now_price.price,
      'base', b.price,
      'buy', case when v.pairs >= private.pm_num('reference.min_pairs') then v.paid else now_price.price end,
      'sell', case when v.pairs >= private.pm_num('reference.min_pairs') then v.got else round(now_price.price * (1 - private.pm_num('fee.rate')), 4) end,
      'rent', null,
      'change7d', coalesce(round(s.price / nullif(coalesce(
          (select d.price from private.goods_price_days d where d.country_code = cc and d.good = k and d.day <= (now() at time zone 'utc')::date - 7 order by d.day desc limit 1),
          (select d.price from private.goods_price_days d where d.country_code = cc and d.good = k order by d.day limit 1)), 0) - 1, 4), 0),
      'forSale', coalesce((select sum(l.quantity) from public.player_market_listings l
                            where l.status = 'live' and l.expires_at > now() and l.country_code = cc and l.kind in ('goods', 'equipmentOrVehicle')
                              and private.market_subject(k) = private.pm_subject(l.kind, l.good)), 0),
      'wanted', coalesce((select round(sum(least(s.baseline * private.pm_num('goods.player_share'), r.bought + r.wanted)))
                            from private.market_report_lines r join private.market_reports h on h.user_id = r.user_id
                           where h.country_code = cc and r.good = k and h.reported_at > now() - make_interval(days => private.pm_num('goods.window_days')::int)), 0),
      'estimated', coalesce(v.pairs, 0) < private.pm_num('reference.min_pairs'))
    from private.goods_prices s
    join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = private.market_subject(s.good)
    cross join lateral (select coalesce(private.goods_price(cc, k), b.price) as price) now_price
    left join lateral private.market_sales(cc, k, now() - interval '30 days', now()) v on true
   where s.country_code = cc and s.good = k;
$$;

create function private.artifact_sales(def text, p_since timestamptz, p_until timestamptz)
returns table (pairs int, paid numeric, got numeric) language sql stable security definer set search_path = '' as $$
  with sales as (
    select percentile_cont(0.5) within group (order by a.sold_for) as paid, percentile_cont(0.5) within group (order by a.sold_for - a.fee) as got
      from public.auctions a
     where a.def_id = def and a.status = 'sold' and a.winner_id is not null and a.closed_at > p_since and a.closed_at <= p_until
       and a.sold_for between private.auction_value(def) / 3 and private.auction_max(def)
       and (private.is_computer(a.seller_id) or private.is_computer(a.winner_id) or not private.linked(a.seller_id, a.winner_id))
     group by a.seller_id, a.winner_id
  )
  select count(*)::int, round((percentile_cont(0.5) within group (order by paid))::numeric, 4), round((percentile_cont(0.5) within group (order by got))::numeric, 4)
    from sales;
$$;

create function private.artifact_quote(def text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
      'key', 'art:' || def,
      'price', case when enough.yes then v.paid else private.auction_value(def) end,
      'base', private.auction_value(def),
      'buy', case when enough.yes then v.paid else private.auction_value(def) end,
      'sell', case when enough.yes then v.got else private.auction_value(def) end,
      'rent', null,
      'change7d', case when enough.yes and w.pairs >= private.pm_num('reference.min_pairs') then round(v.paid / nullif(w.paid, 0) - 1, 4) else 0 end,
      'forSale', (select count(*) from public.auctions a where a.def_id = def and a.status = 'live'),
      'wanted', (select count(distinct x.bidder_id) from public.auctions a join public.auction_bids x on x.auction_id = a.id where a.def_id = def and a.status = 'live'),
      'estimated', not enough.yes)
    from private.artifact_sales(def, now() - interval '30 days', now()) v
    cross join private.artifact_sales(def, now() - interval '37 days', now() - interval '7 days') w
    cross join lateral (select v.pairs >= private.pm_num('reference.min_pairs') as yes) enough
   where private.auction_value(def) is not null;
$$;

create function public.market_prices(p_country text, p_keys text[]) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur text;
begin
  select currency into cur from public.player_market_countries where code = p_country;
  if cur is null then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  if p_keys is null or coalesce(array_length(p_keys, 1), 0) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  return jsonb_build_object('country', p_country, 'currency', cur, 'items', coalesce((
    select jsonb_agg(q.quote order by q.key)
      from (select k as key, case when k like 'art:%' then private.artifact_quote(substr(k, 5)) else private.market_quote(p_country, k) end as quote
              from (select distinct unnest(p_keys) as k) asked) q
     where q.quote is not null), '[]'::jsonb));
end $$;

create or replace function private.pm_reference_server(cc text, subj text, age numeric default 0) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare need int := private.pm_num('reference.min_trades')::int; s record; base numeric; eff numeric;
begin
  if subj like 'good:%' then
    eff := private.goods_price(cc, substr(subj, 6));
    if eff is not null then return eff; end if;
  end if;
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is null then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  if subj like 'model:%' then base := coalesce(private.goods_price(cc, subj), base); end if;
  eff := base;
  if subj like 'model:%' then
    eff := base * private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), least(30, coalesce(age, 0)));
  end if;
  select * into s from private.pm_clean_median(cc, subj);
  if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then
    if subj like 'model:%' then
      return least(base * private.pm_num('used.base_factor') * private.pm_num('reference.drift_high'),
                   greatest(base * private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), 30) * private.pm_num('reference.drift_low'), s.med));
    end if;
    return least(eff * private.pm_num('reference.drift_high'), greatest(eff * private.pm_num('reference.drift_low'), s.med));
  end if;
  return eff;
end $$;

revoke all on function private.market_subject(text), private.goods_price(text, text), private.market_sales(text, text, timestamptz, timestamptz),
  private.market_target(numeric, numeric, numeric, text, numeric), private.goods_market_update(), private.market_quote(text, text),
  private.artifact_sales(text, timestamptz, timestamptz), private.artifact_quote(text), private.pm_reference_server(text, text, numeric)
  from public, anon, authenticated;
revoke all on function public.market_prices(text, text[]), public.goods_market(text) from public, anon;
grant execute on function public.market_prices(text, text[]), public.goods_market(text) to authenticated;
