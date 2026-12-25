create table private.economy (
  country_code text primary key references public.player_market_countries (code),
  step int not null default 0 check (step >= 0),
  phase text not null default 'steady' check (phase in ('boom', 'steady', 'slowdown', 'recession')),
  phase_left int not null check (phase_left >= 0),
  next_phase text check (next_phase in ('boom', 'steady', 'slowdown', 'recession')),
  demand numeric(8, 5) not null default 1 check (demand between 0.85 and 1.08),
  inflation numeric(8, 5) not null default 0.025 check (inflation between 0 and 0.1),
  base_rate numeric(8, 5) not null check (base_rate between 0 and 0.2),
  policy_rate numeric(8, 5) not null check (policy_rate between 0.0025 and 0.2),
  previous_rate numeric(8, 5) not null,
  rate_step int not null default 0,
  fx numeric(8, 5) not null default 1 check (fx between 0.9 and 1.1),
  unemployment numeric(8, 5) not null default 0.05 check (unemployment between 0.025 and 0.12),
  wage_index numeric(8, 5) not null default 1 check (wage_index between 0.97 and 1.08),
  sales_usual numeric(24, 2),
  wages_usual numeric(24, 2),
  build_usual numeric(24, 2),
  sales_ratio numeric(8, 5) not null default 1,
  wages_ratio numeric(8, 5) not null default 1,
  build_ratio numeric(8, 5) not null default 1,
  updated_at timestamptz not null default now()
);

create table private.economy_days (
  country_code text not null references private.economy (country_code) on delete cascade,
  step int not null,
  demand numeric(8, 5) not null,
  primary key (country_code, step)
);

create table private.economy_events (
  id bigint generated always as identity primary key,
  country_code text not null references private.economy (country_code) on delete cascade,
  kind text not null check (kind in ('drought', 'strike', 'shortage')),
  goods text[] not null,
  supply numeric(4, 3) not null check (supply between 0.4 and 1),
  starts_step int not null,
  ends_step int not null check (ends_step > starts_step)
);
create index economy_events_country on private.economy_events (country_code, ends_step);

alter table private.economy enable row level security;
alter table private.economy_days enable row level security;
alter table private.economy_events enable row level security;
revoke all on private.economy, private.economy_days, private.economy_events from public, anon, authenticated;

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('economy.min_players', 5, 1, 1000),
  ('economy.cap_sales_nok', 2000000, 0, 1000000000),
  ('economy.cap_wages_nok', 500000, 0, 1000000000),
  ('economy.cap_build_nok', 5000000, 0, 1000000000),
  ('economy.activity_pull', 0.03, 0, 0.05),
  ('economy.noise', 1, 0, 2),
  ('economy.event_chance', 0.01, 0, 1)
on conflict (key) do nothing;

insert into private.economy (country_code, phase_left, base_rate, policy_rate, previous_rate)
select c.code, 14 + floor(random() * 43)::int, v.rate, v.rate, v.rate
  from public.player_market_countries c
  join (values
    ('NO', 0.04), ('SE', 0.02), ('PL', 0.0575), ('LT', 0.0215), ('DE', 0.0215), ('UK', 0.0425), ('FR', 0.0215), ('ES', 0.0215), ('NL', 0.0215),
    ('US', 0.045), ('CA', 0.0275), ('AU', 0.0385), ('JP', 0.005), ('KR', 0.0275), ('BR', 0.105), ('CH', 0.0025), ('MX', 0.095), ('AE', 0.044),
    ('IT', 0.0215), ('DK', 0.0185), ('FI', 0.0215), ('IE', 0.0215), ('SG', 0.03)
  ) as v (code, rate) on v.code = c.code;

