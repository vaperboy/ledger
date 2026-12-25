insert into public.feature_levels (feature, level) values
-- feature_levels:begin
  ('chain', 6)
-- feature_levels:end
on conflict (feature) do update set level = excluded.level;
