create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', cc, now(), 40);
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric, cur text, wk int, held text default '[]', extra jsonb default '{}') returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.sync_player_account(jsonb_build_object('currency', cur, 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0) || extra, held::jsonb);
end $$;
create temp table mb (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mb where k = $1 $$;
create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;
insert into mb values ('a', pg_temp.mk_player('Arne Aas', 'NO')), ('old', pg_temp.mk_player('Ola Old', 'NO')), ('up', pg_temp.mk_player('Ulla Up', 'NO'));
create function pg_temp.pay(u uuid, x numeric) returns void language sql as $$
  select private.settle(u, x, 'NOK', 'test', gen_random_uuid()::text, 'paid by the server');
$$;

do $$
declare u uuid := pg_temp.id('a'); r jsonb; seq bigint;
begin
  r := pg_temp.sync(u, 190000, 'NOK', 1, '[]', '{"ack":0}');
  seq := (r ->> 'sync')::bigint;
  if seq is null or seq < 1 then raise exception 'the answer must number the sync: %', r; end if;
  perform pg_temp.pay(u, 7000);
  r := pg_temp.sync(u, 192000, 'NOK', 2, '[]', jsonb_build_object('ack', seq));
  perform pg_temp.eq((r ->> 'cash')::numeric, 199000, 'money the server moved and money earned');
  r := pg_temp.sync(u, 192000, 'NOK', 2, '[]', jsonb_build_object('ack', seq));
  perform pg_temp.eq((r ->> 'cash')::numeric, 199000, 'a retry after a lost answer changes nothing');
  r := pg_temp.sync(u, 192500, 'NOK', 3, '[]', jsonb_build_object('ack', seq));
  perform pg_temp.eq((r ->> 'cash')::numeric, 199500, 'a new report that never saw the answer adds only what was earned');
  r := pg_temp.sync(u, 199500, 'NOK', 3, '[]', jsonb_build_object('ack', (r ->> 'sync')::bigint));
  perform pg_temp.eq((r ->> 'cash')::numeric, 199500, 'an app that took the correction changes nothing');
  r := pg_temp.sync(u, 189500, 'NOK', 3, '[]', jsonb_build_object('ack', (r ->> 'sync')::bigint));
  perform pg_temp.eq((r ->> 'cash')::numeric, 189500, 'spending is still taken');
end $$;

do $$
declare u uuid := pg_temp.id('old'); r jsonb;
begin
  perform pg_temp.sync(u, 190000, 'NOK', 1);
  perform pg_temp.pay(u, 7000);
  r := pg_temp.sync(u, 192000, 'NOK', 2);
  perform pg_temp.eq((r ->> 'cash')::numeric, 199000, 'an old app is read as before');
  r := pg_temp.sync(u, 199000, 'NOK', 3);
  perform pg_temp.eq((r ->> 'cash')::numeric, 199000, 'an old app that took the correction');
end $$;

do $$
declare u uuid := pg_temp.id('up'); r jsonb;
begin
  perform pg_temp.sync(u, 190000, 'NOK', 1);
  perform pg_temp.pay(u, 7000);
  perform pg_temp.sync(u, 190000, 'NOK', 2);
  r := pg_temp.sync(u, 197000, 'NOK', 3, '[]', '{"ack":0}');
  perform pg_temp.eq((r ->> 'cash')::numeric, 197000, 'the first report after an update is read against the wallet');
end $$;
