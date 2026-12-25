create table private.trade_countries (
  code text primary key,
  region text not null
);
insert into private.trade_countries (code, region) values
  ('NO', 'Europe'),
  ('SE', 'Europe'),
  ('PL', 'Europe'),
  ('LT', 'Europe'),
  ('DE', 'Europe'),
  ('UK', 'Europe'),
  ('FR', 'Europe'),
  ('ES', 'Europe'),
  ('NL', 'Europe'),
  ('US', 'Americas'),
  ('CA', 'Americas'),
  ('AU', 'Asia and Pacific'),
  ('JP', 'Asia and Pacific'),
  ('KR', 'Asia and Pacific'),
  ('BR', 'Americas'),
  ('CH', 'Europe'),
  ('MX', 'Americas'),
  ('AE', 'Middle East'),
  ('IT', 'Europe'),
  ('DK', 'Europe'),
  ('FI', 'Europe'),
  ('IE', 'Europe'),
  ('SG', 'Asia and Pacific');

create table private.trade_goods (
  good text primary key references private.market_goods (good),
  volume numeric not null check (volume >= 0)
);
insert into private.trade_goods (good, volume)
select v.good, v.volume from (values
  ('grain', 0.002),
  ('grapes', 0.002),
  ('milk', 0.001),
  ('cotton', 0.004),
  ('logs', 1.0),
  ('olives', 0.002),
  ('cocoa', 0.002),
  ('sand', 0.7),
  ('clay', 0.7),
  ('limestone', 0.5),
  ('ironOre', 0.4),
  ('copper', 0.0002),
  ('flour', 0.002),
  ('malt', 0.002),
  ('fabric', 0.0005),
  ('oliveOil', 0.001),
  ('bread', 0.002),
  ('beer', 0.001),
  ('wine', 0.001),
  ('cheese', 0.002),
  ('chocolate', 0.002),
  ('clothes', 0.003),
  ('furniture', 0.8),
  ('windows', 0.05),
  ('cement', 0.7),
  ('steel', 0.3),
  ('glass', 0.5),
  ('timber', 1.0),
  ('bricks', 0.002),
  ('wiring', 0.0002),
  ('pipes', 0.004),
  ('livestock', 0.004),
  ('meat', 0.002),
  ('salmon', 0.002),
  ('soap', 0.002),
  ('medsupplies', 0.001),
  ('paper', 0.003),
  ('fuel', 0.001),
  ('car', 10),
  ('van', 14),
  ('truck', 40),
  ('potatoes', 0.002),
  ('fruit', 0.002),
  ('rice', 0.002),
  ('citrus', 0.002),
  ('coffee', 0.002),
  ('vegetables', 0.002),
  ('greens', 0.003),
  ('dates', 0.002),
  ('tea', 0.003),
  ('avocados', 0.002),
  ('sugarcane', 0.002),
  ('wool', 0.004),
  ('soybeans', 0.002),
  ('maize', 0.002),
  ('machineParts', 0.01),
  ('boat', 30)
) as v (good, volume) join private.market_goods g on g.good = v.good;

create table private.trade_exports (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  from_country text not null references public.player_market_countries (code),
  to_country text not null references public.player_market_countries (code),
  good text not null references private.trade_goods (good),
  units numeric(20, 4) not null check (units > 0),
  created_at timestamptz not null default now(),
  check (from_country <> to_country)
);
create index trade_exports_user on private.trade_exports (user_id, good, created_at);
create index trade_exports_market on private.trade_exports (to_country, good, created_at);
create index trade_exports_origin on private.trade_exports (from_country);
create index trade_exports_good on private.trade_exports (good);

alter table private.trade_countries enable row level security;
alter table private.trade_goods enable row level security;
alter table private.trade_exports enable row level security;
revoke all on private.trade_countries, private.trade_goods, private.trade_exports from public, anon, authenticated;

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('trade.freight_near', 150, 0, 100000),
  ('trade.freight_regional', 300, 0, 100000),
  ('trade.freight_far', 450, 0, 100000),
  ('trade.days_near', 3, 1, 60),
  ('trade.days_regional', 4, 1, 60),
  ('trade.days_far', 5, 1, 60),
  ('trade.duty_raw', 0.05, 0, 1),
  ('trade.duty_processed', 0.04, 0, 1),
  ('trade.duty_finished', 0.08, 0, 1),
  ('trade.handling', 0.02, 0, 1),
  ('trade.near_duty', 0.25, 0, 1),
  ('trade.window_days', 7, 1, 30)
