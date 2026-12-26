create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, age int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level, game_week)
    values (u, nm, true, now() - make_interval(days => age), 'NO', now(), 1, 1);
  return u;
end $$;

do $$
declare young uuid := pg_temp.mk_player('Young One', 3); old_hand uuid := pg_temp.mk_player('Old Account', 70); host uuid := pg_temp.mk_player('Party Host', 90); r jsonb; e jsonb;
begin
  perform pg_temp.as_user(young);
  r := public.new_player_state();
  if not (r ->> 'isNew')::boolean or (r ->> 'realDaysLeft')::int <> 57 then raise exception 'young account: %', r; end if;
  perform pg_temp.as_user(old_hand);
  r := public.new_player_state();
  if (r ->> 'isNew')::boolean or (r ->> 'realDaysLeft')::int <> 0 then raise exception 'old account still new: %', r; end if;
  if not exists (select 1 from private.gate_rules where rpc = 'new_player_state') then raise exception 'no gate'; end if;

  insert into public.hosted_events (host_id, country_code, city_id, kind, colour, place, held_on, stands, cost)
    values (host, 'NO', 'oslo', 'tradeFair', 1, 'square', (now() at time zone 'utc')::date + 5, 4, 40000);
  e := public.city_events('NO', 'oslo') -> 0;
  if (e ->> 'youAreNew')::boolean or (e ->> 'yourFee')::bigint <> 10000 then raise exception 'old account fee: %', e; end if;
  perform pg_temp.as_user(young);
  e := public.city_events('NO', 'oslo') -> 0;
  if not (e ->> 'youAreNew')::boolean or (e ->> 'yourFee')::bigint <> 0 then raise exception 'young account fee: %', e; end if;
end $$;