create function private.economy_signals() returns table (country_code text, signal text, total numeric, players int)
language sql stable security definer set search_path = '' as $$
  with raw as (
    select t.country_code, 'sales'::text as signal, t.buyer_id as user_id, t.total * private.market_fx(c.currency) as nok
      from public.player_market_trades t join public.player_market_countries c on c.code = t.country_code
     where t.kind = 'goods' and t.created_at > now() - interval '7 days' and t.buyer_id is not null and t.seller_id is not null
       and (private.is_computer(t.buyer_id) or private.is_computer(t.seller_id) or not private.linked(t.seller_id, t.buyer_id))
    union all
    select p.country_code, 'wages', h.owner_id, h.value * private.market_fx(c.currency)
      from public.player_holdings h
      join public.profiles p on p.id = h.owner_id
      join public.player_market_countries c on c.code = p.country_code
     where h.kind = 'employmentContract' and p.last_seen_at > now() - interval '7 days'
    union all
    select p.country_code, 'build', r.owner_id, r.value_nok
      from public.holding_registrations r join public.profiles p on p.id = r.owner_id
     where r.kind = 'building' and r.created_at > now() - interval '7 days'
  ), accounts as (
    select r.country_code, r.signal, coalesce(p.link_key, p.id::text) as who, sum(r.nok) as nok
      from raw r join public.profiles p on p.id = r.user_id
     group by 1, 2, 3
  )
  select a.country_code, a.signal, sum(least(a.nok, private.pm_num('economy.cap_' || a.signal || '_nok'))), count(*)::int
    from accounts a group by 1, 2;
$$;

create function private.economy_ratio(p_total numeric, p_usual numeric, p_players int) returns numeric
language sql stable security definer set search_path = '' as $$
  select case when coalesce(p_players, 0) < private.pm_num('economy.min_players') or coalesce(p_usual, 0) <= 0 then 1
              else least(1.5, greatest(0.5, p_total / p_usual)) end;
$$;

create function private.economy_next_phase(p_phase text, p_draw double precision) returns text language sql immutable set search_path = '' as $$
  select case p_phase
    when 'boom' then case when p_draw < 0.5 then 'steady' else 'slowdown' end
    when 'steady' then case when p_draw < 0.3 then 'boom' when p_draw < 0.7 then 'steady' else 'slowdown' end
    when 'slowdown' then case when p_draw < 0.35 then 'recession' else 'steady' end
    else case when p_draw < 0.8 then 'steady' else 'boom' end end;
$$;

create function private.economy_update() returns int language plpgsql security definer set search_path = '' as $$
declare
  e private.economy;
  noise numeric := private.pm_num('economy.noise');
  pull numeric := private.pm_num('economy.activity_pull');
  s record;
  sales numeric; wages numeric; build numeric; sales_p int; wages_p int; build_p int;
  target numeric; activity numeric; demand numeric; infl numeric; want numeric; rate numeric; jobs numeric; pay numeric; money numeric; money_name text;
  kind text; raws text[]; n int := 0; lead_in constant int := 3;
