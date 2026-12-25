create function private.city_num(k text) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare v numeric;
begin
  select value into v from public.city_rules where key = k;
  if v is null then raise exception 'unknown_rule' using errcode = 'P0001'; end if;
  return v;
end $$;

create function private.city_hash(t text) returns bigint language plpgsql immutable set search_path = '' as $$
declare h bigint := 7; b bytea := convert_to(t, 'UTF8'); i int;
begin
  for i in 0 .. length(b) - 1 loop h := (h * 131 + get_byte(b, i)) % 2147483647; end loop;
  return h;
end $$;

create function private.city_stir(x bigint, v bigint) returns bigint language sql immutable set search_path = '' as $$
  select (a * a + a * 7 + 11) % 2147483647 from (select (x * 48271 + v + 1) % 2147483647 as a) s;
$$;

create function private.city_area_of(x int, y int) returns smallint language sql immutable set search_path = '' as $$
  select (case
    when x * x + y * y <= 8 or (y < 0 and 2 * abs(x) <= -y) then 0
    when x > 0 and 2 * abs(y) <= x then 3
    when x < 0 and 2 * abs(y) <= -x then 1
    when y > 0 and 2 * abs(x) <= y then case when x * x + y * y >= 36 then 5 else 4 end
    when x > 0 then 4
    when y > 0 then 2
    else case when x * x + y * y >= 36 then 5 else 4 end
  end)::smallint;
$$;

insert into public.city_cells (area, block, x, y)
select area, (row_number() over (partition by area order by x * x + y * y, y, x) - 1)::int, x, y
  from (select x, y, private.city_area_of(x, y) as area from generate_series(-40, 40) x, generate_series(-40, 40) y) s;

create function private.city_mix_size(p_area int) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.city_mix where area = p_area;
$$;

create function private.city_per_cycle(p_area int) returns int language sql stable security definer set search_path = '' as $$
  select (private.city_mix_size(p_area) + private.city_num('lotsPerBlock')::int - 1) / private.city_num('lotsPerBlock')::int;
$$;

create function private.city_initial(cc text, p_city text, p_area int) returns int language sql stable security definer set search_path = '' as $$
  select greatest(2, (2 * y.places + private.city_mix_size(p_area)) / (2 * private.city_mix_size(p_area))) * private.city_mix_size(p_area) / private.city_num('lotsPerBlock')::int
  from (select (select numbers from public.city_lists where key = 'size.' || x.class)[p_area + 1]
      * case x.class when 'capital' then 90 + least(25, x.population * 25 / 10000)
          when 'big' then 90 + least(25, greatest(0, x.population - private.city_num('townBelow')::int) * 25 / 2850)
          else 80 + least(30, x.population * 30 / private.city_num('townBelow')::int) end / 100 as places
    from (select c.population, case when c.capital then 'capital' when c.population < private.city_num('townBelow') then 'town' else 'big' end as class
          from public.city_cities c where c.country_code = cc and c.city_id = p_city) x) y;
$$;

