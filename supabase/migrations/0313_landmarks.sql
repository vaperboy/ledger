insert into private.funding_kinds (kind, label, target, min_pledge, open_days, work_days, on_place)
  select k.kind, k.label, private.late_num('lm.' || k.kind || '.price'), 10000, 364, private.late_num('lm.' || k.kind || '.stages') * private.late_num('lm.stageDays'), false
    from (values ('stadium', 'Stadium'), ('bridge', 'Bridge'), ('airport', 'Airport')) k(kind, label);

create table public.landmarks (
  id uuid primary key default gen_random_uuid(),
  country_code text not null,
  city_id text not null,
  kind text not null check (kind in ('stadium', 'bridge', 'airport')),
  funding_id uuid not null unique references private.city_funding (id),
  done_stages int not null default 0 check (done_stages >= 0),
  stage_started_at timestamptz not null default now(),
  opened_at timestamptz,
  upkeep_until timestamptz,
  created_at timestamptz not null default now(),
  unique (country_code, city_id, kind)
);
create table public.landmark_supplies (
  id uuid primary key default gen_random_uuid(),
  landmark_id uuid not null references public.landmarks (id) on delete cascade,
  stage int not null check (stage >= 0),
  supplier_id uuid references public.profiles (id) on delete set null,
  name text not null,
  value bigint not null check (value > 0),
  good text,
  quantity bigint check (quantity > 0),
  large boolean not null default false,
  newcomer boolean not null default false,
  imported boolean not null default false,
  created_at timestamptz not null default now()
);
create index landmark_supplies_stage on public.landmark_supplies (landmark_id, stage);
create index landmark_supplies_supplier on public.landmark_supplies (supplier_id);
create table private.landmark_goods (
  kind text not null check (kind in ('stadium', 'bridge', 'airport')),
  good text not null references private.market_goods (good),
  primary key (kind, good)
);
create index landmark_goods_good on private.landmark_goods (good);
insert into private.landmark_goods (kind, good) values
  ('stadium', 'steel'), ('stadium', 'cement'), ('stadium', 'timber'), ('stadium', 'glass'),
  ('bridge', 'steel'), ('bridge', 'cement'),
  ('airport', 'steel'), ('airport', 'cement'), ('airport', 'glass'), ('airport', 'wiring');
alter table private.landmark_goods enable row level security;
revoke all on private.landmark_goods from public, anon, authenticated;
create table private.delivered_out (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  good text not null,
  quantity bigint not null check (quantity > 0),
  primary key (owner_id, good)
);
alter table private.delivered_out enable row level security;
revoke all on private.delivered_out from public, anon, authenticated;

create function private.delivered_net(uid uuid, g text, reported numeric, held numeric) returns numeric language plpgsql security definer set search_path = '' as $$
declare gone bigint;
begin
  select quantity into gone from private.delivered_out where owner_id = uid and good = g;
  if not found then return reported; end if;
  if reported <= held then
    delete from private.delivered_out where owner_id = uid and good = g;
    return reported;
  end if;
  return greatest(held, reported - gone);
end $$;

do $$
declare def text := pg_get_functiondef('private.holdings_reconcile(uuid, jsonb)'::regprocedure);
        goods text := $a$h2.owner_id = uid and h2.kind = 'stockLot') x$a$; sum text := $a$allowed := phone_total + listed + pending;$a$;
begin
  if position(goods in def) = 0 or position(sum in def) = 0 then raise exception 'holdings_reconcile has changed'; end if;
  def := replace(def, goods, $a$h2.owner_id = uid and h2.kind = 'stockLot' union select d.good from private.delivered_out d where d.owner_id = uid) x$a$);
  execute replace(def, sum, $a$allowed := private.delivered_net(uid, g, phone_total + listed + pending, server_total);$a$);
end $$;
alter table public.landmarks enable row level security;
alter table public.landmark_supplies enable row level security;

create function private.landmark_from_funding() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.landmarks (country_code, city_id, kind, funding_id) values (new.country_code, new.city_id, new.kind, new.id) on conflict do nothing;
  return new;
end $$;
create trigger landmark_from_funding after update of status on private.city_funding for each row
  when (new.status = 'funded' and new.kind in ('stadium', 'bridge', 'airport')) execute function private.landmark_from_funding();

create function private.landmark_material(k text, s int) returns bigint language sql stable security definer set search_path = '' as $$
  select private.late_num('lm.' || k || '.price') / private.late_num('lm.' || k || '.stages') * private.late_num('lm.materialPercent') / 100;
