create table public.landmarks (
  id uuid primary key default gen_random_uuid(),
  country_code text not null,
  city_id text not null,
  kind text not null check (kind in ('stadium', 'bridge', 'airport')),
  owner_id uuid references public.profiles (id) on delete set null,
  builder_name text not null,
  paid_stages int not null default 0 check (paid_stages >= 0),
  done_stages int not null default 0 check (done_stages >= 0),
  stage_paid_at timestamptz,
  due_since timestamptz,
  opened_at timestamptz,
  upkeep_until timestamptz,
  created_at timestamptz not null default now(),
  unique (country_code, city_id, kind),
  check (done_stages <= paid_stages)
);
create table public.landmark_payments (
  landmark_id uuid not null references public.landmarks (id) on delete cascade,
  stage int not null check (stage >= 0),
  payer_id uuid references public.profiles (id) on delete set null,
  payer_name text not null,
  amount bigint not null check (amount > 0),
  paid_at timestamptz not null default now(),
  primary key (landmark_id, stage)
);
create table public.landmark_supplies (
  id uuid primary key default gen_random_uuid(),
  landmark_id uuid not null references public.landmarks (id) on delete cascade,
  stage int not null check (stage >= 0),
  supplier_id uuid references public.profiles (id) on delete set null,
  name text not null,
  value bigint not null check (value > 0),
  large boolean not null default false,
  newcomer boolean not null default false,
  imported boolean not null default false,
  created_at timestamptz not null default now()
);
create index landmark_supplies_stage on public.landmark_supplies (landmark_id, stage);
create index landmark_supplies_supplier on public.landmark_supplies (supplier_id);
create index landmark_payments_payer on public.landmark_payments (payer_id);
create index landmarks_owner on public.landmarks (owner_id);
alter table public.landmarks enable row level security;
alter table public.landmark_payments enable row level security;
alter table public.landmark_supplies enable row level security;

create function private.landmark_stage_cost(k text, s int) returns bigint language sql stable security definer set search_path = '' as $$
  select case when s = private.late_num('lm.' || k || '.stages') - 1
    then private.late_num('lm.' || k || '.price') - private.late_num('lm.' || k || '.price') / private.late_num('lm.' || k || '.stages') * (private.late_num('lm.' || k || '.stages') - 1)
    else private.late_num('lm.' || k || '.price') / private.late_num('lm.' || k || '.stages') end;
$$;

create function private.landmark_material(k text, s int) returns bigint language sql stable security definer set search_path = '' as $$
  select private.landmark_stage_cost(k, s) * private.late_num('lm.materialPercent') / 100;
$$;

create function private.landmark_supplied(lm uuid, s int) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(value), 0)::bigint from public.landmark_supplies where landmark_id = lm and stage = s;
$$;

create function private.landmark_tick(p_id uuid) returns public.landmarks language plpgsql security definer set search_path = '' as $$
declare l public.landmarks; need bigint; got bigint; finished timestamptz; window_end timestamptz;
begin
  select * into l from public.landmarks where id = p_id for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.paid_stages = l.done_stages then return l; end if;
  need := private.landmark_material(l.kind, l.done_stages);
  got := private.landmark_supplied(l.id, l.done_stages);
  window_end := l.stage_paid_at + make_interval(days => private.late_num('lm.windowDays')::int);
  finished := l.stage_paid_at + make_interval(days => private.late_num('lm.stageDays')::int);
  if got < need then
    if now() < window_end then return l; end if;
    insert into public.landmark_supplies (landmark_id, stage, name, value, imported) values (l.id, l.done_stages, 'Import desk', need - got, true);
    finished := greatest(finished, window_end);
  else
    finished := greatest(finished, (select max(created_at) from public.landmark_supplies where landmark_id = l.id and stage = l.done_stages));
  end if;
  if now() < finished then return l; end if;
  update public.landmarks set done_stages = done_stages + 1,
      due_since = case when done_stages + 1 < private.late_num('lm.' || kind || '.stages') then finished end,
      opened_at = case when done_stages + 1 = private.late_num('lm.' || kind || '.stages') then finished end,
      upkeep_until = case when done_stages + 1 = private.late_num('lm.' || kind || '.stages') then finished + interval '30 days' end
    where id = l.id returning * into l;
  return l;
end $$;

create function private.landmark_charge(uid uuid, l public.landmarks) returns bigint language plpgsql security definer set search_path = '' as $$
declare cost bigint := private.landmark_stage_cost(l.kind, l.paid_stages);
begin
  insert into public.landmark_payments (landmark_id, stage, payer_id, payer_name, amount) values (l.id, l.paid_stages, uid, private.display_name(uid), cost);
  perform private.late_money(uid, -cost, 'landmark_stage', l.id::text, 'Stage ' || (l.paid_stages + 1) || ' of the ' || l.kind);
  update public.landmarks set paid_stages = paid_stages + 1, stage_paid_at = now(), due_since = null where id = l.id;
  return cost;
end $$;

