do $$
begin
  if exists (select 1 from public.feature_levels where feature = 'suppliers') then raise exception 'suppliers open from the start'; end if;
  if (select count(*) from public.feature_levels where level = 6) <> 1 then raise exception 'level 6 opens insurance only'; end if;
  if not exists (select 1 from public.feature_levels where feature = 'insurance' and level = 6) then raise exception 'insurance stays at level 6'; end if;
end $$;
