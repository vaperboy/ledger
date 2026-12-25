\ir fixtures/market.sql
create function pg_temp.mk(nm text, cats text[] default array['auction', 'city', 'contracts', 'property'], zone text default 'UTC') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now() - interval '1 day');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', cats);
  insert into private.push_players (user_id, timezone) values (u, zone);
  return u;
end $$;
create function pg_temp.got(u uuid) returns text[] language sql as $$
  select coalesce(array_agg(title order by id), '{}') from public.push_outbox where user_id = u;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Events'); ben uuid := pg_temp.mk('Ben Events'); quiet uuid := pg_temp.mk('Quiet Events', array['gift']);
  spot public.city_places; next_door public.city_places; fid uuid;
begin
  perform set_config('request.jwt.claim.sub', ann::text, true);
  perform public.city_browse('NO', 'oslo');
  select p.* into spot from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo'
    and exists (select 1 from public.city_places q where q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.block = p.block and q.id <> p.id)
    and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.id limit 1;
  select q.* into next_door from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.area = spot.area and q.block = spot.block and q.id <> spot.id
    and not exists (select 1 from public.city_holds h where h.place_id = q.id) order by q.id limit 1;
  perform set_config('request.jwt.claim.sub', '', true);
  delete from public.push_outbox;

  insert into public.city_holds (place_id, owner_id, tenure, source, billed_until) values (next_door.id, ben, 'own', 'city', now() + interval '4 days');
  insert into public.city_holds (place_id, owner_id, tenure, source, billed_until, company_key) values (spot.id, ann, 'own', 'city', now() + interval '4 days', 'own.1');
  if pg_temp.got(ben) <> array['An opening party next door'] or pg_temp.got(ann) <> '{}' then raise exception 'opening % %', pg_temp.got(ann), pg_temp.got(ben); end if;

  delete from public.push_outbox;
  insert into private.funding_invites (from_id, to_id, ref) values (ann, quiet, 'x.NO.oslo');
  if pg_temp.got(quiet) <> '{}' then raise exception 'a switched off kind was queued %', pg_temp.got(quiet); end if;

  delete from public.push_outbox;
  insert into private.funding_invites (from_id, to_id, ref) values (ann, ben, 'x.NO.oslo');
  if pg_temp.got(ben) <> array['Ann Events invites you to fund'] then raise exception 'invite %', pg_temp.got(ben); end if;

  delete from public.push_outbox;
  insert into private.city_funding (country_code, city_id, kind, target, expires_at) values ('NO', 'oslo', (select kind from private.funding_kinds where not owned order by kind limit 1), 1000, now() + interval '1 day') returning id into fid;
  insert into private.city_pledges (funding_id, funder_id, amount) values (fid, ben, 1000);
  update private.city_funding set status = 'funded' where id = fid;
  if pg_temp.got(ben) <> array['Funding goal reached'] then raise exception 'funded %', pg_temp.got(ben); end if;

  delete from public.push_outbox;
  insert into private.building_floors (place_id, level, part, landlord_id, ask_rent) values (spot.id, 0, 0, ann, 100);
  update private.building_floors set tenant_id = ben, ask_rent = null, rent = 100, billed_until = now() + interval '1 day' where place_id = spot.id;
  update private.building_floors set notice_at = now() + interval '4 days' where place_id = spot.id;
  update private.building_floors set missed = 1, arrears = 100 where place_id = spot.id;
  delete from private.building_floors where place_id = spot.id;
  if pg_temp.got(ann) <> array['A floor was rented', 'A tenant did not pay', 'A tenant has left'] then raise exception 'landlord %', pg_temp.got(ann); end if;
  if pg_temp.got(ben) <> array['Notice on your floor', 'Rent not paid', 'Your floor lease ended'] then raise exception 'tenant %', pg_temp.got(ben); end if;

  delete from public.push_outbox;
  insert into private.city_centres (place_id, name, units, unit_m2, unit_rent, anchor_m2, anchor_rent) select spot.id, 'Hall', 4, 50, 100, 100, 200;
  insert into private.city_centre_units (place_id, unit, tenant_id, company_key, monthly_rent, deposit, billed_until) values (spot.id, 1, ben, 'own.1', 100, 200, now());
  update private.city_centre_units set missed = 1, arrears = 100 where place_id = spot.id;
  delete from private.city_centre_units where place_id = spot.id;
  if pg_temp.got(ann) <> array['A new tenant', 'A tenant did not pay', 'A centre tenant has left'] then raise exception 'centre owner %', pg_temp.got(ann); end if;
  if pg_temp.got(ben) <> array['Rent not paid', 'You left a shopping centre'] then raise exception 'centre tenant %', pg_temp.got(ben); end if;

  delete from public.push_outbox;
  insert into public.look_listings (look_id, seller_id, method, price, ends_at) values ('hat', ann, 'auction', 10, now() + interval '1 day') returning id into fid;
  insert into private.look_bids (listing_id, bidder_id, amount) values (fid, ben, 20), (fid, ben, 30);
  if cardinality(pg_temp.got(ann)) <> 1 or (pg_temp.got(ann))[1] not like 'A bid on your %' or pg_temp.got(ben) <> '{}' then raise exception 'look bid % %', pg_temp.got(ann), pg_temp.got(ben); end if;
  update public.push_outbox set page = 'map';

  delete from public.push_outbox;
  insert into private.road_projects (key, country_code, city_id, street, kind, room, works) values (gen_random_uuid(), 'NO', 'oslo', '1:Test', 'widen', 1, 0) returning id into fid;
  insert into private.road_takings (project_id, place_id, owner_id, tenure, value, bonus, moving, total, deadline, status)
    values (fid, spot.id, ann, 'own', 1, 0, 0, 1, now(), 'sued');
  update private.road_takings set status = 'paid' where project_id = fid;
  if pg_temp.got(ann) <> array['Your case is decided'] then raise exception 'verdict %', pg_temp.got(ann); end if;

  delete from public.push_outbox;
  update public.city_holds set missed = missed + 1 where place_id = spot.id;
  if pg_temp.got(ann) <> array['Rent not paid'] then raise exception 'city rent %', pg_temp.got(ann); end if;

  if exists (select 1 from public.push_outbox where length(title) > 60 or page not in ('map', 'city')) then raise exception 'long title or no page'; end if;
