\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, lvl int default 20, wk int default 40, age interval default '100 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, level, game_week, created_at, last_seen_at) values (u, nm, true, 'NO', lvl, wk, now() - age, now());
  perform pg_temp.fund(u, 1000000000000);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', left(nm || ' Works', 40), 'Builder', 'Oslo', 'NO');
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Push'); ben uuid := pg_temp.mk('Ben Push'); ev uuid;
begin
  insert into public.device_tokens (token, user_id, environment, categories)
    select replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['money', 'city', 'property'] from unnest(array[ann, ben]) u;
  insert into public.sponsorships (sponsor_id, recipient_id, company_key, company_name, amount) values (ann, ben, 'own.1', 'Ben Works', 20000);
  if not exists (select 1 from public.push_outbox where user_id = ben and dedupe_key like 'sponsor:%' and page = 'rankings') then raise exception 'sponsor push missing'; end if;
  insert into public.hosted_events (host_id, country_code, city_id, kind, colour, place, held_on, stands, cost)
    values (ann, 'NO', 'oslo', 'gala', 1, 'Hall', (now() at time zone 'utc')::date + 3, 2, 1000) returning id into ev;
  insert into public.event_stands (event_id, owner_id, company_key, name, fee) values (ev, ben, 'own.1', 'Ben Works', 0);
  if not exists (select 1 from public.push_outbox where user_id = ann and dedupe_key like 'stand:%' and page = 'map') then raise exception 'stand push missing'; end if;
end $$;
