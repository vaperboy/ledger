insert into public.city_rules (key, value) values
  ('jobPeoplePerHead', 40000), ('jobHeadsFloor', 8), ('jobWageSpan', 0.25), ('jobWageMost', 0.2), ('jobPostDays', 14), ('jobCompanyMost', 30)
on conflict (key) do update set value = excluded.value;

create table public.city_staff_posts (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  role text not null check (role ~ '^[A-Za-z0-9_-]{1,32}$'),
  country_code text not null,
  city_id text not null,
  heads int not null check (heads between 1 and 1000),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_key, role),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create index city_staff_posts_city on public.city_staff_posts (country_code, city_id, role);
alter table public.city_staff_posts enable row level security;
revoke all on public.city_staff_posts from anon, authenticated;

create table public.city_additions (
  id bigint generated always as identity primary key,
  country_code text not null,
  city_id text not null,
  place_id text not null references public.city_places (id) on delete cascade,
  kind text not null check (kind in ('tram', 'park')),
  created_at timestamptz not null default now(),
  unique (place_id, kind),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create index city_additions_city on public.city_additions (country_code, city_id);
alter table public.city_additions enable row level security;
revoke all on public.city_additions from anon, authenticated;

create function private.city_job_supply(cc text, p_city text) returns int language sql stable security definer set search_path = '' as $$
  select greatest(private.city_num('jobHeadsFloor')::int, (population / private.city_num('jobPeoplePerHead'))::int)
    from public.city_cities where country_code = cc and city_id = p_city;
$$;

create function private.city_job_wanted(cc text, p_city text) returns table (role text, wanted int) language sql stable security definer set search_path = '' as $$
  select x.role, sum(x.mine)::int from (
    select j.role, j.owner_id, least(sum(j.heads)::int, (private.city_job_supply(cc, p_city) + 1) / 2) as mine
      from public.city_staff_posts j
     where j.country_code = cc and j.city_id = p_city and not private.is_computer(j.owner_id)
       and j.updated_at > now() - make_interval(days => private.city_num('jobPostDays')::int)
     group by j.role, j.owner_id) x
   group by x.role;
$$;

create table public.city_shop_tax (
  country_code text not null,
  city_id text not null,
  permille int not null default 0 check (permille between 0 and 80),
  next_permille int check (next_permille between 0 and 80),
  next_from timestamptz,
  primary key (country_code, city_id),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
alter table public.city_shop_tax enable row level security;
revoke all on public.city_shop_tax from anon, authenticated;

create function private.city_shop_permille(cc text, p_city text) returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select case when next_from is not null and next_from <= now() then next_permille else permille end
    from public.city_shop_tax where country_code = cc and city_id = p_city), 0);
$$;

create function public.city_job_market(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare supply int; res jsonb;
begin
  perform private.require_player();
  supply := private.city_job_supply(p_country, p_city);
  if supply is null then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  select coalesce(jsonb_object_agg(w.role, jsonb_build_object('wanted', w.wanted, 'supply', supply,
      'factor', round(1 + least(private.city_num('jobWageMost'), private.city_num('jobWageSpan') * greatest(0, w.wanted - supply) / supply), 3))), '{}'::jsonb)
    into res from private.city_job_wanted(p_country, p_city) w;
  return jsonb_build_object('roles', res, 'shopTax', private.city_shop_permille(p_country, p_city));
end $$;

create function public.city_staff_report(p_rows jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int;
begin
  perform private.city_user_lock(uid);
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 600 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if exists (select 1 from jsonb_array_elements(p_rows) e where jsonb_typeof(e) <> 'object'
      or coalesce(e ->> 'company', '') = '' or coalesce(e ->> 'role', '') !~ '^[A-Za-z0-9_-]{1,32}$' or coalesce(e ->> 'heads', '') !~ '^[0-9]{1,4}$') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  delete from public.city_staff_posts where owner_id = uid;
  insert into public.city_staff_posts (owner_id, company_key, role, country_code, city_id, heads)
    select uid, c.company_key, x.role, c.country, y.city_id, least(x.heads, private.city_num('jobCompanyMost')::int)
      from (select e ->> 'company' as company, e ->> 'role' as role, max((e ->> 'heads')::int) as heads from jsonb_array_elements(p_rows) e group by 1, 2) x
      join public.companies_public c on c.owner_id = uid and c.company_key = x.company
      cross join lateral (select t.city_id from public.city_cities t where t.country_code = c.country and (t.city_id = c.city or t.name = c.city)
        order by (t.city_id = c.city) desc, t.city_id limit 1) y
     where x.heads > 0;
  get diagnostics n = row_count;
  return jsonb_build_object('rows', n);
end $$;

create function public.city_additions(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_player();
  return jsonb_build_object('additions', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'placeID', a.place_id, 'kind', a.kind) order by a.id)
    from public.city_additions a where a.country_code = p_country and a.city_id = p_city), '[]'::jsonb));
