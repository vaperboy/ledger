\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, level, game_week, created_at, last_seen_at) values (u, nm, true, 'NO', 20, 40, now() - interval '100 days', now());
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
  ann uuid := pg_temp.mk('Ann Like'); ben uuid := pg_temp.mk('Ben Like'); r jsonb;
begin
  insert into public.home_shows (owner_id, home_key, visit) values (ben, 'b1', '{"museum":true,"countryCode":"NO"}'::jsonb);
  perform pg_temp.as_user(ann);
  r := public.museum_like(ben);
  r := public.museum_like(ben);
  if (r->>'likes')::int <> 1 then raise exception 'a like counted twice: %', r; end if;
  r := public.museum_visit(ben);
  if (r->>'likes')::int <> 1 or (r->>'liked')::boolean is not true then raise exception 'visit misses the like: %', r; end if;
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.museum_like(%L)', ben), 'not_found');

  insert into public.help_points (helper_id, helped_id, kind, ref, points) values (ann, ben, 'sponsor', 'x1', 10);
  perform pg_temp.as_user(ann);
  r := public.helpful_ranking(10);
  if r->'mine'->>'was' is not null then raise exception 'no past rank on the first day: %', r; end if;
  update public.help_ranks set day = day - 5, place = 3 where player_id = ann;
  r := public.helpful_ranking(10);
  if (r->'mine'->>'was')::int <> 3 or (r->'rows'->0->>'was')::int <> 3 then raise exception 'past rank missing: %', r; end if;

  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (ben, 'own.1', 'Ben Bakery', 'Bakery', 'Oslo', 'NO');
  update public.company_first_seen set first_seen = now() - interval '20 days' where owner_id = ben;
  delete from public.companies_public where owner_id = ben;
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (ben, 'own.1', 'Ben Bakery', 'Bakery', 'Oslo', 'NO');
  r := public.sponsor_company_card(ben, 'own.1');
  if (r->>'day')::int <> 21 then raise exception 'company age reset by a sync: %', r; end if;
end $$;
