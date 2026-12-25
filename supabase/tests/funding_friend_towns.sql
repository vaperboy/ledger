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
declare ann uuid := pg_temp.mk('Ann Owner'); ben uuid := pg_temp.mk('Ben Friend'); eve uuid := pg_temp.mk('Eve Stranger'); r jsonb;
begin
  insert into public.companies_public (owner_id, company_key, name, trade, city, country, updated_at) values
    (ben, 'own.1', 'Old Shop', 'cafe', 'Bergen', 'NO', now() - interval '10 days'),
    (ben, 'own.2', 'New Shop', 'cafe', 'Stavanger', 'NO', now()),
    (eve, 'own.1', 'Eve Shop', 'cafe', 'Oslo', 'NO', now());
  insert into public.friendships (requester_id, addressee_id, status) values (ann, ben, 'accepted');
  perform pg_temp.as_user(ann);
  r := public.funding_friend_towns();
  if r <> jsonb_build_object(ben, 'Stavanger') then raise exception 'towns %', r; end if;
end $$;