end $$;

create function private.city_admin_note(actor uuid, act text, cc text, p_city text, before_v jsonb, after_v jsonb) returns void language sql security definer set search_path = '' as $$
  select private.audit(actor, act, cc || '.' || p_city, before_v, after_v, '');
$$;

create function private.city_admin_town(cc text, p_city text) returns jsonb language sql stable security definer set search_path = '' as $$
  with open_places as (
    select p.id, p.floor_m2, p.role, (h.place_id is not null) as held, h.since
      from public.city_places p
      join public.city_areas a on a.country_code = p.country_code and a.city_id = p.city_id and a.area = p.area and p.block < a.blocks
      left join public.city_holds h on h.place_id = p.id
     where p.country_code = cc and p.city_id = p_city),
  n as (
    select count(*)::int as total,
           count(*) filter (where held or role in ('home', 'public'))::int as used,
           count(*) filter (where not held and role not in ('home', 'public') and floor_m2 > 0)::int as ready,
           count(*) filter (where not held and role not in ('home', 'public') and floor_m2 = 0)::int as plots,
           count(*) filter (where held and since > now() - interval '28 days')::int as recent
      from open_places),
  k as (
    select c.owner_id, private.is_computer(c.owner_id) as game from public.companies_public c, public.city_cities t
     where t.country_code = cc and t.city_id = p_city and c.country = cc and (c.city = t.city_id or c.city = t.name)),
  l as (
    select sum(coalesce(a.blocks, private.city_initial(cc, p_city, z.area)))::numeric as blocks, sum(private.city_border(cc, p_city, z.area))::numeric as border
      from public.city_area_kinds z left join public.city_areas a on a.country_code = cc and a.city_id = p_city and a.area = z.area)
  select jsonb_build_object('total', n.total, 'used', n.used, 'ready', n.ready, 'plots', n.plots,
      'players', (select count(distinct owner_id) from k where not game),
      'playerCompanies', (select count(*) from k where not game), 'gameCompanies', (select count(*) from k where game),
      'streetsPercent', floor(100 * least(l.blocks, l.border) / greatest(1, l.border))::int,
      'usedPercent', private.city_occupancy(cc, p_city),
      'weeksToFull', case when n.recent > 0 and ceil(n.total * private.city_num('cityBusyPercent') / 100) > n.used
          then ceil((ceil(n.total * private.city_num('cityBusyPercent') / 100) - n.used) * 4 / n.recent)::int end)
    from n, l;
$$;

create function private.city_next_candidate(cc text) returns public.city_cities language sql stable security definer set search_path = '' as $$
  select c.* from public.city_cities c where c.country_code = cc and not exists (select 1 from public.city_opened o where o.country_code = cc and o.city_id = c.city_id)
   order by c.population desc, c.city_id limit 1;
$$;

create function public.city_admin_state(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare rows jsonb; candidate public.city_cities; newest text; town jsonb;
begin
  perform private.require_admin();
  select coalesce(jsonb_agg(private.city_admin_town(p_country, c.city_id) || jsonb_build_object('city', c.city_id, 'name', c.name,
      'atBorder', private.city_at_border(p_country, c.city_id), 'shopPermille', private.city_shop_permille(p_country, c.city_id),
      'shopNext', (select case when t.next_from > now() then t.next_permille end from public.city_shop_tax t where t.country_code = p_country and t.city_id = c.city_id),
      'shops', (select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id
          where p.country_code = p_country and p.city_id = c.city_id and h.company_key is not null and p.floor_m2 between 1 and 199 and not private.is_computer(h.owner_id)),
      'areas', (select jsonb_agg(jsonb_build_object('area', k.area, 'name', private.city_zone_name(p_country, c.city_id, k.area),
          'blocks', coalesce(a.blocks, private.city_initial(p_country, c.city_id, k.area)), 'border', private.city_border(p_country, c.city_id, k.area),
          'taxPercent', private.city_tax_percent(p_country, c.city_id, k.area)) order by k.area)
        from public.city_area_kinds k left join public.city_areas a on a.country_code = p_country and a.city_id = c.city_id and a.area = k.area),
      'additions', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'placeID', d.place_id, 'kind', d.kind, 'address', p.address) order by d.id)
        from public.city_additions d join public.city_places p on p.id = d.place_id where d.country_code = p_country and d.city_id = c.city_id), '[]'::jsonb)
    ) order by o.opened_at, c.population desc, c.city_id), '[]'::jsonb)
    into rows from public.city_opened o join public.city_cities c on c.country_code = o.country_code and c.city_id = o.city_id where o.country_code = p_country;
  candidate := private.city_next_candidate(p_country);
  select o.city_id into newest from public.city_opened o join public.city_cities c on c.country_code = o.country_code and c.city_id = o.city_id
   where o.country_code = p_country order by o.opened_at desc, c.population, o.city_id desc limit 1;
  if candidate.city_id is not null then
    town := jsonb_build_object('city', candidate.city_id, 'name', candidate.name, 'population', candidate.population,
      'places', (select sum(private.city_initial(p_country, candidate.city_id, k.area)) * private.city_num('lotsPerBlock')::int from public.city_area_kinds k));
  end if;
  return jsonb_build_object('cities', rows, 'candidate', town, 'newest', newest,
    'noticeDays', private.city_num('townNoticeDays')::int, 'busyPercent', private.city_num('cityBusyPercent')::int,
    'next', (select jsonb_build_object('name', c.name, 'opensAt', extract(epoch from n.opens_at))
      from public.city_next n join public.city_cities c on c.country_code = n.country_code and c.city_id = n.city_id where n.country_code = p_country));
