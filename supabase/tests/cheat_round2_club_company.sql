create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at, level)
    values (u, nm, true, 'NO', now() - interval '80 days', now(), 40);
  return u;
end $$;
create function pg_temp.seats(u uuid) returns int language sql as $$ select count(*)::int from public.association_members where owner_id = u $$;

do $$
declare a uuid := pg_temp.mk('Una Unlisted'); h uuid := pg_temp.mk('Hal Honest'); i int;
begin
  insert into public.association_clubs (id, name, region, monthly_fee, discount_cap, standards, owner_name, needs_approval, min_level)
    values ('pg.test000009', 'Round Two', 'NO', 0, 0.05, '{}', 'x', false, 0);
  perform pg_temp.as_user(a);
  for i in 1 .. 20 loop
    perform public.join_club('pg.test000009', i::text, 'Bakery', 'Oslo', 'NO');
    update public.association_members set joined_at = now() - make_interval(mins => 100 - i) where owner_id = a and company_key = i::text;
  end loop;
  if pg_temp.seats(a) > 3 then raise exception 'memberships without a company: %', pg_temp.seats(a); end if;
  if not exists (select 1 from public.association_members where owner_id = a and company_key = '20') then raise exception 'the newest join is kept'; end if;

  perform pg_temp.as_user(h);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    select h, 'own.' || n, 'Firm ' || chr(64 + n), 'Bakery', 'Oslo', 'NO' from generate_series(1, 6) n;
  for i in 1 .. 8 loop
    perform public.join_club('pg.test000009', i::text, 'Bakery', 'Oslo', 'NO');
  end loop;
  if pg_temp.seats(h) <> 8 then raise exception 'six listed companies and two new ones keep their places: %', pg_temp.seats(h); end if;

  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    select h, 'own.' || n, 'Firm ' || chr(64 + n), 'Bakery', 'Oslo', 'NO' from generate_series(9, 14) n;
  for i in 15 .. 20 loop
    perform public.join_club('pg.test000009', i::text, 'Bakery', 'Oslo', 'NO');
  end loop;
  if pg_temp.seats(h) <> 14 then raise exception 'a full company list never loses a place: %', pg_temp.seats(h); end if;
end $$;