end $$;

do $$
declare
  zone text; u uuid; got jsonb;
begin
  select name into zone from pg_timezone_names where name like 'Etc/%' and extract(hour from now() at time zone name) = 23 limit 1;
  u := pg_temp.mk('Night Events', array['city'], zone);
  insert into public.push_outbox (user_id, category, title, body, released_at) values (u, 'city', 'late', 'late', now() - interval '2 hours');
  got := public.claim_push_batch(500);
  if exists (select 1 from jsonb_array_elements(got) x where x ->> 'title' = 'late') then raise exception 'sent in quiet hours %', got; end if;
  select name into zone from pg_timezone_names where name like 'Etc/%' and extract(hour from now() at time zone name) = 12 limit 1;
  update private.push_players set timezone = zone where user_id = u;
  got := public.claim_push_batch(500);
  if not exists (select 1 from jsonb_array_elements(got) x where x ->> 'title' = 'late') then raise exception 'held after quiet hours %', got; end if;
end $$;

do $$
declare
  u uuid := pg_temp.mk('Cap Events', array['city']); i int; base timestamptz := '2027-03-10 09:00 UTC';
begin
  for i in 1..6 loop
    perform private.push_to(u, 'city', 'n' || i, 'body', 'cap:' || i, 'map');
    update public.push_outbox set created_at = base where user_id = u and released_at is null and sent_at is null;
    perform private.push_release(base + (i || ' hours')::interval);
  end loop;
  perform private.push_release(base + interval '10 hours');
  if (select count(*) from public.push_outbox where user_id = u and released_at is not null) <> 3 then
    raise exception 'cap %', (select array_agg(title) from public.push_outbox where user_id = u and released_at is not null);
  end if;
end $$;
