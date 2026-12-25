\ir fixtures/market.sql
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now() - interval '1 day');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['city']);
  return u;
end $$;
create function pg_temp.got(u uuid) returns text[] language sql as $$
  select coalesce(array_agg(title || ' | ' || coalesce(page, '-') order by id), '{}') from public.push_outbox where user_id = u;
$$;

do $$
declare ann uuid := pg_temp.mk('Ann Shop'); ben uuid := pg_temp.mk('Ben Shop'); a text; b text; vid uuid;
begin
  perform set_config('request.jwt.claim.sub', ann::text, true);
  perform public.city_browse('NO', 'oslo');
  select id into a from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id limit 1;
  select id into b from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id offset 1 limit 1;
  insert into private.city_rivalries (a_place, b_place, a_owner, b_owner, trade) values (a, b, ann, ben, 'cafe') returning id into vid;
  if pg_temp.got(ben) <> array['A contest for your shop | map'] or pg_temp.got(ann) <> '{}' then raise exception 'ask push % %', pg_temp.got(ann), pg_temp.got(ben); end if;
  perform set_config('request.jwt.claim.sub', ben::text, true);
  update private.city_rivalries set status = 'running', ends_at = now() where id = vid;
  if pg_temp.got(ann) <> array['Your contest has started | map'] then raise exception 'start push %', pg_temp.got(ann); end if;
  perform set_config('request.jwt.claim.sub', '', true);
  update private.city_rivalries set status = 'done', winner = ann where id = vid;
  if not ('You won the contest | map' = any (pg_temp.got(ann))) or not ('The contest is over | map' = any (pg_temp.got(ben))) then raise exception 'end push % %', pg_temp.got(ann), pg_temp.got(ben); end if;
  insert into public.city_holds (place_id, owner_id, tenure, source, billed_until) values (b, ben, 'own', 'city', now() + interval '4 days') on conflict do nothing;
  delete from public.push_outbox;
  perform set_config('request.jwt.claim.sub', ann::text, true);
  insert into private.city_party (place_id, opened_at, guest_id) values (b, now(), ann);
  if pg_temp.got(ben) <> '{}' then raise exception 'a visit pushed %', pg_temp.got(ben); end if;
  update private.city_party set gift = 'cake' where place_id = b and guest_id = ann;
  if pg_temp.got(ben) <> array['A gift for your opening | map'] then raise exception 'gift push %', pg_temp.got(ben); end if;
end $$;