begin
  perform pg_advisory_xact_lock(hashtextextended('economy_update', 0));
  create temp table if not exists economy_now (country_code text, signal text, total numeric, players int) on commit drop;
  delete from economy_now;
  insert into economy_now select * from private.economy_signals();
  for e in select * from private.economy order by country_code for update loop
    select coalesce(max(total) filter (where signal = 'sales'), 0), coalesce(max(total) filter (where signal = 'wages'), 0),
           coalesce(max(total) filter (where signal = 'build'), 0), coalesce(max(players) filter (where signal = 'sales'), 0),
           coalesce(max(players) filter (where signal = 'wages'), 0), coalesce(max(players) filter (where signal = 'build'), 0)
      into sales, wages, build, sales_p, wages_p, build_p
      from economy_now where economy_now.country_code = e.country_code;
    e.sales_ratio := private.economy_ratio(sales, e.sales_usual, sales_p);
    e.wages_ratio := private.economy_ratio(wages, e.wages_usual, wages_p);
    e.build_ratio := private.economy_ratio(build, e.build_usual, build_p);
    e.step := e.step + 1;

    if e.phase_left > 0 then e.phase_left := e.phase_left - 1; end if;
    if e.next_phase is null and e.phase_left <= 14 then e.next_phase := private.economy_next_phase(e.phase, random()); end if;
    if e.phase_left = 0 then
      e.phase := coalesce(e.next_phase, 'steady');
      e.next_phase := null;
      e.phase_left := case e.phase when 'steady' then 21 + floor(random() * 36)::int when 'boom' then 15 + floor(random() * 28)::int
                                   else 15 + floor(random() * 14)::int end;
    end if;

    activity := least(pull, greatest(-pull, pull * ((e.sales_ratio + e.wages_ratio + e.build_ratio) / 3 - 1) * 2));
    target := case e.phase when 'boom' then 1.04 when 'steady' then 1 when 'slowdown' then 0.95 else 0.875 end + activity;
    demand := e.demand + least(0.01, greatest(-0.01, (target - e.demand) * 0.3)) + (random() - 0.5) * 0.004 * noise;
    e.demand := least(1.08, greatest(0.85, demand));
    infl := e.inflation + (0.025 + (e.demand - 1) * 0.15 - e.inflation) * 0.05 + (random() - 0.5) * 0.0012 * noise;
    e.inflation := least(0.1, greatest(0, infl));
    want := least(0.2, greatest(0.0025, e.base_rate + (e.inflation - 0.025) * 0.9 + (e.demand - 1) * 0.25));
    if abs(want - e.policy_rate) > 0.0035 and e.step - e.rate_step >= 7 then
      e.previous_rate := e.policy_rate;
      e.policy_rate := least(0.2, greatest(0.0025, e.policy_rate + case when want > e.policy_rate then 0.0025 else -0.0025 end));
      e.rate_step := e.step;
    end if;
    jobs := 0.05 - (e.demand - 1) * 0.35 - (e.wages_ratio - 1) * 0.02 - (e.build_ratio - 1) * 0.01;
    e.unemployment := least(0.12, greatest(0.025, e.unemployment + (jobs - e.unemployment) * 0.15));
    pay := 1 + (0.05 - e.unemployment) * 1.5;
    e.wage_index := least(1.08, greatest(0.97, e.wage_index + least(0.004, greatest(-0.004, pay - e.wage_index))));

    update private.economy set step = e.step, phase = e.phase, phase_left = e.phase_left, next_phase = e.next_phase, demand = e.demand,
        inflation = e.inflation, policy_rate = e.policy_rate, previous_rate = e.previous_rate, rate_step = e.rate_step,
        unemployment = e.unemployment, wage_index = e.wage_index, sales_ratio = e.sales_ratio, wages_ratio = e.wages_ratio, build_ratio = e.build_ratio,
        sales_usual = case when sales_p >= private.pm_num('economy.min_players') then coalesce(e.sales_usual + (sales - e.sales_usual) * 0.05, sales) else e.sales_usual end,
        wages_usual = case when wages_p >= private.pm_num('economy.min_players') then coalesce(e.wages_usual + (wages - e.wages_usual) * 0.05, wages) else e.wages_usual end,
        build_usual = case when build_p >= private.pm_num('economy.min_players') then coalesce(e.build_usual + (build - e.build_usual) * 0.05, build) else e.build_usual end,
        updated_at = now()
     where country_code = e.country_code;
    insert into private.economy_days (country_code, step, demand) values (e.country_code, e.step, e.demand)
      on conflict (country_code, step) do update set demand = excluded.demand;
    delete from private.economy_days d where d.country_code = e.country_code and d.step <= e.step - 60;

    delete from private.economy_events v where v.country_code = e.country_code and v.ends_step <= e.step;
    if not exists (select 1 from private.economy_events v where v.country_code = e.country_code) and random() < private.pm_num('economy.event_chance') then
      kind := (array['drought', 'strike', 'shortage'])[1 + floor(random() * 3)::int];
      select array_agg(g.good order by g.good) into raws from private.market_goods g where g.class = 'raw';
      insert into private.economy_events (country_code, kind, goods, supply, starts_step, ends_step)
        select e.country_code, kind,
               case kind when 'drought' then array['cocoa', 'cotton', 'grain', 'grapes', 'olives']
                         when 'strike' then (select array_agg(g.good order by g.good) from private.market_goods g where g.class = 'processed')
                         else array[raws[1 + floor(random() * cardinality(raws))::int]] end,
               case kind when 'strike' then 0.75 else 0.6 end,
               e.step + lead_in, e.step + lead_in + case kind when 'strike' then 7 + floor(random() * 8)::int else 14 + floor(random() * 15)::int end;
    end if;
    n := n + 1;
  end loop;

  for money_name in select distinct c.currency from public.player_market_countries c order by 1 loop
    select least(1.1, greatest(0.9, max(v.fx) + (1 - max(v.fx)) * 0.03 + (avg(v.policy_rate - v.base_rate)) * 0.05 + (random() - 0.5) * 0.006 * noise))
      into money from private.economy v join public.player_market_countries c on c.code = v.country_code where c.currency = money_name;
    update private.economy v set fx = money from public.player_market_countries c where c.code = v.country_code and c.currency = money_name;
  end loop;
  return n;
