\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['auction', 'bid', 'property']);
  return u;
end $$;

create function pg_temp.firm(u uuid, k text, t text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, k || ' AS', t, 'Oslo', 'NO');
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.job(u uuid, k text) returns uuid language plpgsql as $$
declare p public.city_places; made uuid;
begin
  select q.* into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0
    and not exists (select 1 from public.city_service_jobs j where j.place_id = q.id) order by q.id limit 1;
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at) values (p.id, u, k, now() + interval '3 days') returning id into made;
  return made;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Owner'); pip uuid := pg_temp.mk('Pip Plumber'); cal uuid := pg_temp.mk('Cal Cleaner');
  j uuid; j2 uuid; o uuid; o2 uuid; bal numeric; theirs numeric; n int; i int; r jsonb;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(pip, 'own.1', 'plumber');
  perform pg_temp.firm(cal, 'own.1', 'cleaning');
  perform pg_temp.firm(cal, 'own.2', 'cleaning');
  perform pg_temp.firm(ann, 'own.1', 'cafe');

  j := pg_temp.job(ann, 'burstPipe');
  perform pg_temp.as_user(pip);
  perform pg_temp.fails(format('select public.city_service_bid(%L, ''own.1'', 2100)', j), 'job_gone');
  perform pg_temp.as_user(cal);
  perform pg_temp.fails(format('select public.city_service_advertise(%L)', j), 'job_gone');
  perform pg_temp.as_user(ann);
  bal := private.money_balance(ann);
  if public.city_service_advertise(j) <> 105 then raise exception 'advert fee'; end if;
  if private.money_balance(ann) <> bal - 105 then raise exception 'advert not charged'; end if;
  perform pg_temp.as_user(cal);
  perform pg_temp.fails(format('select public.city_service_bid(%L, ''own.1'', 2100)', j), 'wrong_trade');
  perform pg_temp.as_user(pip);
  perform pg_temp.fails(format('select public.city_service_bid(%L, ''own.1'', 2500)', j), 'price_outside_market');
  o := public.city_service_bid(j, 'own.1', 2400);
  if not exists (select 1 from public.push_outbox where user_id = ann and title = 'Offer received' and page = 'city') then raise exception 'offer not told'; end if;
  perform private.city_service_post(q, ann, (select min(kind) from public.city_service_kinds)) from public.city_places q where q.floors > 0 and not exists (select 1 from public.city_service_jobs x where x.place_id = q.id) order by q.id desc limit 1;
  if not exists (select 1 from public.push_outbox where user_id = ann and title = 'Your building needs service') then raise exception 'job not told'; end if;
  delete from public.city_service_jobs x where x.id = (select y.id from public.city_service_jobs y where y.owner_id = ann and y.id <> j order by y.opened_at desc, y.place_id desc limit 1);
  if (select status from public.city_service_offers where id = o) <> 'open' then raise exception 'accepted for an absent owner'; end if;
  perform pg_temp.fails(format('select public.city_service_answer(%L, true)', o), 'offer_gone');
  perform pg_temp.as_user(ann);
  if jsonb_array_length(public.city_service_inbox() -> 'toAnswer') <> 1 then raise exception 'inbox'; end if;
  bal := private.money_balance(ann); theirs := private.money_balance(pip);
  if public.city_service_answer(o, true) <> 'accepted' then raise exception 'answer'; end if;
  if private.money_balance(ann) <> bal - 2400 or private.money_balance(pip) <> theirs + 2400 then raise exception 'money moved wrong'; end if;
  if (select stage from public.city_service_jobs where id = j) <> 'taken' then raise exception 'job not taken'; end if;
  perform pg_temp.fails(format('select public.city_service_answer(%L, true)', o), 'offer_gone');

  j2 := pg_temp.job(ann, 'burstPipe');
  perform public.city_service_authority_set('own.1', 1);
  perform pg_temp.as_user(pip);
  perform public.city_service_authority_set('own.1', 5000);
  perform pg_temp.as_user(ann);
  o2 := public.city_service_call(j2, pip, 'own.1', 2100, 'own.1');
  if (select accepted_by from public.city_service_offers where id = o2) is distinct from 'manager' then raise exception 'manager did not take the call'; end if;
  perform pg_temp.job(ann, 'burstPipe');
  select id into j from public.city_service_jobs where owner_id = ann and stage = 'waiting';
  perform public.city_service_call(j, pip, 'own.1', 2100);
  perform pg_temp.job(ann, 'burstPipe');
  select id into j from public.city_service_jobs where owner_id = ann and stage = 'waiting';
  perform pg_temp.fails(format('select public.city_service_call(%L, %L, ''own.1'', 2100)', j, pip), 'pair_limit');

  j := pg_temp.job(null, 'dirtyOffice');
  perform pg_temp.as_user(cal);
  perform pg_temp.fails(format('select public.city_service_bid(%L, ''own.1'', 1900)', j), 'price_outside_market');
  theirs := private.money_balance(cal);
  o := public.city_service_bid(j, 'own.1', 1800);
  if (select accepted_by from public.city_service_offers where id = o) <> 'government' or private.money_balance(cal) <> theirs + 1800 then raise exception 'government job'; end if;

  bal := private.money_balance(cal);
  o := public.city_service_approach('own.2', ann, 'own.1', 'dirtyOffice', 1800);
  if private.money_balance(cal) <> bal - 50 then raise exception 'offer fee'; end if;
  perform pg_temp.fails(format('select public.city_service_approach(''own.2'', %L, ''own.1'', ''dirtyOffice'', 1800)', ann), 'already_offered');
  perform pg_temp.as_user(ann);
  perform public.city_service_mute(cal, 'own.2', true);
  if (select status from public.city_service_offers where id = o) <> 'declined' then raise exception 'mute declines'; end if;
  perform pg_temp.as_user(cal);
  perform pg_temp.fails(format('select public.city_service_approach(''own.2'', %L, ''own.1'', ''dirtyOffice'', 1800)', ann), 'muted');
  for i in 1 .. 4 loop
    insert into public.city_service_offers (sort, from_id, from_company, to_id, price, status, expires_at) values ('service', cal, 'own.2', ann, 1, 'declined', now());
  end loop;
  perform pg_temp.fails(format('select public.city_service_approach(''own.2'', %L, ''own.1'', ''burstPipe'', 2100)', pip), 'offer_limit');

  o := public.city_service_approach('own.1', ann, 'own.1', 'dirtyOffice', 1800);
  update public.city_service_offers set expires_at = now() - interval '1 minute' where id = o;
  perform private.city_service_tick();
  if (select status from public.city_service_offers where id = o) <> 'expired' then raise exception 'not expired'; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.city_service_answer(%L, true)', o), 'offer_gone');

  select count(*) into n from public.city_service_jobs where owner_id is null and stage = 'waiting';
  if n < 1 or n > 6 then raise exception 'government posted %', n; end if;
  perform private.city_service_tick();
  if (select count(*) from public.city_service_jobs where owner_id is null and stage = 'waiting') > 6 then raise exception 'government posted again'; end if;
  r := public.city_service_map('NO', 'oslo');
  if jsonb_array_length(r) < 1 then raise exception 'map empty'; end if;
  j := pg_temp.job(ann, 'burstPipe');
  update public.city_service_jobs set expires_at = now() - interval '1 day' where id = j;
  perform private.city_service_tick();
  perform pg_temp.as_user(ann);
  r := public.city_service_inbox();
  if not exists (select 1 from jsonb_array_elements(r -> 'lapsed') x where x ->> 'id' = j::text) then raise exception 'lapsed job missing'; end if;
  if exists (select 1 from jsonb_array_elements(r -> 'jobs') x where x ->> 'id' = j::text) then raise exception 'lapsed job still open'; end if;
  if r -> 'now' is null then raise exception 'server time missing'; end if;
  if has_function_privilege('anon', 'public.city_service_inbox()', 'execute') then raise exception 'anon can read'; end if;
  if has_table_privilege('authenticated', 'public.city_service_offers', 'select') then raise exception 'table open'; end if;
end $$;
