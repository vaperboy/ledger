update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '200 days', now());
  return u;
end $$;

create function pg_temp.company(u uuid, k text, p_city text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    select u, k, 'Firm ' || k, name, p_city, 'NO' from public.city_trades where trade = 'cafe';
$$;

do $$
declare old uuid := pg_temp.mk('Saved Player'); holder uuid := pg_temp.mk('Bergen Holder'); there text; r jsonb;
begin
  delete from public.city_opened where country_code = 'NO';
  perform pg_temp.company(old, 'own.1', 'Oslo');
  perform pg_temp.company(old, 'own.2', 'Bergen');
  perform private.city_snapshot_companies();
  perform private.city_open('NO', 'bergen', 0);
  select p.id into there from public.city_places p where p.country_code = 'NO' and p.city_id = 'bergen' and p.role = 'plot' order by p.block, p.lot limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source, billed_until) values (there, holder, 'own', 'city', now() + interval '400 days');

  perform pg_temp.as_user(old);
  r := public.city_register('["own.1", "own.2"]');
  if jsonb_array_length(r -> 'placements') <> 1 or (r -> 'placements' -> 0 ->> 'company') <> 'own.1' or (r ->> 'skipped')::int <> 1 then raise exception 'register wrong %', r; end if;
  if exists (select 1 from public.city_opened where country_code = 'NO' and city_id <> 'oslo') then raise exception 'a saved company opened a town'; end if;
  if (select p.city_id from public.city_holds h join public.city_places p on p.id = h.place_id where h.owner_id = old) <> 'oslo' then raise exception 'not in the capital'; end if;
  if not exists (select 1 from public.city_holds where place_id = there and owner_id = holder) then raise exception 'a holding was taken away'; end if;
  if (select o ->> 'open' from jsonb_array_elements(public.city_list('NO') -> 'cities') o where o ->> 'city' = 'bergen') <> 'false' then raise exception 'bergen reads as open'; end if;
end $$;
