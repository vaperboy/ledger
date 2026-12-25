alter table public.city_additions add column if not exists opens_at timestamptz;

insert into public.city_rules (key, value) values ('tramNoticeDays', 7) on conflict (key) do nothing;

create or replace function public.city_additions(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_player();
  return jsonb_build_object('additions', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'placeID', a.place_id, 'kind', a.kind,
      'opensAt', floor(extract(epoch from a.opens_at))) order by a.id)
    from public.city_additions a where a.country_code = p_country and a.city_id = p_city), '[]'::jsonb));
end $$;

create or replace function public.city_admin_state(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare rows jsonb; candidate public.city_cities; newest text; town jsonb;
begin
  perform private.require_admin();
  select coalesce(jsonb_agg(private.city_admin_town(p_country, c.city_id) || jsonb_build_object('city', c.city_id, 'name', c.name,
      'atBorder', private.city_at_border(p_country, c.city_id), 'shopPermille', private.city_shop_permille(p_country, c.city_id),
      'shopNext', (select case when t.next_from > now() then t.next_permille end from public.city_shop_tax t where t.country_code = p_country and t.city_id = c.city_id),
      'shops', (select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id
          where p.country_code = p_country and p.city_id = c.city_id and h.company_key is not null and p.floor_m2 between 1 and 199 and not private.is_computer(h.owner_id)),
      'areas', (select jsonb_agg(jsonb_build_object('area', k.area, 'name', private.city_zone_name(p_country, c.city_id, k.area),
          'blocks', coalesce(a.blocks, private.city_initial(p_country, c.city_id, k.area)), 'border', private.city_border(p_country, c.city_id, k.area),
          'taxPercent', private.city_tax_percent(p_country, c.city_id, k.area)) order by k.area)
        from public.city_area_kinds k left join public.city_areas a on a.country_code = p_country and a.city_id = c.city_id and a.area = k.area),
      'additions', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'placeID', d.place_id, 'kind', d.kind, 'address', p.address,
          'opensAt', floor(extract(epoch from d.opens_at))) order by d.id)
        from public.city_additions d join public.city_places p on p.id = d.place_id where d.country_code = p_country and d.city_id = c.city_id), '[]'::jsonb)
    ) order by o.opened_at, c.population desc, c.city_id), '[]'::jsonb)
    into rows from public.city_opened o join public.city_cities c on c.country_code = o.country_code and c.city_id = o.city_id where o.country_code = p_country;
  candidate := private.city_next_candidate(p_country);
  select o.city_id into newest from public.city_opened o join public.city_cities c on c.country_code = o.country_code and c.city_id = o.city_id
   where o.country_code = p_country order by o.opened_at desc, c.population, o.city_id desc limit 1;
  if candidate.city_id is not null then
    town := jsonb_build_object('city', candidate.city_id, 'name', candidate.name, 'population', candidate.population,
      'places', (select sum(private.city_initial(p_country, candidate.city_id, k.area)) * private.city_num('lotsPerBlock')::int from public.city_area_kinds k));
  end if;
  return jsonb_build_object('cities', rows, 'candidate', town, 'newest', newest,
    'noticeDays', private.city_num('townNoticeDays')::int, 'busyPercent', private.city_num('cityBusyPercent')::int,
    'next', (select jsonb_build_object('name', c.name, 'opensAt', extract(epoch from n.opens_at))
      from public.city_next n join public.city_cities c on c.country_code = n.country_code and c.city_id = n.city_id where n.country_code = p_country));
end $$;

create or replace function public.city_admin_add(p_place text, p_kind text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); p public.city_places; new_id bigint; town text; opens timestamptz;
begin
  if p_kind is null or p_kind not in ('tram', 'park') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select q.* into p from public.city_places q join public.city_areas a on a.country_code = q.country_code and a.city_id = q.city_id and a.area = q.area
   where q.id = p_place and q.block < a.blocks;
  if not found then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_additions d join public.city_places o on o.id = d.place_id
       where d.kind = p_kind and o.country_code = p.country_code and o.city_id = p.city_id and o.area = p.area and o.block = p.block) then
    raise exception 'no_room' using errcode = 'P0001';
  end if;
  if p_kind = 'tram' then opens := now() + private.game_days(private.city_num('tramNoticeDays')::int); end if;
  insert into public.city_additions (country_code, city_id, place_id, kind, opens_at) values (p.country_code, p.city_id, p.id, p_kind, opens) returning id into new_id;
  select name into town from public.city_cities where country_code = p.country_code and city_id = p.city_id;
  perform private.city_announce(p.country_code, case p_kind when 'tram' then 'A new tram stop is coming' else 'A new park' end,
    case p_kind when 'tram' then town || ' opens a tram stop at ' || p.address || ' on ' || trim(to_char(opens at time zone 'UTC', 'FMDD Month')) || '.'
      else town || ' has a new park at ' || p.address || '.' end);
  perform private.city_admin_note(me, 'city_add', p.country_code, p.city_id, null, jsonb_build_object('id', new_id, 'kind', p_kind, 'address', p.address));
  perform private.push_city(p.country_code, p.city_id, 'town', 'add');
  return jsonb_build_object('id', new_id, 'placeID', p.id, 'kind', p_kind, 'address', p.address, 'opensAt', floor(extract(epoch from opens)));
end $$;