end $$;

create function private.economy_supply(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select min(v.supply) from private.economy_events v join private.economy e on e.country_code = v.country_code
                    where v.country_code = cc and g = any (v.goods) and e.step >= v.starts_step and e.step < v.ends_step), 1);
$$;

create function private.economy_households(cc text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select least(1.1, greatest(0.85, e.demand * (1 + (e.wages_ratio - 1) * 0.2))) from private.economy e where e.country_code = cc), 1);
$$;

create function private.economy_chain(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  with materials as (
    select sum(i.quantity * s.price) as now_cost, sum(i.quantity * s.base) as base_cost
      from private.computer_player_recipe_inputs i
      join private.goods_prices s on s.country_code = cc and s.good = i.input and s.price is not null and s.base is not null
     where i.output = g
  ), made as (
    select m.now_cost, m.base_cost, m.base_cost / nullif(m.base_cost + r.overhead_base, 0) as share
      from materials m join private.computer_player_recipes r on r.output = g
  ), fuel as (
    select coalesce((select s.price / nullif(s.base, 0) from private.goods_prices s where s.country_code = cc and s.good = 'fuel' and g <> 'fuel'), 1) as ratio
  )
  select case when position(':' in g) > 0 then 1 else least(1.3, greatest(0.85,
           1 + coalesce((select share * (now_cost / nullif(base_cost, 0) - 1) from made), 0) + 0.05 * ((select ratio from fuel) - 1))) end;
$$;

create function private.economy_moves(cc text) returns jsonb language sql stable security definer set search_path = '' as $$
  with priced as (
    select s.good, s.price, s.demand, s.supply,
           coalesce((select d.price from private.goods_price_days d where d.country_code = cc and d.good = s.good and d.day <= (now() at time zone 'utc')::date - 7 order by d.day desc limit 1),
                    (select d.price from private.goods_price_days d where d.country_code = cc and d.good = s.good order by d.day limit 1)) as before
      from private.goods_prices s
     where s.country_code = cc and s.price is not null and position(':' in s.good) = 0
  ), moved as (
    select p.*, round(p.price / nullif(p.before, 0) - 1, 4) as change from priced p
  ), top as (
    select * from moved where abs(coalesce(change, 0)) >= 0.02 order by abs(change) desc, good limit 3
  )
  select coalesce(jsonb_agg(jsonb_build_object('good', t.good, 'change', t.change, 'reason', why.reason, 'input', why.input) order by abs(t.change) desc, t.good), '[]'::jsonb)
    from top t
    left join lateral (
      select case
               when t.change > 0 and private.economy_supply(cc, t.good) < 1 then
                 (select v.kind from private.economy_events v join private.economy e on e.country_code = v.country_code
                   where v.country_code = cc and t.good = any (v.goods) and e.step >= v.starts_step and e.step < v.ends_step order by v.supply limit 1)
               when t.change > 0 and private.economy_chain(cc, t.good) > 1.02 then 'input_dearer'
               when t.change < 0 and private.economy_chain(cc, t.good) < 0.98 then 'input_cheaper'
               when t.change > 0 and t.demand > t.supply * 1.02 then 'short'
               when t.change < 0 and t.supply > t.demand * 1.02 then 'surplus'
             end as reason,
             (select i.input from private.computer_player_recipe_inputs i
                join private.goods_prices s on s.country_code = cc and s.good = i.input
               where i.output = t.good and s.base > 0 and (s.price / s.base - 1) * sign(t.change) > 0
               order by i.quantity * abs(s.price - s.base) desc, i.input limit 1) as input
    ) why on true;
$$;

create function public.world_economy() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object('countries', coalesce((
    select jsonb_agg(jsonb_build_object(
        'country', e.country_code, 'step', e.step, 'phase', e.phase, 'nextPhase', e.next_phase, 'stepsLeft', e.phase_left,
        'demand', e.demand, 'growth', coalesce(round(e.demand - (select d.demand from private.economy_days d where d.country_code = e.country_code and d.step <= e.step - 7 order by d.step desc limit 1), 5), 0),
        'inflation', e.inflation, 'policyRate', e.policy_rate, 'previousRate', e.previous_rate, 'fx', e.fx, 'unemployment', e.unemployment,
        'wageIndex', e.wage_index,
        'fuel', coalesce((select round(s.price / nullif(s.base, 0), 4) from private.goods_prices s where s.country_code = e.country_code and s.good = 'fuel'), 1),
        'history', coalesce((select jsonb_agg(d.demand order by d.step) from private.economy_days d where d.country_code = e.country_code and d.step > e.step - 52), '[]'::jsonb),
        'events', coalesce((select jsonb_agg(jsonb_build_object('kind', v.kind, 'goods', to_jsonb(v.goods), 'supply', v.supply,
                                     'startsIn', greatest(0, v.starts_step - e.step), 'stepsLeft', v.ends_step - greatest(e.step, v.starts_step)) order by v.id)
                              from private.economy_events v where v.country_code = e.country_code), '[]'::jsonb),
        'moves', private.economy_moves(e.country_code)) order by e.country_code)
      from private.economy e), '[]'::jsonb));
end $$;

do $$
declare
  body text := pg_get_functiondef('private.goods_market_update()'::regprocedure);
  computers text := 's.baseline * scale as computers,';
  supply text := 'e.supply + (1 - power(0.5, e.days / half)) * (e.computers + coalesce(t.supply, 0) - e.supply) as supply,';
  target text := 'private.market_target(x.base, ';
begin
  if position(computers in body) = 0 or position(supply in body) = 0 or position(target in body) = 0 then
    raise exception 'goods_market_update has changed: the economy could not be joined to it';
  end if;
  body := replace(body, computers, 's.baseline * scale * private.economy_households(s.country_code) as computers,');
  body := replace(body, supply, 'e.supply + (1 - power(0.5, e.days / half)) * (e.computers * private.economy_supply(e.country_code, e.good) + coalesce(t.supply, 0) - e.supply) as supply,');
  body := replace(body, target, 'private.market_target(x.base * private.economy_chain(x.country_code, x.good), ');
  execute body;
end $$;

do $$
declare
  jobs text := pg_get_functiondef('private.run_due_jobs()'::regprocedure);
  marker text := $a$      elsif j.name = 'goods_market' then perform private.goods_market_update();$a$;
begin
  if position(marker in jobs) = 0 then raise exception 'run_due_jobs has changed: the goods market branch was not found'; end if;
  execute replace(jobs, marker, marker || E'\n      elsif j.name = ''economy'' then perform private.economy_update();');
end $$;
insert into public.job_runs (name, every) values ('economy', interval '1 day') on conflict (name) do nothing;

revoke all on function private.economy_signals(), private.economy_ratio(numeric, numeric, int), private.economy_next_phase(text, double precision),
  private.economy_update(), private.economy_supply(text, text), private.economy_households(text), private.economy_chain(text, text), private.economy_moves(text)
  from public, anon, authenticated;
revoke execute on function public.world_economy() from public, anon, authenticated;
grant execute on function public.world_economy() to authenticated;
