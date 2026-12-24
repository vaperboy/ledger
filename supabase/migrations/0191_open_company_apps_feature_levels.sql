drop trigger if exists market_listings_feature_gate on public.market_listings;
drop trigger if exists market_offers_feature_gate on public.market_offers;

delete from public.feature_levels where feature in (
-- feature_levels:removed:begin
  'airStay',
  'insurance',
  'management',
  'marketing',
  'marketplace',
  'phone'
-- feature_levels:removed:end
);

insert into public.feature_levels (feature, level) values
-- feature_levels:begin
  ('store', 2),
  ('auctions', 3),
  ('rivals', 4),
  ('newCompany', 5),
  ('group', 7),
  ('rankings', 9),
  ('research', 11),
  ('weeklyPlan', 14),
  ('bigTrades', 16),
  ('chain', 17),
  ('franchise', 18),
  ('jointVentures', 19),
  ('abroad', 21),
  ('luxury', 22)
-- feature_levels:end
on conflict (feature) do update set level = excluded.level;