on conflict (key) do nothing;

create function private.trade_distance(a text, b text) returns text language sql stable security definer set search_path = '' as $$
  select case when x.region = y.region then 'near'
              when (x.region, y.region) in (('Europe', 'Middle East'), ('Middle East', 'Europe'), ('Americas', 'Asia and Pacific'), ('Asia and Pacific', 'Americas')) then 'regional'
              else 'far' end
    from private.trade_countries x, private.trade_countries y where x.code = a and y.code = b;
$$;

create function private.trade_price(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(private.goods_price(cc, g), (select b.price * private.pm_num('goods.inflation') from public.player_market_base_prices b
                                                where b.country_code = cc and b.subject = private.market_subject(g)));
$$;

create function private.trade_quote(p_from text, p_to text, g text) returns table (price numeric, freight numeric, duty numeric, days int)
language sql stable security definer set search_path = '' as $$
  with basis as (
    select private.trade_price(p_to, g)
             * coalesce((select e.fx from private.economy e where e.country_code = p_to), 1)
             / coalesce((select e.fx from private.economy e where e.country_code = p_from), 1) as price,
           t.volume, m.class, private.trade_distance(p_from, p_to) as distance
      from private.trade_goods t join private.market_goods m on m.good = t.good where t.good = g
  )
  select round(b.price, 6),
         round(b.volume * private.pm_num('trade.freight_' || b.distance) + b.price * private.pm_num('trade.handling'), 6),
         round(b.price * private.pm_num('trade.duty_' || b.class) * case when b.distance = 'near' then private.pm_num('trade.near_duty') else 1 end, 6),
         private.pm_num('trade.days_' || b.distance)::int
    from basis b where b.price is not null and b.distance is not null and p_from <> p_to;
$$;

create function private.trade_room(u uuid, p_to text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(0, trunc(s.baseline * private.pm_num('goods.baseline_scale') * private.pm_num('goods.player_share'))
           - coalesce((select sum(x.units) from private.trade_exports x where x.user_id = u and x.to_country = p_to and x.good = g
                        and x.created_at > now() - make_interval(days => private.pm_num('trade.window_days')::int)), 0))
    from private.goods_prices s where s.country_code = p_to and s.good = g;
$$;

create function private.trade_returns(u uuid, p_from text, p_to text, g text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.trade_exports x where x.user_id = u and x.good = g and x.from_country = p_to and x.to_country = p_from
                  and x.created_at > now() - make_interval(days => private.pm_num('trade.window_days')::int));
$$;

create function private.trade_supply(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(least(k.units, s.baseline * private.pm_num('goods.baseline_scale') * private.pm_num('goods.player_share'))), 0)
    from (select coalesce(p.link_key, p.id::text) as who, sum(x.units) as units
            from private.trade_exports x join public.profiles p on p.id = x.user_id
           where x.to_country = cc and x.good = g and x.created_at > now() - make_interval(days => private.pm_num('trade.window_days')::int)
           group by 1) k
    join private.goods_prices s on s.country_code = cc and s.good = g;
$$;

create function public.export_quotes(p_from text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in first'; end if;
  return jsonb_build_object('from', p_from, 'goods', coalesce((
    select jsonb_object_agg(r.good, r.lines) from (
      select o.good, jsonb_agg(jsonb_build_object('to', o.code, 'price', o.price, 'freight', o.freight, 'duty', o.duty, 'days', o.days, 'room', o.room)
                               order by o.net desc) as lines
        from (select t.good, c.code, q.price, q.freight, q.duty, q.days, private.trade_room(me, c.code, t.good) as room,
                     q.price - q.freight - q.duty as net,
                     row_number() over (partition by t.good order by q.price - q.freight - q.duty desc, c.code) as place
                from private.trade_goods t
                cross join private.trade_countries c
                cross join lateral private.trade_quote(p_from, c.code, t.good) q
               where not private.trade_returns(me, p_from, c.code, t.good)) o
       where o.place <= 5 and o.net > 0 and o.room >= 1
       group by o.good) r), '{}'::jsonb));
end $$;

create table private.trade_requests (
  user_id uuid not null references public.profiles (id) on delete cascade,
  request uuid not null,
  answer jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id, request)
);
alter table private.trade_requests enable row level security;
revoke all on private.trade_requests from public, anon, authenticated;

create function private.trade_free(u uuid, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(0,
    coalesce((select sum(h.quantity) from public.player_holdings h where h.owner_id = u and h.kind = 'stockLot' and h.good = g), 0)
    - coalesce((select sum(l.quantity) from public.player_market_listings l where l.seller_id = u and l.status = 'live' and l.kind = 'goods' and l.good = g), 0));
$$;

create function public.sell_exports(p_request uuid, p_lines jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  cur text;
  old jsonb;
  line jsonb;
  place bigint;
  g text;
  a text;
  b text;
  n bigint;
  q record;
  money numeric;
  total numeric := 0;
  done jsonb := '[]'::jsonb;
  answer jsonb;
begin
  perform private.require_free(me, 'trade');
  if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) > 200 then raise exception 'Bad export request'; end if;
  perform pg_advisory_xact_lock(hashtextextended('trade:' || me::text, 0));
  select r.answer into old from private.trade_requests r where r.user_id = me and r.request = p_request;
  if found then return old; end if;
  cur := private.wallet_currency(me);
  for line, place in select value, ordinality from jsonb_array_elements(p_lines) with ordinality loop
    g := line ->> 'good';
    a := line ->> 'from';
    b := line ->> 'to';
    if jsonb_typeof(line -> 'units') is distinct from 'number' then continue; end if;
    select * into q from private.trade_quote(a, b, g);
    if not found or private.trade_returns(me, a, b, g) then continue; end if;
    n := floor(least((line ->> 'units')::numeric, coalesce(private.trade_room(me, b, g), 0), private.trade_free(me, g)));
    if n is null or n <= 0 then continue; end if;
    money := round(n * (q.price - q.freight - q.duty), 2);
    if money <= 0 then continue; end if;
    perform private.holding_take_stock(me, g, n);
    insert into private.trade_exports (user_id, from_country, to_country, good, units) values (me, a, b, g, n);
    if private.credit_player(me, money, cur, 'export_sale', p_request::text || ':' || place, null, jsonb_build_object('good', g, 'from', a, 'to', b, 'units', n)) <= 0 then
      raise exception 'export_not_paid';
    end if;
    total := total + money;
    done := done || jsonb_build_object('good', g, 'from', a, 'to', b, 'units', n, 'amount', money, 'price', q.price, 'freight', q.freight, 'duty', q.duty);
  end loop;
  answer := jsonb_build_object('request', p_request, 'currency', cur, 'amount', total, 'lines', done);
  insert into private.trade_requests (user_id, request, answer) values (me, p_request, answer);
  delete from private.trade_exports where user_id = me and created_at < now() - interval '30 days';
  delete from private.trade_requests where user_id = me and created_at < now() - interval '30 days';
  return answer;
end $$;

revoke all on function private.trade_distance(text, text), private.trade_price(text, text), private.trade_quote(text, text, text),
  private.trade_room(uuid, text, text), private.trade_returns(uuid, text, text, text), private.trade_supply(text, text), private.trade_free(uuid, text) from public, anon, authenticated;
revoke all on function public.export_quotes(text), public.sell_exports(uuid, jsonb) from public, anon;
grant execute on function public.export_quotes(text), public.sell_exports(uuid, jsonb) to authenticated;

do $$
declare
  body text := pg_get_functiondef('private.goods_market_update()'::regprocedure);
  supply text := 'private.economy_supply(e.country_code, e.good) + coalesce(t.supply, 0)';
begin
  if position(supply in body) = 0 then raise exception 'goods_market_update has changed: exports could not be joined to it'; end if;
  execute replace(body, supply, 'private.economy_supply(e.country_code, e.good) + coalesce(t.supply, 0) + private.trade_supply(e.country_code, e.good)');
end $$;
