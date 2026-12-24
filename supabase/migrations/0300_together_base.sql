insert into public.city_rules (key, value) values
  ('changesDays', 7), ('changesKeepDays', 30), ('changesLimit', 12),
  ('centreMinM2', 1200), ('centreUnitM2', 80), ('centreMinUnits', 3), ('centreMaxUnits', 12), ('centreAnchorPercent', 40),
  ('ventureFeePercent', 12), ('ventureSellDays', 14), ('ventureOfferDays', 7),
  ('restoreFootfallPercent', 10),
  ('buildCrewWeek', 18000), ('buildFreeFloors', 4), ('buildHeightPermille', 30),
  ('usePermit', 40000), ('useWorkPercent', 35), ('useChangeDays', 21),
  ('popupMaxWeeks', 4), ('popupsPerPlayer', 2), ('popupM2', 30),
  ('partyDays', 3), ('stickerDays', 28)
on conflict (key) do nothing;

create table private.together_events (
  id bigint generated always as identity primary key,
  country_code text not null,
  city_id text not null,
  area smallint not null,
  block int not null,
  place_id text not null,
  kind text not null,
  actor uuid,
  at timestamptz not null default clock_timestamp()
);
create index together_events_near on private.together_events (country_code, city_id, area, at desc);
create table private.together_seen (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  country_code text not null,
  city_id text not null,
  at timestamptz not null,
  primary key (owner_id, country_code, city_id)
);
alter table private.together_events enable row level security;
alter table private.together_seen enable row level security;
revoke all on private.together_events, private.together_seen from public, anon, authenticated;

create function private.together_event(p_place text, p_kind text, p_actor uuid) returns void language sql security definer set search_path = '' as $$
  insert into private.together_events (country_code, city_id, area, block, place_id, kind, actor)
    select p.country_code, p.city_id, p.area, p.block, p.id, p_kind, p_actor from public.city_places p where p.id = p_place;
$$;

create function private.together_hold_event() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    perform private.together_event(old.place_id, 'freed', old.owner_id);
    return old;
  end if;
  if tg_op = 'INSERT' then
    perform private.together_event(new.place_id, case when new.company_key is null then 'taken' else 'opened' end, new.owner_id);
  elsif new.owner_id is distinct from old.owner_id then
    perform private.together_event(new.place_id, 'sold', new.owner_id);
  elsif new.company_key is distinct from old.company_key then
    perform private.together_event(new.place_id, case when new.company_key is null then 'closed' else 'opened' end, new.owner_id);
  elsif new.ask_price is not null and old.ask_price is null then
    perform private.together_event(new.place_id, 'forSale', new.owner_id);
  elsif new.built_kind is distinct from old.built_kind then
    perform private.together_event(new.place_id, 'building', new.owner_id);
  end if;
  return new;
end $$;
create trigger together_hold_event after insert or update or delete on public.city_holds for each row execute function private.together_hold_event();

create function public.city_changes(p_country text, p_city text, p_mark boolean default true) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); seen_since timestamptz; out jsonb;
begin
  select at into seen_since from private.together_seen where owner_id = uid and country_code = p_country and city_id = p_city;
  seen_since := greatest(coalesce(seen_since, now() - make_interval(days => private.city_num('changesDays')::int)), now() - make_interval(days => private.city_num('changesKeepDays')::int));
  select coalesce(jsonb_agg(x.row order by x.distance, x.at desc), '[]'::jsonb) into out from (
    select y.distance, y.at, jsonb_build_object('placeID', y.place_id, 'kind', y.kind, 'address', p.address, 'distance', y.distance, 'at', extract(epoch from y.at),
        'company', c.name, 'trade', private.city_trade_id(c.trade), 'owner', case when y.actor is not null then private.display_name(y.actor) end) as row
      from (select distinct on (e.place_id, e.kind) e.place_id, e.kind, e.at, e.actor,
              case when exists (select 1 from public.city_holds h join public.city_places q on q.id = h.place_id
                     where h.owner_id = uid and q.country_code = e.country_code and q.city_id = e.city_id and q.area = e.area and q.block = e.block) then 0 else 1 end as distance
              from private.together_events e
             where e.country_code = p_country and e.city_id = p_city and e.at > seen_since and e.actor is distinct from uid
               and (e.actor is null or not private.is_blocked_between(uid, e.actor))
               and e.area in (select q.area from public.city_holds h join public.city_places q on q.id = h.place_id where h.owner_id = uid and q.country_code = p_country and q.city_id = p_city)
             order by e.place_id, e.kind, e.at desc) y
      join public.city_places p on p.id = y.place_id
      left join public.city_holds h on h.place_id = y.place_id
      left join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key and h.owner_id = y.actor
     order by y.distance, y.at desc limit private.city_num('changesLimit')::int) x;
  if coalesce(p_mark, true) then
    insert into private.together_seen (owner_id, country_code, city_id, at) values (uid, p_country, p_city, clock_timestamp())
      on conflict (owner_id, country_code, city_id) do update set at = excluded.at;
  end if;
  return jsonb_build_object('since', extract(epoch from seen_since), 'changes', out);
end $$;

create function private.together_lock(p_place text) returns void language sql security definer set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended('together:' || p_place, 0));
$$;

create function private.together_alive(p_user uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = p_user and deleted_at is null);
$$;

