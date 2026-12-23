create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, zone text default 'UTC', cats text[] default array['events', 'daily', 'board', 'sale', 'bid', 'auction', 'shares', 'supplier',
  'delivery', 'contracts', 'franchise', 'gift', 'friends', 'messages', 'rank', 'race']) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code) values (u, nm, true, 'NO');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', cats);
  insert into private.push_players (user_id, timezone) values (u, zone);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise exception 'expected % got %: %', code, sqlerrm, sql; end if;
end $$;

create function pg_temp.at(stamp text) returns timestamptz language sql as $$ select (stamp || ' UTC')::timestamptz $$;

create function pg_temp.q(u uuid, cat text, ttl text, made timestamptz, key text default null) returns void language plpgsql as $$
begin
  perform private.queue_push(u, cat, ttl, ttl || ' body', key);
  update public.push_outbox set created_at = made where user_id = u and title = ttl and released_at is null and sent_at is null;
end $$;

create function pg_temp.out(u uuid) returns text[] language sql as $$
  select coalesce(array_agg(title order by released_at, id), '{}') from public.push_outbox where user_id = u and released_at is not null;
$$;

create function pg_temp.waiting(u uuid) returns int language sql as $$
  select count(*)::int from public.push_outbox where user_id = u and released_at is null and sent_at is null;
$$;

do $$
declare
  a uuid := pg_temp.mk('Cap Player'); i int;
begin
  perform pg_temp.q(a, 'sale', 'one', pg_temp.at('2026-12-10 09:00'));
  perform private.push_release(pg_temp.at('2026-12-10 09:01'));
  if pg_temp.out(a) <> array['one'] then raise exception 'first push: %', pg_temp.out(a); end if;
  perform pg_temp.q(a, 'sale', 'two', pg_temp.at('2026-12-10 10:00'));
  perform private.push_release(pg_temp.at('2026-12-10 10:01'));
  perform pg_temp.q(a, 'sale', 'three', pg_temp.at('2026-12-10 11:00'));
  perform pg_temp.q(a, 'messages', 'four', pg_temp.at('2026-12-10 11:00'));
  perform private.push_release(pg_temp.at('2026-12-10 11:01'));
  if pg_temp.out(a) <> array['one', 'two'] or pg_temp.waiting(a) <> 2 then raise exception 'third slot spent early: %', pg_temp.out(a); end if;
  perform private.push_release(pg_temp.at('2026-12-10 18:00'));
  if pg_temp.out(a) <> array['one', 'two', 'While you were away'] then raise exception 'no summary: %', pg_temp.out(a); end if;
  if (select body from public.push_outbox where user_id = a and category = 'summary') <> '2 updates: sales, messages.' then raise exception 'summary words'; end if;
  if (select count(*) from public.push_outbox where user_id = a and bundled_into is not null and sent_at is not null) <> 2 then raise exception 'bundled rows stay queued'; end if;

  perform pg_temp.q(a, 'board', 'urgent', pg_temp.at('2026-12-10 19:00'));
  perform private.push_release(pg_temp.at('2026-12-10 19:01'));
  if (pg_temp.out(a))[4] <> 'urgent' or pg_temp.waiting(a) <> 0 then raise exception 'serious held back by the cap: %', pg_temp.out(a); end if;
  perform pg_temp.q(a, 'sale', 'fifth', pg_temp.at('2026-12-10 20:00'));
  perform private.push_release(pg_temp.at('2026-12-10 20:01'));
  if cardinality(pg_temp.out(a)) <> 4 or pg_temp.waiting(a) <> 1 then raise exception 'cap broken: %', pg_temp.out(a); end if;
  perform pg_temp.q(a, 'board', 'night vote', pg_temp.at('2026-12-10 22:00'));
  perform private.push_release(pg_temp.at('2026-12-10 22:30'));
  if cardinality(pg_temp.out(a)) <> 4 then raise exception 'serious sent in quiet hours: %', pg_temp.out(a); end if;
  perform private.push_release(pg_temp.at('2026-12-11 08:00'));
  if (pg_temp.out(a))[5:6] <> array['fifth', 'night vote'] then raise exception 'carried over push lost: %', pg_temp.out(a); end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Serious Player');
