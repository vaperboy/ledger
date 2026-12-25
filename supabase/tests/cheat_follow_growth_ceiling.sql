create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Co', 'Bakery', 'Oslo', 'NO');
  return u;
end $$;
create function pg_temp.sync(wk int, cash numeric) returns numeric language sql as $$
  select (public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', cash, 'netWorth', 1, 'gameWeek', wk, 'graceWeek', 0)) ->> 'cash')::numeric;
$$;
create function pg_temp.play(u uuid, days int, add numeric) returns void language plpgsql as $$
declare have numeric; wk int := 0;
begin
  perform pg_temp.as_user(u);
  have := pg_temp.sync(0, 190000);
  for d in 1..days loop
    update private.growth_ceiling_days set day = day - 1 where user_id = u;
    update public.player_accounts set week_day = week_day - 1 where owner_id = u;
    wk := wk + 1;
    have := pg_temp.sync(wk, have + add);
  end loop;
end $$;

do $$
declare boss uuid := pg_temp.mk('Owner'); edited uuid := pg_temp.mk('Ceiling Rider'); twice uuid := pg_temp.mk('Twice Lucky'); calm uuid := pg_temp.mk('Honest Baker'); exact uuid := pg_temp.mk('Exact Rider');
        r jsonb; have numeric; nw numeric;
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.play(edited, 5, 1000000000);
  perform pg_temp.play(twice, 2, 1000000000);
  perform pg_temp.play(calm, 6, 100);
  perform pg_temp.as_user(exact);
  have := pg_temp.sync(0, 190000);
  for d in 1..3 loop
    update private.growth_ceiling_days set day = day - 1 where user_id = exact;
    update public.player_accounts set week_day = week_day - 1 where owner_id = exact;
    nw := round(greatest(0, private.server_net_worth_nok(exact)), 2);
    have := pg_temp.sync(d, have + round(private.pm_num('week.profit_base_nok') + private.pm_num('week.profit_share') * nw, 2));
  end loop;

  perform pg_temp.as_user(calm);
  perform pg_temp.expect_error('select public.admin_growth_ceiling()', 'not_admin');
  perform pg_temp.as_user(boss);
  r := public.admin_growth_ceiling() -> 'rows';
  if jsonb_array_length(r) <> 2 then raise exception 'listed %', r; end if;
  if r -> 0 ->> 'name' <> 'Ceiling Rider' or (r -> 0 ->> 'days')::int <> 5 or r -> 1 ->> 'name' <> 'Exact Rider' or (r -> 1 ->> 'days')::int <> 3 then raise exception 'listed %', r; end if;
  update private.growth_ceiling_days set day = day - 7 where user_id in (edited, exact);
  if jsonb_array_length(public.admin_growth_ceiling() -> 'rows') <> 0 then raise exception 'old days still count'; end if;
  if has_function_privilege('anon', 'public.admin_growth_ceiling()', 'execute') then raise exception 'anon may call it'; end if;
end $$;
