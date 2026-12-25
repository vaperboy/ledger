alter table private.building_works add column start_week int, add column need_weeks int, add column asked_at timestamptz;

create or replace function private.building_json(uid uuid, p public.city_places) returns jsonb language plpgsql security definer set search_path = '' as $$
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
        'noticeAt', extract(epoch from f.notice_at));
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
end $$;

create or replace function public.building_rebuild(p_key uuid, p_place text, p_floors int, p_cost bigint, p_style text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; done jsonb; cost bigint; f private.building_floors; told int := 0; notice timestamptz;
  args jsonb := jsonb_build_object('place', p_place, 'floors', p_floors, 'cost', p_cost, 'style', p_style);
begin
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'rebuild', args);
  if done is not null then return done; end if;
  p := private.building_owned(uid, p_place);
  perform private.building_tick(uid);
  select * into p from public.city_places where id = p.id;
  if exists (select 1 from private.building_layouts j where j.joined = p.id or (j.place_id = p.id and j.joined is not null)) then raise exception 'joined_building' using errcode = 'P0001'; end if;
  if exists (select 1 from private.building_works where place_id = p.id) then raise exception 'works_under_way' using errcode = 'P0001'; end if;
  if p_style is not null and not exists (select 1 from public.city_styles where country_code = p.country_code and style_id = p_style) then raise exception 'invalid_style' using errcode = 'P0001'; end if;
  if p_floors <= p.floors or p_floors > private.building_cap(p, p_style) then raise exception 'too_tall' using errcode = 'P0001'; end if;
  cost := private.building_cost(p, p_floors);
  if p_cost <> cost then raise exception 'price_changed' using errcode = 'P0001'; end if;
  delete from private.building_floors where place_id = p.id and tenant_id is null;
  for f in select * from private.building_floors where place_id = p.id loop
    if f.notice_at is null then
      update private.building_floors set notice_at = now() + private.city_period() * private.city_num('noticePeriods')::int where place_id = f.place_id and level = f.level and part = f.part;
      perform private.building_say(f.tenant_id, 'The building will be knocked down', 'You must leave ' || p.address || ' in ' || private.pm_num('lease.period_days')::int * private.city_num('noticePeriods')::int || ' real days.', p.id, 'bad');
    end if;
    told := told + 1;
  end loop;
  if told > 0 then
    select max(notice_at) into notice from private.building_floors where place_id = p.id;
    return jsonb_build_object('noticed', told, 'noticeAt', extract(epoch from notice), 'duplicate', false);
  end if;
  if not private.city_can_pay(uid, cost) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.building_works (place_id, owner_id, floors, style, cost, ready_at) values (p.id, uid, p_floors, p_style, cost, now() + private.city_period() * ceil((20 + 5 * p_floors) / 4.0)::int);
  perform private.city_note(uid, -cost, 'city_works', 'Rebuilding started', 'Materials and crew for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n'));
  return private.city_remember(uid, p_key, 'rebuild', args, jsonb_build_object('charged', cost, 'readyAt', extract(epoch from now() + private.city_period() * ceil((20 + 5 * p_floors) / 4.0)::int)));
end $$;

create function public.building_rebuild_start(p_key uuid, p_place text, p_floors int, p_cost bigint, p_game_week int, p_style text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); reported int; r jsonb; w private.building_works; need int := 20 + 5 * p_floors;
begin
  if p_game_week is null or p_game_week < 0 or p_game_week > 100000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  select game_week into reported from public.player_accounts where owner_id = uid;
  if p_game_week < reported then raise exception 'stale_week' using errcode = 'P0001'; end if;
  if p_game_week - reported > private.pm_num('week.max_jump') then raise exception 'implausible_week' using errcode = 'P0001'; end if;
  r := public.building_rebuild(p_key, p_place, p_floors, p_cost, p_style);
  if r ? 'noticed' then return r; end if;
  update private.building_works set start_week = p_game_week, need_weeks = need, asked_at = now(), ready_at = now() + interval '100 years'
   where place_id = private.building_primary(p_place) and owner_id = uid and start_week is null;
  select * into w from private.building_works where place_id = private.building_primary(p_place) and owner_id = uid;
  return (r - 'readyAt') || jsonb_build_object('startWeek', w.start_week, 'needWeeks', w.need_weeks);
end $$;

create function public.building_rebuild_done(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; w private.building_works; reported int;
begin
  perform private.city_user_lock(uid);
  p := private.city_lock_place(private.building_primary(p_place));
  select * into w from private.building_works where place_id = p.id and owner_id = uid and start_week is not null for update;
  if not found then return jsonb_build_object('done', false); end if;
  select game_week into reported from public.player_accounts where owner_id = uid;
  if coalesce(reported, 0) < w.start_week + w.need_weeks
     or w.need_weeks > private.pm_num('week.per_day') * ((now() at time zone 'utc')::date - (w.asked_at at time zone 'utc')::date + 1) then
    raise exception 'weeks_not_reached' using errcode = 'P0001';
  end if;
  update private.building_works set ready_at = now() where place_id = p.id;
  perform private.building_finish(p.id);
  return jsonb_build_object('done', true, 'floors', w.floors);
end $$;

create function public.building_rebuild_waiting() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('placeID', place_id, 'floors', floors, 'cost', cost, 'startWeek', start_week, 'needWeeks', need_weeks) order by place_id), '[]'::jsonb)
    from private.building_works where owner_id = uid and start_week is not null);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('building_rebuild_start', 10, 50, true, true), ('building_rebuild_done', 20, 200, true, true), ('building_rebuild_waiting', 30, 2000, false, false)
on conflict (rpc) do nothing;

revoke all on function private.building_json(uuid, public.city_places) from public, anon, authenticated;
revoke execute on function public.building_rebuild(uuid, text, int, bigint, text), public.building_rebuild_start(uuid, text, int, bigint, int, text), public.building_rebuild_done(text), public.building_rebuild_waiting() from public, anon, authenticated;
grant execute on function public.building_rebuild(uuid, text, int, bigint, text), public.building_rebuild_start(uuid, text, int, bigint, int, text), public.building_rebuild_done(text), public.building_rebuild_waiting() to authenticated;
