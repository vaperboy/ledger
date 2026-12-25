create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code) values (u, nm, true, 'NO');
  return u;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Health'); ben uuid := pg_temp.mk('Ben Health'); boss uuid := pg_temp.mk('Boss Health');
  today date := private.analytics_today(); r jsonb; msg text;
begin
  insert into public.admins (user_id) values (boss);

  perform pg_temp.as_user(ann);
  begin perform public.admin_health(7); exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'a player read the owner numbers'; end if;
  if has_function_privilege('anon', 'public.admin_health(int)', 'execute') then raise exception 'anon may call admin_health'; end if;

  insert into private.analytics_players (player, first_day, last_day) values ('a', today - 1, today), ('b', today, today);
  insert into private.analytics_player_days (day, player) values (today - 1, 'a'), (today, 'a'), (today, 'b');
  insert into private.analytics_events (player, session, name, build, day, client_at) values
    ('a', gen_random_uuid(), 'session_start', 90, today, now()), ('b', gen_random_uuid(), 'session_start', 90, today, now());
  insert into private.crash_reports (build, version, os, device, kind, signature, summary) values (90, '1', 'iOS', 'iPhone', 'crash', 'x', '');
  insert into public.gold_ledger (user_id, delta, kind, ref) values (ann, -30, 'cosmetic', 'hat'), (ben, -30, 'cosmetic', 'hat'), (ben, 50, 'purchase', 'p'), (boss, -999, 'cosmetic', 'hat'), (ann, -10, 'refund', 'p');
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id) values ('t1', ann, 'gold.small', 't1');

  perform pg_temp.as_user(boss);
  r := public.admin_health(7);
  if jsonb_array_length(r -> 'days') <> 7 then raise exception 'days %', r -> 'days'; end if;
  if (r -> 'days' -> 6) <> jsonb_build_object('day', today, 'active', 2, 'new', 1, 'sessions', 2) then raise exception 'today %', r -> 'days' -> 6; end if;
  if jsonb_array_length(r -> 'weeks') <> 12 or (r -> 'weeks' -> 11 ->> 'active')::int <> 2 then raise exception 'weeks %', r -> 'weeks'; end if;
  if r -> 'items' <> '[{"kind": "cosmetic", "item": "hat", "gold": 60, "times": 2}]'::jsonb then raise exception 'items %', r -> 'items'; end if;
  if r -> 'purchases' <> '[{"product": "gold.small", "times": 1, "buyers": 1}]'::jsonb then raise exception 'purchases %', r -> 'purchases'; end if;
  if (r -> 'economy' ->> 'vacant')::int > (r -> 'economy' ->> 'places')::int or r -> 'economy' ->> 'money' is null then raise exception 'economy %', r -> 'economy'; end if;
  if r -> 'stability' <> '{"build": 90, "sessions": 2, "crashes": 1}'::jsonb then raise exception 'stability %', r -> 'stability'; end if;
end $$;
