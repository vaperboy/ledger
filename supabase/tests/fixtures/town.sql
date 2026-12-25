create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, cc, now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.world() returns void language plpgsql as $$
begin
  perform private.cp_seed_world();
  perform private.town_seed();
end $$;

create function pg_temp.resident(n int default 0) returns uuid language sql as $$
  select user_id from private.computer_players where resident and country_code = 'NO' order by cp_key offset n limit 1;
$$;

create function pg_temp.hold(uid uuid, p_trade text) returns text language plpgsql as $$
declare spot public.city_places; key text;
begin
  perform private.city_is_open('NO', 'oslo');
  perform private.city_open('NO', 'oslo', 4);
  select p.* into spot from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.floors > 0
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.id limit 1;
  key := 'town.' || private.city_hash(spot.id || uid::text);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    values (uid, key, left(private.display_name(uid) || ' ' || p_trade, 40), p_trade, (select name from public.city_cities where country_code = 'NO' and city_id = 'oslo'), 'NO');
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key) values (spot.id, uid, 'lease', 'city', key);
  return spot.id;
end $$;
