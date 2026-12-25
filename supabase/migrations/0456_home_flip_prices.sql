create function private.home_flip_worker(uid uuid, p_country text, p_contractor uuid, p_company text, out factor numeric, out trade text, out name text)
language plpgsql stable security definer set search_path = '' as $$
declare c public.companies_public;
begin
  factor := 1;
  if p_contractor is null then return; end if;
  select * into c from public.companies_public x where x.owner_id = p_contractor and x.company_key = p_company
    and x.trade in ('construction', 'electrician', 'plumber') and x.country = p_country;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_contractor = uid then factor := private.pm_num('flip.own_labour');
  else
    if private.linked(p_contractor, uid) or private.same_device(p_contractor, uid) then raise exception 'linked_account' using errcode = 'P0001'; end if;
    if private.is_blocked_between(p_contractor, uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
    factor := private.pm_num('flip.player_labour');
  end if;
  trade := c.trade;
  name := c.name;
end $$;
revoke all on function private.home_flip_worker(uuid, text, uuid, text) from public, anon, authenticated;

create or replace function public.home_flip_start(p_flip uuid, p_level int, p_contractor uuid default null, p_company text default null, p_warehouse boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips; w record; factor numeric; plan jsonb; known numeric; labour numeric; hours numeric; m jsonb; used jsonb := '[]'::jsonb; off numeric := 0; basis numeric := 0; have bigint; take bigint; worth numeric;
begin
  perform private.require_free(uid, 'trade');
  f := private.home_flip_lock(uid, p_flip);
  if f.status = 'working' and f.level = p_level then return private.home_flip_json(f) || jsonb_build_object('duplicate', true); end if;
  if f.status <> 'owned' or p_level is null or p_level not between 1 and 3 then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  select * into w from private.home_flip_worker(uid, f.country_code, p_contractor, p_company);
  factor := w.factor;
  plan := private.home_flip_plan(f.design_value, f.country_code, p_level, factor);
  select coalesce(sum(private.home_flip_fault_cost(f.design_value, u, false, w.trade)), 0) into known from unnest(f.faults_known) u;
  if coalesce(p_warehouse, false) then
    if f.country_code is distinct from (select country_code from public.profiles where id = uid) then raise exception 'warehouse_abroad' using errcode = 'P0001'; end if;
    for m in select * from jsonb_array_elements(plan -> 'materials') loop
      select coalesce(sum(quantity), 0), coalesce(sum(value) / nullif(sum(quantity), 0), 0) into have, worth
        from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = m ->> 'good' and trade_id is null;
      have := have - coalesce((select sum(l.quantity) from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.kind = 'goods' and l.good = m ->> 'good'), 0);
      take := least(greatest(have, 0), (m ->> 'quantity')::numeric)::bigint;
      if exists (select 1 from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = m ->> 'good' and trade_id is not null) then take := 0; end if;
      continue when take <= 0;
      perform private.holding_take_stock(uid, m ->> 'good', take);
      used := used || jsonb_build_array(jsonb_build_object('good', m ->> 'good', 'quantity', take));
      off := off + round((m ->> 'cost')::numeric * take / (m ->> 'quantity')::numeric);
      basis := basis + round(least(worth * take, (m ->> 'cost')::numeric * take / (m ->> 'quantity')::numeric), 2);
    end loop;
  end if;
  perform private.home_flip_charge(uid, f, (plan ->> 'total')::numeric - off + known, 'work:' || f.jobs, 'Renovation');
  if jsonb_array_length(used) > 0 then
    perform private.pm_note(uid, 0, private.wallet_currency(uid), 'home_flip_goods', f.id::text || ':goods:' || f.jobs, 'Materials from your warehouse',
      jsonb_build_object('flipID', f.id, 'goods', used, 'countryCode', f.country_code));
    update public.home_flips set spent = spent + basis where id = f.id;
  end if;
  labour := round((plan ->> 'labour')::numeric * private.pm_num('flip.builder_profit'));
  if p_contractor is not null and p_contractor <> uid then
    perform private.settle(p_contractor, labour, private.wallet_currency(p_contractor), 'home_flip_labour', f.id::text || ':labour:' || f.jobs,
      'Profit after wages, renovation for ' || private.display_name(uid), jsonb_build_object('flipID', f.id, 'price', labour));
  end if;
  hours := (plan ->> 'weeks')::numeric * private.pm_num('flip.week_hours');
  update public.home_flips set status = 'working', level = p_level, contractor_id = p_contractor, contractor_name = w.name, jobs = jobs + 1, extra_due = 0,
    started_at = now(), done_at = now() + hours * interval '1 hour' where id = f.id returning * into f;
  return private.home_flip_json(f);
end $$;

create function public.home_flip_plans(p_flip uuid, p_contractor uuid default null, p_company text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f public.home_flips; w record;
begin
  select * into f from public.home_flips where id = p_flip and owner_id = uid and status in ('offered', 'owned');
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into w from private.home_flip_worker(uid, f.country_code, p_contractor, p_company);
  return (select jsonb_agg(x.p || jsonb_build_object('faultCost', k.cost, 'after', private.home_flip_after(f.ceiling, f.condition, n)) order by n)
    from generate_series(1, 3) n,
    lateral (select private.home_flip_plan(f.design_value, f.country_code, n, w.factor) as p) x,
    lateral (select coalesce(sum(private.home_flip_fault_cost(f.design_value, u, false, w.trade)), 0) as cost from unnest(f.faults_known) u) k);
end $$;
revoke all on function public.home_flip_plans(uuid, uuid, text) from public, anon;
grant execute on function public.home_flip_plans(uuid, uuid, text) to authenticated;