create function private.together_floor(p public.city_places, h public.city_holds) returns bigint language sql stable security definer set search_path = '' as $$
  select case when h.built_ready_at > now() then 0 when p.floor_m2 > 0 then p.floor_m2 when h.built_floors is not null then p.land_m2 * 6 / 10 * h.built_floors else 0 end;
$$;

create function private.together_price(p public.city_places, p_m2 bigint, p_use text) returns bigint language sql stable security definer set search_path = '' as $$
  select (p_m2 * r.price * a.price_percent * c.rent_mille / 100000)::bigint
    from public.city_rates r, public.city_area_kinds a, public.city_cities c
   where r.use = p_use and a.area = p.area and c.country_code = p.country_code and c.city_id = p.city_id;
$$;

create function private.together_rent(p public.city_places, p_m2 bigint, p_use text) returns bigint language sql stable security definer set search_path = '' as $$
  select greatest(10, (p_m2 * r.rent * a.price_percent * c.rent_mille / 1200000)::bigint / 10 * 10)
    from public.city_rates r, public.city_area_kinds a, public.city_cities c
   where r.use = p_use and a.area = p.area and c.country_code = p.country_code and c.city_id = p.city_id;
$$;

revoke all on function private.together_event(text, text, uuid), private.together_hold_event(), private.together_lock(text), private.together_alive(uuid),
  private.together_floor(public.city_places, public.city_holds), private.together_price(public.city_places, bigint, text), private.together_rent(public.city_places, bigint, text)
  from public, anon, authenticated;
revoke execute on function public.city_changes(text, text, boolean) from public, anon, authenticated;
grant execute on function public.city_changes(text, text, boolean) to authenticated;

create table private.build_specs (
  kind text primary key,
  fixed_weeks numeric not null,
  weeks_per_floor numeric not null,
  crew int not null check (crew > 0),
  permit_fee bigint not null check (permit_fee >= 0),
  materials jsonb not null
);
alter table private.build_specs enable row level security;
revoke all on private.build_specs from public, anon, authenticated;
insert into private.build_specs (kind, fixed_weeks, weeks_per_floor, crew, permit_fee, materials) values
  ('house', 10, 7, 4, 40000, '{"cement":25,"steel":2,"glass":6,"timber":18,"bricks":250,"wiring":8,"pipes":6}'),
  ('apartments', 20, 5, 10, 160000, '{"cement":90,"steel":25,"glass":30,"timber":12,"bricks":400,"wiring":30,"pipes":28}'),
  ('mansion', 16, 12, 8, 120000, '{"cement":78,"steel":10,"glass":39,"timber":52,"bricks":390,"wiring":26,"pipes":23}'),
  ('hotel', 30, 7, 14, 300000, '{"cement":100,"steel":35,"glass":45,"timber":15,"bricks":300,"wiring":45,"pipes":40}'),
  ('casino', 60, 22, 18, 5000000, '{"cement":120,"steel":50,"glass":70,"timber":20,"bricks":200,"wiring":90,"pipes":40}'),
  ('restaurant', 12, 10, 6, 60000, '{"cement":30,"steel":4,"glass":14,"timber":14,"bricks":160,"wiring":16,"pipes":20}'),
  ('factory', 40, 18, 12, 200000, '{"cement":140,"steel":90,"glass":10,"timber":6,"bricks":80,"wiring":40,"pipes":50}'),
  ('warehouse', 20, 15, 8, 120000, '{"cement":110,"steel":70,"glass":4,"timber":8,"bricks":30,"wiring":12,"pipes":6}'),
  ('farm', 10, 8, 5, 50000, '{"cement":40,"steel":12,"glass":2,"timber":40,"bricks":60,"wiring":8,"pipes":14}'),
  ('shop', 10, 8, 5, 60000, '{"cement":30,"steel":5,"glass":25,"timber":8,"bricks":140,"wiring":14,"pipes":8}'),
  ('office', 20, 7, 10, 240000, '{"cement":80,"steel":40,"glass":60,"timber":8,"bricks":120,"wiring":50,"pipes":22}'),
  ('parking', 14, 8, 6, 80000, '{"cement":110,"steel":30,"glass":1,"timber":2,"bricks":10,"wiring":10,"pipes":4}'),
  ('dataCentre', 28, 16, 12, 400000, '{"cement":90,"steel":60,"glass":8,"timber":4,"bricks":40,"wiring":160,"pipes":70}');

create function private.construction_cost(cc text, p_kind text, p_floors int) returns bigint language sql stable security definer set search_path = '' as $$
  with priced as (
    select g.key as good, g.value::numeric as per_floor, coalesce(private.goods_price(cc, g.key), b.price) as price
      from private.build_specs s, jsonb_each_text(s.materials) g
      join public.player_market_base_prices b on b.country_code = cc and b.subject = 'good:' || g.key
     where s.kind = p_kind)
  select round((select sum(ceil(per_floor * p_floors) * price) from priced)
      + s.crew * greatest(2, ceil(s.fixed_weeks + s.weeks_per_floor * p_floors)) * private.city_num('buildCrewWeek')
      + round((select sum(per_floor * price) from priced) * private.city_num('buildHeightPermille') / 1000.0
          * (select coalesce(sum(greatest(0, n - private.city_num('buildFreeFloors'))), 0) from generate_series(1, p_floors) n))
      + s.permit_fee)::bigint
    from private.build_specs s where s.kind = p_kind and p_floors > 0;
$$;
revoke all on function private.construction_cost(text, text, int) from public, anon, authenticated;
