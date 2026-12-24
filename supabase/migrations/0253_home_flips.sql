insert into public.player_market_rules (key, value, minimum, maximum) values
  ('flip.fee', 0.04, 0, 0.2),
  ('flip.inspect', 0.006, 0, 0.05),
  ('flip.window_days', 3, 1, 30),
  ('flip.active_max', 3, 1, 20),
  ('flip.buys_week', 5, 1, 50),
  ('flip.found_extra', 1.3, 1, 3),
  ('flip.paint_cost', 0.06, 0.01, 1),
  ('flip.kitchen_cost', 0.17, 0.01, 1),
  ('flip.full_cost', 0.38, 0.01, 1),
  ('flip.paint_add', 0.14, 0, 1),
  ('flip.kitchen_add', 0.33, 0, 1),
  ('flip.full_add', 0.5, 0, 1),
  ('flip.paint_weeks', 1, 1, 60),
  ('flip.kitchen_weeks', 3, 1, 60),
  ('flip.full_weeks', 7, 1, 60),
  ('flip.week_hours', 24, 0, 168),
  ('flip.damp_cost', 0.07, 0, 1),
  ('flip.wiring_cost', 0.06, 0, 1),
  ('flip.roof_cost', 0.11, 0, 1),
  ('flip.fault_chance', 0.3, 0, 1),
  ('flip.own_labour', 0.85, 0.5, 1),
  ('flip.player_labour', 0.97, 0.5, 1),
  ('flip.matching_trade', 0.9, 0.5, 1),
  ('flip.builder_profit', 0.3, 0, 0.6)
on conflict (key) do nothing;

create table private.home_flip_materials (
  level int not null check (level between 1 and 3),
  good text not null,
  weight numeric not null check (weight > 0 and weight <= 1),
  base_price numeric not null check (base_price > 0),
  primary key (level, good)
);
insert into private.home_flip_materials (level, good, weight, base_price) values
  (1, 'timber', 0.5, 950), (1, 'glass', 0.5, 780),
  (2, 'timber', 0.4, 950), (2, 'pipes', 0.35, 360), (2, 'wiring', 0.25, 480),
  (3, 'cement', 0.25, 280), (3, 'timber', 0.2, 950), (3, 'steel', 0.15, 2300), (3, 'glass', 0.15, 780), (3, 'wiring', 0.1, 480), (3, 'pipes', 0.15, 360)
on conflict (level, good) do nothing;

