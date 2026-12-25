CREATE OR REPLACE FUNCTION public.city_build(p_place text, p_kind text, p_floors integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; kept text; why text; most int; cap int; z public.city_zones;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  if h.tenure <> 'own' then raise exception 'not_owned' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if p.floor_m2 > 0 then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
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
  if private.venture_on(p_place) then raise exception 'venture_open' using errcode = 'P0001'; end if;
  update public.city_holds set built_kind = p_kind, built_floors = p_floors,
      built_ready_at = now() + make_interval(mins => private.city_num('buildMinutesPerFloor')::int * p_floors * private.city_side(p.land_m2))
    where place_id = p_place returning * into h;
  return private.city_hold_json(h) || jsonb_build_object('builtKind', h.built_kind, 'builtFloors', h.built_floors);
end $function$;
