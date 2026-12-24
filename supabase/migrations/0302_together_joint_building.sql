create table private.together_uses (kind text primary key, rate_use text not null, uses text[] not null, place_kind text not null);
insert into private.together_uses (kind, rate_use, uses, place_kind) values
  ('house', 'house', '{}', 'house'), ('apartments', 'house', '{}', 'house'), ('mansion', 'house', '{}', 'house'),
  ('hotel', 'hotel', '{hotel}', 'shopBuilding'), ('casino', 'hotel', '{shop}', 'shopBuilding'),
  ('restaurant', 'kitchen', '{kitchen,shop}', 'shopBuilding'), ('shop', 'shop', '{shop}', 'shopBuilding'), ('office', 'office', '{office}', 'office'),
  ('dataCentre', 'industrial', '{industrial,warehouse}', 'warehouse'), ('factory', 'industrial', '{industrial,warehouse}', 'warehouse'),
  ('warehouse', 'warehouse', '{warehouse}', 'warehouse'), ('farm', 'yard', '{yard}', 'farm'), ('parking', 'yard', '{parking,petrol,carlot}', 'shopBuilding');

create table private.city_ventures (
  id uuid primary key default gen_random_uuid(),
  place_id text not null references public.city_places (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  builder_id uuid not null references public.profiles (id) on delete cascade,
  lender_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null references private.together_uses (kind),
  floors int not null check (floors > 0),
  cost bigint not null check (cost > 0),
  builder_fee bigint not null check (builder_fee >= 0),
  land_value bigint not null check (land_value > 0),
  land_share int not null check (land_share > 0),
  builder_share int not null check (builder_share > 0),
  lender_share int not null check (lender_share > 0),
  builder_signed boolean not null default false,
  lender_signed boolean not null default false,
  held bigint not null default 0 check (held >= 0),
  status text not null default 'open' check (status in ('open', 'building', 'built', 'sold', 'cancelled')),
  sale_net bigint,
  owner_got bigint,
  builder_got bigint,
  lender_got bigint,
  created_at timestamptz not null default now(),
  ready_at timestamptz,
  built_at timestamptz,
  check (land_share + builder_share + lender_share = 100),
  check (owner_id <> builder_id and owner_id <> lender_id and builder_id <> lender_id)
);
create unique index city_ventures_active on private.city_ventures (place_id) where status in ('open', 'building', 'built');
create index city_ventures_owner on private.city_ventures (owner_id);
create index city_ventures_builder on private.city_ventures (builder_id);
create index city_ventures_lender on private.city_ventures (lender_id);
alter table private.together_uses enable row level security;
alter table private.city_ventures enable row level security;
revoke all on private.together_uses, private.city_ventures from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.city_build(text, text, integer)'::regprocedure);
  foreach a in array array['FUNCTION public.city_build(', 'uid uuid := private.require_player();', 'perform private.require_free(uid, ''trade'');'] loop
    if position(a in def) = 0 then raise exception 'city_build changed: %', a; end if;
  end loop;
  def := replace(def, 'FUNCTION public.city_build(', 'FUNCTION private.city_build_as(p_owner uuid, ');
  def := replace(def, 'uid uuid := private.require_player();', 'uid uuid := p_owner;');
  def := replace(def, 'perform private.require_free(uid, ''trade'');', '');
  execute def;
end $$;

create function private.venture_on(p_place text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.city_ventures where place_id = p_place and status in ('open', 'building', 'built'));
$$;

create function private.venture_json(uid uuid, v private.city_ventures) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', v.id, 'placeID', v.place_id, 'address', p.address, 'kind', v.kind, 'floors', v.floors, 'status', v.status,
      'cost', v.cost, 'builderFee', v.builder_fee, 'loan', v.cost + v.builder_fee, 'landValue', v.land_value,
      'landShare', v.land_share, 'builderShare', v.builder_share, 'lenderShare', v.lender_share,
      'owner', private.display_name(v.owner_id), 'builder', private.display_name(v.builder_id), 'lender', private.display_name(v.lender_id),
      'role', case uid when v.owner_id then 'owner' when v.builder_id then 'builder' else 'lender' end,
      'builderSigned', v.builder_signed, 'lenderSigned', v.lender_signed,
      'readyAt', extract(epoch from v.ready_at), 'sellToCityAt', extract(epoch from v.built_at + make_interval(days => private.city_num('ventureSellDays')::int)),
      'saleNet', v.sale_net, 'ownerGot', v.owner_got, 'builderGot', v.builder_got, 'lenderGot', v.lender_got)
    from public.city_places p where p.id = v.place_id;
