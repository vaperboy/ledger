create or replace function private.city_service_anyone(j public.city_service_jobs) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
      from public.companies_public c
      join public.profiles f on f.id = c.owner_id
      join public.city_service_kinds k on k.kind = j.kind and k.trade = private.city_trade_id(c.trade)
     where c.owner_id is distinct from j.owner_id and c.country = (select country_code from public.city_places where id = j.place_id)
       and f.deleted_at is null
       and ((not f.is_bot and not private.is_computer(c.owner_id))
            or exists (select 1 from private.computer_players r where r.user_id = c.owner_id and r.resident and not r.paused))
       and not private.linked(j.owner_id, c.owner_id) and not private.is_blocked_between(j.owner_id, c.owner_id));
$$;

revoke all on function private.city_service_anyone(public.city_service_jobs) from public, anon, authenticated;

create or replace function private.city_service_job_json(j public.city_service_jobs) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', j.id, 'placeID', p.id, 'address', p.address, 'area', p.area, 'x', p.x, 'y', p.y, 'kind', j.kind, 'stage', j.stage,
    'government', j.owner_id is null, 'market', private.city_service_market(j.kind),
    'trades', (select jsonb_agg(k.trade order by k.trade) from public.city_service_kinds k where k.kind = j.kind),
    'openedAt', extract(epoch from j.opened_at), 'expiresAt', extract(epoch from j.expires_at),
    'poster', case when j.owner_id is null then null else private.display_name(j.owner_id) end,
    'tradeMarkets', (select jsonb_object_agg(k.trade, k.market) from public.city_service_kinds k where k.kind = j.kind),
    'nobody', case when j.owner_id = auth.uid() then not private.city_service_anyone(j) end)
  from public.city_places p where p.id = j.place_id;
$$;

create or replace function public.city_service_advertise(p_job uuid) returns bigint language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs; fee bigint := 0;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  j := private.city_service_my_job(uid, p_job);
  if j.stage = 'advertised' then return 0; end if;
  if private.city_service_anyone(j) then
    fee := greatest(1, round(private.city_service_market(j.kind) * private.city_num('serviceAdvertPercent') / 100));
    if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
    perform private.city_note(uid, -fee, 'city_service_advert', 'Job advertised', 'Fee for putting the job on the map.', j.id::text, jsonb_build_object('tone', 'n'));
  end if;
  update public.city_service_jobs set stage = 'advertised' where id = j.id;
  return fee;
end $$;
