create or replace function private.city_job_supply(cc text, p_city text) returns int language sql stable security definer set search_path = '' as $$
  select greatest(private.city_num('jobHeadsFloor')::int, (population::bigint * 1000 / private.city_num('jobPeoplePerHead'))::int)
    from public.city_cities where country_code = cc and city_id = p_city;
$$;
