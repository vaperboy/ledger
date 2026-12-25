insert into public.player_market_rules (key, value, minimum, maximum) values
  ('average.days', 90, 7, 365),
  ('average.days_land', 60, 7, 365),
  ('average.days_lease', 30, 7, 365),
  ('average.floor', 0.7, 0.1, 1),
  ('average.ceiling', 1.5, 1, 10),
  ('demand.days', 30, 1, 365),
  ('demand.step', 0.02, 0, 0.1),
  ('demand.free', 2, 0, 100),
  ('demand.low', 0.85, 0.5, 1),
  ('demand.high', 1.3, 1, 3)
on conflict (key) do nothing;

create function private.market_party(uid uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select p.link_key from public.profiles p where p.id = uid), uid::text, 'city');
$$;

create function private.market_fair(seller uuid, buyer uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select buyer is not null and not private.is_computer(buyer)
     and (seller is null or (seller <> buyer and not private.linked(seller, buyer) and not private.same_device(seller, buyer)));
$$;

create table private.city_deals (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  country_code text not null,
  city_id text not null,
  area smallint not null,
  kind text not null,
  tenure text not null check (tenure in ('own', 'lease')),
  buyer uuid references public.profiles (id) on delete set null,
  seller uuid references public.profiles (id) on delete set null,
  mille int not null check (mille > 0),
  place_id text,
  amount bigint
);
create index city_deals_area on private.city_deals (country_code, city_id, area, at desc);
create index city_deals_buyer on private.city_deals (buyer);
create index city_deals_seller on private.city_deals (seller);
alter table private.city_deals enable row level security;

create function private.city_deal_note() returns trigger language plpgsql security definer set search_path = '' as $$
declare p public.city_places; v numeric; before uuid;
begin
  if new.source = 'saved' then return new; end if;
  if tg_op = 'UPDATE' then
    if old.owner_id = new.owner_id then return new; end if;
    before := old.owner_id;
  end if;
  select * into p from public.city_places where id = new.place_id;
  if not found then return new; end if;
  v := case when new.tenure = 'lease' then new.monthly_rent::numeric * 1000 / nullif(p.base_rent, 0)
            else new.paid::numeric * 1000 / nullif(p.base_price, 0) end;
  if v is null or v <= 0 then return new; end if;
  insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille, place_id, amount)
    values (p.country_code, p.city_id, p.area, p.kind, new.tenure, new.owner_id, before, greatest(1, least(100000, round(v)))::int, p.id,
      case when new.tenure = 'lease' then new.monthly_rent else new.paid end);
  return new;
end $$;
create trigger city_deal_note after insert or update of owner_id on public.city_holds for each row execute function private.city_deal_note();

