create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;

do $$
declare a uuid := pg_temp.mk('Amy Moved'); b uuid := pg_temp.mk('Bo Moved'); c uuid := pg_temp.mk('Cy Apart');
begin
  update private.store_flags set enabled = false where key = 'gate_apple';
  insert into auth.identities (user_id, provider, provider_id) values (a, 'apple', 'sub-moved'), (c, 'apple', 'sub-other');
  perform pg_temp.as_user(a); perform public.register_device('device-aaaaaaaa');
  perform pg_temp.as_user(c); perform public.register_device('device-cccccccc');
  update auth.identities set user_id = b where provider_id = 'sub-moved';
  perform pg_temp.as_user(b); perform public.register_device('device-bbbbbbbb');
  if not private.linked(a, b) then raise exception 'a moved Apple identity does not link the accounts'; end if;
  if private.linked(a, c) or private.linked(b, c) then raise exception 'unrelated accounts linked'; end if;
  if exists (select 1 from public.account_signals where hash like '%sub%') then raise exception 'hash only'; end if;
end $$;
