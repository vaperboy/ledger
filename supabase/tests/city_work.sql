\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.shop(u uuid, k text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, 'Shop ' || k, 'Cafe', 'oslo', 'NO');
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Work'); ben uuid := pg_temp.mk('Ben Work'); cat uuid := pg_temp.mk('Cat Work'); dan uuid := pg_temp.mk('Dan Work');
  boss uuid := pg_temp.mk('Boss Work'); r jsonb; supply int; f numeric; n int; blocks int; town text;
begin
  insert into public.admins (user_id) values (boss);

  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.city_job_market(''NO'', ''oslo'')', 'not_signed_in');
  perform pg_temp.fails('select public.city_staff_report(''[]'')', 'not_signed_in');

  perform pg_temp.shop(ann, 'own.1');
  perform pg_temp.shop(ben, 'own.1');
  perform pg_temp.shop(cat, 'own.1');
  perform pg_temp.shop(dan, 'own.1');
  supply := private.city_job_supply('NO', 'oslo');

  perform pg_temp.as_user(ann);
  r := public.city_staff_report('[{"company":"own.1","role":"chef","heads":1000},{"company":"own.9","role":"chef","heads":3}]');
  if (r ->> 'rows')::int <> 1 then raise exception 'unknown company counted %', r; end if;
  r := public.city_job_market('NO', 'oslo');
  if (r -> 'roles' -> 'chef' ->> 'factor')::numeric <> 1 then raise exception 'one player raised wages %', r; end if;
  perform pg_temp.fails('select public.city_staff_report(''[{"company":"own.1","role":"chef","heads":-2}]'')', 'invalid_request');
  perform pg_temp.fails('select public.city_staff_report(''{}'')', 'invalid_request');

  perform pg_temp.as_user(ben);
  perform public.city_staff_report('[{"company":"own.1","role":"chef","heads":30}]');
  perform pg_temp.as_user(cat);
  perform public.city_staff_report('[{"company":"own.1","role":"chef","heads":30}]');
  perform pg_temp.as_user(dan);
  perform public.city_staff_report('[{"company":"own.1","role":"chef","heads":30}]');
  r := public.city_job_market('NO', 'oslo');
  f := (r -> 'roles' -> 'chef' ->> 'factor')::numeric;
  if f <= 1 or f > 1.2 or (r -> 'roles' -> 'chef' ->> 'supply')::int <> supply then raise exception 'demand did not raise wages %', r; end if;

  update public.city_staff_posts set updated_at = now() - interval '30 days';
  if public.city_job_market('NO', 'oslo') -> 'roles' <> '{}'::jsonb then raise exception 'old posts still count'; end if;

  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select public.city_admin_state(''NO'')', 'not_admin');
  perform pg_temp.fails('select public.city_admin_next_town(''NO'')', 'not_admin');
  perform pg_temp.fails('select public.city_admin_street(''NO'', ''oslo'', 2)', 'not_admin');
  perform pg_temp.fails('select public.city_admin_add(''NO'', ''oslo'', 2, ''tram'')', 'not_admin');
  perform pg_temp.fails('select public.city_admin_remove(1)', 'not_admin');
  perform pg_temp.fails('select public.city_admin_tax(''NO'', ''oslo'', 2, 200)', 'not_admin');
  perform public.city_browse('NO', 'oslo');

  perform pg_temp.as_user(boss);
  perform pg_temp.fails('select public.city_admin_next_town(''NO'')', 'city_not_full');
  r := public.city_admin_add('NO', 'oslo', 2, 'tram');
  perform public.city_admin_add('NO', 'oslo', 2, 'park');
  if jsonb_array_length(public.city_additions('NO', 'oslo') -> 'additions') <> 2 then raise exception 'additions missing'; end if;
  perform public.city_admin_remove((r ->> 'id')::bigint);
  if jsonb_array_length(public.city_additions('NO', 'oslo') -> 'additions') <> 1 then raise exception 'addition not removed'; end if;
  perform pg_temp.fails('select public.city_admin_add(''NO'', ''oslo'', 2, ''castle'')', 'invalid_request');

  select a.blocks into blocks from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 2;
  r := public.city_admin_street('NO', 'oslo', 2);
  if (r ->> 'blocks')::int <= blocks then raise exception 'no new street % %', r, blocks; end if;
  perform public.city_admin_tax('NO', 'oslo', 2, 200);

  update public.city_areas a set blocks = private.city_border('NO', 'oslo', a.area) where a.country_code = 'NO' and a.city_id = 'oslo';
  insert into public.city_areas (country_code, city_id, area, blocks)
    select 'NO', 'oslo', k.area, private.city_border('NO', 'oslo', k.area) from public.city_area_kinds k on conflict do nothing;
  perform pg_temp.fails('select public.city_admin_street(''NO'', ''oslo'', 2)', 'at_border');
  r := public.city_admin_next_town('NO');
  town := r ->> 'city';
  if not exists (select 1 from public.city_opened where country_code = 'NO' and city_id = town) then raise exception 'town not opened %', r; end if;
  r := public.city_admin_state('NO');
  if jsonb_array_length(r -> 'cities') <> 2 then raise exception 'state wrong %', r; end if;

  select count(*) into n from public.admin_audit where actor_id = boss and action in ('city_add', 'city_remove', 'city_street', 'city_tax', 'city_next_town');
  if n <> 6 then raise exception 'actions not logged %', n; end if;
end $$;
