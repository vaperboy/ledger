insert into public.city_rules (key, value) values ('spaceM2', 250), ('warehouseFloorM2', 1500) on conflict (key) do nothing;

create or replace function private.warehouse_floor_m2(p_place text) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce((select case when h.built_floors is not null and p.kind = 'emptyPlot' then h.built_floors * private.city_num('warehouseFloorM2')::bigint
                               when p.floor_m2 > 0 then p.floor_m2
                               else p.land_m2 end
                     from public.city_places p left join public.city_holds h on h.place_id = p.id where p.id = p_place), 0);
$$;

create or replace function private.warehouse_slots(p_place text) returns int language sql stable security definer set search_path = '' as $$
  select least(private.city_num('spaceSlots'), floor(private.warehouse_floor_m2(p_place) / private.city_num('spaceM2')))::int;
$$;
revoke all on function private.warehouse_floor_m2(text), private.warehouse_slots(text) from public, anon, authenticated;

do $$
declare
  def text;
  change record;
begin
  for change in select * from (values
    ('public.warehouse_space_take(uuid)', $a$private.city_num('spaceSlots')$a$, $a$private.warehouse_slots(w.place_id)$a$),
    ('public.warehouse_space_offer(text,bigint)', $a$if p_price is null$a$, $a$if private.warehouse_slots(p_place) = 0 then raise exception 'too_small' using errcode = 'P0001'; end if;
  if p_price is null$a$),
    ('private.warehouse_space_json(public.warehouse_spaces,uuid)', $a$'slots', private.city_num('spaceSlots'),$a$,
      $a$'slots', private.warehouse_slots(p.id), 'floorM2', private.warehouse_floor_m2(p.id), 'spaceM2', private.city_num('spaceM2'),$a$),
    ('public.goods_deal_inbox()', $a$'rentedCountries',$a$, $a$'rentedOutM2', coalesce((select jsonb_object_agg(o.place_id, o.taken * private.city_num('spaceM2')) from (
      select w.place_id, count(*) as taken from public.warehouse_spaces w join public.warehouse_tenants t on t.space_id = w.id
       where w.owner_id = uid and w.status = 'open' group by w.place_id) o), '{}'::jsonb),
    'rentedCountries',$a$)
  ) as v (signature, marker, replacement) loop
    def := pg_get_functiondef(change.signature::regprocedure);
    if position(change.replacement in def) > 0 then continue; end if;
    if position(change.marker in def) = 0 then raise exception '% has changed', change.signature; end if;
    execute replace(def, change.marker, change.replacement);
  end loop;
end $$;
