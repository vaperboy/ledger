do $$
begin
  if exists (select 1 from public.feature_levels where feature = 'suppliers') then raise exception 'suppliers open from the start'; end if;
  if exists (select 1 from public.feature_levels where feature = 'insurance') then raise exception 'insurance open from the start'; end if;
end $$;
