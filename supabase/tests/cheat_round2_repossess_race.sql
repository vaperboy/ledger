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
declare ann uuid; cat uuid; l uuid; said text;
begin
  perform pg_temp.open_session('s');
  perform pg_temp.open_session('a');
  perform pg_temp.open_session('b');
  perform dblink_exec('s', 'update private.sale_customs set method = ''auction'' where country_code = ''NO''');
  ann := pg_temp.player(0); cat := pg_temp.player();
  l := pg_temp.listed(ann, 1);
  perform pg_temp.act_as('a', cat);
  perform pg_temp.act_as('b', ann);
  said := pg_temp.race(format('select public.sale_bid(''home'', %L, 6100000, gen_random_uuid()) ->> ''bid''', l),
                       'select public.sale_repossess(''home'', 1, ''NO'', gen_random_uuid(), ''{}''::jsonb, ''nordic.4'', ''oslo'', ''Home'')::text');
  if said not like '%binding%' then raise exception 'a bid and a repossession at once: %', said; end if;
  if pg_temp.value('s', format('select status from public.home_listings where id = %L', l)) <> 'open' or pg_temp.value('s', 'select count(*)::text from public.home_listings') <> '1' then
    raise exception 'the auction changed';
  end if;
  if pg_temp.balance(cat) <> 20000000 - 610000 then raise exception 'held money changed: %', pg_temp.balance(cat); end if;
  perform dblink_disconnect('a');
  perform dblink_disconnect('b');
  perform dblink_disconnect('s');
end $$;
