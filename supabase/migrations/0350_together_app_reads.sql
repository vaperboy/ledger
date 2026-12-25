create function public.centre_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('placeID', u.place_id, 'unit', u.unit, 'companyKey', u.company_key, 'name', c.name,
        'owner', private.display_name(h.owner_id), 'address', p.address, 'country', p.country_code, 'city', p.city_id,
        'm2', case when u.unit = 0 then c.anchor_m2 else c.unit_m2 end, 'rent', u.monthly_rent, 'arrears', u.arrears,
        'occupied', (select count(*) from private.city_centre_units x where x.place_id = u.place_id),
        'anchored', exists (select 1 from private.city_centre_units x where x.place_id = u.place_id and x.unit = 0)) order by u.since, u.place_id)
    from private.city_centre_units u
    join private.city_centres c on c.place_id = u.place_id
    join public.city_holds h on h.place_id = u.place_id
    join public.city_places p on p.id = u.place_id
   where u.tenant_id = uid), '[]'::jsonb);
end $$;

create function public.centre_list(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.city_require_open(p_country, p_city);
  return coalesce((select jsonb_agg(jsonb_build_object('placeID', c.place_id, 'name', c.name, 'address', p.address, 'owner', private.display_name(h.owner_id),
        'mine', h.owner_id = uid, 'units', c.units, 'unitRent', c.unit_rent, 'anchorRent', c.anchor_rent,
        'occupied', (select count(*) from private.city_centre_units x where x.place_id = c.place_id),
        'anchored', exists (select 1 from private.city_centre_units x where x.place_id = c.place_id and x.unit = 0)) order by c.opened_at, c.place_id)
    from private.city_centres c
    join public.city_holds h on h.place_id = c.place_id
    join public.city_places p on p.id = c.place_id
   where p.country_code = p_country and p.city_id = p_city and not private.is_blocked_between(uid, h.owner_id)), '[]'::jsonb);
end $$;

create function public.venture_quote(p_place text, p_kind text, p_floors int, p_builder boolean default true) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; cost bigint; fee bigint;
begin
  perform private.require_free(uid, 'trade');
  select * into h from public.city_holds where place_id = p_place and owner_id = uid;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if h.tenure <> 'own' or p.floor_m2 > 0 or h.built_kind is not null or h.item_id is not null or h.company_key is not null or h.ask_price is not null or h.arrears > 0 or h.source = 'saved' then
    raise exception 'unsuitable_place' using errcode = 'P0001';
  end if;
  if private.venture_on(p_place) then raise exception 'venture_open' using errcode = 'P0001'; end if;
  if p_floors is null or p_floors < 1 or not exists (select 1 from private.together_uses where kind = p_kind) then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  begin
    perform private.city_build_as(uid, p_place, p_kind, p_floors);
    raise exception 'together_probe' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'together_probe' then raise; end if;
  end;
  cost := private.construction_cost(p.country_code, p_kind, p_floors);
  fee := case when coalesce(p_builder, true) then cost * private.city_num('ventureFeePercent')::int / 100 else 0 end;
  return jsonb_build_object('cost', cost, 'builderFee', fee, 'loan', cost + fee, 'landValue', p.base_price, 'feePercent', private.city_num('ventureFeePercent')::int);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('centre_mine', 30, 2000, false, false), ('centre_list', 30, 2000, false, false), ('venture_quote', 60, 2000, false, false)
on conflict (rpc) do nothing;

revoke execute on function public.centre_mine(), public.centre_list(text, text), public.venture_quote(text, text, int, boolean) from public, anon, authenticated;
grant execute on function public.centre_mine(), public.centre_list(text, text), public.venture_quote(text, text, int, boolean) to authenticated;

create or replace function private.venture_tell(v private.city_ventures, p_user uuid, p_title text, p_body text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null or not private.together_alive(p_user) then return; end if;
  perform private.city_note(p_user, 0, 'city_news', p_title, p_body, v.place_id, jsonb_build_object('tone', 'n', 'ventureID', v.id));
  if p_user is distinct from auth.uid() and not private.is_computer(p_user) then
    perform private.push_to(p_user, 'property', p_title, 'Open the map to see it.', 'venture:' || v.id || ':' || p_title, 'city');
  end if;
end $$;

create function private.centre_tenant_push() returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid;
begin
  select owner_id into owner from public.city_holds where place_id = new.place_id;
  if owner is not null and owner is distinct from auth.uid() and not private.is_computer(owner) then
    perform private.push_to(owner, 'property', 'A new tenant', 'Open the map to see your shopping centre.', 'centre:' || new.place_id || ':' || new.unit || ':' || extract(epoch from new.since)::bigint, 'city');
  end if;
  return new;
end $$;
create trigger centre_tenant_push after insert on private.city_centre_units for each row execute function private.centre_tenant_push();
revoke all on function private.centre_tenant_push() from public, anon, authenticated;

alter table private.city_ventures add column building_at timestamptz;

create function private.venture_started() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'building' and old.status <> 'building' then new.building_at := now(); end if;
  return new;
end $$;
create trigger venture_started before update on private.city_ventures for each row execute function private.venture_started();
revoke all on function private.venture_started() from public, anon, authenticated;

create or replace function private.venture_json(uid uuid, v private.city_ventures) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  return (select jsonb_build_object('id', v.id, 'placeID', v.place_id, 'address', p.address, 'kind', v.kind, 'floors', v.floors, 'status', v.status,
      'cost', v.cost, 'builderFee', v.builder_fee, 'loan', v.cost + v.builder_fee, 'landValue', v.land_value,
      'owner', private.display_name(v.owner_id), 'builder', private.display_name(v.builder_id), 'lender', private.display_name(v.lender_id),
      'role', case uid when v.owner_id then 'owner' when v.builder_id then 'builder' else 'lender' end,
      'builderSigned', v.builder_signed, 'lenderSigned', v.lender_signed,
      'fundingID', (select r.id from private.city_funding r where r.venture_id = v.id order by r.created_at desc limit 1),
      'readyAt', extract(epoch from v.ready_at), 'sellToCityAt', extract(epoch from v.built_at + make_interval(days => private.city_num('ventureSellDays')::int)),
      'buyOut', case when v.status = 'built' then (select s.to_builder + s.to_lender from private.venture_split(v, greatest(p.base_price, v.cost + v.builder_fee)) s) end,
      'closesAt', case when v.status = 'open' and v.lender_id is not null then extract(epoch from v.created_at + make_interval(days => private.city_num('ventureOfferDays')::int)) end,
      'buildingAt', extract(epoch from v.building_at), 'saleNet', v.sale_net, 'ownerGot', v.owner_got, 'builderGot', v.builder_got, 'lenderGot', v.lender_got)
    from public.city_places p where p.id = v.place_id);
end $$;
