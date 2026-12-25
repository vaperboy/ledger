\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create function pg_temp.row(cc text default 'NO') returns private.economy language sql as $$
  select * from private.economy where country_code = cc;
$$;

create function pg_temp.hire(u uuid, amount numeric) returns void language sql as $$
  insert into public.player_holdings (owner_id, kind, item_id, value) values (u, 'employmentContract', nextval('private.holding_ids'), amount);
$$;

update public.player_market_rules set value = 0 where key in ('economy.noise', 'economy.event_chance');

do $$
declare moved private.economy; i int; last numeric := 1; low numeric := 1; warned int := 0;
begin
  if (select count(*) from private.economy) <> 23 then raise exception 'every country needs an economy'; end if;
  if (pg_temp.row()).policy_rate <> 0.04 or (pg_temp.row('BR')).policy_rate <> 0.105 then raise exception 'policy rates start at the country rate'; end if;
  if private.economy_households('NO') <> 1 or private.economy_supply('NO', 'grain') <> 1 or private.economy_chain('NO', 'bread') <> 1 then
    raise exception 'a resting economy must not move any price';
  end if;

  update private.economy set phase = 'slowdown', phase_left = 14, next_phase = null where country_code = 'NO';
  update private.economy set next_phase = 'recession' where country_code = 'NO';
  for i in 1 .. 13 loop
    perform private.economy_update();
    moved := pg_temp.row();
    if moved.phase = 'slowdown' and moved.next_phase = 'recession' then warned := warned + 1; end if;
  end loop;
  if warned < 13 or (pg_temp.row()).phase <> 'slowdown' then raise exception 'a recession must be announced before it starts (%)', warned; end if;
  perform private.economy_update();
  if (pg_temp.row()).phase <> 'recession' then raise exception 'the announced recession did not start'; end if;
  last := (pg_temp.row()).demand;
  for i in 1 .. 14 loop
    perform private.economy_update();
    if last - (pg_temp.row()).demand > 0.0101 then raise exception 'a recession must build slowly'; end if;
    last := (pg_temp.row()).demand;
    low := least(low, last);
  end loop;
  if low > 0.9 or low < 0.85 then raise exception 'recession depth out of limits: %', low; end if;
  moved := pg_temp.row();
  if moved.unemployment <= 0.05 or moved.wage_index >= 1 or moved.inflation >= 0.025 or moved.policy_rate >= 0.04 then
    raise exception 'a recession must raise unemployment and lower pay, inflation and interest: % % % %', moved.unemployment, moved.wage_index, moved.inflation, moved.policy_rate;
  end if;
  if private.economy_households('NO') >= 0.93 then raise exception 'households must spend less in a recession'; end if;
end $$;

do $$
declare i int; u uuid; before numeric; a uuid := pg_temp.mk('Rich One', 'SE');
begin
  update private.economy set phase = 'steady', phase_left = 1000, next_phase = null where country_code = 'SE';
  perform pg_temp.hire(a, 900000000);
  perform private.economy_update();
  if (pg_temp.row('SE')).wages_usual is not null or (pg_temp.row('SE')).wages_ratio <> 1 then raise exception 'one account must not move the economy'; end if;
  if (select total from private.economy_signals() where country_code = 'SE' and signal = 'wages') > private.pm_num('economy.cap_wages_nok') then
    raise exception 'one account is not capped';
  end if;
  for i in 1 .. 6 loop
    u := pg_temp.mk('Worker ' || i, 'SE');
    perform pg_temp.hire(u, 1000);
  end loop;
  perform private.economy_update();
  if (pg_temp.row('SE')).wages_usual is null then raise exception 'seven accounts should set the usual level'; end if;
  for i in 1 .. 200 loop
    perform pg_temp.hire(a, 900000000);
  end loop;
  perform private.economy_update();
  if (pg_temp.row('SE')).wages_ratio > 1.0001 then raise exception 'a capped account still moved the signal: %', (pg_temp.row('SE')).wages_ratio; end if;
  if (pg_temp.row('SE')).demand > 1.0301 then raise exception 'activity pull is not limited'; end if;
end $$;

do $$
declare i int; a numeric; b numeric; ran int;
begin
  update private.economy set phase = 'steady', phase_left = 40, next_phase = null where country_code = 'PL';
  insert into private.economy_events (country_code, kind, goods, supply, starts_step, ends_step)
    select 'PL', 'drought', array['grain'], 0.6, step, step + 30 from private.economy where country_code = 'PL';
  if private.economy_supply('PL', 'grain') <> 0.6 or private.economy_supply('NO', 'grain') <> 1 then raise exception 'a drought cuts supply in its own country only'; end if;
  for i in 1 .. 12 loop
    update private.goods_prices set updated_at = now() - interval '1 day';
    perform private.goods_market_update();
  end loop;
  select price / base into a from private.goods_prices where country_code = 'PL' and good = 'grain';
  select price / base into b from private.goods_prices where country_code = 'DE' and good = 'grain';
  if a <= 1.05 or a <= b then raise exception 'a drought must raise the grain price: % %', a, b; end if;
  select price / base into a from private.goods_prices where country_code = 'PL' and good = 'flour';
  if private.economy_chain('PL', 'flour') <= 1.02 or a <= 1 then raise exception 'dearer grain must reach flour: % %', private.economy_chain('PL', 'flour'), a; end if;
  if private.economy_chain('PL', 'bread') <= 1 then raise exception 'dearer flour must reach bread'; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Reader Player'); j jsonb; pl jsonb;
begin
  perform pg_temp.as_user(u);
  update private.goods_price_days set day = day - 8;
  insert into private.goods_price_days (country_code, good, day, price)
    select 'PL', 'grain', (now() at time zone 'utc')::date - 9, price / 1.3 from private.goods_prices where country_code = 'PL' and good = 'grain'
    on conflict (country_code, good, day) do update set price = excluded.price;
  delete from private.goods_price_days where country_code = 'PL' and good = 'grain' and day <> (now() at time zone 'utc')::date - 9;
  j := public.world_economy();
  if jsonb_array_length(j -> 'countries') <> 23 then raise exception 'all countries expected'; end if;
  select x into pl from jsonb_array_elements(j -> 'countries') x where x ->> 'country' = 'PL';
  if not (pl ?& array['phase', 'demand', 'inflation', 'policyRate', 'fx', 'unemployment', 'wageIndex', 'events', 'moves', 'history']) then raise exception 'fields missing: %', pl; end if;
  if pl -> 'events' -> 0 ->> 'kind' <> 'drought' then raise exception 'event missing'; end if;
  if not exists (select 1 from jsonb_array_elements(pl -> 'moves') m where m ->> 'good' = 'grain' and m ->> 'reason' = 'drought') then
    raise exception 'the grain move must name the drought: %', pl -> 'moves';
  end if;
end $$;

do $$
begin
  update public.job_runs set last_run = null where name = 'economy';
  perform private.run_due_jobs();
  if (select last_run from public.job_runs where name = 'economy') is null then raise exception 'the job did not run'; end if;
  if has_function_privilege('authenticated', 'private.economy_update()', 'execute') or has_function_privilege('anon', 'public.world_economy()', 'execute')
     or not has_function_privilege('authenticated', 'public.world_economy()', 'execute') then raise exception 'wrong grants'; end if;
end $$;