create function private.landmark_builder(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_free(uid, 'trade');
  if private.is_new_player(uid) then raise exception 'too_new' using errcode = 'P0001'; end if;
end $$;

create function public.landmark_start(p_key uuid, p_country text, p_city text, p_kind text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('country', p_country, 'city', p_city, 'kind', p_kind); l public.landmarks; cost bigint;
begin
  perform private.landmark_builder(uid);
  done := private.late_replay(uid, p_key, 'landmark_start', args);
  if done is not null then return done; end if;
  if p_kind is null or p_kind not in ('stadium', 'bridge', 'airport') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.city_require_open(p_country, p_city);
  perform pg_advisory_xact_lock(hashtextextended('landmark:' || p_country || p_city || p_kind, 0));
  if exists (select 1 from public.landmarks where country_code = p_country and city_id = p_city and kind = p_kind) then raise exception 'landmark_taken' using errcode = 'P0001'; end if;
  insert into public.landmarks (country_code, city_id, kind, owner_id, builder_name) values (p_country, p_city, p_kind, uid, private.display_name(uid)) returning * into l;
  cost := private.landmark_charge(uid, l);
  return private.late_remember(uid, p_key, 'landmark_start', args, jsonb_build_object('id', l.id, 'charged', cost));
end $$;

create function private.landmark_pay_stage(uid uuid, p_key uuid, p_action text, p_id uuid, take boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare done jsonb; args jsonb := jsonb_build_object('id', p_id); l public.landmarks; cost bigint;
begin
  perform private.landmark_builder(uid);
  done := private.late_replay(uid, p_key, p_action, args);
  if done is not null then return done; end if;
  l := private.landmark_tick(p_id);
  if l.done_stages = private.late_num('lm.' || l.kind || '.stages') then raise exception 'already_built' using errcode = 'P0001'; end if;
  if l.paid_stages > l.done_stages then raise exception 'stage_in_progress' using errcode = 'P0001'; end if;
  if take then
    if l.owner_id = uid then raise exception 'own_landmark' using errcode = 'P0001'; end if;
    if l.due_since > now() - make_interval(days => (private.late_num('lm.freezeDays') + private.late_num('lm.takeoverDays'))::int) then
      raise exception 'not_free' using errcode = 'P0001';
    end if;
    update public.landmarks set owner_id = uid where id = l.id;
  end if;
  cost := private.landmark_charge(uid, l);
  return private.late_remember(uid, p_key, p_action, args, jsonb_build_object('id', l.id, 'charged', cost));
end $$;

create function public.landmark_pay(p_key uuid, p_id uuid) returns jsonb language sql security definer set search_path = '' as $$
  select private.landmark_pay_stage(private.require_player(), p_key, 'landmark_pay', p_id, false);
$$;

create function public.landmark_takeover(p_key uuid, p_id uuid) returns jsonb language sql security definer set search_path = '' as $$
  select private.landmark_pay_stage(private.require_player(), p_key, 'landmark_takeover', p_id, true);
$$;

create function public.landmark_supply(p_key uuid, p_id uuid, p_company_key text, p_value bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('id', p_id, 'company', p_company_key, 'value', p_value);
        l public.landmarks; company text; need bigint; room bigint; is_large boolean; fresh boolean;
begin
  perform private.require_free(uid, 'trade');
  done := private.late_replay(uid, p_key, 'landmark_supply', args);
  if done is not null then return done; end if;
  l := private.landmark_tick(p_id);
  if l.paid_stages = l.done_stages then raise exception 'no_open_stage' using errcode = 'P0001'; end if;
  if l.owner_id = uid or exists (select 1 from public.landmark_payments m where m.landmark_id = l.id and m.stage = l.done_stages and m.payer_id = uid) then
    raise exception 'own_landmark' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.landmark_payments m where m.landmark_id = l.id and m.stage = l.done_stages
              and (private.linked(uid, m.payer_id) or private.same_device(uid, m.payer_id)))
     or private.linked(uid, l.owner_id) or private.same_device(uid, l.owner_id) then
    raise exception 'linked_account' using errcode = 'P0001';
  end if;
  select c.name into company from public.companies_public c where c.owner_id = uid and c.company_key = p_company_key;
  if company is null then raise exception 'invalid_company' using errcode = 'P0001'; end if;
  is_large := (select count(*) from public.companies_public c where c.owner_id = uid) > private.late_num('lm.largeCompanies');
  fresh := private.is_new_player(uid);
  need := private.landmark_material(l.kind, l.done_stages);
  room := need - private.landmark_supplied(l.id, l.done_stages);
  room := least(room, need * private.late_num('lm.onePercent') / 100
    - coalesce((select sum(value) from public.landmark_supplies where landmark_id = l.id and stage = l.done_stages and supplier_id = uid), 0));
  if is_large then
    room := least(room, need * private.late_num('lm.largePercent') / 100
      - coalesce((select sum(value) from public.landmark_supplies where landmark_id = l.id and stage = l.done_stages and large), 0));
  end if;
  if not fresh then
    room := least(room, need - need * private.late_num('lm.newPercent') / 100
      - coalesce((select sum(value) from public.landmark_supplies where landmark_id = l.id and stage = l.done_stages and not newcomer), 0));
  end if;
  if p_value is null or p_value <= 0 or p_value > room then raise exception 'no_room' using errcode = 'P0001'; end if;
  insert into public.landmark_supplies (landmark_id, stage, supplier_id, name, value, large, newcomer) values (l.id, l.done_stages, uid, company, p_value, is_large, fresh);
  perform private.late_money(uid, p_value, 'landmark_supply', l.id::text, 'Materials delivered to the ' || l.kind);
  perform private.landmark_tick(l.id);
  return private.late_remember(uid, p_key, 'landmark_supply', args, jsonb_build_object('id', l.id, 'paid', p_value));
end $$;

create function public.landmark_upkeep(p_key uuid, p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('id', p_id); l public.landmarks; cost bigint;
begin
  perform private.require_free(uid, 'trade');
  done := private.late_replay(uid, p_key, 'landmark_upkeep', args);
  if done is not null then return done; end if;
  l := private.landmark_tick(p_id);
  if l.owner_id is distinct from uid then raise exception 'not_owner' using errcode = 'P0001'; end if;
  if l.opened_at is null then raise exception 'not_open' using errcode = 'P0001'; end if;
  if l.upkeep_until > now() + interval '60 days' then raise exception 'paid_ahead' using errcode = 'P0001'; end if;
  cost := private.late_num('lm.' || l.kind || '.upkeep');
  perform private.late_money(uid, -cost, 'landmark_upkeep', l.id::text, 'Upkeep of the ' || l.kind);
  update public.landmarks set upkeep_until = greatest(now(), upkeep_until) + interval '30 days' where id = l.id returning * into l;
  return private.late_remember(uid, p_key, 'landmark_upkeep', args, jsonb_build_object('id', l.id, 'charged', cost, 'paidUntil', l.upkeep_until));
end $$;

create function public.city_landmarks(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); one uuid;
begin
  for one in select id from public.landmarks where country_code = p_country and city_id = p_city and paid_stages > done_stages order by id loop
    perform private.landmark_tick(one);
  end loop;
  return coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'mine', coalesce(l.owner_id = uid, false), 'builder', l.builder_name,
      'owner', private.display_name(l.owner_id),
      'status', case when l.opened_at is not null then 'open' when l.paid_stages > l.done_stages then 'building'
        when l.due_since < now() - make_interval(days => (private.late_num('lm.freezeDays') + private.late_num('lm.takeoverDays'))::int) then 'takeover'
        when l.due_since < now() - make_interval(days => private.late_num('lm.freezeDays')::int) then 'frozen' else 'waiting' end,
      'stagesDone', l.done_stages, 'stages', private.late_num('lm.' || l.kind || '.stages'),
      'nextCost', case when l.paid_stages < private.late_num('lm.' || l.kind || '.stages') then private.landmark_stage_cost(l.kind, l.paid_stages) end,
      'materialNeeded', case when l.paid_stages > l.done_stages then private.landmark_material(l.kind, l.done_stages) end,
      'materialSupplied', case when l.paid_stages > l.done_stages then private.landmark_supplied(l.id, l.done_stages) end,
      'upkeep', private.late_num('lm.' || l.kind || '.upkeep'), 'upkeepPaid', coalesce(l.upkeep_until > now(), false), 'openedAt', l.opened_at,
      'wall', jsonb_build_object(
        'payers', coalesce((select jsonb_agg(distinct m.payer_name) from public.landmark_payments m where m.landmark_id = l.id), '[]'::jsonb),
        'suppliers', coalesce((select jsonb_agg(distinct s.name) from public.landmark_supplies s where s.landmark_id = l.id and not s.imported), '[]'::jsonb)))
      order by l.kind)
    from public.landmarks l where l.country_code = p_country and l.city_id = p_city), '[]'::jsonb);
end $$;

revoke all on function private.landmark_stage_cost(text, int), private.landmark_material(text, int), private.landmark_supplied(uuid, int), private.landmark_tick(uuid),
  private.landmark_charge(uuid, public.landmarks), private.landmark_builder(uuid), private.landmark_pay_stage(uuid, uuid, text, uuid, boolean) from public, anon, authenticated;
revoke execute on function public.landmark_start(uuid, text, text, text), public.landmark_pay(uuid, uuid), public.landmark_takeover(uuid, uuid),
  public.landmark_supply(uuid, uuid, text, bigint), public.landmark_upkeep(uuid, uuid), public.city_landmarks(text, text) from public, anon, authenticated;
grant execute on function public.landmark_start(uuid, text, text, text), public.landmark_pay(uuid, uuid), public.landmark_takeover(uuid, uuid),
  public.landmark_supply(uuid, uuid, text, bigint), public.landmark_upkeep(uuid, uuid), public.city_landmarks(text, text) to authenticated;