$$;

create function private.landmark_quote(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(private.goods_price(cc, g),
    (select b.price * private.pm_num('goods.inflation') from public.player_market_base_prices b where b.country_code = cc and b.subject = private.market_subject(g)));
$$;

create function private.landmark_supplied(lm uuid, s int) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(value), 0)::bigint from public.landmark_supplies where landmark_id = lm and stage = s;
$$;

create function private.landmark_tick(p_id uuid) returns public.landmarks language plpgsql security definer set search_path = '' as $$
declare l public.landmarks; need bigint; got bigint; finished timestamptz; window_end timestamptz; stages int;
begin
  select * into l from public.landmarks where id = p_id for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  stages := private.late_num('lm.' || l.kind || '.stages');
  while l.done_stages < stages loop
    need := private.landmark_material(l.kind, l.done_stages);
    got := private.landmark_supplied(l.id, l.done_stages);
    window_end := l.stage_started_at + private.game_days(private.late_num('lm.windowDays')::int);
    finished := l.stage_started_at + private.game_days(private.late_num('lm.stageDays')::int);
    if got < need then
      exit when now() < window_end;
      insert into public.landmark_supplies (landmark_id, stage, name, value, imported) values (l.id, l.done_stages, 'Import desk', need - got, true);
      finished := window_end;
    else
      finished := greatest(finished, (select max(created_at) from public.landmark_supplies where landmark_id = l.id and stage = l.done_stages));
    end if;
    exit when now() < finished;
    update public.landmarks set done_stages = done_stages + 1, stage_started_at = finished,
        opened_at = case when done_stages + 1 = stages then finished end,
        upkeep_until = case when done_stages + 1 = stages then finished + private.game_days(28) end
      where id = l.id returning * into l;
  end loop;
  return l;
end $$;

create function private.landmark_backer(lm public.landmarks, uid uuid) returns text language sql stable security definer set search_path = '' as $$
  select case
    when exists (select 1 from private.city_pledges m where m.funding_id = lm.funding_id and m.refunded_at is null and m.funder_id = uid) then 'own_landmark'
    when exists (select 1 from private.city_pledges m where m.funding_id = lm.funding_id and m.refunded_at is null
                  and (private.linked(uid, m.funder_id) or private.same_device(uid, m.funder_id))) then 'linked_account' end;
$$;

