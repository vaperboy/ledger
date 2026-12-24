create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code) values (u, nm, true, 'NO');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['sale']);
  return u;
end $$;

create function pg_temp.val(r jsonb, m text, k text default '') returns numeric language sql as $$
  select (x ->> 'value')::numeric from jsonb_array_elements(r -> 'rows') x
   where x ->> 'metric' = m and x ->> 'key' = k and (x ->> 'week')::date = date_trunc('week', (now() at time zone 'utc'))::date;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Usage'); ben uuid := pg_temp.mk('Ben Usage'); boss uuid := pg_temp.mk('Ada Lindqvist'); r jsonb; lid uuid;
  nm text;
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.as_user(ann);
  begin
    perform public.admin_usage(4);
    raise exception 'a player read usage';
  exception when others then
    if sqlerrm <> 'not_admin' then raise; end if;
  end;

  insert into public.home_listings (seller_id, request_id, building_id, design, class, country_code, city, title, currency, value, price, package, expires_at)
    values (ann, gen_random_uuid(), 11, 'nordic.4', 'house', 'NO', 'oslo', 'Blue house', 'NOK', 6000000, 6000000, '{}', now() + interval '7 days'),
           (boss, gen_random_uuid(), 12, 'nordic.4', 'house', 'NO', 'oslo', 'Admin house', 'NOK', 6000000, 6000000, '{}', now() + interval '7 days');
  insert into public.company_listings (owner_id, company_key, company_id, company_name, trade, country, currency, value, ask, snapshot, expires_at, share, ownership)
    values (ann, 'own.C1', 1, 'Cafe', 'cafe', 'NO', 'NOK', 100000, 100000, '{}', now() + interval '7 days', 1, 1) returning id into lid;
  insert into public.company_offers (listing_id, buyer_id, price, status, tax_paid, hold) values (lid, ben, 90000, 'pending', 0, 0);
  update public.company_offers set status = 'accepted', answered_at = now() where listing_id = lid;
  insert into public.gold_ledger (user_id, delta, kind, ref) values (ann, -50, 'cosmetic', (select i.item_id from private.store_event_items i join private.store_event_boxes b on b.id = i.box_id where b.set_id = 'neon' order by i.item_id limit 1)),
    (ben, -20, 'service', 'saveSlot'), (ben, 500, 'refund', 'x');
  insert into public.pass_owners (user_id, season, source) values (ann, 1, 'store');
  insert into public.mission_gold (user_id, period_key, mission_id, day, week, gold) values (ann, 'd1', 'm1', 1, 1, 5), (ann, 'd1', 'm2', 1, 1, 5);

  update public.push_outbox set released_at = now();
  update public.push_outbox set sent_at = now();

  perform public.track_events(jsonb_build_array(
    jsonb_build_object('name', 'push_open', 'session', '11111111-1111-1111-1111-111111111111', 'build', 75, 'at', extract(epoch from now()), 'props', '{"category":"sale"}'::jsonb),
    jsonb_build_object('name', 'push_local', 'session', '11111111-1111-1111-1111-111111111111', 'build', 75, 'at', extract(epoch from now()), 'props', '{"category":"money","count":2}'::jsonb),
    jsonb_build_object('name', 'week_snapshot', 'session', '11111111-1111-1111-1111-111111111111', 'build', 75, 'at', extract(epoch from now()),
      'props', '{"homes":2,"homes_let":1,"agencies":1,"places":3}'::jsonb)));

  perform pg_temp.as_user(boss);
  r := public.admin_usage(4);
  if pg_temp.val(r, 'home_listed') <> 1 then raise exception 'homes counted wrong: %', r; end if;
  if pg_temp.val(r, 'company_listed') <> 1 or pg_temp.val(r, 'company_bids') <> 1 or pg_temp.val(r, 'company_sold', 'whole') <> 1 then raise exception 'company sales: %', r; end if;
  select title into nm from private.store_event_sets where id = 'neon';
  if pg_temp.val(r, 'store_set', nm) <> 1 or pg_temp.val(r, 'store_set_gold', nm) <> 50 or pg_temp.val(r, 'store_set_gold', 'service') <> 20 then raise exception 'store by set: %', r; end if;
  if pg_temp.val(r, 'pass_owners', 'store') <> 1 or pg_temp.val(r, 'mission_claims') <> 2 or pg_temp.val(r, 'mission_players') <> 1 then raise exception 'season: %', r; end if;
  if pg_temp.val(r, 'push_sent', 'sale') <> 1 then raise exception 'sent: %', r; end if;
  if pg_temp.val(r, 'push_open', 'sale') <> 1 or pg_temp.val(r, 'push_local', 'money') <> 2 then raise exception 'opened: %', r; end if;
  if pg_temp.val(r, 'players_with_homes') <> 1 or pg_temp.val(r, 'homes_owned') <> 2 or pg_temp.val(r, 'agency_campaigns') <> 1 or pg_temp.val(r, 'places_owned') <> 3 then raise exception 'snapshot: %', r; end if;
  if r::text like '%Ann%' or r::text like '%Ben%' or r::text like '%' || ann::text || '%' then raise exception 'a player is named'; end if;
  perform private.analytics_run();
  if public.admin_usage(4) -> 'rows' <> r -> 'rows' then raise exception 'rollup is not stable'; end if;
end $$;

do $$
declare f text;
begin
  if has_function_privilege('anon', 'public.admin_usage(int)', 'execute') then raise exception 'anon may call admin_usage'; end if;
  foreach f in array array['private.usage_rollup(date)', 'private.usage_run()', 'private.usage_set(text, text, timestamptz)', 'private.usage_player(uuid)'] loop
    if has_function_privilege('authenticated', f, 'execute') then raise exception 'open to players: %', f; end if;
  end loop;
  if has_table_privilege('authenticated', 'private.usage_weeks', 'select') or not (select relrowsecurity from pg_class where oid = 'private.usage_weeks'::regclass) then
    raise exception 'usage table open';
  end if;
end $$;
