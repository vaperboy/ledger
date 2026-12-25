create or replace function public.road_start(p_key uuid, p_country text, p_city text, p_street text, p_kind text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); plan jsonb; pid uuid; p public.city_places; h public.city_holds; o record; free text; name text; need bigint; old private.road_projects;
begin
  if p_key is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('road:' || p_country || ':' || p_city, 0));
  select * into old from private.road_projects where key = p_key;
  if found then return jsonb_build_object('project', old.id, 'duplicate', true); end if;
  if exists (select 1 from private.road_projects j where j.country_code = p_country and j.city_id = p_city and j.street = p_street and j.status <> 'done') then
    raise exception 'road_busy' using errcode = 'P0001';
  end if;
  plan := private.road_plan_json(p_country, p_city, p_street, p_kind);
  need := (plan ->> 'works')::bigint + (plan ->> 'purchases')::bigint;
  if need > private.road_balance(p_country, p_city) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.road_projects (key, country_code, city_id, street, kind, room, works)
    values (p_key, p_country, p_city, p_street, p_kind, (plan ->> 'roomAfter')::int - (plan ->> 'room')::int, (plan ->> 'works')::bigint) returning id into pid;
  perform private.road_book(p_country, p_city, -(plan ->> 'works')::bigint, 'works', pid::text);
  name := substr(p_street, position(':' in p_street) + 1);
  for p in select c.* from jsonb_array_elements(plan -> 'places') with ordinality as j(v, i) join public.city_places c on c.id = j.v ->> 'placeID' order by j.i loop
    select * into h from public.city_holds where place_id = p.id for update;
    if not found then
      insert into private.road_taken (place_id, project_id) values (p.id, pid);
      continue;
    end if;
    select * into o from private.road_offer(p, h.tenure, h.deposit);
    free := private.road_free_place(p_country, p_city, p);
    insert into private.road_takings (project_id, place_id, owner_id, tenure, value, bonus, moving, total, free_place, deadline)
      values (pid, p.id, h.owner_id, h.tenure, o.value, o.bonus, o.moving, o.total, free, now() + make_interval(days => private.city_num('roadNoticeDays')::int));
    perform private.road_book(p_country, p_city, -o.total, 'purchase', pid::text);
    update public.city_holds set ask_price = null where place_id = p.id;
    perform private.road_tell(h.owner_id, 'The city needs ' || p.address,
      'For a road on ' || name || '. You have ' || private.city_num('roadNoticeDays')::int || ' real days: sell for ' || o.total || ' kr, or sue.', 'taking:' || pid || ':' || p.id, jsonb_build_object('place', p.id, 'tone', 'bad'));
  end loop;
  if not exists (select 1 from private.road_takings t where t.project_id = pid) then
    update private.road_projects set status = 'building', done_at = now() + make_interval(days => private.city_num('roadWorkDays')::int) where id = pid;
  end if;
  perform private.audit(uid, 'road_project', p_country || '.' || p_city || ':' || p_street, null, plan, p_kind);
  return jsonb_build_object('project', pid, 'duplicate', false);
end $$;
