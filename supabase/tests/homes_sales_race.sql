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
declare ann uuid := gen_random_uuid(); cat uuid := gen_random_uuid(); dan uuid := gen_random_uuid(); u uuid; l uuid; said text; total numeric; now_ numeric;
        money text := 'select ((select sum(private.money_balance(id)) from public.profiles) + (select coalesce(sum(held), 0) from public.private_offers))::text';
begin
  perform pg_temp.open_session('s');
  perform pg_temp.open_session('a');
  perform pg_temp.open_session('b');
  foreach u in array array[ann, cat, dan] loop
    perform dblink_exec('s', format('insert into auth.users (id, aud, role) values (%L, ''authenticated'', ''authenticated'')', u));
    perform dblink_exec('s', format('insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (%L, ''Racer'', true, ''NO'', now() - interval ''40 days'', now())', u));
    perform pg_temp.value('s', format('select private.money_post(private.money_wallet(%L), 20000000, ''test_fund'', ''race'')::text', u));
  end loop;
  total := pg_temp.value('s', money)::numeric;
  perform dblink_exec('s', format('insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (%L, ''building'', 1, 1, 6000000)', ann));
  perform pg_temp.act_as('s', ann);
  l := pg_temp.value('s', $q$select public.home_list(gen_random_uuid(), 1, 'nordic.4', 'NO', 'oslo', 'Home', 6000000, '{}'::jsonb) ->> 'id'$q$)::uuid;
  perform pg_temp.act_as('a', cat);
  perform pg_temp.act_as('b', dan);

  said := pg_temp.race(format('select public.sale_offer(''home'', %L, 6000000, gen_random_uuid()) ->> ''method''', l),
                       format('select public.sale_offer(''home'', %L, 6300000, gen_random_uuid()) ->> ''method''', l));
  if said <> 'bidding' and said <> 'round' then raise exception 'two offers at once: %', said; end if;
  if pg_temp.value('s', 'select count(*)::text from public.private_offers where status = ''open''') <> '1' then raise exception 'not one leader after two offers'; end if;
  if pg_temp.value('s', format('select method from public.home_listings where id = %L', l)) <> 'round' then raise exception 'no round after two offers'; end if;
  if pg_temp.value('s', money)::numeric <> total then raise exception 'money after two offers'; end if;

  said := pg_temp.race(format('select public.sale_bid(''home'', %L, 6900000, gen_random_uuid()) ->> ''bid''', l),
                       format('select public.sale_bid(''home'', %L, 6900000, gen_random_uuid()) ->> ''bid''', l));
  if pg_temp.value('s', 'select count(*)::text from public.private_offers where status = ''open''') <> '1' then raise exception 'not one leader after two bids: %', said; end if;
  if pg_temp.value('s', format('select (o.buyer_id = %L)::text from public.home_listings h join public.private_offers o on o.id = h.leader_offer where h.id = %L', cat, l)) <> 'true' then
    raise exception 'the first of two equal bids lost: %', said; end if;
  if pg_temp.value('s', 'select coalesce(sum(held), 0)::text from public.private_offers')::numeric <> 6900000 then raise exception 'held after two bids'; end if;
  if pg_temp.value('s', money)::numeric <> total then raise exception 'money after two bids'; end if;

  perform pg_temp.value('s', format('update public.home_listings set ends_at = now() - interval ''1 second'' where id = %L returning id::text', l));
  said := pg_temp.race(format('select public.sale_state(''home'', %L) ->> ''status''', l), format('select public.sale_state(''home'', %L) ->> ''status''', l));
  if pg_temp.value('s', format('select status from public.home_listings where id = %L', l)) <> 'sold' then raise exception 'not sold: %', said; end if;
  if pg_temp.value('s', 'select count(*)::text from public.settlements where kind = ''home_buy''') <> '1' then raise exception 'bought twice'; end if;
  now_ := pg_temp.value('s', money)::numeric;
  if now_ <> total - pg_temp.value('s', format('select round(price * 0.04, 2)::text from public.home_listings where id = %L', l))::numeric then raise exception 'money after the sale: % %', now_, total; end if;

  total := pg_temp.value('s', money)::numeric;
  perform dblink_exec('s', format('insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (%L, ''plot'', 2, 1, 6000000)', ann));
  perform pg_temp.act_as('s', ann);
  l := pg_temp.value('s', $q$select public.player_market_create('plot', 'NO', null, '[{"kind":"plot","id":2}]'::jsonb, 1, 6000000) ->> 'id'$q$)::uuid;
  said := pg_temp.race(format('select public.sale_offer(''plot'', %L, 6000000, gen_random_uuid()) ->> ''method''', l),
                       format('select public.sale_offer(''plot'', %L, 6300000, gen_random_uuid()) ->> ''method''', l));
  if pg_temp.value('s', format('select method from public.player_market_listings where id = %L', l)) <> 'round' then raise exception 'no plot round: %', said; end if;
  said := pg_temp.race(format('select public.sale_bid(''plot'', %L, 6900000, gen_random_uuid()) ->> ''bid''', l),
                       format('select public.sale_bid(''plot'', %L, 6900000, gen_random_uuid()) ->> ''bid''', l));
  if pg_temp.value('s', format('select (o.buyer_id = %L)::text from public.player_market_listings h join public.private_offers o on o.id = h.leader_offer where h.id = %L', cat, l)) <> 'true' then
    raise exception 'the first of two equal plot bids lost: %', said; end if;
  if pg_temp.value('s', money)::numeric <> total then raise exception 'money after two plot bids'; end if;
  perform pg_temp.value('s', format('update public.player_market_listings set ends_at = now() - interval ''1 second'' where id = %L returning id::text', l));
  said := pg_temp.race(format('select public.sale_state(''plot'', %L) ->> ''status''', l), format('select public.sale_state(''plot'', %L) ->> ''status''', l));
  if pg_temp.value('s', 'select count(*)::text from public.player_market_trades') <> '1' then raise exception 'plot bought twice: %', said; end if;
  now_ := pg_temp.value('s', money)::numeric;
  if now_ <> total - pg_temp.value('s', 'select sum(fee)::text from public.player_market_trades')::numeric then raise exception 'money after the plot sale: % %', now_, total; end if;

  perform dblink_disconnect('a');
  perform dblink_disconnect('b');
  perform dblink_disconnect('s');
end $$;
