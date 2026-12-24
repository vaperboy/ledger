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

do $$
declare u uuid := gen_random_uuid(); wk int := private.friend_week();
        open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Rita Late', true, now() - interval '40 days');
  perform pg_temp.as_user(u);
  perform public.submit_race_score(wk, 0.1);
  perform public.submit_race_score(open_week, 0.2);
  perform public.submit_goal_units(wk, 10);
  perform public.submit_goal_units(open_week, 10);
  perform pg_temp.expect_error(format('select public.submit_race_score(%s, 100)', open_week - 1), 'invalid_value');
  perform pg_temp.expect_error(format('select public.submit_race_score(%s, 100)', wk - 3), 'invalid_value');
  perform pg_temp.expect_error(format('select public.submit_goal_units(%s, 1000000)', open_week - 1), 'invalid_value');
end $$;
