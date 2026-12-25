\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, level, game_week, created_at, last_seen_at) values (u, nm, true, 'NO', 20, 40, now() - interval '100 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Lend'); ben uuid := pg_temp.mk('Ben Lend'); cal uuid := pg_temp.mk('Cal Lend'); r jsonb;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (ann, ben, 'accepted'), (cal, ben, 'accepted');
  insert into public.home_shows (owner_id, home_key, visit) values (ben, 'b1', '{"museum":true,"countryCode":"NO"}'::jsonb);

  perform pg_temp.as_user(ann);
  r := public.museum_lend_targets();
  if jsonb_array_length(r) <> 1 or (r->0->>'room')::int <> 6 then raise exception 'targets wrong: %', r; end if;
  perform pg_temp.fails(format('select public.museum_lend(%L, %L, %L, %L, %L, 3)', ben, 'lux.1', 'Coupe', 'object', 'pearl'), 'bad_days');
  perform pg_temp.fails(format('select public.museum_lend(%L, %L, %L, %L, %L, 7)', cal, 'lux.1', 'Coupe', 'object', 'pearl'), 'not_found');
  r := public.museum_lend(ben, 'lux.1', 'Coupe', 'object', 'pearl', 14);
  if (r->>'until')::date <> (now() at time zone 'utc')::date + 14 then raise exception 'until wrong: %', r; end if;
  perform pg_temp.fails(format('select public.museum_lend(%L, %L, %L, %L, %L, 7)', ben, 'lux.1', 'Coupe', 'object', 'pearl'), 'already_lent');

  r := public.my_museum_loans();
  if jsonb_array_length(r->'given') <> 1 or r->'given'->0->>'name' <> 'Ben Lend' then raise exception 'given wrong: %', r; end if;
  r := public.museum_visit(ben);
  if r->'loans'->0->>'name' <> 'Ann Lend' or r->'loans'->0->>'title' <> 'Coupe' then raise exception 'visit misses the loan: %', r; end if;

  update public.museum_loans set until = (now() at time zone 'utc')::date - 1;
  r := public.museum_visit(ben);
  if jsonb_array_length(r->'loans') <> 0 then raise exception 'the piece did not come home: %', r; end if;
  perform public.museum_lend(ben, 'lux.1', 'Coupe', 'object', 'pearl', 7);

  for i in 2..6 loop perform public.museum_lend(ben, 'lux.' || i, 'Piece', 'object', 'pearl', 7); end loop;
  perform pg_temp.fails(format('select public.museum_lend(%L, %L, %L, %L, %L, 7)', ben, 'lux.9', 'Piece', 'object', 'pearl'), 'no_room');
end $$;
