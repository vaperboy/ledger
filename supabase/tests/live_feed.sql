create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text, lvl int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, level, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, lvl, now());
  return u;
end $$;

create temp table lf_cast (k text primary key, id uuid);
insert into lf_cast values ('a', pg_temp.mk_player('Ada Feed', 'NO', 10)), ('b', pg_temp.mk_player('Bo Feed', 'UK', 10)), ('c', pg_temp.mk_player('Cy Feed', 'US', 10));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from lf_cast where k = $1 $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); c0 bigint; r jsonb; n int;
begin
  perform pg_temp.as_user(a);
  c0 := (public.live_since(null) ->> 'cursor')::bigint;
  perform public.send_friend_request(b);
  perform pg_temp.as_user(b);
  r := public.live_since(c0);
  if not exists (select 1 from jsonb_array_elements(r -> 'events') e where e ->> 'kind' = 'friends' and e ->> 'topic' = 'u:' || b::text) then
    raise exception 'friend pulse missing for b: %', r;
  end if;
  perform pg_temp.as_user(c);
  r := public.live_since(c0);
  if jsonb_array_length(r -> 'events') <> 0 then raise exception 'c saw a private pulse: %', r; end if;
  perform pg_temp.as_user(null);
  perform pg_temp.expect_error('select public.live_since(null)', 'not_signed_in');

  perform pg_temp.as_user(c);
  c0 := (public.live_since(null) ->> 'cursor')::bigint;
  perform private.pulse('auctions', 'test', 'x');
  perform private.pulse('auctions', 'test', 'x');
  select count(*) into n from public.live_feed where topic = 'auctions' and kind = 'test' and ref = 'x';
  if n <> 1 then raise exception 'one-second rule failed: %', n; end if;
  r := public.live_since(c0);
  if not exists (select 1 from jsonb_array_elements(r -> 'events') e where e ->> 'topic' = 'auctions' and e ->> 'kind' = 'test') then
    raise exception 'public pulse missing for c: %', r;
  end if;
end $$;

do $$
declare b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); n int;
begin
  perform pg_temp.as_user(c);
  set local role authenticated;
  select count(*) into n from public.live_feed where topic = 'u:' || b::text;
  if n <> 0 then reset role; raise exception 'c read b private rows: %', n; end if;
  select count(*) into n from public.live_feed where topic = 'auctions';
  if n = 0 then reset role; raise exception 'public topic unreadable'; end if;
  reset role;
end $$;

do $$
declare c uuid := pg_temp.id('c'); oldest bigint; r jsonb;
begin
  insert into public.live_feed (topic, kind, ref) select 'news', 'filler', i::text from generate_series(1, 5) i;
  delete from public.live_feed where id not in (select id from public.live_feed order by id desc limit 3);
  select min(id) into oldest from public.live_feed;
  perform pg_temp.as_user(c);
  r := public.live_since(oldest - 2);
  if (r ->> 'reset')::boolean is not true then raise exception 'reset expected: %', r; end if;
end $$;

do $$
begin
  if has_function_privilege('anon', 'public.live_since(bigint,text[])', 'execute') then
    raise exception 'anon may run live_since';
  end if;
end $$;
