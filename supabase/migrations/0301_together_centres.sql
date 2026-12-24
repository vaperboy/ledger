create table private.city_centres (
  place_id text primary key references public.city_places (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  units int not null check (units > 1),
  unit_m2 int not null check (unit_m2 > 0),
  unit_rent bigint not null check (unit_rent > 0),
  anchor_m2 int not null check (anchor_m2 > 0),
  anchor_rent bigint not null check (anchor_rent > 0),
  opened_at timestamptz not null default now()
);
create table private.city_centre_units (
  place_id text not null references private.city_centres (place_id) on delete cascade,
  unit int not null check (unit >= 0),
  tenant_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null,
  monthly_rent bigint not null check (monthly_rent > 0),
  deposit bigint not null check (deposit >= 0),
  arrears bigint not null default 0 check (arrears >= 0),
  missed int not null default 0,
  billed_until timestamptz not null,
  since timestamptz not null default now(),
  primary key (place_id, unit),
  unique (tenant_id, company_key)
);
alter table private.city_centres enable row level security;
alter table private.city_centre_units enable row level security;
revoke all on private.city_centres, private.city_centre_units from public, anon, authenticated;

create function private.centre_json(uid uuid, p_place text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('placeID', c.place_id, 'name', c.name, 'owner', private.display_name(h.owner_id), 'mine', h.owner_id = uid,
    'anchored', exists (select 1 from private.city_centre_units u where u.place_id = c.place_id and u.unit = 0),
    'units', (select jsonb_agg(jsonb_build_object('unit', n, 'anchor', n = 0, 'm2', case when n = 0 then c.anchor_m2 else c.unit_m2 end,
          'rent', coalesce(u.monthly_rent, case when n = 0 then c.anchor_rent else c.unit_rent end), 'company', f.name, 'trade', private.city_trade_id(f.trade),
          'mine', coalesce(u.tenant_id = uid, false)) order by n)
        from generate_series(0, c.units - 1) n
        left join private.city_centre_units u on u.place_id = c.place_id and u.unit = n
        left join public.companies_public f on f.owner_id = u.tenant_id and f.company_key = u.company_key))
    from private.city_centres c join public.city_holds h on h.place_id = c.place_id where c.place_id = p_place;
$$;

create function private.centre_end(u private.city_centre_units, p_owner uuid, why text) returns bigint language plpgsql security definer set search_path = '' as $$
declare owed bigint := least(u.arrears, u.deposit); back bigint; p public.city_places;
begin
  back := u.deposit - owed;
  select * into p from public.city_places where id = u.place_id;
  delete from private.city_centre_units where place_id = u.place_id and unit = u.unit;
  if private.together_alive(u.tenant_id) then
    perform private.city_note(u.tenant_id, back, 'property_release', 'You left the shopping centre', why || ': ' || p.address || '.', u.place_id,
      jsonb_build_object('tone', 'n', 'companyKey', u.company_key, 'amount', back));
  end if;
  if owed > 0 and private.together_alive(p_owner) then
    perform private.city_note(p_owner, owed, 'centre_rent', 'Unpaid rent from a deposit', 'Deposit used at ' || p.address || '.', u.place_id, jsonb_build_object('tone', 'n'));
  end if;
  perform private.push_city(p.country_code, p.city_id, 'place', p.id);
  return back;
end $$;

create function public.centre_open(p_place text, p_name text, p_units int, p_unit_rent bigint, p_anchor_rent bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; area bigint; anchor int; each_unit int; label text := btrim(coalesce(p_name, ''));
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  if exists (select 1 from private.city_centres where place_id = p_place) then return private.centre_json(uid, p_place); end if;
  if h.tenure <> 'own' then raise exception 'not_owned' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  area := private.together_floor(p, h);
  if p.area not in (0, 4) or area < private.city_num('centreMinM2') then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
  if char_length(label) not between 1 and 40 or private.name_problem(label) is not null then raise exception 'invalid_name' using errcode = 'P0001'; end if;
  if p_units is null or p_units not between private.city_num('centreMinUnits')::int and private.city_num('centreMaxUnits')::int then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  anchor := area * private.city_num('centreAnchorPercent')::int / 100;
  each_unit := (area - anchor) / (p_units - 1);
  if each_unit < private.city_num('centreUnitM2') then raise exception 'too_many_units' using errcode = 'P0001'; end if;
  if p_unit_rent is null or p_anchor_rent is null or not private.pm_in_band(p_unit_rent, private.together_rent(p, each_unit, 'shop'))
     or not private.pm_in_band(p_anchor_rent, private.together_rent(p, anchor, 'shop')) then
    raise exception 'outside_band' using errcode = 'P0001', detail = private.together_rent(p, each_unit, 'shop') || ',' || private.together_rent(p, anchor, 'shop');
  end if;
  insert into private.city_centres (place_id, name, units, unit_m2, unit_rent, anchor_m2, anchor_rent) values (p_place, label, p_units, each_unit, p_unit_rent, anchor, p_anchor_rent);
  perform private.together_event(p_place, 'centre', uid);
  perform private.push_city(p.country_code, p.city_id, 'place', p.id);
  return private.centre_json(uid, p_place);
end $$;

create function public.centre_quote(p_place text, p_units int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; area bigint; anchor bigint; each_unit bigint;
begin
  select * into h from public.city_holds where place_id = p_place and owner_id = uid;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  area := private.together_floor(p, h);
  if h.tenure <> 'own' or p.area not in (0, 4) or area < private.city_num('centreMinM2') then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
  if p_units is null or p_units not between private.city_num('centreMinUnits')::int and private.city_num('centreMaxUnits')::int then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  anchor := area * private.city_num('centreAnchorPercent')::int / 100;
  each_unit := (area - anchor) / (p_units - 1);
  if each_unit < private.city_num('centreUnitM2') then raise exception 'too_many_units' using errcode = 'P0001'; end if;
  return jsonb_build_object('floorM2', area, 'units', p_units, 'unitM2', each_unit, 'unitRent', private.together_rent(p, each_unit, 'shop'),
    'anchorM2', anchor, 'anchorRent', private.together_rent(p, anchor, 'shop'));
end $$;

create function public.centre_read(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if exists (select 1 from public.city_holds where place_id = p_place and private.is_blocked_between(uid, owner_id)) then return null; end if;
  return private.centre_json(uid, p_place);
end $$;

create function public.centre_rent(p_key uuid, p_place text, p_unit int, p_company_key text, p_at_most bigint default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; c private.city_centres; done jsonb; kind text; rent bigint; dep bigint; fee bigint;
  args jsonb := jsonb_build_object('place', p_place, 'unit', p_unit, 'company', p_company_key, 'atMost', p_at_most);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'centre_rent', args);
  if done is not null then return done; end if;
  perform private.together_lock(p_place);
  select * into c from private.city_centres where place_id = p_place for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into h from public.city_holds where place_id = p_place for share;
  select * into p from public.city_places where id = p_place;
  perform private.sale_people(h.owner_id, uid);
  if p_unit is null or p_unit not between 0 and c.units - 1 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if exists (select 1 from private.city_centre_units where place_id = p_place and unit = p_unit) then raise exception 'place_taken' using errcode = 'P0001'; end if;
  select t.category into kind from public.companies_public f join public.city_trades t on t.trade = private.city_trade_id(f.trade) where f.owner_id = uid and f.company_key = p_company_key;
  if not found then raise exception 'unknown_company' using errcode = 'P0001'; end if;
  if kind not in ('shop', 'food', 'market', 'gym', 'leisure', 'clinic', 'office') or (p_unit = 0 and kind not in ('market', 'gym', 'leisure')) then
    raise exception 'unsuitable_place' using errcode = 'P0001';
  end if;
  if exists (select 1 from private.city_centre_units where tenant_id = uid and company_key = p_company_key)
     or exists (select 1 from public.city_holds where owner_id = uid and company_key = p_company_key) then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
  rent := case when p_unit = 0 then c.anchor_rent else c.unit_rent end;
  dep := rent * private.city_num('depositMonths')::bigint;
  if p_at_most is not null and rent > p_at_most then raise exception 'price_changed' using errcode = 'P0001', detail = rent::text; end if;
  if not private.city_can_pay(uid, rent + dep) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.city_centre_units (place_id, unit, tenant_id, company_key, monthly_rent, deposit, billed_until)
    values (p_place, p_unit, uid, p_company_key, rent, dep, now() + private.city_period());
  fee := ceil(private.pm_fee(rent))::bigint;
  perform private.city_note(uid, -dep, 'property_hold', 'Deposit held', 'Deposit for ' || c.name || '.', p_place, jsonb_build_object('tone', 'n', 'companyKey', p_company_key, 'amount', dep));
  perform private.city_note(uid, -rent, 'centre_rent', 'Rent paid', 'Rent at ' || c.name || '.', p_place, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  perform private.city_note(h.owner_id, rent - fee, 'centre_rent', 'A new tenant', 'Rent from ' || c.name || '.', p_place, jsonb_build_object('tone', 'good', 'fee', fee));
  perform private.together_event(p_place, 'opened', uid);
  perform private.push_city(p.country_code, p.city_id, 'place', p.id);
  return private.city_remember(uid, p_key, 'centre_rent', args, private.centre_json(uid, p_place) || jsonb_build_object('charged', rent + dep));
end $$;

create function public.centre_leave(p_place text, p_unit int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); u private.city_centre_units; owner uuid; back bigint;
begin
  perform private.together_lock(p_place);
  select * into u from private.city_centre_units where place_id = p_place and unit = p_unit and tenant_id = uid for update;
  if not found then return jsonb_build_object('placeID', p_place, 'returned', 0, 'repeated', true); end if;
  select owner_id into owner from public.city_holds where place_id = p_place;
  back := private.centre_end(u, owner, 'You gave the unit up');
  return jsonb_build_object('placeID', p_place, 'returned', back);
end $$;

create function public.centre_close(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.together_lock(p_place);
  if not exists (select 1 from public.city_holds where place_id = p_place and owner_id = uid) then raise exception 'not_held' using errcode = 'P0001'; end if;
  if exists (select 1 from private.city_centre_units where place_id = p_place) then raise exception 'has_tenants' using errcode = 'P0001'; end if;
  delete from private.city_centres where place_id = p_place;
  return jsonb_build_object('placeID', p_place, 'closed', true);
end $$;

create function private.centre_bill() returns int language plpgsql security definer set search_path = '' as $$
declare u private.city_centre_units; owner uuid; owed bigint; fee bigint; n int := 0; i int; lim int := private.city_num('missedPeriodsLimit')::int; c private.city_centres;
begin
  for u in select * from private.city_centre_units x where x.billed_until <= now()
              or not exists (select 1 from public.companies_public f where f.owner_id = x.tenant_id and f.company_key = x.company_key)
            order by x.billed_until limit 500 for update skip locked loop
    select owner_id into owner from public.city_holds where place_id = u.place_id;
    select * into c from private.city_centres where place_id = u.place_id;
    n := n + 1;
    if not exists (select 1 from public.companies_public f where f.owner_id = u.tenant_id and f.company_key = u.company_key) then
      perform private.centre_end(u, owner, 'The company is closed');
      continue;
    end if;
    i := 0;
    while u.billed_until <= now() and u.missed < lim and i < 12 loop
      owed := u.arrears + u.monthly_rent;
      if private.city_can_pay(u.tenant_id, owed) then
        fee := ceil(private.pm_fee(owed))::bigint;
        perform private.city_note(u.tenant_id, -owed, 'centre_rent', 'Rent paid', 'Rent at ' || c.name || '.', u.place_id, jsonb_build_object('tone', 'n', 'companyKey', u.company_key));
        perform private.city_note(owner, owed - fee, 'centre_rent', 'Rent received', 'Rent from ' || c.name || '.', u.place_id, jsonb_build_object('tone', 'good', 'fee', fee));
        u.arrears := 0; u.missed := 0;
      else
        u.arrears := owed; u.missed := u.missed + 1;
      end if;
      u.billed_until := u.billed_until + private.city_period();
      i := i + 1;
    end loop;
    update private.city_centre_units set arrears = u.arrears, missed = u.missed, billed_until = u.billed_until where place_id = u.place_id and unit = u.unit;
    if u.missed >= lim then perform private.centre_end(u, owner, 'Rent was not paid'); end if;
  end loop;
  return n;
end $$;

create function private.centre_on_hold_gone() returns trigger language plpgsql security definer set search_path = '' as $$
declare u private.city_centre_units;
begin
  for u in select * from private.city_centre_units where place_id = old.place_id for update loop
    perform private.centre_end(u, old.owner_id, 'The centre closed');
  end loop;
  delete from private.city_centres where place_id = old.place_id;
  return old;
end $$;
create trigger centre_on_hold_gone before delete on public.city_holds for each row execute function private.centre_on_hold_gone();

revoke all on function private.centre_json(uuid, text), private.centre_end(private.city_centre_units, uuid, text), private.centre_bill(), private.centre_on_hold_gone() from public, anon, authenticated;
revoke execute on function public.centre_open(text, text, int, bigint, bigint), public.centre_read(text), public.centre_quote(text, int), public.centre_rent(uuid, text, int, text, bigint), public.centre_leave(text, int), public.centre_close(text) from public, anon, authenticated;
grant execute on function public.centre_open(text, text, int, bigint, bigint), public.centre_read(text), public.centre_quote(text, int), public.centre_rent(uuid, text, int, text, bigint), public.centre_leave(text, int), public.centre_close(text) to authenticated;
