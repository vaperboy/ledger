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
declare ann uuid := pg_temp.mk('Ann Owner'); ben uuid := pg_temp.mk('Ben Baker'); spot text; r jsonb;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select id into spot from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id limit 1;
  insert into public.companies_public (owner_id, company_key, name, trade, city, country, staff) values (ben, 'own.1', 'Quay Bakery', 'bakery', 'Oslo', 'NO', 14);
  if public.city_company_card(spot) is not null then raise exception 'card for an empty place'; end if;
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, company_since) values (spot, ben, 'lease', 'city', 'own.1', now() - interval '104 days');
  update public.city_holds set company_since = now() - interval '104 days' where place_id = spot;
  r := public.city_company_card(spot);
  if r ->> 'name' <> 'Quay Bakery' or (r ->> 'staff')::int <> 14 or (r ->> 'openDays')::int <> 104 or r ? 'rating' then raise exception 'card %', r; end if;
  perform pg_temp.as_user(ben);
  if public.city_company_card(spot) is not null then raise exception 'own card'; end if;
end $$;