create function public.landmark_supply(p_key uuid, p_id uuid, p_company_key text, p_good text, p_quantity bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('id', p_id, 'company', p_company_key, 'good', p_good, 'quantity', p_quantity);
        l public.landmarks; company text; need bigint; room bigint; is_large boolean; fresh boolean; refused text; unit numeric; worth bigint; free bigint;
begin
  perform private.require_free(uid, 'trade');
  done := private.late_replay(uid, p_key, 'landmark_supply', args);
  if done is not null then return done; end if;
  l := private.landmark_tick(p_id);
  if l.opened_at is not null then raise exception 'no_open_stage' using errcode = 'P0001'; end if;
  refused := private.landmark_backer(l, uid);
  if refused is not null then raise exception '%', refused using errcode = 'P0001'; end if;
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
  if not exists (select 1 from private.landmark_goods g where g.kind = l.kind and g.good = p_good) then raise exception 'not_needed' using errcode = 'P0001'; end if;
  unit := private.landmark_quote(l.country_code, p_good);
  if unit is null or p_quantity is null or p_quantity < 1 or p_quantity > 1000000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if floor(p_quantity * unit) > room or floor(p_quantity * unit) < 1 then raise exception 'no_room' using errcode = 'P0001'; end if;
  worth := floor(p_quantity * unit);
  perform 1 from public.player_holdings h where h.owner_id = uid and h.kind = 'stockLot' and h.good = p_good for update;
  free := coalesce((select sum(h.quantity) from public.player_holdings h where h.owner_id = uid and h.kind = 'stockLot' and h.good = p_good), 0)
        - coalesce((select sum(m.quantity) from public.player_market_listings m where m.seller_id = uid and m.status = 'live' and m.kind = 'goods' and m.good = p_good), 0);
  if p_quantity > free then raise exception 'not_held' using errcode = 'P0001'; end if;
  perform private.holding_take_stock(uid, p_good, p_quantity);
  insert into private.delivered_out as d (owner_id, good, quantity) values (uid, p_good, p_quantity)
    on conflict (owner_id, good) do update set quantity = d.quantity + excluded.quantity;
  insert into public.landmark_supplies (landmark_id, stage, supplier_id, name, value, good, quantity, large, newcomer)
    values (l.id, l.done_stages, uid, company, worth, p_good, p_quantity, is_large, fresh);
  perform private.late_money(uid, worth, 'landmark_supply', l.id::text, 'Materials delivered to the ' || l.kind);
  perform private.treasury_post(l.country_code, -worth, 'landmark_materials', l.id::text);
  perform private.landmark_tick(l.id);
  return private.late_remember(uid, p_key, 'landmark_supply', args, jsonb_build_object('id', l.id, 'paid', worth, 'good', p_good, 'quantity', p_quantity));
end $$;

create function public.landmark_upkeep(p_key uuid, p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('id', p_id); l public.landmarks; cost bigint;
begin
  perform private.require_free(uid, 'trade');
  done := private.late_replay(uid, p_key, 'landmark_upkeep', args);
  if done is not null then return done; end if;
  l := private.landmark_tick(p_id);
  if l.opened_at is null then raise exception 'not_open' using errcode = 'P0001'; end if;
  if l.upkeep_until > now() + private.game_days(56) then raise exception 'paid_ahead' using errcode = 'P0001'; end if;
  cost := private.late_num('lm.' || l.kind || '.upkeep');
  perform private.late_money(uid, -cost, 'landmark_upkeep', l.id::text, 'Upkeep of the ' || l.kind);
  update public.landmarks set upkeep_until = greatest(now(), upkeep_until) + private.game_days(28) where id = l.id returning * into l;
  return private.late_remember(uid, p_key, 'landmark_upkeep', args, jsonb_build_object('id', l.id, 'charged', cost, 'paidUntil', l.upkeep_until));
end $$;

create function public.landmarks_read(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); one uuid;
begin
  for one in select id from public.landmarks where country_code = p_country and city_id = p_city and opened_at is null order by id loop
    perform private.landmark_tick(one);
  end loop;
  return coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', case when l.opened_at is null then 'building' else 'open' end,
      'stagesDone', l.done_stages, 'stages', private.late_num('lm.' || l.kind || '.stages'),
      'materialNeeded', case when l.opened_at is null then private.landmark_material(l.kind, l.done_stages) end,
      'materialSupplied', case when l.opened_at is null then private.landmark_supplied(l.id, l.done_stages) end,
      'maySupply', private.landmark_backer(l, uid) is null,
      'materials', (select coalesce(jsonb_agg(jsonb_build_object('good', g.good, 'price', private.landmark_quote(l.country_code, g.good)) order by g.good), '[]'::jsonb)
        from private.landmark_goods g where g.kind = l.kind),
      'upkeep', private.late_num('lm.' || l.kind || '.upkeep'), 'upkeepPaid', coalesce(l.upkeep_until > now(), false), 'openedAt', l.opened_at,
      'funders', (select coalesce(jsonb_agg(jsonb_build_object('name', case when x.funder_id is not null then private.display_name(x.funder_id) end, 'amount', x.amount, 'mine', coalesce(x.funder_id = uid, false), 'state', x.funder_id is null) order by x.amount desc, x.first), '[]'::jsonb)
        from (select funder_id, sum(amount)::bigint as amount, min(id) as first from private.city_pledges where funding_id = l.funding_id and refunded_at is null group by funder_id) x),
      'suppliers', coalesce((select jsonb_agg(distinct s.name) from public.landmark_supplies s where s.landmark_id = l.id and not s.imported), '[]'::jsonb))
      order by l.kind)
    from public.landmarks l where l.country_code = p_country and l.city_id = p_city), '[]'::jsonb);
end $$;

revoke all on function private.landmark_from_funding(), private.landmark_material(text, int), private.landmark_quote(text, text), private.delivered_net(uuid, text, numeric, numeric), private.landmark_supplied(uuid, int), private.landmark_tick(uuid),
  private.landmark_backer(public.landmarks, uuid) from public, anon, authenticated;
revoke execute on function public.landmark_supply(uuid, uuid, text, text, bigint), public.landmark_upkeep(uuid, uuid), public.landmarks_read(text, text) from public, anon, authenticated;
grant execute on function public.landmark_supply(uuid, uuid, text, text, bigint), public.landmark_upkeep(uuid, uuid), public.landmarks_read(text, text) to authenticated;
