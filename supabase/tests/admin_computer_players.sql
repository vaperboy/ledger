create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute stmt; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;
create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;
create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('player', pg_temp.mk_player('Plain Player')), ('admin', pg_temp.mk_player('Kari Helper'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.admins (user_id) values (pg_temp.id('admin'));

do $$
declare r jsonb; cp uuid; cp2 uuid; n int;
begin
  perform private.cp_seed_world();
  select user_id into cp from private.computer_players order by cp_key limit 1;
  select user_id into cp2 from private.computer_players order by cp_key desc limit 1;

  perform pg_temp.as_user(pg_temp.id('player'));
  perform pg_temp.expect_error($q$select public.admin_computer_players()$q$, 'not_admin');
  perform pg_temp.expect_error(format($q$select public.admin_computer_player_listings(%L)$q$, cp), 'not_admin');
  perform pg_temp.expect_error(format($q$select public.admin_computer_player_pause(%L, true, 'testing')$q$, cp), 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_computer_players_pause_all(true, 'testing')$q$, 'not_admin');
  if exists (select 1 from private.computer_players where paused) then raise exception 'a refused call paused a player'; end if;

  perform pg_temp.as_user(pg_temp.id('admin'));
  r := public.admin_computer_players();
  if (r ->> 'count')::int <> 46 or jsonb_array_length(r -> 'players') <> 46 or (r ->> 'paused')::int <> 0 then raise exception 'list wrong: %', r - 'players'; end if;
  perform pg_temp.expect_error(format($q$select public.admin_computer_player_pause(%L, true, '')$q$, cp), 'invalid_input');
  perform pg_temp.expect_error(format($q$select public.admin_computer_player_pause(%L, true, 'testing')$q$, gen_random_uuid()), 'unknown_computer_player');
  perform pg_temp.expect_error(format($q$select public.admin_computer_player_listings(%L)$q$, pg_temp.id('player')), 'unknown_computer_player');

  perform public.admin_computer_player_pause(cp, true, 'checking prices');
  if not (select paused from private.computer_players where user_id = cp) then raise exception 'not paused'; end if;
  if (select count(*) from public.admin_audit where action = 'computer_player_pause' and target = cp::text and reason = 'checking prices' and actor_id = pg_temp.id('admin')) <> 1 then raise exception 'pause not logged'; end if;

  update private.computer_players set last_run_at = null;
  n := private.cp_run_all(true);
  if n <> 45 or (select runs from private.computer_players where user_id = cp) <> 0 then raise exception 'a paused player ran (ran %)', n; end if;
  r := public.admin_computer_player_listings(cp2);
  if jsonb_typeof(r) <> 'array' then raise exception 'listings not an array'; end if;

  r := public.admin_computer_players_pause_all(true, 'maintenance');
  if (r ->> 'changed')::int <> 45 or (select count(*) from private.computer_players where not paused) <> 0 then raise exception 'pause all wrong: %', r; end if;
  if private.cp_run_all(true) <> 0 then raise exception 'paused players ran'; end if;
  perform public.admin_computer_players_pause_all(false, 'maintenance over');
  if (select count(*) from private.computer_players where paused) <> 0 then raise exception 'resume all failed'; end if;
  if (select count(*) from public.admin_audit where action = 'computer_players_pause_all') <> 2 then raise exception 'pause all not logged'; end if;
end $$;
