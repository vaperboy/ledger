create function pg_temp.digest(cc text, p_city text) returns table (places int, sum bigint) language plpgsql as $$
declare p public.city_places; line bytea; i int; h bigint := 7; n int := 0; c public.city_cities; a int;
begin
  select * into c from public.city_cities where country_code = cc and city_id = p_city;
  for a in 0 .. 5 loop
    perform private.city_make(cc, p_city, a, 0, private.city_initial(c.population, a) + private.city_per_cycle(a));
  end loop;
  for p in select * from public.city_places q where q.country_code = cc and q.city_id = p_city order by q.area, q.block, q.lot loop
    line := convert_to(concat_ws('|', p.id, p.x, p.y, p.address, p.land_m2, p.floor_m2, p.floors, p.kind, array_to_string(p.uses, ','), p.footfall, p.base_price, p.base_rent, case when p.starter then 1 else 0 end, p.style, p.role, coalesce(p.civic, '')) || E'\n', 'UTF8');
    for i in 0 .. length(line) - 1 loop h := (h * 131 + get_byte(line, i)) % 2147483647; end loop;
    n := n + 1;
  end loop;
  return query select n, h;
end $$;

create function pg_temp.expect(cc text, p_city text, p_places int, p_sum bigint) returns void language plpgsql as $$
declare r record;
begin
  select * into r from pg_temp.digest(cc, p_city);
  if r.places <> p_places or r.sum <> p_sum then raise exception 'layout of % % differs: % places, digest %', cc, p_city, r.places, r.sum; end if;
end $$;

do $$
declare c public.city_cities; a int; t record; n int; before text[];
begin
  perform pg_temp.expect('NO', 'oslo', 1200, 1079273290);
  perform pg_temp.expect('NO', 'bergen', 1000, 1658420582);
  perform pg_temp.expect('NO', 'small', 600, 420322100);
  perform pg_temp.expect('JP', 'tyo', 1600, 1626937822);
  perform pg_temp.expect('UK', 'lon', 1600, 1348180445);
  perform pg_temp.expect('US', 'nyc', 1600, 1589976982);
  perform pg_temp.expect('PL', 'zakopane', 600, 312282130);

  for c in select * from public.city_cities where city_id in ('small', 'oslo', 'keswick', 'giethoorn') loop
    for a in 0 .. 5 loop perform private.city_open(c.country_code, c.city_id, a); end loop;
    for t in select * from public.city_trades loop
      select count(*) into n from public.city_places where country_code = c.country_code and city_id = c.city_id and t.use = any (uses);
      if n < 4 then raise exception '% % has % places for %', c.country_code, c.city_id, n, t.trade; end if;
    end loop;
  end loop;

  select array_agg(id order by id) into before from public.city_places where country_code = 'NO' and city_id = 'small' and area = 0;
  if private.city_grow('NO', 'small', 0) <> (select blocks from public.city_areas where country_code = 'NO' and city_id = 'small' and area = 0) then raise exception 'grow moved'; end if;
  if (select array_agg(id order by id) from public.city_places where country_code = 'NO' and city_id = 'small' and area = 0) is distinct from before then raise exception 'ids changed'; end if;
end $$;
