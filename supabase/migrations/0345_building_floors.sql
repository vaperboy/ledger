create table private.building_layouts (
  place_id text primary key references public.city_places (id) on delete cascade,
  divided int[] not null default '{}',
  joined text unique references public.city_places (id) on delete cascade,
  check (joined is distinct from place_id)
);
create table private.building_floors (
  place_id text not null references public.city_places (id) on delete cascade,
  level int not null check (level >= 0),
  part int not null default 0 check (part in (0, 1)),
  landlord_id uuid not null references public.profiles (id) on delete cascade,
  ask_rent bigint check (ask_rent > 0),
  tenant_id uuid references public.profiles (id) on delete cascade,
  company_key text check (char_length(company_key) between 1 and 64),
  rent bigint not null default 0 check (rent >= 0),
  deposit bigint not null default 0 check (deposit >= 0),
  arrears bigint not null default 0 check (arrears >= 0),
  missed int not null default 0 check (missed >= 0),
  billed_until timestamptz,
  notice_at timestamptz,
  since timestamptz,
  primary key (place_id, level, part),
  check (tenant_id is null or (rent > 0 and billed_until is not null)),
  check (tenant_id is null or ask_rent is null),
  check (tenant_id is distinct from landlord_id)
);
create index building_floors_landlord on private.building_floors (landlord_id);
create index building_floors_tenant on private.building_floors (tenant_id);
create index building_floors_due on private.building_floors (billed_until) where tenant_id is not null;
create table private.building_works (
  place_id text primary key references public.city_places (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  floors int not null check (floors > 0),
  style text,
  cost bigint not null check (cost > 0),
  ready_at timestamptz not null
);
create index building_works_owner on private.building_works (owner_id);
alter table private.building_layouts enable row level security;
alter table private.building_floors enable row level security;
alter table private.building_works enable row level security;
revoke all on private.building_layouts, private.building_floors, private.building_works from public, anon, authenticated;

insert into public.city_rules (key, value) values
  ('floorRentLowPercent', 50), ('floorRentHighPercent', 150), ('floorShopPercent', 120), ('floorFlatPercent', 90),
  ('divideFeePercent', 1), ('joinFeePercent', 3), ('rebuildPercent', 50), ('rebuildDemolishPercent', 5),
  ('rebuildTallPercent', 3), ('rebuildTallFrom', 4), ('smallUnitPercent', 120), ('noticePeriods', 2)
on conflict (key) do nothing;

create function private.building_owned(uid uuid, p_place text) returns public.city_places language plpgsql security definer set search_path = '' as $$
declare p public.city_places;
begin
  perform private.city_user_lock(uid);
  p := private.city_lock_place(p_place);
  if not exists (select 1 from public.city_holds h where h.place_id = p.id and h.owner_id = uid and h.tenure = 'own') then raise exception 'not_owned' using errcode = 'P0001'; end if;
  if p.floor_m2 = 0 or p.floors = 0 then raise exception 'no_building' using errcode = 'P0001'; end if;
  return p;
end $$;

create function private.building_primary(p_place text) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select l.place_id from private.building_layouts l where l.joined = p_place), p_place);
$$;

create function private.building_area(p public.city_places, p_level int, p_part int) returns bigint language plpgsql stable security definer set search_path = '' as $$
declare l private.building_layouts; q public.city_places; m2 bigint; halves int := 1;
begin
  select * into l from private.building_layouts where place_id = p.id;
  if p_level < p.floors then m2 := case when p_level = 0 then p.floor_m2 - p.floor_m2 / p.floors * (p.floors - 1) else p.floor_m2 / p.floors end; else m2 := 0; end if;
  if l.joined is not null then
    select * into q from public.city_places where id = l.joined;
    if p_level < q.floors then m2 := m2 + case when p_level = 0 then q.floor_m2 - q.floor_m2 / q.floors * (q.floors - 1) else q.floor_m2 / q.floors end; end if;
  end if;
  if l.place_id is not null and p_level = any (l.divided) then halves := 2; end if;
  if m2 = 0 or p_part >= halves or p_part < 0 then raise exception 'invalid_floor' using errcode = 'P0001'; end if;
  return m2 / halves;