end $$;

create function public.city_admin_next_town(p_country text, p_early boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); newest text; candidate public.city_cities; met boolean;
begin
  perform pg_advisory_xact_lock(hashtextextended('city-open:' || p_country, 0));
  if exists (select 1 from public.city_next n where n.country_code = p_country) then raise exception 'town_opening' using errcode = 'P0001'; end if;
  select o.city_id into newest from public.city_opened o join public.city_cities c on c.country_code = o.country_code and c.city_id = o.city_id
   where o.country_code = p_country order by o.opened_at desc, c.population, o.city_id desc limit 1;
  candidate := private.city_next_candidate(p_country);
  if candidate.city_id is null then raise exception 'no_more_towns' using errcode = 'P0001'; end if;
  met := newest is not null and private.city_at_border(p_country, newest) and private.city_occupancy(p_country, newest) >= private.city_num('cityBusyPercent');
  if not met and not coalesce(p_early, false) then raise exception 'city_not_full' using errcode = 'P0001'; end if;
  insert into public.city_next (country_code, city_id, opens_at) values (p_country, candidate.city_id, now() + private.game_days(private.city_num('townNoticeDays')::int));
  perform private.city_announce(p_country, 'A new town is opening', candidate.name || ' opens in ' || private.city_num('townNoticeDays')::int || ' game days.');
  perform private.city_admin_note(me, 'city_next_town', p_country, candidate.city_id, null, jsonb_build_object('town', candidate.name, 'early', not met));
  return jsonb_build_object('city', candidate.city_id, 'name', candidate.name);
end $$;

create function public.city_admin_shop_tax(p_country text, p_city text, p_permille int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); was int; town text;
begin
  select name into town from public.city_cities where country_code = p_country and city_id = p_city;
  if town is null then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  if p_permille is null or p_permille not between 0 and 80 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  was := private.city_shop_permille(p_country, p_city);
  insert into public.city_shop_tax (country_code, city_id, permille, next_permille, next_from) values (p_country, p_city, was, p_permille, now() + private.game_days(7))
    on conflict (country_code, city_id) do update set permille = excluded.permille, next_permille = excluded.next_permille, next_from = excluded.next_from;
  perform private.city_announce(p_country, 'Small shop tax', town || ': ' || trim(to_char(p_permille / 10.0, '990.0')) || ' percent of weekly profit for shops under 200 m2, in 7 game days.');
  perform private.city_admin_note(me, 'city_shop_tax', p_country, p_city, jsonb_build_object('permille', was), jsonb_build_object('permille', p_permille));
  return jsonb_build_object('permille', was, 'next', p_permille);
end $$;

create function public.city_admin_street(p_country text, p_city text, p_area int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); r public.city_areas; most int; now_blocks int;
begin
  if not exists (select 1 from public.city_opened where country_code = p_country and city_id = p_city) then raise exception 'city_closed' using errcode = 'P0001'; end if;
  if p_area is null or p_area not between 0 and 5 then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  r := private.city_open(p_country, p_city, p_area);
  most := private.city_border(p_country, p_city, p_area);
  if r.blocks >= most then raise exception 'at_border' using errcode = 'P0001'; end if;
  update public.city_areas set grow_at = now() where country_code = p_country and city_id = p_city and area = p_area;
  now_blocks := private.city_grow(p_country, p_city, p_area);
  perform private.city_announce(p_country, 'A new street is open', (select name from public.city_cities where country_code = p_country and city_id = p_city)
    || ' has a new street in ' || private.city_zone_name(p_country, p_city, p_area) || '.');
  perform private.city_admin_note(me, 'city_street', p_country, p_city, jsonb_build_object('area', p_area, 'blocks', r.blocks), jsonb_build_object('area', p_area, 'blocks', now_blocks));
  return jsonb_build_object('area', p_area, 'blocks', now_blocks);
