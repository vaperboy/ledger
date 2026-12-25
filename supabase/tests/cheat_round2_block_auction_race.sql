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

create function pg_temp.player(money numeric default 20000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  perform dblink_exec('s', format('insert into auth.users (id, aud, role) values (%L, ''authenticated'', ''authenticated'')', u));
  perform dblink_exec('s', format('insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (%L, ''Racer'', true, ''NO'', now() - interval ''40 days'', now())', u));
  if money > 0 then perform pg_temp.value('s', format('select private.money_post(private.money_wallet(%L), %s, ''test_fund'', ''race'')::text', u, money)); end if;
  return u;
end $$;

create function pg_temp.listed(seller uuid, item bigint) returns uuid language plpgsql as $$
declare l uuid;
begin
  perform dblink_exec('s', format('insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (%L, ''building'', %s, 1, 6000000)', seller, item));
  perform pg_temp.act_as('s', seller);
  l := pg_temp.value('s', format($q$select public.home_list(gen_random_uuid(), %s, 'nordic.4', 'NO', 'oslo', 'Home', 6000000, '{}'::jsonb) ->> 'id'$q$, item))::uuid;
  perform pg_temp.value('s', format('select public.sale_choose(''home'', %L, ''auction'') ->> ''method''', l));
  return l;
end $$;

create function pg_temp.balance(u uuid) returns numeric language sql as $$
  select pg_temp.value('s', format('select private.money_balance(%L)::text', u))::numeric;
$$;

do $$
declare ann uuid; cat uuid; l uuid; said text; item bigint;
begin
  perform pg_temp.open_session('s');
  perform pg_temp.open_session('a');
  perform pg_temp.open_session('b');
  perform dblink_exec('s', 'update private.sale_customs set method = ''auction'' where country_code = ''NO''');

  for item in 1 .. 2 loop
    ann := pg_temp.player(0); cat := pg_temp.player();
    l := pg_temp.listed(ann, item);
    perform pg_temp.act_as('a', cat);
    perform pg_temp.act_as('b', cat);
    perform pg_temp.value('a', format('select public.sale_bid(''home'', %L, 6100000, gen_random_uuid()) ->> ''bid''', l));
    perform pg_temp.value('s', format('update public.home_listings set ends_at = now() - interval ''1 second'' where id = %L returning id::text', l));
    perform pg_temp.value('s', 'select private.sales_tick()::text');
    perform dblink_exec('s', format('insert into public.blocks (blocker_id, blocked_id) values (%L, %L)', ann, cat));
    if item = 2 then perform dblink_exec('s', format('update public.player_holdings set value = 60000000 where owner_id = %L', ann)); end if;
    said := pg_temp.race(format('select public.sale_pay(''home'', %L) ->> ''status''', l), format('select public.sale_pay(''home'', %L) ->> ''status''', l));
    if item = 1 and (pg_temp.value('s', format('select status from public.home_listings where id = %L', l)) <> 'sold' or pg_temp.balance(cat) <> 14000000) then
      raise exception 'two payments at once: % %', said, pg_temp.balance(cat);
    end if;
    if item = 2 and (pg_temp.value('s', format('select status from public.home_listings where id = %L', l)) <> 'withdrawn' or pg_temp.balance(cat) <> 20000000) then
      raise exception 'two payments on a failed sale: % %', said, pg_temp.balance(cat);
    end if;
  end loop;

  perform dblink_disconnect('a');
  perform dblink_disconnect('b');
  perform dblink_disconnect('s');
end $$;
