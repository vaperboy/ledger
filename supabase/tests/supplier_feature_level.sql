do $$
begin
  if (select level from public.feature_levels where feature = 'suppliers') <> 6 then raise exception 'suppliers open at level 6'; end if;
  if (select count(*) from public.feature_levels where level = 6) <> 2 then raise exception 'level 6 opens insurance and suppliers'; end if;
  if not exists (select 1 from public.feature_levels where feature = 'insurance' and level = 6) then raise exception 'insurance stays at level 6'; end if;
end $$;
