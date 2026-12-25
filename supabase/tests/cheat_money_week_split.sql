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
create function pg_temp.mk(nm text, anon boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  return u;
end $$;
create function pg_temp.sync(wk int, cash numeric) returns numeric language sql as $$
  select (public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', cash, 'netWorth', 1, 'gameWeek', wk, 'graceWeek', 0)) ->> 'cash')::numeric;
$$;

do $$
declare u uuid; start numeric; got numeric; weeks int := 300; allowed numeric;
begin
  u := pg_temp.mk('Sly Splitter');
  perform pg_temp.as_user(u);
  start := pg_temp.sync(0, 190000);
  for wk in 1..weeks loop
    got := pg_temp.sync(wk, 1000000000000);
  end loop;
  allowed := weeks * (20000 + 0.015 * start);
  if got - start > allowed + 1 then raise exception 'reporting week by week paid % where one report pays at most %', got - start, allowed; end if;
  if got - start < weeks * 20000 then raise exception 'weeks under the ceiling must still be paid: %', got - start; end if;
  update public.player_accounts set week_day = week_day - 1 where owner_id = u;
  start := got;
  got := pg_temp.sync(weeks + 1, 1000000000000);
  if got - start < 0.015 * start then raise exception 'a new real day counts the allowance from the money then held: %', got - start; end if;
end $$;
