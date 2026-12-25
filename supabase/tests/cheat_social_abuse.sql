create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true),
         set_config('request.jwt.claims', case when u is null then '' else json_build_object('sub', u, 'role', 'authenticated')::text end, true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '80 days', now());
  return u;
end $$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if position(code in msg) = 0 then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;
create temp table who (k text primary key, id uuid);
insert into who values ('a', pg_temp.mk('Ada Abuse')), ('b', pg_temp.mk('Ben Target'));
grant select on who to authenticated;
grant execute on all functions in schema pg_temp to authenticated;

do $$
declare a uuid := (select id from who where k = 'a'); b uuid := (select id from who where k = 'b');
begin
  perform pg_temp.as_user(a);
  set local role authenticated;
  perform pg_temp.fails(format('update public.profiles set country_code = ''SE'' where id = %L', a), 'permission denied');
  update public.profiles set avatar_colour = 2 where id = a;
  perform pg_temp.fails(format('insert into public.reports (reporter_id, target_id, reason, created_at) values (%L, %L, ''spam'', now() - interval ''1 year'')', a, b), 'permission denied');
  perform pg_temp.fails(format('insert into public.reports (reporter_id, target_id, reason, action, resolved_by) values (%L, %L, ''spam'', repeat(''x'', 100000), %L)', a, b, b), 'permission denied');
  for i in 1 .. 20 loop
    insert into public.reports (reporter_id, target_id, reason, note) values (a, b, 'spam', 'n');
  end loop;
  perform pg_temp.fails(format('insert into public.reports (reporter_id, target_id, reason) values (%L, %L, ''spam'')', a, b), 'rate_limited');
  reset role;
  if (select country_code from public.profiles where id = a) <> 'NO' then raise exception 'country moved'; end if;
end $$;

do $$
declare a uuid := (select id from who where k = 'a'); ids uuid[] := '{}'; u uuid; n int;
begin
  for i in 1 .. 60 loop
    u := pg_temp.mk('Pal ' || chr(65 + i % 26) || chr(65 + i / 26));
    insert into public.friendships (requester_id, addressee_id, status) values (a, u, 'accepted');
    ids := ids || u;
  end loop;
  perform pg_temp.as_user(a);
  n := public.send_pass_notices(ids[1:50]);
  n := n + public.send_pass_notices(ids[51:60]);
  if n > 50 then raise exception 'one player sent % notices in a day', n; end if;
end $$;

do $$
declare a uuid := (select id from who where k = 'a');
begin
  perform pg_temp.as_user(a);
  perform pg_temp.fails('select public.join_club((select id from public.association_clubs where region = ''NO'' and not needs_approval and min_level <= 1 limit 1), ''own.1'', (select trade_name from public.association_clubs where region = ''NO'' and not needs_approval and min_level <= 1 limit 1), ''Oslo'', null)', 'invalid_company');
  insert into public.association_clubs (id, name, region, monthly_fee, discount_cap, standards, owner_id, owner_name, needs_approval, min_level)
    values ('pg.test000001', 'Oslo Only', 'NO', 0, 0.05, '{}', (select id from who where k = 'b'), 'Ben', false, 0);
  perform pg_temp.fails('select public.join_club(''pg.test000001'', ''own.1'', ''Bakery'', ''Oslo'', null)', 'invalid_company');
  perform pg_temp.fails('select public.apply_to_group(''pg.test000001'', ''own.1'', ''Firm'', ''Bakery'', null, '''')', 'invalid_application');
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    select a, 'own.' || n, 'Firm', 'Bakery', 'Oslo', 'NO' from generate_series(1, 12) n;
  for i in 1 .. 50 loop
    perform public.join_club('pg.test000001', 'own.' || i, 'Bakery', 'Oslo', 'NO');
  end loop;
  perform pg_temp.fails('select public.join_club(''pg.test000001'', ''own.51'', ''Bakery'', ''Oslo'', ''NO'')', 'rate_limited');
end $$;

do $$
declare a uuid := (select id from who where k = 'a'); b uuid := (select id from who where k = 'b'); t text; d uuid; lst uuid;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  t := 'friend:' || least(a, b) || ':' || greatest(a, b);
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.send_chat(%L, ''figures'', ''what a b1tch'', ''{}'', ''cheat-chat-001'')', t), 'message_rejected');
  perform pg_temp.fails(format('select public.send_chat(%L, ''vote'', ''fuck you'', ''{}'', ''cheat-chat-002'')', t), 'message_rejected');
  perform pg_temp.fails(format('select public.send_chat(%L, ''offer'', '''', ''{"amount":1,"line":"Fuck you"}'', ''cheat-chat-003'')', t), 'message_rejected');
  perform pg_temp.fails(format('select public.send_chat(%L, ''offer'', '''', ''{"amount":1,"details":[{"label":"a","value":"cunt"}]}'', ''cheat-chat-004'')', t), 'message_rejected');
  perform public.send_chat(t, 'figures', '', '{"price":90,"line":"Price"}'::jsonb, 'cheat-chat-005');

  insert into public.market_listings (seller_id, kind, title, item, price, currency)
    values (b, 'equipment', 'Oven', '{"id":"oven-1"}'::jsonb, 100, 'NOK') returning id into lst;
  insert into public.market_offers (listing_id, buyer_id, seller_id, kind, price) values (lst, a, b, 'offer', 90) returning id into d;
  insert into public.blocks (blocker_id, blocked_id) values (b, a);
  perform pg_temp.fails(format('select public.send_chat(%L, ''figures'', ''hello'', ''{}'', ''cheat-chat-006'')', 'deal:' || d), 'not_your_thread');
end $$;

do $$
declare own uuid := pg_temp.mk('Owen Invite'); pal uuid := pg_temp.mk('Pia Invite'); place text; fid uuid; v uuid;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (own, pal, 'accepted');
  perform pg_temp.as_user(own);
  perform public.city_browse('NO', 'oslo');
  select id into place from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id limit 1;
  insert into private.city_funding (country_code, city_id, kind, place_id, target, expires_at, owner_id)
    select 'NO', 'oslo', kind, place, 100000, now() + interval '5 days', own from private.funding_kinds where not owned limit 1 returning id into fid;
  perform public.funding_invite(fid, pal);
  perform pg_temp.fails(format('select public.funding_invite(%L, %L)', fid, pal), 'already_invited');
end $$;
