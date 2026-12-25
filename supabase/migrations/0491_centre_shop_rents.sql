create table private.city_centre_rents (
  place_id text not null references private.city_centres (place_id) on delete cascade,
  unit int not null check (unit >= 0),
  rent bigint not null check (rent > 0),
  primary key (place_id, unit)
);
alter table private.city_centre_rents enable row level security;
revoke all on private.city_centre_rents from public, anon, authenticated;

do $$
declare def text; marker text;
begin
  def := pg_get_functiondef('private.centre_json(uuid, text)'::regprocedure);
  marker := '''rent'', coalesce(u.monthly_rent, case when n = 0 then c.anchor_rent else c.unit_rent end),';
  if position(marker in def) = 0 then raise exception 'centre_json changed'; end if;
  execute replace(def, marker, '''rent'', coalesce(u.monthly_rent, (select r.rent from private.city_centre_rents r where r.place_id = c.place_id and r.unit = n), case when n = 0 then c.anchor_rent else c.unit_rent end),
          ''suggested'', (select private.together_rent(p, case when n = 0 then c.anchor_m2 else c.unit_m2 end, ''shop'') from public.city_places p where p.id = c.place_id),');
  def := pg_get_functiondef('public.centre_rent(uuid, text, int, text, bigint)'::regprocedure);
  marker := 'rent := case when p_unit = 0 then c.anchor_rent else c.unit_rent end;';
  if position(marker in def) = 0 then raise exception 'centre_rent changed'; end if;
  execute replace(def, marker, 'rent := coalesce((select r.rent from private.city_centre_rents r where r.place_id = p_place and r.unit = p_unit), case when p_unit = 0 then c.anchor_rent else c.unit_rent end);');
end $$;

create function public.centre_set_rent(p_place text, p_unit int, p_rent bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c private.city_centres; p public.city_places; suggested bigint;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  if not exists (select 1 from public.city_holds where place_id = p_place and owner_id = uid) then raise exception 'not_held' using errcode = 'P0001'; end if;
  perform private.together_lock(p_place);
  select * into c from private.city_centres where place_id = p_place for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_unit is null or p_unit not between 0 and c.units - 1 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if exists (select 1 from private.city_centre_units where place_id = p_place and unit = p_unit) then raise exception 'place_taken' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  suggested := private.together_rent(p, case when p_unit = 0 then c.anchor_m2 else c.unit_m2 end, 'shop');
  if p_rent is null or not private.pm_in_band(p_rent, suggested) then
    raise exception 'outside_band' using errcode = 'P0001', detail = suggested::text;
  end if;
  insert into private.city_centre_rents (place_id, unit, rent) values (p_place, p_unit, p_rent)
    on conflict (place_id, unit) do update set rent = excluded.rent;
  perform private.push_city(p.country_code, p.city_id, 'place', p.id);
  return private.centre_json(uid, p_place);
end $$;
revoke execute on function public.centre_set_rent(text, int, bigint) from public, anon;
grant execute on function public.centre_set_rent(text, int, bigint) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('centre_set_rent', 20, 300, true, true)
on conflict (rpc) do nothing;
