create extension if not exists dblink;

create function pg_temp.open_session(c text) returns void language plpgsql as $$
begin
  perform dblink_connect(c, format('host=%s port=%s dbname=%s', split_part(current_setting('unix_socket_directories'), ',', 1), current_setting('port'), current_database()));
end $$;

create function pg_temp.act_as(c text, u uuid) returns void language plpgsql as $$
begin
  perform dblink_exec(c, format('set request.jwt.claim.sub = %L', u::text));
  perform dblink_exec(c, 'set request.jwt.claim.role = ''authenticated''');
end $$;

create function pg_temp.value(c text, q text) returns text language sql as $$
  select v from dblink(c, q) as t(v text);
$$;

create function pg_temp.race(first_sql text, second_sql text) returns text language plpgsql as $$
declare waited boolean; answer text; problem text;
begin
  perform dblink_exec('a', 'begin');
  perform pg_temp.value('a', first_sql);
  perform dblink_send_query('b', second_sql);
  perform pg_sleep(0.5);
  waited := dblink_is_busy('b') = 1;
  perform dblink_exec('a', 'commit');
  select v into answer from dblink_get_result('b', false) as t(v text);
  problem := dblink_error_message('b');
  perform * from dblink_get_result('b', false) as t(v text);
  if not waited then raise exception 'the second session did not wait for the first: % %', answer, problem; end if;
  return coalesce(nullif(problem, 'OK'), answer);
end $$;

do $$
declare ann uuid := gen_random_uuid(); ben uuid := gen_random_uuid(); u uuid; place text; other text; k uuid; said text; spots text[];
begin
  perform pg_temp.open_session('s');
  perform pg_temp.open_session('a');
  perform pg_temp.open_session('b');
  perform dblink_exec('s', 'update public.city_rules set value = 0 where key = ''sealedBids''');
  foreach u in array array[ann, ben] loop
    perform dblink_exec('s', format('insert into auth.users (id, aud, role) values (%L, ''authenticated'', ''authenticated'')', u));
    perform dblink_exec('s', format('insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (%L, ''Racer'', true, ''NO'', now() - interval ''40 days'', now())', u));
    perform pg_temp.value('s', format('select private.money_post(private.money_wallet(%L), 1000000000, ''test_fund'', ''race'')::text', u));
  end loop;
  perform pg_temp.act_as('a', ann);
  perform pg_temp.act_as('b', ben);
  perform pg_temp.act_as('s', ann);
  perform pg_temp.value('s', 'select public.city_browse(''NO'', ''oslo'', 2)::text');

  select array_agg(v order by v) into spots from dblink('s', 'select id from public.city_places where country_code = ''NO'' and city_id = ''oslo'' and area = 2 and role in (''ready'', ''plot'') and not starter') as t(v text);

  for i in 0 .. 3 loop
    place := spots[i + 1];
    said := pg_temp.race(format('select public.city_lease(%L, %L)::text', gen_random_uuid(), place),
                         format('select public.%s(%L, %L)::text', case when i % 2 = 0 then 'city_lease' else 'city_buy' end, gen_random_uuid(), place));
    if said not like '%place_taken%' then raise exception 'round %: %', i, said; end if;
    if pg_temp.value('s', format('select string_agg(owner_id::text, '','') from public.city_holds where place_id = %L', place)) <> ann::text then raise exception 'round %: wrong holder', i; end if;
  end loop;

  place := spots[5];
  other := spots[6];
  said := pg_temp.race(format('select public.city_lease(%L, %L)::text', gen_random_uuid(), place), format('select public.city_lease(%L, %L)::text', gen_random_uuid(), other));
  if said like '%ERROR%' or (said::jsonb ->> 'placeID') <> other then raise exception 'two different places did not both succeed: %', said; end if;

  perform pg_temp.act_as('b', ann);
  place := spots[7];
  k := gen_random_uuid();
  said := pg_temp.race(format('select public.city_lease(%L, %L)::text', k, place), format('select public.city_lease(%L, %L)::text', k, place));
  if said like '%ERROR%' or not (said::jsonb ->> 'duplicate')::boolean then raise exception 'the same request twice was not one request: %', said; end if;
  if pg_temp.value('s', format('select count(*)::text from public.money_entries where kind = ''st_city_deposit'' and account_id = private.money_wallet(%L)', ann)) <> '6' then
    raise exception 'a deposit was charged twice';
  end if;

  perform pg_temp.act_as('b', ben);
  place := spots[8];
  said := pg_temp.value('s', format('select (private.money_balance(%L))::text', ben));
  other := pg_temp.race(format('select public.city_buy(%L, %L)::text', gen_random_uuid(), place), format('select public.city_buy(%L, %L)::text', gen_random_uuid(), place));
  if other not like '%place_taken%' then raise exception 'two buyers: %', other; end if;
  if pg_temp.value('s', format('select (private.money_balance(%L))::text', ben)) <> said then raise exception 'the loser paid'; end if;
  if pg_temp.value('s', format('select count(*)::text from public.city_holds where place_id = %L and owner_id = %L', place, ann)) <> '1' then raise exception 'wrong owner'; end if;

  perform dblink_disconnect('a');
  perform dblink_disconnect('b');
  perform dblink_disconnect('s');
end $$;