create function private.market_stats(v numeric[], b uuid[], s uuid[], t timestamptz[], p_days int, p_floor numeric default null, p_ceiling numeric default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  with fair as (
    select x.v, x.b, x.s, x.t from unnest(v, b, s, t) as x(v, b, s, t)
     where x.t > now() - make_interval(days => p_days) and x.v > 0 and private.market_fair(x.s, x.b)
  ), pairs as (
    select least(coalesce(p_ceiling, 'Infinity'), greatest(coalesce(p_floor, 0), percentile_cont(0.5) within group (order by f.v)::numeric)) as m, max(f.t) as at
      from fair f group by private.market_party(f.b), private.market_party(f.s)
  ), all_pairs as (
    select count(*)::int as n, percentile_cont(0.5) within group (order by m) as price, min(m) as low, max(m) as high,
           percentile_cont(0.25) within group (order by m) as q1, percentile_cont(0.75) within group (order by m) as q3
      from pairs
  ), lately as (
    select count(*) filter (where at > now() - interval '30 days') as n_new, count(*) filter (where at <= now() - interval '30 days') as n_old,
           percentile_cont(0.5) within group (order by m) filter (where at > now() - interval '30 days') as new,
           percentile_cont(0.5) within group (order by m) filter (where at <= now() - interval '30 days') as old
      from pairs
  )
  select jsonb_build_object('deals', a.n, 'days', p_days,
      'price', case when a.n >= private.pm_num('reference.min_pairs') then round(a.price::numeric, 2) end,
      'low', case when a.n >= private.pm_num('reference.min_pairs') then round(a.low, 2) end,
      'high', case when a.n >= private.pm_num('reference.min_pairs') then round(a.high, 2) end,
      'bandLow', case when a.n >= private.pm_num('reference.min_pairs') then round(a.q1::numeric, 2) end,
      'bandHigh', case when a.n >= private.pm_num('reference.min_pairs') then round(a.q3::numeric, 2) end,
      'change', case when l.n_new >= private.pm_num('reference.min_pairs') and l.n_old >= private.pm_num('reference.min_pairs') then round(((l.new / l.old - 1) * 100)::numeric) end)
    from all_pairs a, lately l;
$$;

create function private.city_stats(cc text, p_city text, p_area int, p_kind text, p_tenure text, p_size_from bigint, p_days int) returns jsonb
language sql stable security definer set search_path = '' as $$
  select private.market_stats(array_agg(d.mille::numeric), array_agg(d.buyer), array_agg(d.seller), array_agg(d.at), p_days,
      private.pm_num('average.floor') * 1000, private.pm_num('average.ceiling') * 1000)
    from private.city_deals d left join public.city_places p on p.id = d.place_id
   where d.country_code = cc and d.kind = p_kind and d.tenure = p_tenure
     and (p_city is null or (d.city_id = p_city and d.area = p_area))
     and (p_size_from is null or (p.land_m2 >= p_size_from and p.land_m2 < p_size_from + 100));
$$;

create function private.demand_mille(takers int, sellers int) returns int language sql stable security definer set search_path = '' as $$
  select round(1000 * least(private.pm_num('demand.high'), greatest(private.pm_num('demand.low'),
    1 + private.pm_num('demand.step') * (greatest(0, takers - private.pm_num('demand.free')) - greatest(0, sellers - private.pm_num('demand.free'))))))::int;
$$;

create function private.city_demand_mille(cc text, p_city text, p_area int) returns int language sql stable security definer set search_path = '' as $$
  select private.demand_mille(
    (select count(distinct private.market_party(d.buyer))::int from private.city_deals d
      where d.country_code = cc and d.city_id = p_city and d.area = p_area and d.seller is null and d.buyer is not null and not private.is_computer(d.buyer)
        and d.at > now() - make_interval(days => private.pm_num('demand.days')::int)),
    (select count(distinct private.market_party(h.owner_id))::int from public.city_holds h join public.city_places p on p.id = h.place_id
      where p.country_code = cc and p.city_id = p_city and p.area = p_area and h.ask_price is not null and not private.is_computer(h.owner_id)));
$$;

create function public.place_market(p_place text, p_tenure text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; town text; days int; size_from bigint; got jsonb; scope text := 'area'; base bigint; asking numeric; demand int;
begin
  if p_tenure is null or p_tenure not in ('own', 'lease') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.city_places where id = p_place) then perform private.city_lock_place(p_place); end if;
  select * into p from public.city_places where id = p_place;
  perform private.city_require_open(p.country_code, p.city_id);
  select name into town from public.city_cities where country_code = p.country_code and city_id = p.city_id;
  days := private.pm_num(case when p_tenure = 'lease' then 'average.days_lease' when p.floor_m2 = 0 then 'average.days_land' else 'average.days' end)::int;
  if p.floor_m2 = 0 then size_from := p.land_m2 / 100 * 100; end if;
  got := private.city_stats(p.country_code, p.city_id, p.area, p.kind, p_tenure, size_from, days);
  if got ->> 'price' is null then
    scope := 'country';
    got := private.city_stats(p.country_code, null, null, p.kind, p_tenure, size_from, days);
    if got ->> 'price' is null and size_from is not null then
      size_from := null;
      got := private.city_stats(p.country_code, null, null, p.kind, p_tenure, null, days);
    end if;
  end if;
  if got ->> 'price' is null then scope := 'none'; end if;
  base := case when p_tenure = 'lease' then p.base_rent else p.base_price end;
  demand := private.city_demand_mille(p.country_code, p.city_id, p.area);
  if p_tenure = 'own' then
    select percentile_cont(0.5) within group (order by x.m) into asking from (
      select distinct on (private.market_party(h.owner_id)) least(private.pm_num('average.ceiling') * 1000, greatest(private.pm_num('average.floor') * 1000, h.ask_price::numeric * 1000 / nullif(q.base_price, 0))) as m
        from public.city_holds h join public.city_places q on q.id = h.place_id
       where q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.kind = p.kind and h.ask_price is not null
       order by private.market_party(h.owner_id), h.place_id) x;
  end if;
  return got || jsonb_build_object('base', base, 'mille', demand, 'scope', scope, 'kind', p.kind, 'city', town, 'country', p.country_code,
    'area', private.city_zone_name(p.country_code, p.city_id, p.area), 'sizeFrom', size_from, 'asking', round(asking),
    'sales', coalesce((select jsonb_agg(jsonb_build_object('address', y.address, 'size', y.size, 'price', y.amount,
        'daysAgo', greatest(0, floor(extract(epoch from now() - y.at) / 86400))) order by y.at desc) from (
      select * from (
        select distinct on (private.market_party(d.buyer), private.market_party(d.seller)) q.address, case when q.floor_m2 = 0 then q.land_m2 else q.floor_m2 end as size, d.amount, d.at
          from private.city_deals d join public.city_places q on q.id = d.place_id
         where d.country_code = p.country_code and d.city_id = p.city_id and d.area = p.area and d.tenure = p_tenure and d.kind = p.kind and d.amount > 0
           and d.at > now() - make_interval(days => days) and private.market_fair(d.seller, d.buyer)
         order by private.market_party(d.buyer), private.market_party(d.seller), d.at desc) z order by z.at desc limit 3) y), '[]'::jsonb));
end $$;
revoke all on function public.place_market(text, text) from public, anon;
grant execute on function public.place_market(text, text) to authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.city_buy(uuid, text, bigint)'::regprocedure);
  a := 'price := p.base_price * private.city_multiplier(held + 1, open_places) / 1000;';
  if position(a in def) = 0 then raise exception 'city_buy changed: price'; end if;
  execute replace(def, a, 'price := p.base_price * private.city_multiplier(held + 1, open_places) / 1000 * private.city_demand_mille(p.country_code, p.city_id, p.area) / 1000;');

  def := pg_get_functiondef('private.city_take_lease(uuid, public.city_places, text)'::regprocedure);
  a := 'rent := p.base_rent * private.city_multiplier(held + 1, open_places) / 1000;';
  if position(a in def) = 0 then raise exception 'city_take_lease changed'; end if;
  execute replace(def, a, 'rent := p.base_rent * private.city_multiplier(held + 1, open_places) / 1000 * private.city_demand_mille(p.country_code, p.city_id, p.area) / 1000;');

  def := pg_get_functiondef('public.city_browse(text, text, int)'::regprocedure);
  a := '''priceMultiplier'', private.city_multiplier(held + 1, open_places),';
  if position(a in def) = 0 then raise exception 'city_browse changed'; end if;
  execute replace(def, a, '''demandMille'', private.city_demand_mille(p_country, p_city, a), ' || a);
end $$;

do $$
declare f text;
begin
  foreach f in array array['market_party(uuid)', 'market_fair(uuid, uuid)', 'city_deal_note()', 'market_stats(numeric[], uuid[], uuid[], timestamptz[], int, numeric, numeric)',
    'city_stats(text, text, int, text, text, bigint, int)', 'demand_mille(int, int)', 'city_demand_mille(text, text, int)'] loop
    execute format('revoke all on function private.%s from public, anon, authenticated', f);
  end loop;
end $$;
