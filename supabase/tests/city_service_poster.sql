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

do $$
declare ann uuid := pg_temp.mk('Ann Owner'); spot text; made uuid; town uuid; r jsonb;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select id into spot from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id limit 1;
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at) values (spot, ann, 'burstPipe', now() + interval '3 days') returning id into made;
  select private.city_service_job_json(j) into r from public.city_service_jobs j where j.id = made;
  if r ->> 'poster' <> 'Ann Owner' or (r ->> 'government')::boolean then raise exception 'poster %', r; end if;
  update public.city_service_jobs set owner_id = null where id = made;
  select private.city_service_job_json(j) into r from public.city_service_jobs j where j.id = made;
  if r ->> 'poster' is not null or not (r ->> 'government')::boolean then raise exception 'town job %', r; end if;
end $$;
