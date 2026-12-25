create function private.building_cap(p public.city_places, p_style text) returns int language sql stable security definer set search_path = '' as $$
  select least(
    coalesce((select floors from public.city_floor_caps where country_code = p.country_code and area = p.area), p.floors),
    coalesce((select floors_max from public.city_styles where country_code = p.country_code and style_id = coalesce(p_style, p.style)), 1000),
    coalesce((select nullif(max_floors, 0) from public.city_zones where area = p.area), 1000));
$$;

create function private.building_cost(p public.city_places, p_floors int) returns bigint language sql stable security definer set search_path = '' as $$
  select p.base_price * private.city_num('rebuildDemolishPercent')::bigint / 100
    + p.base_price * private.city_num('rebuildPercent')::bigint * p_floors / (p.floors * 100)
      * (100 + private.city_num('rebuildTallPercent')::bigint * greatest(0, p_floors - private.city_num('rebuildTallFrom')::int)) / 100;
$$;

create function private.building_json(uid uuid, p public.city_places) returns jsonb language plpgsql security definer set search_path = '' as $$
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
    'works', case when w.place_id is not null and mine then jsonb_build_object('floors', w.floors, 'cost', w.cost, 'readyAt', extract(epoch from w.ready_at)) end,
    'divideFee', p.base_price * private.city_num('divideFeePercent')::bigint / 100,
    'missedLimit', private.city_num('missedPeriodsLimit'), 'depositMonths', private.city_num('depositMonths'), 'periodDays', private.pm_num('lease.period_days'),
    'rentLowPercent', private.city_num('floorRentLowPercent'), 'rentHighPercent', private.city_num('floorRentHighPercent'),
    'neighbours', case when mine and l.joined is null then (select coalesce(jsonb_agg(jsonb_build_object('placeID', o.id, 'address', o.address,
          'fee', (p.base_price + o.base_price) * private.city_num('joinFeePercent')::bigint / 100) order by o.lot), '[]'::jsonb)
        from public.city_places o join public.city_holds h on h.place_id = o.id and h.owner_id = uid and h.tenure = 'own'
       where o.country_code = p.country_code and o.city_id = p.city_id and o.area = p.area and o.block = p.block and abs(o.lot - p.lot) = 1 and o.floor_m2 > 0
         and not exists (select 1 from private.building_layouts j where j.joined = o.id or (j.place_id = o.id and j.joined is not null))) else '[]'::jsonb end);
end $$;

