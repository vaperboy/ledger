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
  boss uuid := pg_temp.mk('Boss Work'); r jsonb; spot text; supply int; f numeric; n int; blocks int; town text;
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
  if (select population from public.city_cities where country_code = 'NO' and city_id = 'oslo') <> 710 or supply <> 18 then raise exception 'a city of 710 thousand has 18 workers per job, got %', supply; end if;
  if exists (select 1 from public.city_cities c where private.city_job_supply(c.country_code, c.city_id) <> greatest(8, round(c.population * 1000 / 40000.0)::int)) then
    raise exception 'workers per job do not follow the number of people';
  end if;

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
  perform pg_temp.fails('select public.city_admin_add(''x'', ''tram'')', 'not_admin');
  perform pg_temp.fails('select public.city_admin_shop_tax(''NO'', ''oslo'', 30)', 'not_admin');
  perform pg_temp.fails('select public.city_admin_remove(1)', 'not_admin');
  perform pg_temp.fails('select public.city_admin_tax(''NO'', ''oslo'', 2, 200)', 'not_admin');
  perform public.city_browse('NO', 'oslo');

  perform pg_temp.as_user(boss);
  perform pg_temp.fails('select public.city_admin_next_town(''NO'')', 'city_not_full');
  select p.id into spot from public.city_places p join public.city_areas a using (country_code, city_id, area)
   where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 2 and p.block < a.blocks order by p.block, p.lot limit 1;
  r := public.city_admin_add(spot, 'tram');
  perform public.city_admin_add(spot, 'park');
  perform pg_temp.fails(format('select public.city_admin_add(%L, ''park'')', spot), 'no_room');
  perform pg_temp.fails('select public.city_admin_add(''nowhere'', ''park'')', 'invalid_place');
  if jsonb_array_length(public.city_additions('NO', 'oslo') -> 'additions') <> 2 then raise exception 'additions missing'; end if;
  perform public.city_admin_remove((r ->> 'id')::bigint);
  if jsonb_array_length(public.city_additions('NO', 'oslo') -> 'additions') <> 1 then raise exception 'addition not removed'; end if;
  perform pg_temp.fails(format('select public.city_admin_add(%L, ''castle'')', spot), 'invalid_request');
  perform public.city_admin_shop_tax('NO', 'oslo', 30);
  if (public.city_job_market('NO', 'oslo') ->> 'shopTax')::int <> 0 then raise exception 'shop tax started without notice'; end if;
  update public.city_shop_tax set next_from = now() - interval '1 second';
  if (public.city_job_market('NO', 'oslo') ->> 'shopTax')::int <> 30 then raise exception 'shop tax not in force'; end if;
  perform pg_temp.fails('select public.city_admin_shop_tax(''NO'', ''oslo'', 81)', 'invalid_request');

  select a.blocks into blocks from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 2;
  r := public.city_admin_street('NO', 'oslo', 2);
  if (r ->> 'blocks')::int <= blocks then raise exception 'no new street % %', r, blocks; end if;
  perform public.city_admin_tax('NO', 'oslo', 2, 200);

  update public.city_areas a set blocks = private.city_border('NO', 'oslo', a.area) where a.country_code = 'NO' and a.city_id = 'oslo';
  insert into public.city_areas (country_code, city_id, area, blocks)
    select 'NO', 'oslo', k.area, private.city_border('NO', 'oslo', k.area) from public.city_area_kinds k on conflict do nothing;
  perform pg_temp.fails('select public.city_admin_street(''NO'', ''oslo'', 2)', 'at_border');
  r := public.city_admin_state('NO');
  if (r -> 'cities' -> 0 ->> 'total')::int <= 0 or r -> 'candidate' ->> 'name' is null then raise exception 'state wrong %', r; end if;
  r := public.city_admin_next_town('NO', true);
  town := r ->> 'city';
  if exists (select 1 from public.city_opened where country_code = 'NO' and city_id = town) then raise exception 'town opened without notice'; end if;
  if public.city_admin_state('NO') -> 'next' ->> 'name' is null then raise exception 'next town not waiting'; end if;
  perform pg_temp.fails('select public.city_admin_next_town(''NO'', true)', 'town_opening');
  select count(*) into n from public.admin_audit where actor_id = boss and action in ('city_add', 'city_remove', 'city_street', 'city_tax', 'city_next_town', 'city_shop_tax');
  if n <> 7 then raise exception 'actions not logged %', n; end if;
end $$;
