create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, level) values (u, nm, true, now() - interval '40 days', 25);
  return u;
end $$;

create function pg_temp.thread(x uuid, y uuid) returns text language sql as $$
  select 'friend:' || least(x, y)::text || ':' || greatest(x, y)::text $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise; end if;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'a', pg_temp.mk_player('Ada Ames');
insert into cast_ids select 'b', pg_temp.mk_player('Ben Beta');
insert into cast_ids select 'c', pg_temp.mk_player('Cy Chase');
insert into cast_ids select 'd', pg_temp.mk_player('Di Dune');
insert into cast_ids select 'e', pg_temp.mk_player('Ed Earle');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

insert into public.friendships (requester_id, addressee_id, status) values
  (pg_temp.id('a'), pg_temp.id('b'), 'accepted'),
  (pg_temp.id('d'), pg_temp.id('e'), 'accepted');

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); t text := pg_temp.thread(pg_temp.id('a'), pg_temp.id('b')); r jsonb; mid bigint; n int;
begin
  perform pg_temp.as_user(a);
  r := public.send_chat(t, 'text', 'hello', '{}'::jsonb, 'r-chat-0000001');
  mid := (r ->> 'id')::bigint;
  if mid is null then raise exception 'no id: %', r; end if;
  r := public.send_chat(t, 'text', 'hello', '{}'::jsonb, 'r-chat-0000001');
  if not coalesce((r ->> 'replayed')::boolean, false) or (r ->> 'id')::bigint <> mid then raise exception 'not replayed: %', r; end if;
  select count(*) into n from public.chat_messages where thread = t;
  if n <> 1 then raise exception 'rows: %', n; end if;
  perform pg_temp.as_user(b);
  r := public.chat_since(t, 0);
  if jsonb_array_length(r -> 'messages') <> 1 or (r #>> '{messages,0,body}') <> 'hello' then raise exception 'since: %', r; end if;
  if (r #>> array['theirs', a::text, 'delivered'])::bigint <> 0 then raise exception 'delivered: %', r; end if;
  perform public.chat_read(t, mid);
  perform pg_temp.as_user(a);
  r := public.chat_since(t, 0);
  if (r #>> array['theirs', b::text, 'read'])::bigint <> mid then raise exception 'read: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); t text := pg_temp.thread(pg_temp.id('a'), pg_temp.id('b'));
begin
  perform pg_temp.as_user(c);
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', ''hi'', ''{}'', ''r-chat-0000002'')', t), 'not_your_thread');
  perform pg_temp.fails(format('select public.chat_since(%L, 0)', t), 'not_your_thread');
  insert into public.blocks (blocker_id, blocked_id) values (a, b);
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', ''hi'', ''{}'', ''r-chat-0000003'')', t), 'not_your_thread');
  perform pg_temp.fails(format('select public.chat_since(%L, 0)', t), 'not_your_thread');
  perform pg_temp.as_user(b);
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', ''hi'', ''{}'', ''r-chat-0000004'')', t), 'not_your_thread');
  perform pg_temp.fails(format('select public.chat_since(%L, 0)', t), 'not_your_thread');
  delete from public.blocks where blocker_id = a and blocked_id = b;
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
end $$;

do $$
declare d uuid := pg_temp.id('d'); e uuid := pg_temp.id('e'); a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); t text := pg_temp.thread(pg_temp.id('d'), pg_temp.id('e'));
        l uuid := gen_random_uuid(); o uuid := gen_random_uuid(); dt text; r jsonb; i int;
begin
  insert into public.market_listings (id, seller_id, kind, title, item, price, currency) values (l, a, 'car', 'Test car', '{"id":"i1","kind":"car","title":"Test car"}'::jsonb, 100, 'USD');
  insert into public.market_offers (id, listing_id, buyer_id, seller_id, kind, price, status) values (o, l, b, a, 'buy', 100, 'pending');
  dt := 'deal:' || o::text;
  perform pg_temp.as_user(b);
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', ''hi'', ''{}'', ''r-chat-0000005'')', dt), 'invalid_request');
  perform pg_temp.fails(format('select public.send_chat(%L, ''offer'', '''', ''{"price":90}'', ''r-chat-0000009'')', dt), 'invalid_request');
  r := public.send_chat(dt, 'figures', '', '{"price":90}'::jsonb, 'r-chat-0000006');
  if (r ->> 'id') is null then raise exception 'figures card: %', r; end if;
  perform pg_temp.as_user(d);
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', %L, ''{}'', ''r-chat-0000007'')', t, repeat('x', 201)), 'message_rejected');
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', ''what a b1tch'', ''{}'', ''r-chat-0000008'')', t), 'message_rejected');
  for i in 1..20 loop
    perform public.send_chat(t, 'text', 'm' || i, '{}'::jsonb, 'r-chat-rate-' || lpad(i::text, 3, '0'));
  end loop;
  perform pg_temp.fails(format('select public.send_chat(%L, ''text'', ''one more'', ''{}'', ''r-chat-rate-021'')', t), 'rate_limited');
end $$;

do $$
declare e uuid := pg_temp.id('e'); t text := pg_temp.thread(pg_temp.id('d'), pg_temp.id('e')); r jsonb; mid bigint;
begin
  perform pg_temp.as_user(e);
  r := public.chat_unread();
  if jsonb_array_length(r) <> 1 or r #>> '{0,thread}' <> t or (r #>> '{0,count}')::int <> 20 then raise exception 'unread: %', r; end if;
  mid := (r #>> '{0,last}')::bigint;
  perform public.chat_read(t, mid);
  r := public.chat_unread();
  if r <> '[]'::jsonb then raise exception 'unread after read: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); r jsonb; f jsonb;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, c, 'accepted');
  update public.profiles set privacy = 'private' where id = c;
  update public.profiles set last_seen_at = now() where id = b;
  perform pg_temp.as_user(a);
  r := public.friends_presence();
  select x into f from jsonb_array_elements(r -> 'friends') x where x ->> 'playerID' = b::text;
  if not coalesce((f ->> 'online')::boolean, false) then raise exception 'b offline: %', r; end if;
  if exists (select 1 from jsonb_array_elements(r -> 'friends') x where x ->> 'playerID' = c::text) then raise exception 'private friend listed: %', r; end if;
  update public.profiles set last_seen_at = now() - interval '10 minutes' where id = b;
  r := public.friends_presence();
  select x into f from jsonb_array_elements(r -> 'friends') x where x ->> 'playerID' = b::text;
  if coalesce((f ->> 'online')::boolean, true) then raise exception 'b online: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); c uuid := pg_temp.id('c'); t text := pg_temp.thread(pg_temp.id('a'), pg_temp.id('b'));
begin
  perform pg_temp.as_user(a);
  if not private.may_talk('thread:' || t) then raise exception 'a refused'; end if;
  perform pg_temp.as_user(c);
  if private.may_talk('thread:' || t) then raise exception 'c allowed'; end if;
end $$;
