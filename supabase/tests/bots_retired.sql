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

create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('player', pg_temp.mk_player('Plain Player')), ('admin', pg_temp.mk_player('Kari Helper'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.admins (user_id) values (pg_temp.id('admin'));

do $$
declare f text; made int;
begin
  foreach f in array array['private.bot_tick()', 'private.bot_tick_run()', 'private.bot_create(int)', 'private.bot_ensure(int)', 'private.bot_target()', 'private.bot_desk(bigint)', 'private.bot_trade(bigint)',
                           'private.bot_company_open(uuid)', 'private.bot_company_offers(bigint)', 'private.bot_retire()', 'private.bot_events(public.bots,public.profiles,bigint)'] loop
    if to_regprocedure(f) is not null then raise exception '% still exists', f; end if;
  end loop;
  if exists (select 1 from public.job_runs where name = 'bots') then raise exception 'the bot job is still scheduled'; end if;
  if not exists (select 1 from public.job_runs where name = 'computer_players' and every = interval '1 day') then raise exception 'the computer player job is not scheduled daily'; end if;
  if private.supply_fill() <> 0 then raise exception 'supply_fill must open no suppliers'; end if;
  update public.job_runs set last_run = null;
  perform private.run_due_jobs();
  perform private.run_due_jobs();
  if exists (select 1 from public.bots where not startup and not collector) or exists (select 1 from public.bot_companies) or exists (select 1 from public.supply_listings) then
    raise exception 'the jobs made fake players, bot companies or supplier listings';
  end if;
  if exists (select 1 from public.desk_requests) then raise exception 'desk requests appeared from nowhere'; end if;
end $$;

do $$
declare r jsonb; n int;
begin
  perform private.cp_seed_world();
  update public.job_runs set last_run = null where name = 'computer_players';
  perform private.run_due_jobs();
  if (select count(*) from private.computer_players where runs = 1) <> 46 then raise exception 'the daily job must run every computer player once'; end if;
  perform private.run_due_jobs();
  update public.job_runs set last_run = null where name = 'computer_players';
  perform private.run_due_jobs();
  if (select max(runs) from private.computer_players) <> 1 then raise exception 'a computer player ran twice in one week'; end if;
  update private.computer_players set last_run_at = now() - interval '8 days';
  update public.job_runs set last_run = null where name = 'computer_players';
  perform private.run_due_jobs();
  if (select min(runs) from private.computer_players) <> 2 then raise exception 'a computer player did not run the week after'; end if;
end $$;

do $$
declare r jsonb;
begin
  perform pg_temp.as_user(pg_temp.id('player'));
  perform pg_temp.expect_error($q$select public.admin_bots()$q$, 'not_admin');
  perform pg_temp.as_user(pg_temp.id('admin'));
  r := public.admin_bots();
  if (r ->> 'active')::int <> 0 or jsonb_array_length(r -> 'companies') <> 0 then raise exception 'the admin bot view must be empty: %', r; end if;
  if (public.admin_bots_pause(true) ->> 'ok') <> 'true' or (public.admin_bots_count(5) ->> 'ok') <> 'true' then raise exception 'admin bot calls keep their shape'; end if;
end $$;
