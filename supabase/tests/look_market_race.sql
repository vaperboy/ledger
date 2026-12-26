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
declare sel uuid := gen_random_uuid(); ann uuid := gen_random_uuid(); ben uuid := gen_random_uuid(); u uuid; id text; said text;
begin
  perform pg_temp.open_session('s');
  perform pg_temp.open_session('a');
  perform pg_temp.open_session('b');
  foreach u in array array[sel, ann, ben] loop
    perform dblink_exec('s', format('insert into auth.users (id, aud, role) values (%L, ''authenticated'', ''authenticated'')', u));
    perform dblink_exec('s', format('insert into public.profiles (id, display_name, adult_confirmed, level, created_at) values (%L, ''Racer'', true, 10, now() - interval ''40 days'')', u));
    perform pg_temp.value('s', format('select private.store_credit(%L, 100, ''test'')::text', u));
  end loop;
  perform dblink_exec('s', format('insert into public.cosmetic_grants (user_id, cosmetic_id, source) select %L, x, ''store'' from unnest(array[''outfit.navypin'', ''hair.afro'', ''gold.flair.bull'']) x', sel));
  perform pg_temp.act_as('s', sel);
  perform pg_temp.act_as('a', ann);
  perform pg_temp.act_as('b', ben);

  id := pg_temp.value('s', 'select public.look_list(''outfit.navypin'', 60, ''price'', null, ''race-list-1'') ->> ''listing''');
  said := pg_temp.race(format('select public.look_buy(%L, 60, ''race-buys-a'')::text', id), format('select public.look_buy(%L, 60, ''race-buys-b'')::text', id));
  if said not like '%look_gone%' then raise exception 'two buyers both got it: %', said; end if;
  if pg_temp.value('s', format('select balance::text from public.gold_wallets where user_id = %L', ben)) <> '100' then raise exception 'the loser paid'; end if;
  if pg_temp.value('s', 'select string_agg(user_id::text, '','') from public.cosmetic_grants where cosmetic_id = ''outfit.navypin''') <> ann::text then raise exception 'the look was copied'; end if;

  id := pg_temp.value('s', 'select public.look_list(''hair.afro'', 60, ''price'', null, ''race-list-2'') ->> ''listing''');
  perform pg_temp.act_as('a', sel);
  said := pg_temp.race(format('select public.look_cancel(%L, ''race-cancel-a'')::text', id), format('select public.look_buy(%L, 60, ''race-buys-c'')::text', id));
  if said not like '%look_gone%' then raise exception 'bought after the seller took it back: %', said; end if;

  perform pg_temp.act_as('b', sel);
  said := pg_temp.race('select public.look_list(''hair.afro'', 60, ''price'', null, ''race-list-a'')::text', 'select public.look_list(''hair.afro'', 60, ''price'', null, ''race-list-b'')::text');
  if said not like '%look_listed%' then raise exception 'listed twice: %', said; end if;

  id := pg_temp.value('s', 'select public.look_list(''gold.flair.bull'', 60, ''price'', null, ''race-list-3'') ->> ''listing''');
  said := pg_temp.value('s', 'select l.id::text from public.look_listings l where l.look_id = ''hair.afro'' and l.status = ''live''');
  perform pg_temp.act_as('a', ben);
  perform pg_temp.act_as('b', ben);
  said := pg_temp.race(format('select public.look_buy(%L, 60, ''race-spend-a'')::text', id), format('select public.look_buy(%L, 60, ''race-spend-b'')::text', said));
  if said not like '%not_enough_gold%' then raise exception 'the same gold was spent twice: %', said; end if;
  if pg_temp.value('s', format('select balance::text from public.gold_wallets where user_id = %L', ben)) <> '40' then raise exception 'wrong balance after two buys'; end if;

  perform dblink_disconnect('a');
  perform dblink_disconnect('b');
  perform dblink_disconnect('s');
end $$;