begin
  perform pg_temp.q(a, 'sale', 'plain a', pg_temp.at('2026-12-10 09:00'));
  perform pg_temp.q(a, 'sale', 'plain b', pg_temp.at('2026-12-10 09:00'));
  perform pg_temp.q(a, 'sale', 'plain c', pg_temp.at('2026-12-10 09:00'));
  perform pg_temp.q(a, 'board', 'vote', pg_temp.at('2026-12-10 09:00'));
  perform private.push_release(pg_temp.at('2026-12-10 09:01'));
  if pg_temp.out(a) <> array['vote', 'While you were away'] then raise exception 'serious not first or burst not bundled: %', pg_temp.out(a); end if;
  if (select body from public.push_outbox where user_id = a and category = 'summary') <> '3 updates: sales.' then raise exception 'burst summary'; end if;
  perform pg_temp.q(a, 'sale', 'late plain', pg_temp.at('2026-12-10 12:00'));
  perform pg_temp.q(a, 'board', 'late vote', pg_temp.at('2026-12-10 12:00'));
  perform private.push_release(pg_temp.at('2026-12-10 12:01'));
  if (pg_temp.out(a))[3] <> 'late vote' or pg_temp.waiting(a) <> 1
     or (select body from public.push_outbox where user_id = a and title = 'late vote') <> 'late vote body' then
    raise exception 'last slot with serious: %', pg_temp.out(a);
  end if;
end $$;

do $$
declare
  utc uuid := pg_temp.mk('Utc Player'); oslo uuid := pg_temp.mk('Oslo Player', 'Europe/Oslo'); tokyo uuid := pg_temp.mk('Tokyo Player', 'Asia/Tokyo');
  la uuid := pg_temp.mk('West Player', 'America/Los_Angeles'); who uuid;
begin
  foreach who in array array[utc, oslo, tokyo, la] loop perform pg_temp.q(who, 'sale', 'night', pg_temp.at('2027-01-10 21:00')); end loop;
  perform private.push_release(pg_temp.at('2027-01-10 21:30'));
  if cardinality(pg_temp.out(utc)) <> 1 or cardinality(pg_temp.out(oslo)) <> 0 or cardinality(pg_temp.out(tokyo)) <> 0 or cardinality(pg_temp.out(la)) <> 1 then
    raise exception 'quiet hours 21:30 UTC: % % % %', pg_temp.out(utc), pg_temp.out(oslo), pg_temp.out(tokyo), pg_temp.out(la);
  end if;
  foreach who in array array[utc] loop perform pg_temp.q(who, 'sale', 'late', pg_temp.at('2027-01-10 22:00')); end loop;
  perform private.push_release(pg_temp.at('2027-01-10 22:00'));
  perform private.push_release(pg_temp.at('2027-01-10 22:59'));
  if cardinality(pg_temp.out(utc)) <> 1 then raise exception 'sent in the night: %', pg_temp.out(utc); end if;
  if cardinality(pg_temp.out(tokyo)) <> 0 then raise exception 'tokyo before 08:00: %', pg_temp.out(tokyo); end if;
  perform private.push_release(pg_temp.at('2027-01-10 23:00'));
  if cardinality(pg_temp.out(tokyo)) <> 1 or cardinality(pg_temp.out(oslo)) <> 0 then raise exception 'tokyo morning: % %', pg_temp.out(tokyo), pg_temp.out(oslo); end if;
  perform private.push_release(pg_temp.at('2027-01-11 00:00'));
  perform private.push_release(pg_temp.at('2027-01-11 06:59'));
  if cardinality(pg_temp.out(utc)) <> 1 or cardinality(pg_temp.out(oslo)) <> 0 then raise exception 'midnight: % %', pg_temp.out(utc), pg_temp.out(oslo); end if;
  perform private.push_release(pg_temp.at('2027-01-11 07:00'));
  if cardinality(pg_temp.out(oslo)) <> 1 then raise exception 'oslo morning: %', pg_temp.out(oslo); end if;
  perform private.push_release(pg_temp.at('2027-01-11 08:00'));
  if cardinality(pg_temp.out(utc)) <> 2 then raise exception 'utc morning: %', pg_temp.out(utc); end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Once Player'); b uuid := pg_temp.mk('Off Player', 'UTC', array['gift']); c uuid := pg_temp.mk('Seen Player');
