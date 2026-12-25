insert into public.city_rules (key, value) values ('roadVehicleTaxYear', 3600) on conflict (key) do nothing;

create function private.road_scale(cc text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select cost_index from private.computer_player_countries where country_code = cc), 1);
$$;

create function private.road_vehicle_cap(uid uuid, cc text) returns bigint language sql stable security definer set search_path = '' as $$
  select ceil(private.city_num('roadVehicleTaxYear') * private.road_scale(cc) * 4 / 52 * 1.1
      * (select count(*) from public.player_holdings where owner_id = uid and kind = 'vehicle'))::bigint;
$$;
revoke all on function private.road_scale(text), private.road_vehicle_cap(uuid, text) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.road_vehicle_tax(text, text, bigint)'::regprocedure);
  a := 'if taken = 0 or not exists';
  if position(a in def) = 0 then raise exception 'road_vehicle_tax changed'; end if;
  execute replace(def, a, 'taken := least(taken, private.road_vehicle_cap(uid, p_country));
  ' || a);

  def := pg_get_functiondef('private.road_tolls(text, text)'::regprocedure);
  a := 'amount := r.vans * private.city_num(''roadTollDays'')::bigint * private.city_num(''roadTollPerTrip'')::bigint;';
  if position(a in def) = 0 then raise exception 'road_tolls changed'; end if;
  execute replace(def, a, 'amount := round(r.vans * private.city_num(''roadTollDays'')::bigint * private.city_num(''roadTollPerTrip'')::bigint * private.road_scale(cc))::bigint;');
end $$;
