create or replace function private.race_average(growth numeric, start_week int, end_week int) returns numeric language sql immutable set search_path = '' as $$
  select case when end_week is null or end_week = start_week then 0 else round(growth / greatest(4, coalesce(end_week - start_week, 4)), 4) end;
$$;
