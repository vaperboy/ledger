create table public.city_shop_tax_paid (
  user_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  country_code text not null,
  city_id text not null,
  amount bigint not null check (amount between 0 and 1000000000),
  reported_at timestamptz not null default now(),
  primary key (user_id, company_key)
);
create index city_shop_tax_paid_town on public.city_shop_tax_paid (country_code, city_id, reported_at);
alter table public.city_shop_tax_paid enable row level security;

create function public.report_city_shop_tax(p_country text, p_city text, p_company text, p_amount bigint) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_company is null or char_length(p_company) not between 1 and 64 or p_amount is null or p_amount not between 0 and 1000000000 then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  if private.city_shop_permille(p_country, p_city) = 0 or private.is_computer(uid) then return; end if;
  if not exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id
                  where h.owner_id = uid and h.company_key = p_company and p.country_code = p_country and p.city_id = p_city and p.floor_m2 between 1 and 199) then
    return;
  end if;
  insert into public.city_shop_tax_paid (user_id, company_key, country_code, city_id, amount) values (uid, p_company, p_country, p_city, p_amount)
    on conflict (user_id, company_key) do update set country_code = excluded.country_code, city_id = excluded.city_id, amount = excluded.amount, reported_at = now();
end $$;
revoke all on function public.report_city_shop_tax(text, text, text, bigint) from public, anon;
grant execute on function public.report_city_shop_tax(text, text, text, bigint) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('report_city_shop_tax', 30, 2000, true, true)
  on conflict (rpc) do nothing;

CREATE OR REPLACE FUNCTION public.city_admin_state(p_country text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare rows jsonb; candidate public.city_cities; newest text; town jsonb;
begin
  perform private.require_admin();
  select coalesce(jsonb_agg(private.city_admin_town(p_country, c.city_id) || jsonb_build_object('city', c.city_id, 'name', c.name,
      'atBorder', private.city_at_border(p_country, c.city_id), 'shopPermille', private.city_shop_permille(p_country, c.city_id),
      'shopNext', (select case when t.next_from > now() then t.next_permille end from public.city_shop_tax t where t.country_code = p_country and t.city_id = c.city_id),
      'shops', (select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id
          where p.country_code = p_country and p.city_id = c.city_id and h.company_key is not null and p.floor_m2 between 1 and 199 and not private.is_computer(h.owner_id)),
      'shopPays', (select percentile_disc(0.5) within group (order by t.amount) from public.city_shop_tax_paid t
          join public.profiles pr on pr.id = t.user_id and pr.deleted_at is null
          where t.country_code = p_country and t.city_id = c.city_id and t.reported_at > now() - interval '8 days'),
      'shopBudget', (select sum(t.amount) from public.city_shop_tax_paid t join public.profiles pr on pr.id = t.user_id and pr.deleted_at is null
          where t.country_code = p_country and t.city_id = c.city_id and t.reported_at > now() - interval '8 days'),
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
end $function$;
