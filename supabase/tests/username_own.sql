create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, anon boolean, device text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, country_code, level, last_seen_at)
    values (u, nm, true, 'NO', 5, now());
  if device is not null then insert into public.device_leases (user_id, device_id) values (u, device); end if;
  return u;
end $$;

create temp table un_cast (k text primary key, id uuid);
insert into un_cast values
  ('old', pg_temp.mk('Matas', true, 'device-owner-0001')),
  ('me', pg_temp.mk('Player AB12', false, 'device-owner-0001')),
  ('stranger', pg_temp.mk('Odd', false, 'device-other-0002')),
  ('ghost', pg_temp.mk('Lena', true, 'device-other-0003')),
  ('sibling', pg_temp.mk('Kari', false, 'device-owner-0001'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from un_cast where k = $1 $$;

update public.profiles set username = 'Matas' where id = pg_temp.id('old');
insert into public.username_reservations (name_key, owner_id) values ('matas', pg_temp.id('old'));
update public.profiles set username = 'Odd' where id = pg_temp.id('stranger');
insert into public.username_reservations (name_key, owner_id) values ('odd', pg_temp.id('stranger'));

do $$
declare me uuid := pg_temp.id('me'); r text;
begin
  if not private.own_account(me, pg_temp.id('old')) then raise exception 'an anonymous account on the same device is the player''s own'; end if;
  if private.own_account(me, pg_temp.id('sibling')) then raise exception 'a signed-in account on the same device is someone else'; end if;
  if private.own_account(me, pg_temp.id('ghost')) then raise exception 'an anonymous account on another device is someone else'; end if;
  if private.own_account(me, pg_temp.id('stranger')) then raise exception 'a stranger is not the player'; end if;

  if private.username_state(me, 'Matas') <> 'ok' then raise exception 'own older name reads taken'; end if;
  if private.username_state(me, 'matas') <> 'ok' then raise exception 'own older name in other case reads taken'; end if;
  if private.username_state(me, 'Odd') <> 'taken' then raise exception 'stranger''s name not taken'; end if;
  if private.username_state(me, 'Lena') <> 'taken' then raise exception 'anonymous stranger''s name not taken'; end if;
  if private.username_state(me, 'Kari') <> 'taken' then raise exception 'same-device signed-in name not taken'; end if;

  perform pg_temp.as_user(me);
  r := public.claim_username('Matas');
  if r <> 'ok' then raise exception 'claiming own older name: %', r; end if;
  if (select owner_id from public.username_reservations where name_key = 'matas') <> me then raise exception 'reservation did not move to the player'; end if;
  if (select username from public.profiles where id = me) <> 'Matas' then raise exception 'name not set'; end if;
  if (select username from public.profiles where id = pg_temp.id('old')) is not null then raise exception 'older account kept the username'; end if;

  r := public.claim_username('Matas');
  if r <> 'ok' then raise exception 'claiming own current name again: %', r; end if;
  if private.username_state(me, 'Matas') <> 'ok' then raise exception 'own current name reads taken'; end if;

  r := public.claim_username('Odd');
  if r <> 'taken' then raise exception 'claimed a stranger''s name: %', r; end if;

  perform pg_temp.as_user(pg_temp.id('stranger'));
  if private.username_state(pg_temp.id('stranger'), 'Matas') <> 'taken' then raise exception 'the player''s name is free to a stranger'; end if;
  r := public.claim_username('Matas');
  if r <> 'taken' then raise exception 'stranger took the player''s name: %', r; end if;
end $$;

do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (a, 'authenticated', 'authenticated'), (b, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code) values (a, 'Sigrid', true, 'NO'), (b, 'Player CD34', true, 'NO');
  insert into auth.identities (user_id, provider, provider_id) values (a, 'apple', 'apple-sub-1'), (b, 'apple', 'apple-sub-1');
  if private.username_state(b, 'Sigrid') <> 'ok' then raise exception 'same Apple identity reads taken'; end if;
end $$;