$$;

create function private.venture_tell(v private.city_ventures, p_user uuid, p_title text, p_body text) returns void language sql security definer set search_path = '' as $$
  select private.city_note(p_user, 0, 'city_news', p_title, p_body, v.place_id, jsonb_build_object('tone', 'n', 'ventureID', v.id))
   where private.together_alive(p_user);
$$;

create function private.venture_cancel_one(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v private.city_ventures;
begin
  select * into v from private.city_ventures where id = p_id for update;
  if not found or v.status <> 'open' then return; end if;
  if exists (select 1 from public.profiles where id = v.owner_id) then update private.city_ventures set status = 'cancelled', held = 0 where id = v.id;
  else delete from private.city_ventures where id = v.id;
  end if;
  if v.held > 0 and private.together_alive(v.lender_id) then
    perform private.city_note(v.lender_id, v.held, 'property_release', 'Your loan money is back', 'The building plan was cancelled.', v.place_id, jsonb_build_object('tone', 'n', 'ventureID', v.id, 'amount', v.held));
  end if;
end $$;

create function private.venture_finish(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v private.city_ventures; p public.city_places; u private.together_uses; built_m2 bigint;
begin
  select * into v from private.city_ventures where id = p_id for update;
  if not found or v.status <> 'building' or v.ready_at > now() then return; end if;
  select * into p from public.city_places where id = v.place_id for update;
  select * into u from private.together_uses where kind = v.kind;
  built_m2 := p.land_m2 * 6 / 10 * v.floors;
  update public.city_places set floor_m2 = built_m2, floors = v.floors, kind = u.place_kind, uses = u.uses, base_price = base_price + v.cost,
    base_rent = greatest(base_rent, private.together_rent(p, built_m2, u.rate_use)) where id = p.id;
  update private.city_ventures set status = 'built', built_at = now(), held = 0 where id = v.id;
  perform private.city_note(v.builder_id, v.held, 'venture_fee', 'Building finished', 'Your builder fee for ' || p.address || '.', p.id, jsonb_build_object('tone', 'good', 'ventureID', v.id));
  perform private.venture_tell(v, v.owner_id, 'Building finished', p.address || ' can be put up for sale.');
  perform private.venture_tell(v, v.lender_id, 'Building finished', p.address || ' can be put up for sale.');
  perform private.together_event(p.id, 'building', v.owner_id);
  perform private.push_city(p.country_code, p.city_id, 'place', p.id);
end $$;

create function private.together_sale_pay(p_seller uuid, p public.city_places, p_net bigint, p_fee bigint) returns void language plpgsql security definer set search_path = '' as $$
declare v private.city_ventures; to_lender bigint; to_land bigint; rest bigint; to_builder bigint; to_cut bigint; to_owner bigint;
begin
  select * into v from private.city_ventures where place_id = p.id and status = 'built' for update;
  if not found then
    perform private.city_note(p_seller, p_net, 'city_sale', 'Place sold', 'Sold ' || p.address || '.', p.id, jsonb_build_object('release', p.id, 'tone', 'good', 'fee', p_fee));
    return;
  end if;
  to_lender := least(p_net, v.cost + v.builder_fee);
  to_land := least(p_net - to_lender, v.land_value);
  rest := p_net - to_lender - to_land;
  to_builder := rest * v.builder_share / 100;
  to_cut := rest * v.lender_share / 100;
  to_owner := to_land + rest - to_builder - to_cut;
  to_lender := to_lender + to_cut;
  update private.city_ventures set status = 'sold', sale_net = p_net, owner_got = to_owner, builder_got = to_builder, lender_got = to_lender where id = v.id;
  perform private.city_note(p_seller, to_owner, 'venture_share', 'Your share of the sale', 'Sold ' || p.address || '.', p.id, jsonb_build_object('release', p.id, 'tone', 'good', 'ventureID', v.id));
  if to_builder > 0 and private.together_alive(v.builder_id) then
    perform private.city_note(v.builder_id, to_builder, 'venture_share', 'Your share of the sale', 'Sold ' || p.address || '.', p.id, jsonb_build_object('tone', 'good', 'ventureID', v.id));
  end if;
  if to_lender > 0 and private.together_alive(v.lender_id) then
    perform private.city_note(v.lender_id, to_lender, 'venture_share', 'Loan and share paid back', 'Sold ' || p.address || '.', p.id, jsonb_build_object('tone', 'good', 'ventureID', v.id));
  end if;
end $$;

create function public.venture_offer(p_place text, p_kind text, p_floors int, p_builder uuid, p_lender uuid, p_land_share int, p_builder_share int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; u private.together_uses; v private.city_ventures; cost bigint; fee bigint;
  low int := private.city_num('ventureMinShare')::int;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into v from private.city_ventures where place_id = p_place and status in ('open', 'building', 'built');
  if found then
    if v.status = 'open' and (v.kind, v.floors, v.builder_id, v.lender_id, v.land_share, v.builder_share) = (p_kind, p_floors, p_builder, p_lender, p_land_share, p_builder_share) then
      return private.venture_json(uid, v);
    end if;
    raise exception 'venture_open' using errcode = 'P0001';
  end if;
  select * into p from public.city_places where id = p_place;
  if h.tenure <> 'own' or p.floor_m2 > 0 or h.built_kind is not null or h.item_id is not null or h.company_key is not null or h.ask_price is not null or h.arrears > 0 or h.source = 'saved' then
    raise exception 'unsuitable_place' using errcode = 'P0001';
  end if;
  select * into u from private.together_uses where kind = p_kind;
  if not found or p_floors is null or p_floors < 1 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_land_share is null or p_builder_share is null or p_land_share < low or p_builder_share < low or 100 - p_land_share - p_builder_share < low then
    raise exception 'invalid_shares' using errcode = 'P0001';
  end if;
  if p_builder is null or p_lender is null or p_builder = p_lender or not private.together_alive(p_builder) or not private.together_alive(p_lender)
     or private.is_computer(p_builder) or private.is_computer(p_lender) then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform private.sale_people(uid, p_builder);
  perform private.sale_people(uid, p_lender);
  if private.linked(p_builder, p_lender) or private.same_device(p_builder, p_lender) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  begin
    perform private.city_build_as(uid, p_place, p_kind, p_floors);
    raise exception 'together_probe' using errcode = 'P0001';
  exception when others then
    if sqlerrm <> 'together_probe' then raise; end if;
  end;
  cost := private.together_price(p, p.land_m2 * 6 / 10 * p_floors, u.rate_use);
  fee := cost * private.city_num('ventureFeePercent')::int / 100;
  insert into private.city_ventures (place_id, owner_id, builder_id, lender_id, kind, floors, cost, builder_fee, land_value, land_share, builder_share, lender_share)
    values (p_place, uid, p_builder, p_lender, p_kind, p_floors, cost, fee, p.base_price, p_land_share, p_builder_share, 100 - p_land_share - p_builder_share)
    returning * into v;
  perform private.venture_tell(v, p_builder, 'Build it together', private.display_name(uid) || ' asks you to build at ' || p.address || '.');
  perform private.venture_tell(v, p_lender, 'Build it together', private.display_name(uid) || ' asks you to lend for ' || p.address || '.');
  return private.venture_json(uid, v);
end $$;

create function public.venture_sign(p_key uuid, p_venture uuid, p_loan bigint, p_lender_share int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v private.city_ventures; done jsonb; total bigint; started jsonb; p public.city_places;
  args jsonb := jsonb_build_object('venture', p_venture, 'loan', p_loan, 'lenderShare', p_lender_share);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'venture_sign', args);
  if done is not null then return done; end if;
  select * into v from private.city_ventures where id = p_venture and uid in (builder_id, lender_id) for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if v.status <> 'open' or v.created_at < now() - make_interval(days => private.city_num('ventureOfferDays')::int) then raise exception 'closed' using errcode = 'P0001'; end if;
  total := v.cost + v.builder_fee;
  if p_loan is distinct from total or p_lender_share is distinct from v.lender_share then raise exception 'price_changed' using errcode = 'P0001', detail = total::text; end if;
  perform private.sale_people(v.owner_id, uid);
  if uid = v.lender_id then
    if v.lender_signed then raise exception 'already_signed' using errcode = 'P0001'; end if;
    if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
    if not private.city_can_pay(uid, total) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
    update private.city_ventures set lender_signed = true, held = total where id = v.id returning * into v;
    perform private.city_note(uid, -total, 'property_hold', 'Money held for a building', 'Loan held until the building is sold.', v.place_id, jsonb_build_object('tone', 'n', 'ventureID', v.id, 'amount', total));
  else
    if v.builder_signed then raise exception 'already_signed' using errcode = 'P0001'; end if;
    update private.city_ventures set builder_signed = true where id = v.id returning * into v;
  end if;
  if v.builder_signed and v.lender_signed then
    started := private.city_build_as(v.owner_id, v.place_id, v.kind, v.floors);
    select * into p from public.city_places where id = v.place_id;
    update private.city_ventures set status = 'building', held = v.builder_fee, ready_at = (select built_ready_at from public.city_holds where place_id = v.place_id) where id = v.id returning * into v;
    perform private.treasury_post(p.country_code, v.cost, 'venture_works', v.id::text);
    perform private.venture_tell(v, v.owner_id, 'Work has started', p.address || ' is being built.');
  end if;
  return private.city_remember(uid, p_key, 'venture_sign', args, private.venture_json(uid, v));
end $$;

create function public.venture_cancel(p_venture uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v private.city_ventures;
begin
  select * into v from private.city_ventures where id = p_venture and uid in (owner_id, builder_id, lender_id) for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if v.status not in ('open', 'cancelled') then raise exception 'binding' using errcode = 'P0001'; end if;
  perform private.venture_cancel_one(v.id);
  select * into v from private.city_ventures where id = p_venture;
  return private.venture_json(uid, v);
end $$;

create function public.venture_sell_city(p_key uuid, p_venture uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v private.city_ventures; done jsonb; p public.city_places; h public.city_holds; price bigint; args jsonb := jsonb_build_object('venture', p_venture);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'venture_sell_city', args);
  if done is not null then return done; end if;
  perform private.venture_finish(p_venture);
  select * into v from private.city_ventures where id = p_venture and uid in (owner_id, builder_id, lender_id) for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if v.status <> 'built' or v.built_at + make_interval(days => private.city_num('ventureSellDays')::int) > now() then raise exception 'not_yet' using errcode = 'P0001'; end if;
  select * into h from public.city_holds where place_id = v.place_id for update;
  select * into p from public.city_places where id = v.place_id;
  price := greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears);
  perform private.together_sale_pay(v.owner_id, p, price, 0);
  delete from public.city_holds where place_id = v.place_id;
  select * into v from private.city_ventures where id = p_venture;
  return private.city_remember(uid, p_key, 'venture_sell_city', args, private.venture_json(uid, v));
end $$;

create function public.venture_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r record;
begin
  for r in select id, status from private.city_ventures where uid in (owner_id, builder_id, lender_id) and status in ('open', 'building') loop
    if r.status = 'building' then perform private.venture_finish(r.id);
    elsif exists (select 1 from private.city_ventures where id = r.id and created_at < now() - make_interval(days => private.city_num('ventureOfferDays')::int)) then
      perform private.venture_cancel_one(r.id);
    end if;
  end loop;
  return coalesce((select jsonb_agg(private.venture_json(uid, v) order by v.created_at desc) from
    (select * from private.city_ventures where uid in (owner_id, builder_id, lender_id) order by created_at desc limit 30) v), '[]'::jsonb);
end $$;

create function private.venture_on_hold_gone() returns trigger language plpgsql security definer set search_path = '' as $$
declare v private.city_ventures; back bigint; p public.city_places;
begin
  for v in select * from private.city_ventures where place_id = old.place_id and status in ('open', 'building', 'built') for update loop
    if v.status = 'open' then
      perform private.venture_cancel_one(v.id);
      continue;
    end if;
    select * into p from public.city_places where id = old.place_id;
    back := v.held + least(greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100), v.cost);
    if exists (select 1 from public.profiles where id = v.owner_id) then update private.city_ventures set status = 'cancelled', held = 0, lender_got = back where id = v.id;
    else delete from private.city_ventures where id = v.id;
    end if;
    if back > 0 and private.together_alive(v.lender_id) then
      perform private.city_note(v.lender_id, back, 'property_release', 'Loan money back', 'The building plan ended: ' || p.address || '.', v.place_id, jsonb_build_object('tone', 'bad', 'ventureID', v.id, 'amount', back));
    end if;
  end loop;
  return old;
end $$;
create trigger venture_on_hold_gone before delete on public.city_holds for each row execute function private.venture_on_hold_gone();

do $$
declare def text; a text; f text; hit text;
begin
  def := pg_get_functiondef('public.city_buy(uuid, text, bigint)'::regprocedure);
  a := 'perform private.city_note(seller, price - fee, ''city_sale'', ''Place sold'', ''Sold '' || p.address || ''.'', p.id, jsonb_build_object(''release'', p.id, ''tone'', ''good'', ''fee'', fee));';
  if position(a in def) = 0 then raise exception 'city_buy changed: seller'; end if;
  execute replace(def, a, 'perform private.together_sale_pay(seller, p, price - fee, fee);');

  def := pg_get_functiondef('public.city_ask(text, bigint)'::regprocedure);
  a := 'update public.city_holds set ask_price = p_price';
  if position(a in def) = 0 then raise exception 'city_ask changed'; end if;
  execute replace(def, a, 'if private.venture_on(p_place) and p_price is not null then
    if not exists (select 1 from private.city_ventures where place_id = p_place and status = ''built'') then raise exception ''venture_open'' using errcode = ''P0001''; end if;
    if p_price - ceil(private.pm_fee(p_price))::bigint < (select cost + builder_fee from private.city_ventures where place_id = p_place and status = ''built'') then
      raise exception ''below_contract'' using errcode = ''P0001''; end if;
  end if;
  ' || a);

  def := pg_get_functiondef('public.city_give_up(uuid, text)'::regprocedure);
  a := 'if private.city_listed(uid, h.asset_kind, h.item_id)';
  if position(a in def) = 0 then raise exception 'city_give_up changed'; end if;
  execute replace(def, a, 'if private.venture_on(p.id) then raise exception ''venture_open'' using errcode = ''P0001''; end if;
  ' || a);

  def := pg_get_functiondef('public.city_use(text, text)'::regprocedure);
  a := 'update public.city_holds set company_key = p_company_key';
  if position(a in def) = 0 then raise exception 'city_use changed'; end if;
  execute replace(def, a, 'if p_company_key is not null and private.venture_on(p_place) then raise exception ''venture_open'' using errcode = ''P0001''; end if;
  ' || a);

  def := pg_get_functiondef('public.city_link(text, text, bigint)'::regprocedure);
  a := 'update public.city_holds set asset_kind = p_kind';
  if position(a in def) = 0 then raise exception 'city_link changed'; end if;
  execute replace(def, a, 'if private.venture_on(p_place) then raise exception ''venture_open'' using errcode = ''P0001''; end if;
  ' || a);

  def := pg_get_functiondef('public.city_build(text, text, integer)'::regprocedure);
  a := 'update public.city_holds set built_kind = p_kind';
  if position(a in def) = 0 then raise exception 'city_build changed: update'; end if;
  execute replace(def, a, 'if private.venture_on(p_place) then raise exception ''venture_open'' using errcode = ''P0001''; end if;
  ' || a);

  def := pg_get_functiondef('private.city_bill_one(text)'::regprocedure);
  a := 'elsif not private.city_listed(h.owner_id, h.asset_kind, h.item_id) then';
  if position(a in def) = 0 then raise exception 'city_bill_one changed: listed'; end if;
  execute replace(def, a, 'elsif not private.venture_on(h.place_id) and not private.city_listed(h.owner_id, h.asset_kind, h.item_id) then');
end $$;

revoke all on function private.city_build_as(uuid, text, text, integer), private.venture_on(text), private.venture_json(uuid, private.city_ventures), private.venture_tell(private.city_ventures, uuid, text, text),
  private.venture_cancel_one(uuid), private.venture_finish(uuid), private.together_sale_pay(uuid, public.city_places, bigint, bigint), private.venture_on_hold_gone() from public, anon, authenticated;
revoke execute on function public.venture_offer(text, text, int, uuid, uuid, int, int), public.venture_sign(uuid, uuid, bigint, int), public.venture_cancel(uuid), public.venture_sell_city(uuid, uuid), public.venture_mine() from public, anon, authenticated;
grant execute on function public.venture_offer(text, text, int, uuid, uuid, int, int), public.venture_sign(uuid, uuid, bigint, int), public.venture_cancel(uuid), public.venture_sell_city(uuid, uuid), public.venture_mine() to authenticated;