end $$;

create function public.city_admin_add(p_place text, p_kind text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); p public.city_places; new_id bigint; town text;
begin
  if p_kind is null or p_kind not in ('tram', 'park') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select q.* into p from public.city_places q join public.city_areas a on a.country_code = q.country_code and a.city_id = q.city_id and a.area = q.area
   where q.id = p_place and q.block < a.blocks;
  if not found then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_additions d join public.city_places o on o.id = d.place_id
       where d.kind = p_kind and o.country_code = p.country_code and o.city_id = p.city_id and o.area = p.area and o.block = p.block) then
    raise exception 'no_room' using errcode = 'P0001';
  end if;
  insert into public.city_additions (country_code, city_id, place_id, kind) values (p.country_code, p.city_id, p.id, p_kind) returning id into new_id;
  select name into town from public.city_cities where country_code = p.country_code and city_id = p.city_id;
  perform private.city_announce(p.country_code, case p_kind when 'tram' then 'A new tram stop' else 'A new park' end,
    town || ' has a new ' || case p_kind when 'tram' then 'tram stop' else 'park' end || ' at ' || p.address || '.');
  perform private.city_admin_note(me, 'city_add', p.country_code, p.city_id, null, jsonb_build_object('id', new_id, 'kind', p_kind, 'address', p.address));
  perform private.push_city(p.country_code, p.city_id, 'town', 'add');
  return jsonb_build_object('id', new_id, 'placeID', p.id, 'kind', p_kind, 'address', p.address);
end $$;

create function public.city_admin_remove(p_id bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); d public.city_additions;
begin
  delete from public.city_additions where id = p_id returning * into d;
  if not found then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.city_admin_note(me, 'city_remove', d.country_code, d.city_id, jsonb_build_object('id', d.id, 'kind', d.kind, 'place', d.place_id), null);
  perform private.push_city(d.country_code, d.city_id, 'town', 'add');
  return jsonb_build_object('id', d.id);
end $$;

create or replace function public.city_admin_tax(p_country text, p_city text, p_area int, p_percent int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); was int;
begin
  if not exists (select 1 from public.city_cities where country_code = p_country and city_id = p_city) then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  if p_area is null or p_area not between 0 and 5 then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  if p_percent is null or p_percent not between 0 and 500 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  was := private.city_tax_percent(p_country, p_city, p_area);
  insert into public.city_area_settings (country_code, city_id, area, tax_percent) values (p_country, p_city, p_area, p_percent)
    on conflict (country_code, city_id, area) do update set tax_percent = excluded.tax_percent;
  perform private.city_admin_note(me, 'city_tax', p_country, p_city, jsonb_build_object('area', p_area, 'taxPercent', was), jsonb_build_object('area', p_area, 'taxPercent', p_percent));
  perform private.push_city(p_country, p_city, 'town', 'tax');
  return jsonb_build_object('country', p_country, 'city', p_city, 'area', p_area, 'taxPercent', p_percent);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('city_job_market', 60, 3000, false, false), ('city_staff_report', 10, 500, false, false), ('city_additions', 60, 3000, false, false),
  ('city_admin_state', 60, 3000, false, false), ('city_admin_next_town', 5, 20, true, true), ('city_admin_street', 10, 200, true, true),
  ('city_admin_add', 20, 200, true, true), ('city_admin_remove', 20, 200, true, true), ('city_admin_shop_tax', 10, 100, true, true)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'cityStaffPosts', private.acct_rows('select * from public.city_staff_posts where owner_id = $1', uid), $a$ || marker);
end $$;

revoke all on function private.city_job_supply(text, text), private.city_job_wanted(text, text), private.city_shop_permille(text, text), private.city_admin_town(text, text), private.city_next_candidate(text), private.city_admin_note(uuid, text, text, text, jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.city_job_market(text, text), public.city_staff_report(jsonb), public.city_additions(text, text), public.city_admin_state(text),
  public.city_admin_next_town(text, boolean), public.city_admin_street(text, text, int), public.city_admin_add(text, text), public.city_admin_remove(bigint), public.city_admin_shop_tax(text, text, int) from public, anon, authenticated;
grant execute on function public.city_job_market(text, text), public.city_staff_report(jsonb), public.city_additions(text, text), public.city_admin_state(text),
  public.city_admin_next_town(text, boolean), public.city_admin_street(text, text, int), public.city_admin_add(text, text), public.city_admin_remove(bigint), public.city_admin_shop_tax(text, text, int) to authenticated;
