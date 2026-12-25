CREATE OR REPLACE FUNCTION private.warehouse_space_json(w warehouse_spaces, viewer uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('id', w.id, 'placeID', p.id, 'address', p.address, 'countryCode', p.country_code, 'cityID', p.city_id, 'price', w.price,
    'ownerName', private.display_name(w.owner_id), 'mine', w.owner_id = viewer,
    'taken', (select count(*) from public.warehouse_tenants t where t.space_id = w.id), 'slots', private.warehouse_slots(p.id), 'floorM2', private.warehouse_floor_m2(p.id), 'spaceM2', private.city_num('spaceM2'),
    'rented', exists (select 1 from public.warehouse_tenants t where t.space_id = w.id and t.tenant_id = viewer),
    'tenants', case when w.owner_id = viewer then coalesce((select jsonb_agg(private.display_name(t.tenant_id) order by t.since)
      from public.warehouse_tenants t where t.space_id = w.id), '[]'::jsonb) else '[]'::jsonb end,
    'unpaid', case when w.owner_id = viewer then (select count(*) from public.warehouse_tenants t where t.space_id = w.id and private.rent_idle(t.tenant_id, t.since, t.paid_at)) else 0 end,
    'arrivedAt', case when w.owner_id = viewer then (select extract(epoch from max(s.created_at)) from public.settlements s where s.recipient_id = w.owner_id and s.kind = 'city_space_rent') end)
  from public.city_places p where p.id = w.place_id;
$function$;

CREATE OR REPLACE FUNCTION private.building_json(uid uuid, p city_places)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l private.building_layouts; q public.city_places; mine boolean; top int; lv int; pt int; parts int; units jsonb := '[]'::jsonb; f private.building_floors; w private.building_works; cap int;
begin
  select * into l from private.building_layouts where place_id = p.id;
  mine := exists (select 1 from public.city_holds h where h.place_id = p.id and h.owner_id = uid and h.tenure = 'own');
  top := p.floors;
  if l.joined is not null then select * into q from public.city_places where id = l.joined; top := greatest(top, q.floors); end if;
  for lv in 0 .. top - 1 loop
    parts := case when l.place_id is not null and lv = any (l.divided) then 2 else 1 end;
    for pt in 0 .. parts - 1 loop
      select * into f from private.building_floors x where x.place_id = p.id and x.level = lv and x.part = pt;
      units := units || jsonb_build_object('level', lv, 'part', pt, 'm2', private.building_area(p, lv, pt), 'fair', private.building_fair(p, lv, pt),
        'askRent', f.ask_rent, 'rent', case when f.tenant_id is not null and (mine or f.tenant_id = uid) then f.rent end,
        'tenant', case when f.tenant_id is not null then private.display_name(f.tenant_id) end, 'mine', coalesce(f.tenant_id = uid, false),
        'arrears', case when f.tenant_id is not null and (mine or f.tenant_id = uid) then f.arrears end,
        'missed', case when f.tenant_id is not null and (mine or f.tenant_id = uid) then f.missed end,
        'noticeAt', extract(epoch from f.notice_at),
        'paidAt', case when mine and f.tenant_id is not null then extract(epoch from greatest(f.since, f.paid_at)) end,
        'unpaid', coalesce(mine and f.tenant_id is not null and private.rent_idle(f.tenant_id, f.since, f.paid_at), false));
    end loop;
  end loop;
  select * into w from private.building_works where place_id = p.id;
  cap := private.building_cap(p, null);
  return jsonb_build_object('placeID', p.id, 'address', p.address, 'owned', mine, 'floors', p.floors, 'floorM2', p.floor_m2, 'style', p.style,
    'joined', l.joined, 'joinedAddress', q.address, 'divided', coalesce(to_jsonb(l.divided), '[]'::jsonb), 'units', units,
    'cap', greatest(cap, p.floors),
    'rebuild', case when mine and l.joined is null then (select coalesce(jsonb_agg(jsonb_build_object('floors', n, 'cost', private.building_cost(p, n)) order by n), '[]'::jsonb) from generate_series(p.floors + 1, cap) n) else '[]'::jsonb end,
    'works', case when w.place_id is not null and mine then jsonb_build_object('floors', w.floors, 'cost', w.cost, 'readyAt', extract(epoch from w.ready_at), 'startWeek', w.start_week, 'needWeeks', w.need_weeks) end,
    'divideFee', p.base_price * private.city_num('divideFeePercent')::bigint / 100,
    'missedLimit', private.city_num('missedPeriodsLimit'), 'depositMonths', private.city_num('depositMonths'), 'periodDays', private.pm_num('lease.period_days'),
    'rentLowPercent', private.city_num('floorRentLowPercent'), 'rentHighPercent', private.city_num('floorRentHighPercent'),
    'neighbours', case when mine and l.joined is null then (select coalesce(jsonb_agg(jsonb_build_object('placeID', o.id, 'address', o.address,
          'fee', (p.base_price + o.base_price) * private.city_num('joinFeePercent')::bigint / 100) order by o.lot), '[]'::jsonb)
        from public.city_places o join public.city_holds h on h.place_id = o.id and h.owner_id = uid and h.tenure = 'own'
       where o.country_code = p.country_code and o.city_id = p.city_id and o.area = p.area and o.block = p.block and abs(o.lot - p.lot) = 1 and o.floor_m2 > 0
         and not exists (select 1 from private.building_layouts j where j.joined = o.id or (j.place_id = o.id and j.joined is not null))) else '[]'::jsonb end);
end $function$;

CREATE OR REPLACE FUNCTION private.city_jobs()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.city_expire();
  perform private.city_empty_warn();
  perform private.city_grow_due();
  perform private.town_jobs();
  perform private.city_close_losers();
  perform private.city_fill();
end $function$;