end $$;

create function private.building_fair(p public.city_places, p_level int, p_part int) returns bigint language plpgsql stable security definer set search_path = '' as $$
declare l private.building_layouts; q public.city_places; rent bigint := p.base_rent; m2 bigint := p.floor_m2; percent int := 100; top int := p.floors;
begin
  select * into l from private.building_layouts where place_id = p.id;
  if l.joined is not null then
    select * into q from public.city_places where id = l.joined;
    rent := rent + q.base_rent; m2 := m2 + q.floor_m2; top := greatest(top, q.floors);
  end if;
  if p_level = 0 then percent := private.city_num('floorShopPercent')::int; elsif p_level = top - 1 then percent := private.city_num('floorFlatPercent')::int; end if;
  return greatest(1, rent * private.building_area(p, p_level, p_part) / greatest(1, m2) * percent / 100
    * (case when p_level = any (coalesce(l.divided, '{}')) then private.city_num('smallUnitPercent')::int else 100 end) / 100);
end $$;

create function private.building_say(uid uuid, title text, body text, place text, tone text default 'n') returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_note(uid, 0, 'city_note', title, body, place, jsonb_build_object('tone', tone));
end $$;

create function private.building_vacate(f private.building_floors, why text) returns void language plpgsql security definer set search_path = '' as $$
declare back bigint := greatest(0, f.deposit - f.arrears); kept bigint := least(f.deposit, f.arrears); p public.city_places;
begin
  select * into p from public.city_places where id = f.place_id;
  delete from private.building_floors where place_id = f.place_id and level = f.level and part = f.part;
  if f.tenant_id is null then return; end if;
  perform private.city_note(f.tenant_id, back, 'city_floor_end', 'You left a floor', why || ': ' || p.address || '. Deposit returned.', p.id, jsonb_build_object('tone', 'n'));
  perform private.city_note(f.landlord_id, kept, 'city_floor_end', 'A floor is empty again', why || ': ' || p.address || '.', p.id, jsonb_build_object('tone', 'n'));
end $$;

