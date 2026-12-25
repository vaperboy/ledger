\ir fixtures/market.sql

do $$
declare a int; ready int; sizes int; rents int; same int;
begin
  for a in 0 .. 5 loop
    perform private.city_open('UK', 'lon', a);
    select count(*), count(distinct floor_m2), count(distinct base_rent) into ready, sizes, rents from public.city_places
     where country_code = 'UK' and city_id = 'lon' and area = a and role = 'ready';
    select max(n) into same from (select count(*) as n from public.city_places
     where country_code = 'UK' and city_id = 'lon' and area = a and role = 'ready' group by kind, floor_m2, base_rent) t;
    if sizes < least(40, ready / 3) or rents < least(40, ready / 3) or same * 12 > ready then
      raise exception 'area % has too little variety: % places, % sizes, % rents, % alike', a, ready, sizes, rents, same;
    end if;
  end loop;
end $$;
