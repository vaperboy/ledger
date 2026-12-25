\ir fixtures/market.sql
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now() - interval '1 day');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['city', 'friends']);
  return u;
end $$;
create function pg_temp.got(u uuid) returns text[] language sql as $$
  select coalesce(array_agg(title order by id), '{}') from public.push_outbox where user_id = u;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Goal'); ben uuid := pg_temp.mk('Ben Goal'); boss uuid := pg_temp.mk('Boss Goal');
  wk int := private.friend_week(); spot text; fid uuid; k text; r jsonb; msg text;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (ann, ben, 'accepted');
  delete from public.push_outbox;
  insert into public.friend_goal_units (user_id, week, units) values (ann, wk, 100);
  if pg_temp.got(ann) <> '{}' or pg_temp.got(ben) <> '{}' then raise exception 'early goal % %', pg_temp.got(ann), pg_temp.got(ben); end if;
  insert into public.friend_goal_units (user_id, week, units) values (ben, wk, 900);
  if pg_temp.got(ann) <> array['Shared goal reached'] or pg_temp.got(ben) <> array['Shared goal reached'] then raise exception 'goal % %', pg_temp.got(ann), pg_temp.got(ben); end if;
  update public.friend_goal_units set units = 950 where user_id = ben;
  if cardinality(pg_temp.got(ann)) <> 1 then raise exception 'goal twice %', pg_temp.got(ann); end if;

  delete from public.push_outbox;
  perform set_config('request.jwt.claim.sub', ann::text, true);
  perform public.city_browse('NO', 'oslo');
  perform set_config('request.jwt.claim.sub', '', true);
  select id into spot from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id limit 1;
  select kind into k from private.funding_kinds where not owned order by kind limit 1;
  insert into private.city_funding (country_code, city_id, kind, target, expires_at) values ('NO', 'oslo', k, 1000, now()) returning id into fid;
  insert into private.city_pledges (funding_id, funder_id, amount) values (fid, ben, 100);
  update private.city_funding set status = 'expired' where id = fid;
  if pg_temp.got(ben) <> array['Your pledge is back'] then raise exception 'refund %', pg_temp.got(ben); end if;

  delete from public.push_outbox;
  delete from private.city_funding where id = fid;
  insert into private.city_funding (country_code, city_id, kind, place_id, target, status, expires_at) values ('NO', 'oslo', k, spot, 1000, 'funded', now()) returning id into fid;
  insert into private.city_pledges (funding_id, funder_id, amount) values (fid, ben, 1000);
  delete from private.city_landmarks where country_code = 'NO' and city_id = 'oslo' and kind = 'theatre';
  delete from private.city_landmarks where place_id = spot;
  insert into private.city_landmarks (place_id, country_code, city_id, kind) values (spot, 'NO', 'oslo', 'theatre');
  delete from public.push_outbox;
  update private.city_landmarks set opened_at = now() where place_id = spot;
  if pg_temp.got(ben) <> array['A project you funded is open'] then raise exception 'project open %', pg_temp.got(ben); end if;

  perform set_config('request.jwt.claim.sub', ann::text, true);
  begin perform public.admin_activity(30); exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'a player read the activity numbers'; end if;
  if has_function_privilege('anon', 'public.admin_activity(int)', 'execute') then raise exception 'anon may call admin_activity'; end if;
  insert into public.admins (user_id) values (boss);
  perform set_config('request.jwt.claim.sub', boss::text, true);
  r := public.admin_activity(30);
  if not (r -> 'rows' @> '[{"group": "Shared goal", "title": "Players adding units", "value": 2}]') then raise exception 'activity %', r; end if;
  if not (r -> 'rows' @> '[{"group": "Funding", "title": "Goals reached", "value": 0}]') then raise exception 'activity funding %', r; end if;
end $$;