begin
  perform private.queue_push(a, 'sale', 'same', 'thing', 'trade:1');
  perform private.queue_push(a, 'sale', 'same', 'thing', 'trade:1');
  perform private.queue_push(a, 'sale', 'plain', 'thing');
  perform private.queue_push(a, 'sale', 'plain', 'thing');
  if (select count(*) from public.push_outbox where user_id = a) <> 2 then raise exception 'queued twice'; end if;
  update public.push_outbox set sent_at = now() where user_id = a;
  perform private.queue_push(a, 'sale', 'same', 'thing', 'trade:1');
  if (select count(*) from public.push_outbox where user_id = a) <> 2 then raise exception 'pushed the same thing again'; end if;

  perform private.queue_push(b, 'sale', 'off', 'off');
  if exists (select 1 from public.push_outbox where user_id = b) then raise exception 'queued for a switch that is off'; end if;
  perform pg_temp.q(b, 'gift', 'gift on', pg_temp.at('2026-12-10 09:00'));
  update public.device_tokens set categories = '{}' where user_id = b;
  perform private.push_release(pg_temp.at('2026-12-10 09:01'));
  if cardinality(pg_temp.out(b)) <> 0 or pg_temp.waiting(b) <> 0 then raise exception 'sent after the switch went off'; end if;

  update public.profiles set last_seen_at = pg_temp.at('2026-12-10 09:00') where id = c;
  perform pg_temp.q(c, 'sale', 'seen in app', pg_temp.at('2026-12-10 08:59'));
  perform pg_temp.q(c, 'sale', 'while playing', pg_temp.at('2026-12-10 09:00:30'));
  perform private.push_release(pg_temp.at('2026-12-10 09:01'));
  if cardinality(pg_temp.out(c)) <> 0 or pg_temp.waiting(c) <> 1 then raise exception 'pushed to a player in the app'; end if;
  perform private.push_release(pg_temp.at('2026-12-10 09:05'));
  if pg_temp.out(c) <> array['while playing'] then raise exception 'held push lost: %', pg_temp.out(c); end if;
end $$;

do $$
declare
  a uuid := pg_temp.mk('Local Player'); r jsonb;
  noon timestamptz := date_trunc('day', now() at time zone 'utc') at time zone 'utc' + interval '1 day 12 hours';
begin
  if has_function_privilege('anon', 'public.push_plan(text, int, jsonb)', 'execute') or not has_function_privilege('authenticated', 'public.push_plan(text, int, jsonb)', 'execute')
     or has_function_privilege('authenticated', 'private.queue_push(uuid, text, text, text, text)', 'execute')
     or has_table_privilege('authenticated', 'private.push_players', 'select') or has_table_privilege('authenticated', 'private.push_local', 'insert') then
    raise exception 'push permissions';
  end if;
  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.push_plan(''UTC'', 18, ''[]'')', 'not_signed_in');
  perform pg_temp.as_user(a);
  perform pg_temp.fails('select public.push_plan(''UTC'', 24, ''[]'')', 'invalid_value');
  perform pg_temp.fails('select public.push_plan(''UTC'', 18, ''{}'')', 'invalid_value');
  perform pg_temp.fails('select public.push_plan(''UTC'', 18, ''[{"category":"sale","at":1}]'')', 'invalid_value');
  r := public.push_plan('Europe/Oslo', 19, jsonb_build_array(
    jsonb_build_object('category', 'events', 'at', extract(epoch from noon)),
    jsonb_build_object('category', 'daily', 'at', extract(epoch from noon + interval '1 minute')),
    jsonb_build_object('category', 'daily', 'at', extract(epoch from noon + interval '30 days'))));
  if (r ->> 'sent')::int <> 0 then raise exception 'sent today: %', r; end if;
  if (select timezone || ' ' || reminder_hour from private.push_players where user_id = a) <> 'Europe/Oslo 19'
     or (select count(*) from private.push_local where user_id = a) <> 2 then raise exception 'plan not stored'; end if;
  perform public.push_plan('Not/AZone', 19, jsonb_build_array(jsonb_build_object('category', 'events', 'at', extract(epoch from noon)),
    jsonb_build_object('category', 'daily', 'at', extract(epoch from noon + interval '1 minute'))));
  if (select timezone from private.push_players where user_id = a) <> 'Europe/Oslo' then raise exception 'bad zone replaced a good one'; end if;

  perform pg_temp.q(a, 'sale', 'x', noon - interval '1 hour');
  perform pg_temp.q(a, 'messages', 'y', noon - interval '1 hour');
  perform private.push_release(noon - interval '30 minutes');
  if cardinality(pg_temp.out(a)) <> 0 then raise exception 'phone pushes not counted: %', pg_temp.out(a); end if;
  perform private.push_release(noon + interval '6 hours');
  if pg_temp.out(a) <> array['While you were away'] then raise exception 'third slot with phone pushes: %', pg_temp.out(a); end if;

  perform public.push_plan('Europe/Oslo', 19, '[]');
  if exists (select 1 from private.push_local where user_id = a) then raise exception 'cancelled phone pushes kept'; end if;
  insert into private.push_local (user_id, category, fire_at) values (a, 'daily', now() - interval '1 minute');
  perform public.push_plan('Europe/Oslo', 19, '[]');
  if (select count(*) from private.push_local where user_id = a) <> 1 then raise exception 'fired phone push forgotten'; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Player'); ben uuid := pg_temp.mk('Ben Player'); week int := private.friend_week() - 1;
