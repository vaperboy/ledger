insert into public.player_market_rules (key, value, minimum, maximum) values
  ('average.days', 90, 7, 365),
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
  mille int not null check (mille > 0)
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
  insert into private.city_deals (country_code, city_id, area, kind, tenure, buyer, seller, mille)
    values (p.country_code, p.city_id, p.area, p.kind, new.tenure, new.owner_id, before, greatest(1, least(100000, round(v)))::int);
  return new;
end $$;
create trigger city_deal_note after insert or update of owner_id on public.city_holds for each row execute function private.city_deal_note();

create function private.city_median(cc text, p_city text, p_area int, p_kind text, p_tenure text, out mille int, out pairs int)
language sql stable security definer set search_path = '' as $$
  with each_pair as (
    select percentile_cont(0.5) within group (order by d.mille) as m
      from private.city_deals d
     where d.country_code = cc and d.city_id = p_city and d.area = p_area and d.kind = p_kind and d.tenure = p_tenure
       and d.at > now() - make_interval(days => private.pm_num('average.days')::int)
       and private.market_fair(d.seller, d.buyer)
     group by private.market_party(d.buyer), private.market_party(d.seller)
  )
  select case when count(*) >= private.pm_num('reference.min_pairs') then
           least(private.pm_num('average.ceiling') * 1000, greatest(private.pm_num('average.floor') * 1000, percentile_cont(0.5) within group (order by m)))::int end,
         count(*)::int
    from each_pair;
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

create function public.place_averages(p_country text, p_city text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.city_cities where country_code = p_country and city_id = p_city) then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('area', k.area, 'kind', k.kind,
      'sale', s.mille, 'deals', s.pairs, 'rent', r.mille, 'lets', r.pairs, 'asking', a.mille, 'forSale', a.n,
      'demand', private.city_demand_mille(p_country, p_city, k.area)) order by k.area, k.kind)
    from (select distinct p.area, p.kind from public.city_places p where p.country_code = p_country and p.city_id = p_city) k
    cross join lateral private.city_median(p_country, p_city, k.area, k.kind, 'own') s
    cross join lateral private.city_median(p_country, p_city, k.area, k.kind, 'lease') r
    cross join lateral (select count(*)::int as n,
        least(private.pm_num('average.ceiling') * 1000, greatest(private.pm_num('average.floor') * 1000,
          percentile_cont(0.5) within group (order by h.ask_price::numeric * 1000 / nullif(p.base_price, 0))))::int as mille
      from (select distinct on (private.market_party(x.owner_id)) x.* from public.city_holds x join public.city_places q on q.id = x.place_id
             where q.country_code = p_country and q.city_id = p_city and q.area = k.area and q.kind = k.kind and x.ask_price is not null
             order by private.market_party(x.owner_id), x.place_id) h
      join public.city_places p on p.id = h.place_id) a
   ), '[]'::jsonb);
end $$;
revoke all on function public.place_averages(text, text) from public, anon;
grant execute on function public.place_averages(text, text) to authenticated;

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
  foreach f in array array['market_party(uuid)', 'market_fair(uuid, uuid)', 'city_deal_note()', 'city_median(text, text, int, text, text)', 'demand_mille(int, int)', 'city_demand_mille(text, text, int)'] loop
    execute format('revoke all on function private.%s from public, anon, authenticated', f);
  end loop;
end $$;
