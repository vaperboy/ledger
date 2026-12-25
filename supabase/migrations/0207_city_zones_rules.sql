alter table public.city_areas add column grow_at timestamptz;
alter table public.city_holds add column built_kind text, add column built_floors int check (built_floors > 0);
alter table public.city_holds add column built_ready_at timestamptz;
insert into public.city_rules (key, value) values ('buildMinutesPerFloor', 5) on conflict (key) do update set value = excluded.value;
create table public.city_next (
  country_code text primary key references public.player_market_countries (code),
  city_id text not null,
  opens_at timestamptz not null,
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create index city_next_city on public.city_next (country_code, city_id);
alter table public.city_next enable row level security;
revoke all on public.city_next from anon, authenticated;
grant select on public.city_next to authenticated;
create policy city_next_read on public.city_next for select to authenticated using (true);

create function private.city_zone_name(cc text, p_city text, p_area int) returns text language sql stable security definer set search_path = '' as $$
  select case when exists (select 1 from public.city_inland where country_code = cc and city_id = p_city) then inland_name else name end from public.city_zones where area = p_area;
$$;

create function private.city_side(land bigint) returns int language sql immutable set search_path = '' as $$
  select coalesce((select min(s) from generate_series(1, 9) s where s * s * 144 * 120 >= land * 100), 10);
$$;

create function private.city_extra(cc text, p_city text) returns public.city_extra_rules language sql stable security definer set search_path = '' as $$
  select * from public.city_extra_rules where idx = private.city_hash(cc || ':' || p_city) % greatest(1, (select count(*) from public.city_extra_rules));
$$;

create function private.city_check(cc text, p_city text, p_area int, p_category text, p_m2 bigint, p_side int) returns text language plpgsql stable security definer set search_path = '' as $$
declare z public.city_zones; here text; what text; most int; extra public.city_extra_rules;
begin
  select * into z from public.city_zones where area = p_area;
  here := private.city_zone_name(cc, p_city, p_area);
  select label into what from public.city_categories where category = p_category;
  what := coalesce(what, p_category);
  if z.max_side > 0 and p_side > z.max_side then return here || ': no plot wider than ' || z.max_side || ' squares.'; end if;
  select max_m2 into most from public.city_zone_rules where area = p_area and category = p_category;
  if not found then return what || ': not allowed in ' || here || '.'; end if;
  if p_category = 'house' and z.flats_from > 1 then return what || ': not allowed in ' || here || ', only flats from floor ' || z.flats_from || ' above a business.'; end if;
  extra := private.city_extra(cc, p_city);
  if extra.area = p_area and p_category = any (extra.categories) then return what || ': not allowed in ' || here || ' of this town, ' || extra.rule || '.'; end if;
  if most > 0 and p_m2 > most then return what || ': at most ' || most || ' m2 in ' || here || '.'; end if;
  return null;
end $$;

create function private.city_refusal(cc text, p_city text, p_area int, p_category text, p_m2 bigint, p_side int) returns text language plpgsql stable security definer set search_path = '' as $$
declare why text; other int;
begin
  why := private.city_check(cc, p_city, p_area, p_category, p_m2, p_side);
  if why is null then return null; end if;
  select x.a into other from public.city_zones z, unnest(z.near) with ordinality x (a, n)
   where z.area = p_area and private.city_check(cc, p_city, x.a, p_category, p_m2, p_side) is null order by x.n limit 1;
  return case when other is null then why else why || ' Try ' || private.city_zone_name(cc, p_city, other) || '.' end;
end $$;

create function private.city_home_near(p public.city_places, p_reach int) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare seed bigint; lots int := private.city_num('lotsPerBlock')::int; found record;
begin
  seed := private.city_hash(p.country_code || ':' || p.city_id || ':' || private.city_num('layoutVersion')::int::text);
  for found in select c.area::int as area, min(c.block) as block from public.city_cells c join public.city_area_kinds a on a.area = c.area
      cross join generate_series(0, lots - 1) l (lot)
      cross join lateral (select private.city_mix_size(c.area::int) as size) s
      join public.city_mix m on m.area = c.area and m.idx = (((c.block * lots + l.lot) * a.step + private.city_stir(seed, 100 + c.area) % (s.size / lots) * lots) % s.size)::int
     where c.x between (p.x - p_reach) / 2 - 1 and (p.x + p_reach) / 2 + 1 and c.y between (p.y - p_reach) / 2 - 1 and (p.y + p_reach) / 2 + 1
       and abs(c.x * 2 + l.lot % 2 - p.x) <= p_reach and abs(c.y * 2 + l.lot / 2 - p.y) <= p_reach
       and (c.x * 2 + l.lot % 2, c.y * 2 + l.lot / 2) <> (p.x, p.y) and m.kind = 'house'
     group by c.area loop
    if found.block < private.city_border(p.country_code, p.city_id, found.area) then return true; end if;
  end loop;
  return false;
end $$;

create function private.city_nightlife(p public.city_places) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare open_blocks int; span int;
begin
  if p.area <> 0 then return false; end if;
  open_blocks := private.city_initial(p.country_code, p.city_id, 0);
  span := least(open_blocks, 5);
  return p.block >= private.city_hash('night:' || p.country_code || ':' || p.city_id) % (open_blocks - span + 1)
     and p.block < private.city_hash('night:' || p.country_code || ':' || p.city_id) % (open_blocks - span + 1) + span;
end $$;

create function private.city_noise(p public.city_places, p_category text) returns text language plpgsql stable security definer set search_path = '' as $$
declare what text; reach int := case p_category when 'factory' then 6 when 'nightclub' then 2 when 'workshop' then 2 end;
begin
  select c.label into what from public.city_categories c where c.category = p_category and c.noisy;
  if what is null or reach is null or (p_category = 'nightclub' and private.city_nightlife(p)) or (p_category = 'factory' and p.area = 3) or not private.city_home_near(p, reach) then return null; end if;
  return what || ': needs distance to homes, and a home is ' || case when reach > 2 then 'closer than ' || reach || ' plots' else 'next door' end || '.';
end $$;

create function private.city_local_rule(cc text, p_city text) returns text language sql stable security definer set search_path = '' as $$
  select case (private.city_hash('local:' || cc || ':' || p_city) % 3)
    when 0 then case when exists (select 1 from public.city_styles s where s.country_code = cc and s.style_id = any (array['wooden', 'falured', 'fiwood', 'timber', 'chalet', 'halftimber', 'colombage', 'tudor', 'hanok', 'machiya'])) then 'woodenOldTown' else 'calmOldTown' end
    when 1 then 'calmOldTown' else 'quietAfter23' end;
$$;

create function private.city_closing_hour(p public.city_places, p_category text) returns int language sql stable security definer set search_path = '' as $$
  select case when p_category = any (array['food', 'nightclub', 'casino']) and private.city_local_rule(p.country_code, p.city_id) = 'quietAfter23' and not private.city_nightlife(p) and private.city_home_near(p, 2) then 23 end;
$$;

create function private.city_place_refusal(p public.city_places, p_category text) returns text language sql stable security definer set search_path = '' as $$
  select case when p_category is null then null else coalesce(
    private.city_refusal(p.country_code, p.city_id, p.area, p_category, coalesce(nullif(p.floor_m2, 0), p.land_m2), private.city_side(p.land_m2)),
    private.city_noise(p, p_category)) end;
$$;

create function private.city_max_floors(cc text, p_city text, p_area int) returns int language plpgsql stable security definer set search_path = '' as $$
declare most int; extra public.city_extra_rules;
begin
  select max_floors into most from public.city_zones where area = p_area;
  extra := private.city_extra(cc, p_city);
  if extra.area = p_area and extra.max_floors > 0 then most := case when most > 0 then least(most, extra.max_floors) else extra.max_floors end; end if;
  return nullif(most, 0);
end $$;

create function private.city_border(cc text, p_city text, p_area int) returns int language sql stable security definer set search_path = '' as $$
  select least((select count(*)::int from public.city_cells where area = p_area),
      x.n + greatest(2 * private.city_mix_size(p_area) / private.city_num('lotsPerBlock')::int, (x.n * private.city_num('borderPercent')::int + 99) / 100))
    from (select private.city_initial(cc, p_city, p_area) as n) x;
$$;

create function private.city_state_places(cc text, p_city text, p_area int default null) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.city_places p join public.city_areas a on a.country_code = p.country_code and a.city_id = p.city_id and a.area = p.area
   where p.country_code = cc and p.city_id = p_city and (p_area is null or p.area = p_area) and p.block < a.blocks and p.role in ('home', 'public')
     and not exists (select 1 from public.city_holds h where h.place_id = p.id);
$$;

create function private.city_announce(cc text, p_title text, p_body text) returns void language sql security definer set search_path = '' as $$
  select private.city_note(p.id, 0, 'city_news', p_title, p_body, cc, jsonb_build_object('tone', 'n'))
    from public.profiles p where p.country_code = cc and p.deleted_at is null and not private.is_computer(p.id);
$$;

create function private.city_starter_ok(uid uuid, p public.city_places) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p.starter and exists (select 1 from public.city_holds h join public.city_places q on q.id = h.place_id
                            where h.owner_id = uid and q.starter and q.id <> p.id and h.source <> 'saved') then
    raise exception 'starter_used' using errcode = 'P0001', detail = 'You already hold a starter place. Give it up first.';
  end if;
end $$;

create function private.city_fits(t public.city_trades, p public.city_places) returns boolean language sql immutable set search_path = '' as $$
  select coalesce(nullif(p.floor_m2, 0), p.land_m2)::double precision >= t.m2::double precision * t.min_size::double precision * 0.8
     and coalesce(nullif(p.floor_m2, 0), p.land_m2)::double precision <= t.m2::double precision * t.max_size::double precision * 1.35;
$$;

create or replace function private.city_make(cc text, p_city text, p_area int, p_from int, p_to int) returns void language plpgsql security definer set search_path = '' as $$
declare
  cap int; c public.city_cities; a public.city_area_kinds; e public.city_mix; cell public.city_cells; seed bigint; base bigint; n bigint; mix_size int; offs bigint;
  lots int := private.city_num('lotsPerBlock')::int; percents int[]; streets text[]; name_count int; blk int; lt int; size bigint; fl int; fm bigint; lm bigint;
  looks text[]; foot bigint; price bigint; rent bigint; rate public.city_rates; land_rate public.city_rates; street text; door int; is_starter boolean; widest int; zone_floors int;
begin
  select * into c from public.city_cities where country_code = cc and city_id = p_city;
  if not found then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  select * into a from public.city_area_kinds where area = p_area;
  if not found then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  select numbers into percents from public.city_lists where key = 'percentTiers';
  select array_agg(template order by idx) into streets from public.city_streets where country_code = cc;
  if streets is null then streets := array['Main Street {n}']; end if;
  select floors into cap from public.city_floor_caps where country_code = cc and area = p_area;
  cap := coalesce(cap, 1000);
  select array_agg(style_id order by style_id collate "C") into looks from public.city_styles where country_code = cc and (p_area <> 1 or not modern);
  if looks is null then select array_agg(style_id order by style_id collate "C") into looks from public.city_styles where country_code = cc; end if;
  select max_side into widest from public.city_zones where area = p_area;
  zone_floors := coalesce(private.city_max_floors(cc, p_city, p_area), 1000);
  name_count := cardinality(streets);
  mix_size := private.city_mix_size(p_area);
  seed := private.city_hash(cc || ':' || p_city || ':' || private.city_num('layoutVersion')::int::text);
  offs := private.city_stir(seed, 100 + p_area) % (mix_size / lots) * lots;
  select * into land_rate from public.city_rates where use = 'land';
  for blk in p_from .. p_to - 1 loop
    select * into cell from public.city_cells where area = p_area and block = blk;
    exit when not found;
    for lt in 0 .. lots - 1 loop
      n := blk * lots + lt;
      select * into e from public.city_mix where area = p_area and idx = ((n * a.step + offs) % mix_size)::int;
      base := private.city_stir(private.city_stir(private.city_stir(seed, p_area), blk), lt);
      size := greatest(10, e.m2::bigint * percents[1 + (private.city_stir(base, 1) % cardinality(percents))::int] / 100 * (80 + private.city_stir(base, 6) % 41) / 100);
      fm := 0; fl := 0; lm := size;
      if not e.land then
        fl := case when e.kind in ('warehouse', 'farm') then 1 else least(cap, zone_floors, coalesce((select floors_max from public.city_styles s where s.country_code = cc and s.style_id = looks[1 + (private.city_stir(base, 5) % cardinality(looks))::int]), 1000), (select l.numbers[1 + (private.city_stir(base, 2) % cardinality(l.numbers))::int] from public.city_lists l where l.key = 'floors.' || cc || '.' || p_area)) end;
        fm := size;
        lm := case when e.kind = 'farm' then size * 6 else greatest(80, size * 13 / (10 * fl)) end;
      end if;
      lm := greatest(lm, e.min_land_m2);
      if widest > 0 then lm := least(lm, widest * widest * 144 * 120 / 100); end if;
      foot := a.footfall::bigint * (400 + 23 * floor(sqrt(c.population::double precision))::bigint) / 1000 * (70 + private.city_stir(base, 3) % 61) / 100;
      if e.land then
        select * into rate from public.city_rates where use = case when e.kind = 'forest' then 'slope' else 'land' end;
        price := lm::bigint * rate.price * a.price_percent * greatest(c.rent_mille, 300) * (case when e.kind = 'forest' then 1000 else a.land_mille end) / 100000000;
        rent := price * land_rate.rent / 1000 / 12;
      else
        select * into rate from public.city_rates where use = e.use;
        price := fm * rate.price * a.price_percent * c.rent_mille / 100000;
        rent := fm * rate.rent * a.price_percent * c.rent_mille / 1200000;
      end if;
      price := greatest(1000, price * (85 + private.city_stir(base, 7) % 31) / 100 / 1000 * 1000);
      rent := greatest(10, rent * (85 + private.city_stir(base, 7) % 31) / 100 / 10 * 10);
      street := streets[1 + (blk + p_area * name_count / 6) % name_count];
      door := blk / name_count * 24 + p_area * 4 + lt + 1;
      is_starter := e.role = 'ready' and fm > 0 and fm <= 150 and p_area in (1, 2, 4) and private.city_stir(base, 4) % 100 < 30;
      insert into public.city_places (id, country_code, city_id, area, block, lot, x, y, address, land_m2, floor_m2, floors, kind, uses, footfall, base_price, base_rent, starter, style, role, civic)
      values (cc || '.' || p_city || '.' || private.city_num('layoutVersion')::int::text || '.' || p_area || '.' || blk || '.' || lt, cc, p_city, p_area, blk, lt,
              cell.x * 2 + lt % 2, cell.y * 2 + lt / 2, replace(street, '{n}', door::text), lm, fm, fl, e.kind, e.uses, foot, price, rent, is_starter, coalesce(looks[1 + (private.city_stir(base, 5) % cardinality(looks))::int], 'plain'), e.role, e.civic)
      on conflict (id) do nothing;
    end loop;
  end loop;
end $$;

create or replace function private.city_occupancy(cc text, p_city text) returns int language sql stable security definer set search_path = '' as $$
  select (100 * ((select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id where p.country_code = cc and p.city_id = p_city)
      + private.city_state_places(cc, p_city))
    / greatest(1, (select sum(coalesce(a.blocks, private.city_initial(cc, p_city, k.area)) * private.city_num('lotsPerBlock')::int)
         from public.city_cities c cross join public.city_area_kinds k
         left join public.city_areas a on a.country_code = c.country_code and a.city_id = c.city_id and a.area = k.area
        where c.country_code = cc and c.city_id = p_city)))::int;
$$;

create function private.city_at_border(cc text, p_city text) returns boolean language sql stable security definer set search_path = '' as $$
  select (select count(*) from public.city_area_kinds) = (select count(*) from public.city_areas a join public.city_cities c on c.country_code = a.country_code and c.city_id = a.city_id
    where a.country_code = cc and a.city_id = p_city and a.blocks >= private.city_border(cc, p_city, a.area));
$$;

create or replace function private.city_open_next(cc text) returns text language plpgsql security definer set search_path = '' as $$
declare next_city text; newest text; waiting public.city_next; town text;
begin
  perform pg_advisory_xact_lock(hashtextextended('city-open:' || cc, 0));
  select * into waiting from public.city_next where country_code = cc;
  if found then
    if waiting.opens_at > now() then return null; end if;
    insert into public.city_opened (country_code, city_id) values (cc, waiting.city_id) on conflict do nothing;
    delete from public.city_next where country_code = cc;
    perform private.city_fill_one(cc, waiting.city_id);
    return waiting.city_id;
  end if;
  select o.city_id into newest from public.city_opened o join public.city_cities c on c.country_code = o.country_code and c.city_id = o.city_id
   where o.country_code = cc order by o.opened_at desc, c.population, o.city_id desc limit 1;
  if newest is null or not private.city_at_border(cc, newest) or private.city_occupancy(cc, newest) < private.city_num('cityBusyPercent') then return null; end if;
  select c.city_id into next_city from public.city_cities c
   where c.country_code = cc and not exists (select 1 from public.city_opened o where o.country_code = cc and o.city_id = c.city_id)
   order by c.population desc, c.city_id limit 1;
  if next_city is null then return null; end if;
  insert into public.city_next (country_code, city_id, opens_at) values (cc, next_city, now() + private.game_days(private.city_num('townNoticeDays')::int));
  select name into town from public.city_cities where country_code = cc and city_id = next_city;
  perform private.city_announce(cc, 'A new town is opening', town || ' opens in ' || private.city_num('townNoticeDays')::int || ' game days.');
  return null;
end $$;

create or replace function private.city_grow(cc text, p_city text, p_area int) returns int language plpgsql security definer set search_path = '' as $$
declare r public.city_areas; c public.city_cities; taken bigint; lots int := private.city_num('lotsPerBlock')::int; border int; next_blocks int; town text;
begin
  r := private.city_open(cc, p_city, p_area);
  select * into c from public.city_cities where country_code = cc and city_id = p_city;
  border := private.city_border(cc, p_city, p_area);
  if r.grow_at is not null then
    if r.grow_at > now() then return r.blocks; end if;
    next_blocks := greatest(r.blocks, least(border, r.blocks + private.city_per_cycle(p_area)));
    perform private.city_make(cc, p_city, p_area, r.blocks, next_blocks);
    update public.city_areas set blocks = next_blocks, grow_at = null where country_code = cc and city_id = p_city and area = p_area;
    return next_blocks;
  end if;
  select count(*) into taken from public.city_holds h join public.city_places p on p.id = h.place_id where p.country_code = cc and p.city_id = p_city and p.area = p_area;
  taken := taken + private.city_state_places(cc, p_city, p_area);
  if r.blocks < border and taken * 100 >= private.city_num('growthFullPercent')::int * r.blocks * lots then
    update public.city_areas set grow_at = now() + private.game_days(private.city_num('growthNoticeDays')::int) where country_code = cc and city_id = p_city and area = p_area;
    perform private.city_announce(cc, 'A new street is coming', c.name || ' builds a new street in ' || private.city_zone_name(cc, p_city, p_area) || ' in four weeks.');
  end if;
  return r.blocks;
end $$;

create function private.city_grow_due() returns int language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select country_code, city_id, area from public.city_areas where grow_at <= now() order by 1, 2, 3 loop
    perform private.city_grow(r.country_code, r.city_id, r.area);
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function private.city_fill_one(cc text, p_city text) returns int language plpgsql security definer set search_path = '' as $$
declare a int; open_places int; real_count int; fake_count int; target int; bots uuid[]; spot public.city_places; bot uuid; trade_row public.city_trades; company text; gone record; n int := 0; state_count int;
begin
  select array_agg(user_id order by user_id) into bots from private.computer_players c where exists (select 1 from public.profiles p where p.id = c.user_id and p.deleted_at is null);
  if bots is null then return 0; end if;
  for a in select area from public.city_area_kinds order by area loop
    perform private.city_open(cc, p_city, a);
    open_places := private.city_open_places(cc, p_city, a);
    select count(*) filter (where f.place_id is null), count(f.place_id) into real_count, fake_count
      from public.city_holds h join public.city_places p on p.id = h.place_id left join private.city_fake f on f.place_id = h.place_id
     where p.country_code = cc and p.city_id = p_city and p.area = a;
    state_count := private.city_state_places(cc, p_city, a);
    target := greatest(0, open_places * private.city_num('botFillPercent')::int / 100 - state_count - real_count);
    if fake_count > target then
      for gone in select h.place_id, h.owner_id, f.company_key from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id
                   where p.country_code = cc and p.city_id = p_city and p.area = a order by private.city_hash(h.place_id), h.place_id limit fake_count - target loop
        delete from public.city_holds where place_id = gone.place_id;
        delete from public.companies_public where owner_id = gone.owner_id and company_key = gone.company_key;
      end loop;
    elsif fake_count < target then
      for spot in select p.* from public.city_places p where p.country_code = cc and p.city_id = p_city and p.area = a and p.role = 'firm' and p.block < open_places / private.city_num('lotsPerBlock')::int
                     and exists (select 1 from public.city_trades t where t.use = any (p.uses) and private.city_place_refusal(p, t.category) is null)
                     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by private.city_hash(p.id), p.id collate "C" limit target - fake_count loop
        bot := bots[1 + private.city_hash(spot.id) % cardinality(bots)];
        select t.* into trade_row from public.city_trades t where t.use = any (spot.uses) and private.city_place_refusal(spot, t.category) is null
         order by not private.city_fits(t, spot), (select count(*) from private.city_fake f join public.city_places q on q.id = f.place_id join public.companies_public c on c.company_key = f.company_key
                       join public.city_holds h on h.place_id = f.place_id and h.owner_id = c.owner_id
                      where q.country_code = cc and q.city_id = p_city and c.trade = t.name), private.city_hash(spot.id || t.trade), t.trade collate "C" limit 1;
        company := 'city.' || private.city_hash(spot.id);
        insert into public.companies_public (owner_id, company_key, name, trade, city, country)
          values (bot, company, left(split_part(private.display_name(bot), ' ', 1) || ' ' || trade_row.name, 40), trade_row.name,
            (select name from public.city_cities where country_code = cc and city_id = p_city), cc)
          on conflict (owner_id, company_key) do nothing;
        perform private.city_take_lease(bot, spot, company);
        insert into private.city_fake (place_id, company_key) values (spot.id, company);
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end $$;

create or replace function private.city_company_ok(uid uuid, p_company text, p public.city_places) returns void language plpgsql security definer set search_path = '' as $$
declare trade_id text; wanted text; kept text; why text;
begin
  select c.trade into trade_id from public.companies_public c where c.owner_id = uid and c.company_key = p_company;
  if not found then raise exception 'unknown_company' using errcode = 'P0001'; end if;
  select t.use, t.category into wanted, kept from public.city_trades t where t.trade = private.city_trade_id(trade_id);
  if wanted is not null and not wanted = any (p.uses) then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.city_holds where place_id = p.id and owner_id = uid and company_key = p_company) then
    why := private.city_place_refusal(p, kept);
    if why is not null then raise exception 'zone_refused' using errcode = 'P0001', detail = why; end if;
  end if;
  if (select count(*) from public.city_holds where owner_id = uid and company_key = p_company and place_id <> p.id) >= private.city_num('placesPerCompany') then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
