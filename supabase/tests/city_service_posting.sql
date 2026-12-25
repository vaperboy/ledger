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
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['auction', 'bid', 'property']);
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

create function pg_temp.job(u uuid, k text) returns uuid language plpgsql as $$
declare p public.city_places; made uuid;
begin
  select q.* into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0
    and not exists (select 1 from public.city_service_jobs j where j.place_id = q.id) order by q.id limit 1;
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at) values (p.id, u, k, now() + interval '3 days') returning id into made;
  return made;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Owner'); pip uuid := pg_temp.mk('Pip Plumber');
  j uuid; bal numeric; r jsonb; fee bigint;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(ann, 'own.1', 'cafe');
  delete from public.companies_public c where c.owner_id <> ann and private.city_trade_id(c.trade) = 'security';

  j := pg_temp.job(ann, 'alarm');
  r := public.city_service_inbox() -> 'jobs' -> 0;
  if (r ->> 'nobody')::boolean is distinct from true then raise exception 'nobody can come: %', r; end if;
  if (r -> 'tradeMarkets' ->> 'security')::int <> 500 then raise exception 'trade price: %', r; end if;
  bal := private.money_balance(ann);
  if public.city_service_advertise(j) <> 0 then raise exception 'a fee with nobody to come'; end if;
  if private.money_balance(ann) <> bal then raise exception 'money taken with nobody to come'; end if;
  if (select stage from public.city_service_jobs where id = j) <> 'advertised' then raise exception 'not posted'; end if;

  perform pg_temp.firm(pip, 'own.1', 'plumber');
  j := pg_temp.job(ann, 'burstPipe');
  select x into r from jsonb_array_elements(public.city_service_inbox() -> 'jobs') x where x ->> 'id' = j::text;
  if (r ->> 'nobody')::boolean is distinct from false then raise exception 'a plumber can come: %', r; end if;
  bal := private.money_balance(ann);
  fee := public.city_service_advertise(j);
  if fee <> 105 or private.money_balance(ann) <> bal - 105 then raise exception 'advert fee % moved %', fee, bal - private.money_balance(ann); end if;
end $$;
