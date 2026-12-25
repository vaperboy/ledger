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
  ann uuid := pg_temp.mk('Ann Read'); ben uuid := pg_temp.mk('Ben Read'); r jsonb;
begin
  insert into public.sponsorships (sponsor_id, recipient_id, company_key, company_name, amount) values (ann, ben, 'own.1', 'Ben Works', 20000);
  perform pg_temp.as_user(ann);
  r := public.sponsor_room(ben);
  if (r->>'received')::bigint <> 20000 or (r->>'pairLeft')::bigint <> private.late_num('sp.pairMonth') - 20000 then raise exception 'room wrong: %', r; end if;
  if r->'sponsors'->>0 <> 'Ann Read' then raise exception 'sponsor name missing: %', r; end if;
  insert into public.home_shows (owner_id, home_key, visit) values (ben, 'b1', '{"museum":true,"countryCode":"NO"}'::jsonb);
  perform public.museum_visit(ben);
  perform pg_temp.as_user(ben);
  r := public.my_museum_visits();
  if (r->>'count')::int <> 1 or r->'people'->0->>'name' <> 'Ann Read' then raise exception 'visits wrong: %', r; end if;
end $$;