create function public.building_get(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places;
begin
  p := private.city_lock_place(private.building_primary(p_place));
  perform private.building_tick(uid);
  select * into p from public.city_places where id = p.id;
  if p.floor_m2 = 0 or p.floors = 0 then raise exception 'no_building' using errcode = 'P0001'; end if;
  return private.building_json(uid, p);
end $$;

create function public.building_offer(p_place text, p_level int, p_part int, p_rent bigint default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; fair bigint; f private.building_floors;
begin
  p := private.building_owned(uid, p_place);
  if private.building_primary(p.id) <> p.id then raise exception 'joined_building' using errcode = 'P0001'; end if;
  perform private.building_tick(uid);
  select * into f from private.building_floors where place_id = p.id and level = p_level and part = p_part;
  if f.tenant_id is not null then raise exception 'floor_let' using errcode = 'P0001'; end if;
  if p_rent is null then
    delete from private.building_floors where place_id = p.id and level = p_level and part = p_part;
  else
    fair := private.building_fair(p, p_level, p_part);
    if p_rent < greatest(1, fair * private.city_num('floorRentLowPercent')::bigint / 100) or p_rent > fair * private.city_num('floorRentHighPercent')::bigint / 100 then
      raise exception 'outside_band' using errcode = 'P0001';
    end if;
    if exists (select 1 from private.building_works where place_id = p.id) then raise exception 'works_under_way' using errcode = 'P0001'; end if;
    insert into private.building_floors (place_id, level, part, landlord_id, ask_rent) values (p.id, p_level, p_part, uid, p_rent)
      on conflict (place_id, level, part) do update set ask_rent = excluded.ask_rent, landlord_id = excluded.landlord_id;
  end if;
  return private.building_json(uid, p);
end $$;

create function public.building_offers(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.city_require_open(p_country, p_city);
  perform private.building_tick(uid);
  return (select coalesce(jsonb_agg(jsonb_build_object('placeID', f.place_id, 'level', f.level, 'part', f.part, 'address', p.address, 'm2', private.building_area(p, f.level, f.part),
      'rent', f.ask_rent, 'deposit', f.ask_rent * private.city_num('depositMonths')::bigint, 'landlord', private.display_name(f.landlord_id), 'uses', p.uses) order by f.ask_rent, f.place_id, f.level), '[]'::jsonb)
    from private.building_floors f join public.city_places p on p.id = f.place_id
   where p.country_code = p_country and p.city_id = p_city and f.tenant_id is null and f.ask_rent is not null and f.landlord_id <> uid and not private.is_blocked_between(uid, f.landlord_id));
end $$;

create function public.building_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.building_tick(uid);
  return (select coalesce(jsonb_agg(jsonb_build_object('placeID', f.place_id, 'level', f.level, 'part', f.part, 'address', p.address, 'rent', f.rent, 'deposit', f.deposit,
      'arrears', f.arrears, 'landlord', private.display_name(f.landlord_id), 'noticeAt', extract(epoch from f.notice_at)) order by p.address, f.level, f.part), '[]'::jsonb)
    from private.building_floors f join public.city_places p on p.id = f.place_id where f.tenant_id = uid);
end $$;

create function public.building_take(p_key uuid, p_place text, p_level int, p_part int, p_rent bigint, p_company_key text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; f private.building_floors; done jsonb; dep bigint;
  args jsonb := jsonb_build_object('place', p_place, 'level', p_level, 'part', p_part, 'rent', p_rent, 'company', p_company_key);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'floor_take', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  select * into f from private.building_floors where place_id = p.id and level = p_level and part = p_part for update;
  if not found or f.tenant_id is not null or f.ask_rent is null or private.is_blocked_between(uid, f.landlord_id) then raise exception 'floor_taken' using errcode = 'P0001'; end if;
  if f.landlord_id = uid or private.linked(uid, f.landlord_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if f.ask_rent <> p_rent then raise exception 'price_changed' using errcode = 'P0001'; end if;
  if p_company_key is not null and not exists (select 1 from public.companies_public c where c.owner_id = uid and c.company_key = p_company_key) then raise exception 'unknown_company' using errcode = 'P0001'; end if;
  dep := f.ask_rent * private.city_num('depositMonths')::bigint;
  if not private.city_can_pay(uid, dep + f.ask_rent) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_note(uid, -(dep + f.ask_rent), 'city_floor_take', 'You rented a floor', 'Deposit and first rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  perform private.city_note(f.landlord_id, f.ask_rent, 'city_floor_rent', 'A floor was rented', private.display_name(uid) || ' moved in at ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  update private.building_floors set tenant_id = uid, company_key = p_company_key, rent = f.ask_rent, ask_rent = null, deposit = dep, arrears = 0, missed = 0,
    billed_until = now() + private.city_period(), notice_at = null, since = now() where place_id = p.id and level = p_level and part = p_part;
  return private.city_remember(uid, p_key, 'floor_take', args, jsonb_build_object('charged', dep + f.ask_rent, 'rent', f.ask_rent, 'deposit', dep));
end $$;

create function public.building_end(p_place text, p_level int, p_part int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; f private.building_floors;
begin
  perform private.city_user_lock(uid);
  p := private.city_lock_place(p_place);
  perform private.building_tick(uid);
  select * into f from private.building_floors where place_id = p.id and level = p_level and part = p_part for update;
  if not found or f.tenant_id is null or (f.tenant_id <> uid and f.landlord_id <> uid) then raise exception 'not_held' using errcode = 'P0001'; end if;
  if f.tenant_id = uid then
    perform private.building_vacate(f, 'The tenant moved out');
  elsif f.notice_at is null then
    update private.building_floors set notice_at = now() + private.city_period() * private.city_num('noticePeriods')::int where place_id = p.id and level = p_level and part = p_part;
    perform private.building_say(f.tenant_id, 'Notice on your floor', 'You must leave ' || p.address || ' in ' || private.pm_num('lease.period_days')::int * private.city_num('noticePeriods')::int || ' days.', p.id, 'bad');
  end if;
  return private.building_json(uid, p);
end $$;

create function public.building_divide(p_key uuid, p_place text, p_level int, p_divided boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; done jsonb; fee bigint; now_divided boolean;
  args jsonb := jsonb_build_object('place', p_place, 'level', p_level, 'divided', p_divided);
begin
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'floor_divide', args);
  if done is not null then return done; end if;
  p := private.building_owned(uid, p_place);
  if private.building_primary(p.id) <> p.id then raise exception 'joined_building' using errcode = 'P0001'; end if;
  perform private.building_area(p, p_level, 0);
  if exists (select 1 from private.building_floors where place_id = p.id and level = p_level) then raise exception 'floor_let' using errcode = 'P0001'; end if;
  select coalesce(p_level = any (divided), false) into now_divided from private.building_layouts where place_id = p.id;
  if coalesce(now_divided, false) = p_divided then raise exception 'no_change' using errcode = 'P0001'; end if;
  fee := p.base_price * private.city_num('divideFeePercent')::bigint / 100;
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.building_layouts (place_id) values (p.id) on conflict (place_id) do nothing;
  update private.building_layouts set divided = case when p_divided then array_append(divided, p_level) else array_remove(divided, p_level) end where place_id = p.id;
  perform private.city_note(uid, -fee, 'city_works', 'Building work paid', case when p_divided then 'A floor was divided at ' else 'A floor was made whole at ' end || p.address || '.', p.id, jsonb_build_object('tone', 'n'));
  return private.city_remember(uid, p_key, 'floor_divide', args, jsonb_build_object('charged', fee));
end $$;

create function public.building_join(p_key uuid, p_place text, p_other text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; o public.city_places; done jsonb; fee bigint; args jsonb := jsonb_build_object('place', p_place, 'other', p_other);
begin
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'place_join', args);
  if done is not null then return done; end if;
  p := private.building_owned(uid, p_place);
  o := private.building_owned(uid, p_other);
  if o.id = p.id or o.country_code <> p.country_code or o.city_id <> p.city_id or o.area <> p.area or o.block <> p.block or abs(o.lot - p.lot) <> 1 then
    raise exception 'not_next_door' using errcode = 'P0001';
  end if;
  if exists (select 1 from private.building_layouts j where j.joined in (p.id, o.id) or (j.place_id in (p.id, o.id) and j.joined is not null)) then raise exception 'joined_building' using errcode = 'P0001'; end if;
  if exists (select 1 from private.building_floors where place_id in (p.id, o.id)) then raise exception 'floor_let' using errcode = 'P0001'; end if;
  if exists (select 1 from private.building_works where place_id in (p.id, o.id)) then raise exception 'works_under_way' using errcode = 'P0001'; end if;
  fee := (p.base_price + o.base_price) * private.city_num('joinFeePercent')::bigint / 100;
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  delete from private.building_layouts where place_id = o.id;
  insert into private.building_layouts (place_id, joined) values (p.id, o.id) on conflict (place_id) do update set joined = excluded.joined;
  perform private.city_note(uid, -fee, 'city_works', 'Building work paid', p.address || ' and ' || o.address || ' are now one place.', p.id, jsonb_build_object('tone', 'n'));
  return private.city_remember(uid, p_key, 'place_join', args, jsonb_build_object('charged', fee));
end $$;

create function public.building_separate(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places;
begin
  p := private.building_owned(uid, private.building_primary(p_place));
  if exists (select 1 from private.building_floors where place_id = p.id) then raise exception 'floor_let' using errcode = 'P0001'; end if;
  update private.building_layouts set joined = null where place_id = p.id;
  return private.building_json(uid, p);
end $$;

create function public.building_rebuild(p_key uuid, p_place text, p_floors int, p_cost bigint, p_style text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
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
      perform private.building_say(f.tenant_id, 'The building will be knocked down', 'You must leave ' || p.address || ' in ' || private.pm_num('lease.period_days')::int * private.city_num('noticePeriods')::int || ' days.', p.id, 'bad');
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

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('building_get', 60, 3000, false, false), ('building_mine', 30, 2000, false, false), ('building_offers', 30, 2000, false, false), ('building_offer', 30, 400, true, true), ('building_take', 10, 100, true, true),
  ('building_end', 20, 200, true, true), ('building_divide', 20, 100, true, true), ('building_join', 10, 50, true, true), ('building_separate', 10, 50, true, true),
  ('building_rebuild', 10, 50, true, true)
on conflict (rpc) do nothing;

revoke all on function private.building_cap(public.city_places, text), private.building_cost(public.city_places, int), private.building_json(uuid, public.city_places) from public, anon, authenticated;
revoke execute on function public.building_get(text), public.building_mine(), public.building_offer(text, int, int, bigint), public.building_offers(text, text), public.building_take(uuid, text, int, int, bigint, text),
  public.building_end(text, int, int), public.building_divide(uuid, text, int, boolean), public.building_join(uuid, text, text), public.building_separate(text),
  public.building_rebuild(uuid, text, int, bigint, text) from public, anon, authenticated;
grant execute on function public.building_get(text), public.building_mine(), public.building_offer(text, int, int, bigint), public.building_offers(text, text), public.building_take(uuid, text, int, int, bigint, text),
  public.building_end(text, int, int), public.building_divide(uuid, text, int, boolean), public.building_join(uuid, text, text), public.building_separate(text),
  public.building_rebuild(uuid, text, int, bigint, text) to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-buildings', '*/10 * * * *', 'select private.building_tick()');
  end if;
end $$;