end $$;

create or replace function private.city_take_lease(uid uuid, p public.city_places, p_company_key text) returns public.city_holds language plpgsql security definer set search_path = '' as $$
declare h public.city_holds; open_places int; held int; rent bigint; dep bigint;
begin
  if exists (select 1 from public.city_holds where place_id = p.id) then raise exception 'place_taken' using errcode = 'P0001'; end if;
  if p.role in ('home', 'public') then raise exception 'state_place' using errcode = 'P0001', detail = 'This is a home or a public building of the town.'; end if;
  perform private.city_starter_ok(uid, p);
  if p_company_key is not null then perform private.city_company_ok(uid, p_company_key, p); end if;
  open_places := private.city_open_places(p.country_code, p.city_id, p.area);
  held := private.city_held(uid, p.country_code, p.city_id, p.area);
  rent := p.base_rent * private.city_multiplier(held + 1, open_places) / 1000;
  dep := rent * private.city_num('depositMonths')::bigint;
  if not private.city_can_pay(uid, dep + rent) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, monthly_rent, deposit, billed_until, empty_since)
    values (p.id, uid, 'lease', 'city', p_company_key, rent, dep, now() + private.city_period(), case when p_company_key is null then now() end)
    returning * into h;
  perform private.city_note(uid, -dep, 'city_deposit', 'Deposit paid to the city', 'Deposit for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  perform private.city_note(uid, -rent, 'city_rent', 'Rent paid to the city', 'Rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  return h;
end $$;

create or replace function public.city_buy(p_key uuid, p_place text, p_at_most bigint default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; open_places int; held int; price bigint; levy bigint := 0; fee bigint := 0; done jsonb;
  seller uuid; args jsonb := jsonb_build_object('place', p_place, 'atMost', p_at_most);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'buy', args);
  if done is not null then return done; end if;
  if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
  p := private.city_lock_place(p_place);
  open_places := private.city_open_places(p.country_code, p.city_id, p.area);
  held := private.city_held(uid, p.country_code, p.city_id, p.area);
  select * into h from public.city_holds where place_id = p.id for update;
  if not found then
    if p.role in ('home', 'public') then raise exception 'state_place' using errcode = 'P0001', detail = 'This is a home or a public building of the town.'; end if;
    price := p.base_price * private.city_multiplier(held + 1, open_places) / 1000;
  else
    seller := h.owner_id;
    if seller = uid or h.tenure <> 'own' or h.ask_price is null or private.is_blocked_between(uid, seller) then raise exception 'place_taken' using errcode = 'P0001'; end if;
    if private.linked(uid, seller) then raise exception 'own_listing' using errcode = 'P0001'; end if;
    if not private.pm_in_band(h.ask_price, p.base_price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if private.city_listed(seller, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
    price := h.ask_price;
    levy := p.base_price * private.city_multiplier(held + 1, open_places) / 1000 - p.base_price;
    fee := ceil(private.pm_fee(price))::bigint;
  end if;
  perform private.city_starter_ok(uid, p);
  if p_at_most is not null and price + levy > p_at_most then raise exception 'price_changed' using errcode = 'P0001', detail = (price + levy)::text; end if;
  if not private.city_can_pay(uid, price + levy) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_note(uid, -price, 'city_purchase', 'Place bought', 'Bought ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  if levy > 0 then perform private.city_note(uid, -levy, 'city_levy', 'City fee for holding much of an area', 'Fee for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n')); end if;
  if seller is null then
    insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until, empty_since)
      values (p.id, uid, 'own', 'city', price, now() + private.city_period(), now()) returning * into h;
    perform private.city_taken_more(p.country_code, p.city_id, p.area);
  else
    if h.item_id is not null then
      delete from public.player_holdings where owner_id = seller and kind = h.asset_kind and item_id = h.item_id;
      if found then insert into public.holding_retired (owner_id, kind, item_id) values (seller, h.asset_kind, h.item_id) on conflict do nothing; end if;
    end if;
    update public.city_holds set owner_id = uid, source = 'player', company_key = null, asset_kind = null, item_id = null, paid = price, ask_price = null,
      arrears = 0, missed = 0, billed_until = now() + private.city_period(), empty_since = now(), since = now() where place_id = p.id returning * into h;
    perform private.city_note(seller, price - fee, 'city_sale', 'Place sold', 'Sold ' || p.address || '.', p.id, jsonb_build_object('release', p.id, 'tone', 'good', 'fee', fee));
  end if;
  return private.city_remember(uid, p_key, 'buy', args, private.city_hold_json(h) || jsonb_build_object('charged', price + levy));
end $$;

create or replace function public.city_register(p_companies jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done public.city_registrations; k record; t public.city_trades; p public.city_places; placements jsonb := '[]'::jsonb;
  asked text[]; skipped int := 0; n int := 0; town text; a int; res jsonb;
begin
  perform private.city_user_lock(uid);
  select * into done from public.city_registrations where owner_id = uid;
  if found then return done.result || jsonb_build_object('duplicate', true); end if;
  if p_companies is null or jsonb_typeof(p_companies) <> 'array' or jsonb_array_length(p_companies) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select extract(epoch from created_at) from public.profiles where id = uid) > private.city_num('registerBefore')
     or extract(epoch from now()) > private.city_num('registerUntil') then
    raise exception 'city_register_closed' using errcode = 'P0001';
  end if;
  select coalesce(array_agg(distinct x.key), '{}'::text[]) into asked
    from (select case jsonb_typeof(e) when 'string' then e #>> '{}' when 'object' then e ->> 'company' end as key from jsonb_array_elements(p_companies) e) x
   where x.key is not null;
  skipped := (select count(*) from unnest(asked) x where not exists (select 1 from private.city_known_companies c where c.owner_id = uid and c.company_key = x));
  for k in select c.company_key, c.trade, c.country, coalesce(
        (select y.city_id from public.city_cities y where y.country_code = c.country and (y.city_id = c.city or y.name = c.city) order by (y.city_id = c.city) desc, y.city_id limit 1),
        private.city_start(c.country)) as city_id
      from private.city_known_companies c where c.owner_id = uid and c.company_key = any (asked)
     order by c.country, 4, c.company_key loop
    select * into t from public.city_trades where trade = private.city_trade_id(k.trade);
    if not found or k.city_id is null or n >= private.city_num('registerCap')
       or exists (select 1 from public.city_holds where owner_id = uid and company_key = k.company_key) then
      skipped := skipped + 1;
      continue;
    end if;
    town := k.city_id;
    perform private.city_is_open(k.country, town);
    insert into public.city_opened (country_code, city_id) values (k.country, town) on conflict do nothing;
    for a in select area from public.city_area_kinds order by area loop
      perform private.city_open(k.country, town, a);
    end loop;
    select q.* into p from public.city_places q
     where q.country_code = k.country and q.city_id = town and t.use = any (q.uses) and q.role not in ('home', 'public') and private.city_place_refusal(q, t.category) is null and not exists (select 1 from public.city_holds h where h.place_id = q.id)
     order by (coalesce(nullif(q.floor_m2, 0), q.land_m2) > t.m2 * 135 / 100), abs(coalesce(nullif(q.floor_m2, 0), q.land_m2) - t.m2), q.base_rent, q.area, q.block, q.lot
     limit 1;
    if not found then
      skipped := skipped + 1;
      continue;
    end if;
    insert into public.city_holds (place_id, owner_id, tenure, source, company_key) values (p.id, uid, 'lease', 'saved', k.company_key);
    n := n + 1;
    placements := placements || jsonb_build_object('company', k.company_key, 'place', p.id);
    perform private.city_grow(k.country, town, p.area);
  end loop;
  res := jsonb_build_object('placements', placements, 'skipped', skipped);
  insert into public.city_registrations (owner_id, result) values (uid, res);
  return res || jsonb_build_object('duplicate', false);
end $$;

create or replace function public.city_browse(p_country text, p_city text, p_area int default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a int; areas jsonb := '[]'::jsonb; r public.city_areas; open_places int; held int; taken int; town public.city_cities;
begin
  perform private.city_require_open(p_country, p_city);
  if p_area is not null and p_area not between 0 and 5 then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  perform private.city_expire(p_country, p_city);
  perform private.city_grow_due();
  perform private.city_open_next(p_country);
  select * into town from public.city_cities where country_code = p_country and city_id = p_city;
  for a in select area from public.city_area_kinds where p_area is null or area = p_area order by area loop
    r := private.city_open(p_country, p_city, a, false);
    open_places := private.city_open_places(p_country, p_city, a);
    held := private.city_held(uid, p_country, p_city, a);
    select count(*)::int into taken from public.city_holds h join public.city_places p on p.id = h.place_id where p.country_code = p_country and p.city_id = p_city and p.area = a;
    taken := taken + private.city_state_places(p_country, p_city, a);
    areas := areas || jsonb_build_object('zone', private.city_zone_name(p_country, p_city, a), 'border', private.city_border(p_country, p_city, a), 'growsAt', extract(epoch from r.grow_at), 'area', a, 'openBlocks', r.blocks, 'places', open_places, 'free', open_places - taken, 'mine', held,
      'priceMultiplier', private.city_multiplier(held + 1, open_places), 'landTaxPpm', private.city_tax_ppm(held, open_places),
      'taxPercent', private.city_tax_percent(p_country, p_city, a));
  end loop;
  return jsonb_build_object('country', p_country, 'city', p_city, 'layoutVersion', private.city_num('layoutVersion'), 'areas', areas,
    'holders', (select coalesce(jsonb_agg(jsonb_build_object('placeID', h.place_id, 'name', private.display_name(h.owner_id), 'mine', h.owner_id = uid, 'tenure', h.tenure,
        'companyKey', case when h.owner_id = uid then h.company_key end, 'askPrice', h.ask_price,
        'trade', (select private.city_trade_id(c.trade) from public.companies_public c where c.owner_id = h.owner_id and c.company_key = h.company_key),
        'company', (select c.name from public.companies_public c where c.owner_id = h.owner_id and c.company_key = h.company_key),
        'style', h.style_id) order by h.place_id), '[]'::jsonb)
      from public.city_holds h join public.city_places p on p.id = h.place_id
     where p.country_code = p_country and p.city_id = p_city and (p_area is null or p.area = p_area)
       and (h.owner_id = uid or not private.is_blocked_between(uid, h.owner_id))));
end $$;

create or replace function public.city_list(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_player();
  if not exists (select 1 from public.city_cities where country_code = p_country) then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  perform private.city_is_open(p_country, private.city_start(p_country));
  perform private.city_open_next(p_country);
  return jsonb_build_object('country', p_country, 'next', (select jsonb_build_object('city', city_id, 'opensAt', extract(epoch from opens_at)) from public.city_next where country_code = p_country), 'cities', (select jsonb_agg(jsonb_build_object('city', c.city_id, 'open', o.city_id is not null,
      'occupancy', case when o.city_id is not null then private.city_occupancy(p_country, c.city_id) end) order by c.population desc, c.city_id)
    from public.city_cities c left join public.city_opened o on o.country_code = c.country_code and o.city_id = c.city_id where c.country_code = p_country));
end $$;

create or replace function public.city_place(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; c public.city_cities; a public.city_area_kinds; land bigint; firm public.companies_public; shown boolean;
begin
  if not exists (select 1 from public.city_places where id = p_place) then perform private.city_lock_place(p_place); end if;
  select * into p from public.city_places where id = p_place;
  perform private.city_require_open(p.country_code, p.city_id);
  select * into c from public.city_cities where country_code = p.country_code and city_id = p.city_id;
  select * into a from public.city_area_kinds where area = p.area;
  land := case when p.floor_m2 = 0 then p.base_price
    else least(p.base_price, p.land_m2 * (select price from public.city_rates where use = 'land') * a.price_percent * greatest(c.rent_mille, 300) * a.land_mille / 100000000) end;
  select * into h from public.city_holds where place_id = p.id;
  shown := h.place_id is not null and (h.owner_id = uid or not private.is_blocked_between(uid, h.owner_id));
  if shown then select * into firm from public.companies_public where owner_id = h.owner_id and company_key = h.company_key; end if;
  return jsonb_build_object('placeID', p.id, 'address', p.address, 'landM2', p.land_m2, 'floorM2', p.floor_m2, 'floors', p.floors, 'kind', p.kind,
    'customerCapacity', p.floor_m2 / private.city_num('customerM2')::int, 'zone', private.city_zone_name(p.country_code, p.city_id, p.area), 'role', p.role, 'civic', p.civic, 'landValue', land, 'buildingValue', p.base_price - land, 'style', coalesce(h.style_id, p.style),
    'taken', h.place_id is not null, 'owner', case when shown then private.display_name(h.owner_id) end, 'company', firm.name, 'trade', private.city_trade_id(firm.trade), 'askPrice', h.ask_price);
end $$;

create or replace function private.city_jobs() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_expire();
  perform private.city_bill();
  perform private.city_grow_due();
  perform private.city_fill();
end $$;

create function public.city_build(p_place text, p_kind text, p_floors int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; kept text; why text; most int; cap int; z public.city_zones;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  if h.tenure <> 'own' then raise exception 'not_owned' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  select category into kept from public.city_building_categories where kind = p_kind;
  if kept is null or p_floors is null or p_floors < 1 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  why := coalesce(private.city_refusal(p.country_code, p.city_id, p.area, kept, p.land_m2, private.city_side(p.land_m2)), private.city_noise(p, kept));
  select * into z from public.city_zones where area = p.area;
  if why is null and kept in ('house', 'flats') and p_floors < z.flats_from then
    why := 'Homes start on floor ' || z.flats_from || ' in ' || private.city_zone_name(p.country_code, p.city_id, p.area) || ': build at least ' || z.flats_from || ' floors.';
  end if;
  most := private.city_max_floors(p.country_code, p.city_id, p.area);
  if p.area = 1 then
    select greatest(k.floors_min, coalesce(max(q.floors), 0)) into cap from public.city_area_kinds k
      left join public.city_places q on q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.block = p.block and q.id <> p.id
     where k.area = p.area group by k.floors_min;
    most := least(coalesce(most, cap), cap);
  end if;
  select floors into cap from public.city_floor_caps where country_code = p.country_code and area = p.area;
  if cap is not null then most := least(coalesce(most, cap), cap); end if;
  if why is null and most is not null and p_floors > most then
    why := 'At most ' || most || ' floors in ' || private.city_zone_name(p.country_code, p.city_id, p.area) || '.';
  end if;
  if why is not null then raise exception 'zone_refused' using errcode = 'P0001', detail = why; end if;
  update public.city_holds set built_kind = p_kind, built_floors = p_floors,
      built_ready_at = now() + make_interval(mins => private.city_num('buildMinutesPerFloor')::int * p_floors * private.city_side(p.land_m2))
    where place_id = p_place returning * into h;
  return private.city_hold_json(h) || jsonb_build_object('builtKind', h.built_kind, 'builtFloors', h.built_floors);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('city_build', 30, 600, true, true) on conflict (rpc) do nothing;

revoke all on function private.city_zone_name(text, text, int), private.city_side(bigint), private.city_extra(text, text), private.city_check(text, text, int, text, bigint, int),
  private.city_refusal(text, text, int, text, bigint, int), private.city_noise(public.city_places, text), private.city_place_refusal(public.city_places, text),
  private.city_max_floors(text, text, int), private.city_border(text, text, int), private.city_state_places(text, text, int), private.city_announce(text, text, text),
  private.city_starter_ok(uuid, public.city_places), private.city_fits(public.city_trades, public.city_places), private.city_at_border(text, text), private.city_grow_due()
  from public, anon, authenticated;
revoke execute on function public.city_build(text, text, int) from public, anon, authenticated;
grant execute on function public.city_build(text, text, int) to authenticated;

create or replace function public.city_link(p_place text, p_kind text, p_item_id bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places;
begin
  if p_kind is null or p_kind not in ('plot', 'building') or p_item_id is null or p_item_id not between 0 and 999999999999 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if p_kind = 'building' and h.source = 'city' and p.floors = 0 then
    if h.built_kind is null then raise exception 'not_built' using errcode = 'P0001', detail = 'Start the building through the city first.'; end if;
    if h.built_ready_at > now() then raise exception 'still_building' using errcode = 'P0001', detail = 'The building is not finished yet.'; end if;
  end if;
  if private.city_listed(uid, h.asset_kind, h.item_id) and (h.asset_kind, h.item_id) is distinct from (p_kind, p_item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_holds where owner_id = uid and asset_kind = p_kind and item_id = p_item_id and place_id <> p_place) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  update public.city_holds set asset_kind = p_kind, item_id = p_item_id where place_id = p_place returning * into h;
  return private.city_hold_json(h);
end $$;

create or replace function public.city_style(p_place text, p_style text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places;
begin
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if p_style is not null and not exists (select 1 from public.city_styles where country_code = p.country_code and style_id = p_style) then raise exception 'invalid_style' using errcode = 'P0001'; end if;
  if p_style = 'neon' and not private.city_nightlife(p) then
    raise exception 'style_refused' using errcode = 'P0001', detail = 'Bold styles are only allowed on the nightlife street.';
  end if;
  if p_style is not null and p.area = 1 and private.city_local_rule(p.country_code, p.city_id) = 'woodenOldTown'
     and not p_style = any (array['wooden', 'falured', 'fiwood', 'timber', 'chalet', 'halftimber', 'colombage', 'tudor', 'hanok', 'machiya']) then
    raise exception 'style_refused' using errcode = 'P0001', detail = 'Old town: wooden houses only.';
  end if;
  update public.city_holds set style_id = p_style where place_id = p_place;
  return jsonb_build_object('placeID', p_place, 'style', coalesce(p_style, p.style));
end $$;

revoke execute on function private.city_home_near(public.city_places, int), private.city_local_rule(text, text), private.city_closing_hour(public.city_places, text), private.city_nightlife(public.city_places) from public, anon, authenticated;
