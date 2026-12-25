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
declare ann uuid := pg_temp.mk('Ann Tax'); ben uuid := pg_temp.mk('Ben Tax'); boss uuid := pg_temp.mk('Boss Tax'); town jsonb; spots text[];
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select array_agg(id) into spots from (select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.floor_m2 between 1 and 199
    and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.id limit 2) x;
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key) values (spots[1], ann, 'lease', 'city', 'own.1'), (spots[2], ben, 'lease', 'city', 'own.1');

  perform public.report_city_shop_tax('NO', 'oslo', 'own.1', 300);
  if exists (select 1 from public.city_shop_tax_paid) then raise exception 'a payment was kept while there is no tax'; end if;

  insert into public.city_shop_tax (country_code, city_id, permille) values ('NO', 'oslo', 30);
  perform public.report_city_shop_tax('NO', 'oslo', 'own.1', 300);
  perform public.report_city_shop_tax('NO', 'oslo', 'own.1', 400);
  perform public.report_city_shop_tax('NO', 'oslo', 'own.7', 900000);
  perform pg_temp.fails('select public.report_city_shop_tax(''NO'', ''oslo'', ''own.1'', -1)', 'invalid_value');
  perform pg_temp.as_user(ben);
  perform public.report_city_shop_tax('NO', 'oslo', 'own.1', 1000);

  perform pg_temp.as_user(boss);
  select v into town from jsonb_array_elements(public.city_admin_state('NO') -> 'cities') v where v ->> 'city' = 'oslo';
  if (town ->> 'shopPays')::int <> 400 or (town ->> 'shopBudget')::int <> 1400 then raise exception 'tax figures: % %', town -> 'shopPays', town -> 'shopBudget'; end if;
  update public.city_shop_tax_paid set reported_at = now() - interval '20 days';
  select v into town from jsonb_array_elements(public.city_admin_state('NO') -> 'cities') v where v ->> 'city' = 'oslo';
  if town -> 'shopBudget' <> 'null'::jsonb then raise exception 'old payments still count'; end if;
end $$;