create function private.city_make(cc text, p_city text, p_area int, p_from int, p_to int) returns void language plpgsql security definer set search_path = '' as $$
declare
  cap int; c public.city_cities; a public.city_area_kinds; e public.city_mix; cell public.city_cells; seed bigint; base bigint; n bigint; mix_size int; offs bigint;
  lots int := private.city_num('lotsPerBlock')::int; percents int[]; streets text[]; name_count int; blk int; lt int; size bigint; fl int; fm bigint; lm bigint;
  looks text[]; foot bigint; price bigint; rent bigint; rate public.city_rates; land_rate public.city_rates; street text; door int; is_starter boolean;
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
  select array_agg(style_id order by style_id collate "C") into looks from public.city_styles where country_code = cc;
  name_count := cardinality(streets);
  mix_size := private.city_mix_size(p_area);
  seed := private.city_hash(cc || ':' || p_city || ':' || private.city_num('layoutVersion')::int::text);
  offs := private.city_stir(seed, 100 + p_area) % mix_size;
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
        fl := case when e.kind in ('warehouse', 'farm') then 1 else least(cap, coalesce((select floors_max from public.city_styles s where s.country_code = cc and s.style_id = looks[1 + (private.city_stir(base, 5) % cardinality(looks))::int]), 1000), a.floors_min + (private.city_stir(base, 2) % (a.floors_max - a.floors_min + 1))::int) end;
        fm := size;
        lm := case when e.kind = 'farm' then size * 6 else greatest(80, size * 13 / (10 * fl)) end;
      end if;
      lm := greatest(lm, e.min_land_m2);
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
      is_starter := fm > 0 and fm <= 150 and p_area in (1, 2, 4) and private.city_stir(base, 4) % 100 < 30;
      insert into public.city_places (id, country_code, city_id, area, block, lot, x, y, address, land_m2, floor_m2, floors, kind, uses, footfall, base_price, base_rent, starter, style)
      values (cc || '.' || p_city || '.' || private.city_num('layoutVersion')::int::text || '.' || p_area || '.' || blk || '.' || lt, cc, p_city, p_area, blk, lt,
              cell.x * 2 + lt % 2, cell.y * 2 + lt / 2, replace(street, '{n}', door::text), lm, fm, fl, e.kind, e.uses, foot, price, rent, is_starter, coalesce(looks[1 + (private.city_stir(base, 5) % cardinality(looks))::int], 'plain'))
      on conflict (id) do nothing;
    end loop;
  end loop;
end $$;

create function private.city_open(cc text, p_city text, p_area int, p_lock boolean default true) returns public.city_areas language plpgsql security definer set search_path = '' as $$
declare r public.city_areas; c public.city_cities; wanted int;
begin
  if p_lock then select * into r from public.city_areas where country_code = cc and city_id = p_city and area = p_area for update;
  else select * into r from public.city_areas where country_code = cc and city_id = p_city and area = p_area; end if;
  if found then return r; end if;
  select * into c from public.city_cities where country_code = cc and city_id = p_city;
  if not found then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  if p_area is null or p_area not between 0 and 5 then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  wanted := private.city_initial(cc, p_city, p_area);
  perform pg_advisory_xact_lock(hashtextextended('city-area:' || cc || ':' || p_city || ':' || p_area, 0));
  select * into r from public.city_areas where country_code = cc and city_id = p_city and area = p_area for update;
  if found then return r; end if;
  perform private.city_make(cc, p_city, p_area, 0, wanted);
  insert into public.city_areas (country_code, city_id, area, blocks) values (cc, p_city, p_area, wanted) returning * into r;
  return r;
end $$;

create function private.city_grow(cc text, p_city text, p_area int) returns int language plpgsql security definer set search_path = '' as $$
declare r public.city_areas; taken bigint; lots int := private.city_num('lotsPerBlock')::int; full_at int := private.city_num('growthFullPercent')::int; top int; next_blocks int;
begin
  r := private.city_open(cc, p_city, p_area);
  select count(*) into taken from public.city_holds h join public.city_places p on p.id = h.place_id where p.country_code = cc and p.city_id = p_city and p.area = p_area;
  select count(*)::int into top from public.city_cells where area = p_area;
  next_blocks := r.blocks;
  while taken * 100 >= full_at * next_blocks * lots and next_blocks < top loop
    next_blocks := least(top, next_blocks + private.city_per_cycle(p_area));
  end loop;
  if next_blocks > r.blocks then
    perform private.city_make(cc, p_city, p_area, r.blocks, next_blocks);
    update public.city_areas set blocks = next_blocks where country_code = cc and city_id = p_city and area = p_area;
  end if;
  return next_blocks;
end $$;

revoke all on function private.city_num(text), private.city_hash(text), private.city_stir(bigint, bigint), private.city_area_of(int, int), 
  private.city_mix_size(int), private.city_per_cycle(int), private.city_initial(text, text, int), private.city_make(text, text, int, int, int),
  private.city_open(text, text, int, boolean), private.city_grow(text, text, int) from public, anon, authenticated;