begin
  perform pg_temp.as_user(ann);
  insert into public.friendships (requester_id, addressee_id) values (ann, ben);
  update public.friendships set status = 'accepted' where requester_id = ann;
  insert into public.chat_messages (thread, sender_id, kind, body) values ('friend:' || least(ann, ben) || ':' || greatest(ann, ben), ann, 'text', 'private words 500');
  insert into public.chat_messages (thread, sender_id, kind, body) values ('friend:' || least(ann, ben) || ':' || greatest(ann, ben), ann, 'text', 'again');
  insert into public.friend_notices (recipient_id, sender_id, text) values (ben, ann, 'Ann Player passed you in net worth.');
  insert into public.player_market_trades (listing_id, seller_id, buyer_id, kind, country_code, subject, quantity, unit_price, total, fee)
    values (null, ben, ann, 'goods', 'NO', 'flour', 1, 10, 10, 0);
  if (select count(*) from public.push_outbox where user_id = ben and category = 'friends') <> 1
     or (select count(*) from public.push_outbox where user_id = ann and category = 'friends') <> 1
     or (select count(*) from public.push_outbox where user_id = ben and category = 'messages') <> 1
     or (select count(*) from public.push_outbox where user_id = ben and category = 'rank') <> 1
     or (select count(*) from public.push_outbox where user_id = ben and category = 'sale') <> 1 then
    raise exception 'triggers: %', (select jsonb_agg(category) from public.push_outbox where user_id in (ann, ben));
  end if;
  if exists (select 1 from public.push_outbox where user_id in (ann, ben) and (title || body) ~ 'private words|500|flour') then raise exception 'private content in a push'; end if;

  insert into public.friend_race_scores (user_id, week, growth) values (ann, week, 0.1), (ben, week, 0.2);
  perform private.push_race(now());
  perform private.push_race(now());
  if (select count(*) from public.push_outbox where user_id = ben and category = 'race') <> 1 then raise exception 'race push'; end if;

  delete from auth.users where id = ben;
  if exists (select 1 from private.push_players where user_id = ben) or exists (select 1 from public.push_outbox where user_id = ben) then raise exception 'push data kept after deletion'; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Challenge One'); b uuid := pg_temp.mk('Challenge Two'); cid uuid;
begin
  insert into public.friend_challenges (challenger_id, opponent_id, goal) values (a, b, 'sales') returning id into cid;
  if not exists (select 1 from public.push_outbox where user_id = b and category = 'friends' and title like '% challenged you') then raise exception 'no push for a challenge'; end if;
  update public.friend_challenges set status = 'accepted', week = 1 where id = cid;
  if not exists (select 1 from public.push_outbox where user_id = a and title like '% accepted your challenge') then raise exception 'no push for the answer'; end if;
  update public.friend_challenges set status = 'done' where id = cid;
  if (select count(*) from public.push_outbox where user_id in (a, b) and title = 'Your challenge is over') <> 2 then raise exception 'no push for the result'; end if;
end $$;