create table public.home_flips (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  design text not null references public.home_designs (design),
  district text not null check (district in ('Outskirts', 'Suburbs', 'Centre', 'Old town')),
  condition int not null check (condition between 0 and 100),
  design_value numeric(18, 2) not null check (design_value > 0),
  ceiling numeric(18, 2) not null check (ceiling > 0),
  price numeric(18, 2) not null check (price > 0),
  window_no bigint not null,
  slot int not null check (slot between 1 and 8),
  status text not null default 'offered' check (status in ('offered', 'owned', 'working', 'finished', 'sold')),
  inspected boolean not null default false,
  faults_known text[] not null default '{}',
  level int check (level between 1 and 3),
  contractor_id uuid references public.profiles (id) on delete set null,
  contractor_name text,
  jobs int not null default 0 check (jobs >= 0),
  extra_due numeric(18, 2) not null default 0 check (extra_due >= 0),
  spent numeric(18, 2) not null default 0 check (spent >= 0),
  sale numeric(18, 2) check (sale >= 0),
  started_at timestamptz,
  done_at timestamptz,
  bought_at timestamptz,
  sold_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index home_flips_offer on public.home_flips (owner_id, window_no, country_code, slot);
create index home_flips_owner on public.home_flips (owner_id, status);
create index home_flips_design on public.home_flips (design);
create index home_flips_contractor on public.home_flips (contractor_id) where contractor_id is not null;
alter table public.home_flips enable row level security;
revoke all on public.home_flips from anon, authenticated;

create table private.home_flip_faults (
  flip_id uuid primary key references public.home_flips (id) on delete cascade,
  faults text[] not null check (faults <@ array['damp', 'wiring', 'roof'])
);

create function private.home_flip_trade_fault(p_trade text) returns text language sql immutable set search_path = '' as $$
  select case p_trade when 'plumber' then 'damp' when 'electrician' then 'wiring' when 'construction' then 'roof' end;
$$;

create function private.home_flip_fault_cost(p_value numeric, p_fault text, p_found boolean, p_trade text) returns numeric language sql stable security definer set search_path = '' as $$
  select round(p_value * private.pm_num('flip.' || p_fault || '_cost')
    * case when p_found then private.pm_num('flip.found_extra') else 1 end
    * case when private.home_flip_trade_fault(p_trade) = p_fault then private.pm_num('flip.matching_trade') else 1 end);
$$;

create function private.home_flip_level(p_level int) returns text language sql immutable set search_path = '' as $$
  select case p_level when 1 then 'paint' when 2 then 'kitchen' when 3 then 'full' end;
$$;

create function private.home_flip_after(p_ceiling numeric, p_condition int, p_level int) returns numeric language sql stable security definer set search_path = '' as $$
  select least(p_ceiling, round(p_ceiling * (0.5 + p_condition * 0.004 + private.pm_num('flip.' || private.home_flip_level(p_level) || '_add'))));
$$;

create function private.home_flip_plan(p_value numeric, p_country text, p_level int, p_labour_factor numeric) returns jsonb language sql stable security definer set search_path = '' as $$
  with total as (select p_value * private.pm_num('flip.' || private.home_flip_level(p_level) || '_cost') as t),
  prices as (
    select m.good, m.weight, coalesce(b.price, m.base_price) as reference, coalesce(private.goods_price(p_country, m.good), b.price, m.base_price) as market
      from private.home_flip_materials m
      left join public.player_market_base_prices b on b.country_code = p_country and b.subject = 'good:' || m.good
     where m.level = p_level),
  goods as (
    select r.good, greatest(1, ceil(total.t * 0.4 * r.weight / r.reference)) as qty, least(r.reference * 2, greatest(r.reference * 0.5, r.market)) as unit
      from total, prices r),
  sum as (select round(sum(qty * unit)) as materials, jsonb_agg(jsonb_build_object('good', good, 'quantity', qty, 'cost', round(qty * unit)) order by good) as list from goods)
  select jsonb_build_object('level', p_level, 'weeks', private.pm_num('flip.' || private.home_flip_level(p_level) || '_weeks')::int,
    'materials', sum.list, 'materialsCost', sum.materials, 'labour', round(total.t * 0.6 * p_labour_factor),
    'total', sum.materials + round(total.t * 0.6 * p_labour_factor)) from sum, total;
$$;

create function private.home_flip_json(f public.home_flips) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare d public.home_designs; plans jsonb;
begin
  select * into d from public.home_designs where design = f.design;
  if f.status in ('offered', 'owned') then
    select jsonb_agg(p || jsonb_build_object('faultCost', k.cost, 'after', private.home_flip_after(f.ceiling, f.condition, n)) order by n) into plans
      from generate_series(1, 3) n,
      lateral (select private.home_flip_plan(f.design_value, f.country_code, n, 1) as p) x,
      lateral (select coalesce(sum(private.home_flip_fault_cost(f.design_value, u, false, null)), 0) as cost from unnest(f.faults_known) u) k;
  end if;
  return jsonb_build_object('id', f.id, 'design', f.design, 'title', d.title, 'countryCode', f.country_code, 'district', f.district, 'condition', f.condition,
    'price', f.price, 'ceiling', f.ceiling, 'status', f.status, 'inspected', f.inspected, 'inspectFee', round(f.design_value * private.pm_num('flip.inspect')),
    'faults', to_jsonb(f.faults_known), 'level', f.level, 'contractor', f.contractor_name, 'extraDue', f.extra_due, 'spent', f.spent, 'sale', f.sale,
    'secondsLeft', case when f.status = 'working' then greatest(0, ceil(extract(epoch from f.done_at - now()))) end,
    'sellFor', case when f.status = 'owned' then round(f.price * 0.9 * (1 - private.pm_num('flip.fee')))
                    when f.status = 'finished' then round(private.home_flip_after(f.ceiling, f.condition, f.level) * (1 - private.pm_num('flip.fee'))) end,
    'plans', coalesce(plans, '[]'::jsonb));
end $$;

create function private.home_flip_offers(uid uuid, p_country text) returns void language plpgsql security definer set search_path = '' as $$
declare w bigint := floor(extract(epoch from now()) / (86400 * private.pm_num('flip.window_days'))); ci numeric; d public.home_designs;
  s int; dist int; cond int; v numeric; ceil_value numeric; faults text[]; new_id uuid;
begin
  select cost_index into ci from private.computer_player_countries where country_code = p_country;
  if not found then raise exception 'invalid_home' using errcode = 'P0001'; end if;
  for s in 1..4 loop
    continue when exists (select 1 from public.home_flips where owner_id = uid and window_no = w and country_code = p_country and slot = s);
    select * into d from public.home_designs where split_part(design, '.', 1) = private.home_region(p_country)
      and case when s = 4 then class in ('villa', 'manor') else class in ('studio', 'flat', 'terraced', 'house') end order by random() limit 1;
    dist := 1 + floor(random() * 4)::int;
    cond := 20 + floor(random() * 31)::int;
    v := round(d.base_cost * ci);
    ceil_value := round(v * (array[1.0, 1.15, 1.3, 1.45])[dist]);
    insert into public.home_flips (owner_id, country_code, design, district, condition, design_value, ceiling, price, window_no, slot)
      values (uid, p_country, d.design, (array['Outskirts', 'Suburbs', 'Centre', 'Old town'])[dist], cond, v, ceil_value, round(ceil_value * (0.5 + cond * 0.004)), w, s)
      returning id into new_id;
    faults := array(select u from unnest(array['damp', 'wiring', 'roof']) u where random() < private.pm_num('flip.fault_chance'));
    insert into private.home_flip_faults (flip_id, faults) values (new_id, faults);
  end loop;
end $$;

create function private.home_flip_reveal(f public.home_flips) returns public.home_flips language plpgsql security definer set search_path = '' as $$
declare hidden text[]; trade text;
begin
  if f.status <> 'working' or now() < f.started_at + (f.done_at - f.started_at) / 2 then return f; end if;
  select array(select u from unnest(x.faults) u where not u = any(f.faults_known)) into hidden from private.home_flip_faults x where x.flip_id = f.id;
  if coalesce(cardinality(hidden), 0) = 0 then return f; end if;
  update public.home_flips set faults_known = f.faults_known || hidden,
    extra_due = f.extra_due + (select sum(private.home_flip_fault_cost(f.design_value, u, true, null)) from unnest(hidden) u)
   where id = f.id returning * into f;
  return f;
end $$;

create function private.home_flip_lock(uid uuid, p_flip uuid) returns public.home_flips language plpgsql security definer set search_path = '' as $$
declare f public.home_flips;
begin
  perform pg_advisory_xact_lock(hashtextextended('flip.' || uid::text, 0));
  select * into f from public.home_flips where id = p_flip and owner_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.home_flip_reveal(f);
end $$;

create function private.home_flip_charge(uid uuid, f public.home_flips, p_amount numeric, p_part text, p_label text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_amount <= 0 then return; end if;
  if not private.is_computer(uid) and private.money_balance(uid) < p_amount then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.settle(uid, -p_amount, private.wallet_currency(uid), 'home_flip_pay', f.id::text || ':' || p_part, p_label,
    jsonb_build_object('flipID', f.id, 'price', p_amount));
  update public.home_flips set spent = spent + p_amount where id = f.id;
end $$;

create function public.home_flips(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips; w bigint := floor(extract(epoch from now()) / (86400 * private.pm_num('flip.window_days')));
begin
  perform pg_advisory_xact_lock(hashtextextended('flip.' || uid::text, 0));
  perform private.home_flip_offers(uid, p_country);
  for f in select * from public.home_flips where owner_id = uid and status = 'working' for update loop perform private.home_flip_reveal(f); end loop;
  return jsonb_build_object(
    'offers', coalesce((select jsonb_agg(private.home_flip_json(x) order by x.slot) from public.home_flips x
                         where x.owner_id = uid and x.status = 'offered' and x.window_no = w and x.country_code = p_country), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(private.home_flip_json(x) order by (x.status = 'sold'), x.bought_at desc, x.id) from
                       (select * from public.home_flips where owner_id = uid and status <> 'offered' order by (status = 'sold'), bought_at desc limit 20) x), '[]'::jsonb));
end $$;

create function public.home_flip_inspect(p_flip uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips;
begin
  perform private.require_free(uid, 'trade');
  f := private.home_flip_lock(uid, p_flip);
  if f.inspected then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.status not in ('offered', 'owned') then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  perform private.home_flip_charge(uid, f, round(f.design_value * private.pm_num('flip.inspect')), 'inspect', 'Inspection');
  update public.home_flips set inspected = true, faults_known = (select faults from private.home_flip_faults where flip_id = f.id) where id = f.id returning * into f;
  return private.home_flip_json(f);
end $$;

create function public.home_flip_buy(p_flip uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips; w bigint := floor(extract(epoch from now()) / (86400 * private.pm_num('flip.window_days')));
begin
  perform private.require_free(uid, 'trade');
  f := private.home_flip_lock(uid, p_flip);
  if f.status <> 'offered' then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.window_no <> w then raise exception 'gone' using errcode = 'P0001'; end if;
  if (select count(*) from public.home_flips where owner_id = uid and status in ('owned', 'working', 'finished')) >= private.pm_num('flip.active_max') then
    raise exception 'too_many' using errcode = 'P0001';
  end if;
  if (select count(*) from public.home_flips where owner_id = uid and bought_at > now() - interval '7 days') >= private.pm_num('flip.buys_week') then
    raise exception 'sales_limit' using errcode = 'P0001';
  end if;
  perform private.home_flip_charge(uid, f, f.price, 'buy', 'Run-down home');
  update public.home_flips set status = 'owned', bought_at = now() where id = f.id returning * into f;
  return private.home_flip_json(f);
end $$;

create function public.home_flip_start(p_flip uuid, p_level int, p_contractor uuid default null, p_company text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips; c public.companies_public; factor numeric := 1; plan jsonb; known numeric; labour numeric; hours numeric;
begin
  perform private.require_free(uid, 'trade');
  f := private.home_flip_lock(uid, p_flip);
  if f.status = 'working' and f.level = p_level then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.status <> 'owned' or p_level is null or p_level not between 1 and 3 then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  if p_contractor is not null then
    select * into c from public.companies_public where owner_id = p_contractor and company_key = p_company
      and trade in ('construction', 'electrician', 'plumber') and country = f.country_code;
    if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
    if p_contractor = uid then factor := private.pm_num('flip.own_labour');
    else
      if private.linked(p_contractor, uid) or private.same_device(p_contractor, uid) then raise exception 'linked_account' using errcode = 'P0001'; end if;
      if private.is_blocked_between(p_contractor, uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
      factor := private.pm_num('flip.player_labour');
    end if;
  end if;
  plan := private.home_flip_plan(f.design_value, f.country_code, p_level, factor);
  select coalesce(sum(private.home_flip_fault_cost(f.design_value, u, false, c.trade)), 0) into known from unnest(f.faults_known) u;
  perform private.home_flip_charge(uid, f, (plan ->> 'total')::numeric + known, 'work:' || f.jobs, 'Renovation');
  labour := round((plan ->> 'labour')::numeric * private.pm_num('flip.builder_profit'));
  if p_contractor is not null and p_contractor <> uid then
    perform private.settle(p_contractor, labour, private.wallet_currency(p_contractor), 'home_flip_labour', f.id::text || ':labour:' || f.jobs,
      'Profit after wages, renovation for ' || private.display_name(uid), jsonb_build_object('flipID', f.id, 'price', labour));
  end if;
  hours := (plan ->> 'weeks')::numeric * private.pm_num('flip.week_hours');
  update public.home_flips set status = 'working', level = p_level, contractor_id = p_contractor, contractor_name = c.name, jobs = jobs + 1, extra_due = 0,
    started_at = now(), done_at = now() + hours * interval '1 hour' where id = f.id returning * into f;
  return private.home_flip_json(f);
end $$;

create function public.home_flip_stop(p_flip uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips;
begin
  f := private.home_flip_lock(uid, p_flip);
  if f.status = 'owned' then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.status <> 'working' then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  update public.home_flips set status = 'owned', level = null, contractor_id = null, contractor_name = null, extra_due = 0, started_at = null, done_at = null
   where id = f.id returning * into f;
  return private.home_flip_json(f);
end $$;

create function public.home_flip_finish(p_flip uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips;
begin
  perform private.require_free(uid, 'trade');
  f := private.home_flip_lock(uid, p_flip);
  if f.status = 'finished' then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.status <> 'working' then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  if now() < f.done_at then raise exception 'not_ready' using errcode = 'P0001'; end if;
  perform private.home_flip_charge(uid, f, f.extra_due, 'extra:' || f.jobs, 'Faults found during the work');
  update public.home_flips set status = 'finished', extra_due = 0 where id = f.id returning * into f;
  return private.home_flip_json(f);
end $$;

create function public.home_flip_sell(p_flip uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips; gross numeric; fee numeric;
begin
  perform private.require_free(uid, 'trade');
  f := private.home_flip_lock(uid, p_flip);
  if f.status = 'sold' then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.status not in ('owned', 'finished') then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  gross := case when f.status = 'finished' then private.home_flip_after(f.ceiling, f.condition, f.level) else round(f.price * 0.9) end;
  fee := round(gross * private.pm_num('flip.fee'));
  update public.home_flips set status = 'sold', sale = gross - fee, sold_at = now() where id = f.id returning * into f;
  perform private.settle(uid, gross - fee, private.wallet_currency(uid), 'home_flip_sale', f.id::text || ':sale', 'Home sold',
    jsonb_build_object('flipID', f.id, 'price', gross, 'fee', fee, 'spent', f.spent));
  return private.home_flip_json(f);
end $$;

create function public.home_flip_contractors(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('ownerID', x.owner_id, 'key', x.company_key, 'name', x.name, 'trade', x.trade, 'mine', x.owner_id = uid) order by (x.owner_id = uid) desc, x.name)
    from (select c.* from public.companies_public c join public.profiles p on p.id = c.owner_id and p.deleted_at is null
           where c.country = p_country and c.trade in ('construction', 'electrician', 'plumber')
             and (c.owner_id = uid or (not private.linked(c.owner_id, uid) and not private.is_blocked_between(c.owner_id, uid)))
           order by (c.owner_id = uid) desc, c.updated_at desc limit 20) x), '[]'::jsonb);
end $$;

do $$
declare f text;
begin
  foreach f in array array['home_flips(text)', 'home_flip_inspect(uuid)', 'home_flip_buy(uuid)', 'home_flip_start(uuid, int, uuid, text)', 'home_flip_stop(uuid)',
    'home_flip_finish(uuid)', 'home_flip_sell(uuid)', 'home_flip_contractors(text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on private.home_flip_faults, private.home_flip_materials from public, anon, authenticated;
revoke all on function private.home_flip_trade_fault(text), private.home_flip_fault_cost(numeric, text, boolean, text), private.home_flip_level(int),
  private.home_flip_after(numeric, int, int), private.home_flip_plan(numeric, text, int, numeric), private.home_flip_json(public.home_flips),
  private.home_flip_offers(uuid, text), private.home_flip_reveal(public.home_flips), private.home_flip_lock(uuid, uuid),
  private.home_flip_charge(uuid, public.home_flips, numeric, text, text) from public, anon, authenticated;
