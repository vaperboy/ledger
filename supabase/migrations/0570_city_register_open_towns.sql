create or replace function public.city_register(p_companies jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done public.city_registrations; k record; t public.city_trades; p public.city_places; placements jsonb := '[]'::jsonb;
  asked text[]; skipped int := 0; n int := 0; town text; a int; res jsonb;
begin
  perform private.city_user_lock(uid);
  select * into done from public.city_registrations where owner_id = uid;
  if found then return done.result || jsonb_build_object('duplicate', true); end if;
  if p_companies is null or jsonb_typeof(p_companies) <> 'array' or jsonb_array_length(p_companies) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select extract(epoch from created_at) from public.profiles where id = uid) > private.city_num('registerBefore')
     or extract(epoch from now()) > private.city_num('registerUntil') then
    raise exception 'city_register_closed' using errcode = 'P0001';
  end if;
  select coalesce(array_agg(distinct x.key), '{}'::text[]) into asked
    from (select case jsonb_typeof(e) when 'string' then e #>> '{}' when 'object' then e ->> 'company' end as key from jsonb_array_elements(p_companies) e) x
   where x.key is not null;
  skipped := (select count(*) from unnest(asked) x where not exists (select 1 from private.city_known_companies c where c.owner_id = uid and c.company_key = x));
  for k in select c.company_key, c.trade, c.country, coalesce(
        (select y.city_id from public.city_cities y where y.country_code = c.country and (y.city_id = c.city or y.name = c.city) order by (y.city_id = c.city) desc, y.city_id limit 1),
        private.city_start(c.country)) as city_id
      from private.city_known_companies c where c.owner_id = uid and c.company_key = any (asked)
     order by c.country, 4, c.company_key loop
    select * into t from public.city_trades where trade = private.city_trade_id(k.trade);
    if not found or k.city_id is null or n >= private.city_num('registerCap')
       or exists (select 1 from public.city_holds where owner_id = uid and company_key = k.company_key) then
      skipped := skipped + 1;
      continue;
    end if;
    town := k.city_id;
    if not private.city_is_open(k.country, town) then
      skipped := skipped + 1;
      continue;
    end if;
    for a in select area from public.city_area_kinds order by area loop
      perform private.city_open(k.country, town, a);
    end loop;
    select q.* into p from public.city_places q
     where q.country_code = k.country and q.city_id = town and t.use = any (q.uses) and q.role not in ('home', 'public') and private.city_place_refusal(q, t.category) is null and not exists (select 1 from public.city_holds h where h.place_id = q.id)
     order by (coalesce(nullif(q.floor_m2, 0), q.land_m2) > t.m2 * 135 / 100), abs(coalesce(nullif(q.floor_m2, 0), q.land_m2) - t.m2), q.base_rent, q.area, q.block, q.lot
     limit 1;
    if not found then
      skipped := skipped + 1;
      continue;
    end if;
    insert into public.city_holds (place_id, owner_id, tenure, source, company_key) values (p.id, uid, 'lease', 'saved', k.company_key);
    n := n + 1;
    placements := placements || jsonb_build_object('company', k.company_key, 'place', p.id);
    perform private.city_grow(k.country, town, p.area);
  end loop;
  res := jsonb_build_object('placements', placements, 'skipped', skipped);
  insert into public.city_registrations (owner_id, result) values (uid, res);
  return res || jsonb_build_object('duplicate', false);
end $$;
