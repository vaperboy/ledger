create or replace function private.city_service_job_json(j public.city_service_jobs) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', j.id, 'placeID', p.id, 'address', p.address, 'area', p.area, 'x', p.x, 'y', p.y, 'kind', j.kind, 'stage', j.stage,
    'government', j.owner_id is null, 'market', private.city_service_market(j.kind),
    'trades', (select jsonb_agg(k.trade order by k.trade) from public.city_service_kinds k where k.kind = j.kind),
    'openedAt', extract(epoch from j.opened_at), 'expiresAt', extract(epoch from j.expires_at),
    'poster', case when j.owner_id is null then null else private.display_name(j.owner_id) end)
  from public.city_places p where p.id = j.place_id;
$$;