create function private.building_bill_one(p_place text, p_level int, p_part int) returns void language plpgsql security definer set search_path = '' as $$
declare f private.building_floors; p public.city_places; owed bigint; n int := 0; lim int := private.city_num('missedPeriodsLimit')::int;
begin
  select * into f from private.building_floors where place_id = p_place and level = p_level and part = p_part for update;
  if not found or f.tenant_id is null then return; end if;
  select * into p from public.city_places where id = f.place_id;
  while f.billed_until <= now() and n < 12 loop
    exit when f.notice_at is not null and f.notice_at <= f.billed_until;
    owed := f.arrears + f.rent;
    if private.city_can_pay(f.tenant_id, owed) then
      perform private.city_note(f.tenant_id, -owed, 'city_floor_rent_paid', 'Floor rent paid', 'Rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', f.company_key));
      perform private.city_note(f.landlord_id, owed, 'city_floor_rent', 'Floor rent received', 'Rent from ' || private.display_name(f.tenant_id) || ', ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
      f.arrears := 0; f.missed := 0;
    else
      f.arrears := owed; f.missed := f.missed + 1;
      if f.missed < lim then
        perform private.building_say(f.tenant_id, case when f.missed = 1 then 'Rent was not paid' else 'Last warning about rent' end,
          'You owe rent for ' || p.address || '. After ' || lim || ' missed payments you lose the floor and the deposit covers the debt.', p.id, 'bad');
        perform private.building_say(f.landlord_id, 'A tenant did not pay', 'Rent for ' || p.address || ' is owed. Missed payments: ' || f.missed || ' of ' || lim || '.', p.id, 'bad');
      end if;
    end if;
    f.billed_until := f.billed_until + private.city_period();
    n := n + 1;
    update private.building_floors set arrears = f.arrears, missed = f.missed, billed_until = f.billed_until where place_id = f.place_id and level = f.level and part = f.part;
    exit when f.missed >= lim;
  end loop;
  if f.missed >= lim then perform private.building_vacate(f, 'Rent was not paid');
  elsif f.notice_at is not null and f.notice_at <= now() then perform private.building_vacate(f, 'The notice period ended');
  end if;
end $$;

create function private.building_finish(p_place text) returns void language plpgsql security definer set search_path = '' as $$
declare w private.building_works; p public.city_places; each_m2 bigint;
begin
  select * into w from private.building_works where place_id = p_place and ready_at <= now() for update;
  if not found then return; end if;
  delete from private.building_works where place_id = p_place;
  select * into p from public.city_places where id = p_place for update;
  each_m2 := p.floor_m2 / p.floors;
  update public.city_places set floors = w.floors, floor_m2 = p.floor_m2 + each_m2 * (w.floors - p.floors), style = coalesce(w.style, style),
    base_price = p.base_price + p.base_price * (w.floors - p.floors) / (p.floors * 2),
    base_rent = p.base_rent + p.base_rent * (w.floors - p.floors) / p.floors where id = p_place;
  if w.style is not null then update public.city_holds set style_id = w.style where place_id = p_place and owner_id = w.owner_id; end if;
  perform private.city_note(w.owner_id, 0, 'city_rebuilt', 'Your building is ready', p.address || ' now has ' || w.floors || ' floors.', p.id,
    jsonb_build_object('tone', 'good', 'floors', w.floors));
end $$;

create function private.building_tick(uid uuid default null) returns int language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select place_id, level, part from private.building_floors
            where tenant_id is not null and (billed_until <= now() or notice_at <= now()) and (uid is null or tenant_id = uid or landlord_id = uid)
            order by billed_until, place_id, level, part limit case when uid is null then 2000 else 60 end loop
    perform private.building_bill_one(r.place_id, r.level, r.part);
    n := n + 1;
  end loop;
  for r in select place_id from private.building_works where ready_at <= now() and (uid is null or owner_id = uid) order by ready_at, place_id limit 500 loop
    perform private.building_finish(r.place_id);
    n := n + 1;
  end loop;
  return n;
end $$;

create function private.building_on_holds() returns trigger language plpgsql security definer set search_path = '' as $$
declare f private.building_floors;
begin
  if tg_op = 'DELETE' then
    delete from private.building_works where place_id = old.place_id;
    for f in select * from private.building_floors where place_id = old.place_id loop
      perform private.building_vacate(f, 'The building changed hands');
    end loop;
    delete from private.building_layouts where place_id = old.place_id or joined = old.place_id;
    return old;
  end if;
  if new.owner_id <> old.owner_id then
    delete from private.building_works where place_id = new.place_id;
    for f in select * from private.building_floors where place_id = new.place_id loop
      if f.tenant_id is null or f.tenant_id = new.owner_id then perform private.building_vacate(f, 'The building changed hands');
      else
        update private.building_floors set landlord_id = new.owner_id where place_id = f.place_id and level = f.level and part = f.part;
        perform private.building_say(f.tenant_id, 'New landlord', 'The building you rent a floor in was sold.', f.place_id);
      end if;
    end loop;
    delete from private.building_layouts where joined = new.place_id or (place_id = new.place_id and joined is not null);
  end if;
  return new;
end $$;
create trigger building_on_holds_delete before delete on public.city_holds for each row execute function private.building_on_holds();
create trigger building_on_holds_owner after update of owner_id on public.city_holds for each row execute function private.building_on_holds();

revoke all on function private.building_owned(uuid, text), private.building_primary(text), private.building_area(public.city_places, int, int),
  private.building_fair(public.city_places, int, int), private.building_say(uuid, text, text, text, text), private.building_vacate(private.building_floors, text),
  private.building_bill_one(text, int, int), private.building_finish(text), private.building_tick(uuid), private.building_on_holds() from public, anon, authenticated;
