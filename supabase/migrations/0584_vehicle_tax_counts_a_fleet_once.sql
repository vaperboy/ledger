create function private.road_vehicle_left(uid uuid, cc text) returns bigint language sql stable security definer set search_path = '' as $$
  select greatest(0, private.road_vehicle_cap(uid, cc) - ceil(private.road_scale(cc) * coalesce(
      (select sum(l.amount / private.road_scale(l.country_code)) from private.road_ledger l
        where l.kind = 'vehicle_tax' and l.ref = uid::text and l.at > now() - make_interval(days => greatest(1, private.pm_num('lease.period_days')::int))), 0))::bigint);
$$;
revoke all on function private.road_vehicle_left(uuid, text) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.road_vehicle_tax(text, text, bigint)'::regprocedure);
  a := 'taken := least(taken, private.road_vehicle_cap(uid, p_country));';
  if position(a in def) = 0 then raise exception 'road_vehicle_tax changed'; end if;
  execute replace(def, a, 'perform pg_advisory_xact_lock(hashtext(''vehicle_tax:'' || uid::text));
  taken := least(taken, private.road_vehicle_left(uid, p_country));');
end $$;
