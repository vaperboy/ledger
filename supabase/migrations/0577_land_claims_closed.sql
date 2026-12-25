insert into public.player_market_rules (key, value, minimum, maximum) values ('land.claims_open', 0, 0, 1) on conflict (key) do nothing;

CREATE OR REPLACE FUNCTION public.land_claim(p_key uuid, p_country text, p_city text, p_district text, p_m2 integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); c public.land_countries; p public.land_plots; total bigint; factor numeric; repeated boolean := false;
begin
  perform private.require_free(uid, 'trade');
  if p_key is null or p_country is null or p_city is null or char_length(p_city) not between 1 and 64
     or p_district is null or char_length(p_district) not between 1 and 64 or p_m2 is null then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.land_user_lock(uid);
  select * into p from public.land_plots where claimed_by = uid and claim_key = p_key;
  repeated := found;
  if repeated then
    if p.country_code <> p_country or p.city <> p_city or p.district <> p_district or p.m2 <> p_m2 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    c := private.land_lock(p_country);
    perform private.land_expire(p_country);
    select * into p from public.land_plots where id = p.id;
  else
    if private.pm_num('land.claims_open') < 1 then raise exception 'land_closed' using errcode = 'P0001'; end if;
    if p_m2 < private.pm_num('land.min_m2') or p_m2 > private.pm_num('land.max_m2') then raise exception 'invalid_size' using errcode = 'P0001'; end if;
    if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
    if (select count(*) from public.land_plots where claimed_by = uid and created_at > now() - interval '1 hour') >= private.pm_num('land.claim_hour')
       or (select count(*) from public.land_plots where claimed_by = uid and created_at > now() - interval '1 day') >= private.pm_num('land.claim_day') then
      raise exception 'rate_limited' using errcode = 'P0001';
    end if;
    perform private.land_lock(p_country);
    perform private.land_expire(p_country);
    select * into c from public.land_countries where code = p_country;
    total := private.land_total(c.area_km2);
    if p_m2 > total - c.taken_m2 then raise exception 'no_land_left' using errcode = 'P0001', detail = greatest(0, total - c.taken_m2)::text; end if;
    factor := private.land_factor(total, c.taken_m2);
    insert into public.land_plots (owner_id, claimed_by, claim_key, country_code, city, district, m2, source, status, price_factor, expires_at)
      values (uid, uid, p_key, p_country, p_city, p_district, p_m2, 'state', 'held', factor,
              now() + make_interval(mins => private.pm_num('land.hold_minutes')::int))
      returning * into p;
  end if;
  select * into c from public.land_countries where code = p_country;
  return private.land_plot_json(p) || jsonb_build_object('status', case when p.owner_id <> uid then 'transferred' else p.status end,
    'duplicate', repeated, 'leftM2', greatest(0, private.land_total(c.area_km2) - c.taken_m2));
end $function$;
